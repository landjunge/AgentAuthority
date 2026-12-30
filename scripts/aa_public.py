"""Public packaging only. Fixed approved product revisions, no release credentials."""

import argparse
import hashlib
import importlib.util
import json
import os
import platform
import plistlib
import re
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import urllib.request
import zipfile
from pathlib import Path

MAC = "81ad393dada92506df69e297c00821ed19a4ac1b"
LINUX = "234b7d46d206059cf97948a8e9d9e116087c8422"
RUNTIME = "593734e6a277a7d00166b9253570a83e9a290aa92ca46d6db8ab67f28374f1c9"
PY_SHA = "233f8e15255b3e1d1fd47ea5dd5230dfed803f371138e896e54d98c60ae19f6f"
PY_SIZE = 25030095
URL = (
    "https://github.com/astral-sh/python-build-standalone/releases/download/20261009/"
    "cpython-3.12.15%2B20261009-aarch64-apple-darwin-install_only_stripped.tar.gz"
)
MANIFEST = "PACKAGE-MANIFEST.json"


def require(ok):
    if not ok:
        raise ValueError("Public package verification failed")


def digest(raw):
    return hashlib.sha256(raw).hexdigest()


def output(*args):
    return subprocess.check_output(args, text=True).strip()


def clean(source, commit):
    require(output("git", "-C", source, "rev-parse", "HEAD") == commit)
    require(not output("git", "-C", source, "status", "--porcelain", "--untracked-files=all"))


def public(name, data):
    require(
        not name.startswith("/")
        and not {"..", "", ".git", "__MACOSX", ".DS_Store"} & set(name.split("/"))
    )
    require(
        not name.lower().endswith((".log", ".sqlite", ".db", ".key", ".p12", ".provisionprofile"))
    )
    # CPython ntpath includes a literal Windows path example.
    require(
        not re.search(
            rb"/(?:Users|home)/[\w.-]+/|/private/var/folders/|"
            rb"originalLocalRepository|BEGIN [A-Z ]*PRIVATE KEY|"
            rb"gh[pousr]_[a-zA-Z0-9]{28,}|github_pat_[a-zA-Z0-9_]{35,}",
            data,
        )
    )


def runtime_hash(files):
    return digest(
        json.dumps(
            {
                k: v
                for k, v in files.items()
                if k.startswith("agent_authority/") or k == "__main__.py"
            },
            sort_keys=True,
            separators=(",", ":"),
        ).encode()
    )


def browser(source, work, out):
    require(sys.platform == "linux" and sys.version_info[:2] == (3, 13))
    original = work / "original"
    subprocess.run(
        [sys.executable, "-IB", source / "scripts/package_browser.py", "--output", original],
        check=True,
        stdout=subprocess.DEVNULL,
    )
    target = out / "agent-authority-browser.pyz"
    with zipfile.ZipFile(original / target.name) as z:
        meta = json.loads(z.read(MANIFEST))
        require(meta["sourceCommit"] == LINUX and meta["sourceClean"] is True)
        require(meta["role"] == "observer_only" and meta["productionIntegration"] == "blocked")
        require(meta["runtimeSha256"] == runtime_hash(meta["files"]) == RUNTIME)
        files = {
            k: z.read(k)
            for k in meta["files"]
            if k in ("__main__.py", "LICENSE") or k.startswith("agent_authority/")
        }
        require("LICENSE" in files and "__main__.py" in files)
        hashes = {k: digest(v) for k, v in files.items()}
        require(
            runtime_hash(hashes) == RUNTIME
            and all(meta["files"][k] == h for k, h in hashes.items())
        )
        meta["files"] = hashes
        files[MANIFEST] = (json.dumps(meta, sort_keys=True, indent=2) + "\n").encode()
    with target.open("xb") as f:
        f.write(b"#!/usr/bin/env python3\n")
        with zipfile.ZipFile(f, "w") as archive:
            for name, data in sorted(files.items()):
                public(name, data)
                entry = zipfile.ZipInfo(name)
                entry.external_attr = 0o100644 << 16
                archive.writestr(entry, data, compress_type=zipfile.ZIP_DEFLATED)
    target.chmod(0o755)
    evidence = work / "probe.json"
    subprocess.run(
        [
            sys.executable,
            "-IB",
            source / "scripts/check_browser_package.py",
            "--package",
            target,
            "--evidence",
            evidence,
        ],
        check=True,
        stdout=subprocess.DEVNULL,
        timeout=240,
    )
    check = json.loads(evidence.read_bytes())
    require(check["passed"] is True and check["runtimeSha256"] == RUNTIME)
    print("Browser checks passed", len(check["checks"]))
    return target


def fetch(work):
    with urllib.request.urlopen(URL, timeout=90) as response:
        raw = response.read(PY_SIZE + 1)
    require(len(raw) == PY_SIZE and digest(raw) == PY_SHA)
    archive = work / "runtime.tar.gz"
    archive.write_bytes(raw)
    with tarfile.open(archive) as source:
        source.extractall(work / "python-runtime", filter="data")
    return work / "python-runtime/python/bin/python3.12"


def header(path):
    data = json.loads(path.read_bytes())
    keys = ("appId", "file", "sha256", "viewport")
    files = [{k: item[k] for k in keys} for item in data["files"]]
    require(bool(files))
    path.write_text(json.dumps({"version": data["version"], "files": files}, sort_keys=True) + "\n")


def arm(source, work, out):
    require(sys.platform == "darwin" and platform.machine() == "arm64")
    spec = importlib.util.spec_from_file_location(
        "builder", source / "native/macos/scripts/build_app.py"
    )
    builder = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(builder)
    python = fetch(work)
    require(output("lipo", "-archs", python) == "arm64")

    def build(args, commit, repo, snapshot):
        require(commit == MAC)
        # Keep SwiftPM's generated source references outside personal home directories.
        with tempfile.TemporaryDirectory(dir="/private/tmp", prefix="aa-arm-") as tmp:
            tree = Path(tmp) / "source"
            shutil.move(snapshot, tree)
            header(
                tree / "native/macos/Sources/AgentAuthorityMac/Resources/ProductHeader/"
                "networkpunkt-appbar-assets.json"
            )
            return builder.extract_build(args, commit, repo, tree)

    with tempfile.TemporaryDirectory(dir=builder.private_staging_root()) as tmp:
        args = argparse.Namespace(
            output=Path(tmp) / "stage",
            runtime_python=python,
            configuration="release",
            sign="-",
            team="",
            host_profile=None,
            collector_profile=None,
            skip_runtime=False,
            review_label="",
        )
        result = builder.run_snapshot_build(args, build_function=build)
        require(
            result["engine_sha"] == MAC
            and result["runtime_included"] is True
            and result["collector_activated"] is False
            and result["bundle_build"] == "5"
        )
        app = args.output / "Agent Authority.app"
        info = plistlib.loads((app / "Contents/Info.plist").read_bytes())
        require(info["CFBundleIdentifier"] == "de.agentauthority.observer")
        subprocess.run(["codesign", "--verify", "--deep", "--strict", app], check=True)
        images = []
        for path in app.rglob("*"):
            require(not path.is_symlink())
            if path.is_dir():
                continue
            require(stat.S_ISREG(path.stat().st_mode))
            data = path.read_bytes()
            public(path.relative_to(app).as_posix(), data)
            if data[:4] in (b"\xcf\xfa\xed\xfe", b"\xca\xfe\xba\xbe", b"\xca\xfe\xba\xbf"):
                require(output("lipo", "-archs", path) == "arm64")
                images.append(path.name)
        require(
            {"AgentAuthorityMac", "AAProcessProbe", "AAWriter", "AACollector", "python3.12"}
            <= set(images)
        )
        runtime = app / "Contents/Resources/Runtime/bin/python3.12"
        subprocess.run(
            [
                runtime,
                "-IB",
                "-c",
                "import ssl,sqlite3,platform; assert platform.machine() == 'arm64'",
            ],
            check=True,
        )
        target = out / "Agent-Authority-0.1.0-build5-macOS-arm64.zip"
        subprocess.run(["ditto", "-c", "-k", "--norsrc", "--keepParent", app, target], check=True)
        with zipfile.ZipFile(target) as z:
            require(z.testzip() is None)
            for entry in z.infolist():
                if not entry.is_dir():
                    require(entry.filename.startswith("Agent Authority.app/"))
                    public(entry.filename, z.read(entry))
        return target


def main():
    job = sys.argv[1]
    require(job in ("arm", "browser") and os.environ.get("GITHUB_ACTIONS") == "true")
    source = Path("product").resolve(strict=True)
    commit = MAC if job == "arm" else LINUX
    clean(source, commit)
    out = Path("shipping").absolute()
    out.mkdir()
    with tempfile.TemporaryDirectory() as tmp:
        package = (arm if job == "arm" else browser)(source, Path(tmp), out)
    clean(source, commit)
    (out / "SHA256SUMS").write_text(f"{digest(package.read_bytes())}  {package.name}\n")


if __name__ == "__main__":
    main()
