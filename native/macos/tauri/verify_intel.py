"""Verify x86_64 architecture of an existing macOS .app bundle."""

import argparse
import hashlib
import json
import os
import plistlib
import subprocess
from pathlib import Path

LIPO = "/usr/bin/lipo"
MACHO_MAGICS = {
    b"\xfe\xed\xfa\xce",
    b"\xce\xfa\xed\xfe",
    b"\xfe\xed\xfa\xcf",
    b"\xcf\xfa\xed\xfe",
    b"\xca\xfe\xba\xbe",
    b"\xbe\xba\xfe\xca",
    b"\xca\xfe\xba\xbf",
    b"\xbf\xba\xfe\xca",
}


def is_macho(path):
    with path.open("rb") as stream:
        return stream.read(4) in MACHO_MAGICS


def sha256(path):
    digest = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            digest.update(block)
    return digest.hexdigest()


def verify(bundle):
    bundle = Path(bundle).resolve(strict=True)
    if not bundle.is_dir() or bundle.suffix != ".app":
        raise ValueError("Expected an existing .app bundle directory")
    plist_path = (bundle / "Contents/Info.plist").resolve(strict=True)
    plist_path.relative_to(bundle)
    with plist_path.open("rb") as stream:
        info = plistlib.load(stream)
    executable = info.get("CFBundleExecutable")
    if not isinstance(executable, str) or not executable or Path(executable).name != executable:
        raise ValueError("Invalid CFBundleExecutable")
    main = (bundle / "Contents/MacOS" / executable).resolve(strict=True)
    main.relative_to(bundle)
    if not main.is_file():
        raise ValueError("CFBundleExecutable is missing")

    if not is_macho(main):
        raise ValueError("CFBundleExecutable is not Mach-O")
    files = {main}
    external = []

    def walk_error(error):
        raise error

    for directory, dirs, names in os.walk(bundle, followlinks=False, onerror=walk_error):
        parent = Path(directory)
        for name in list(dirs) + names:
            candidate = parent / name
            if candidate.is_symlink():
                try:
                    resolved = candidate.resolve(strict=True)
                except (OSError, RuntimeError):
                    external.append(
                        {
                            "path": candidate.relative_to(bundle).as_posix(),
                            "error": "broken_or_looping_symlink",
                        }
                    )
                    continue
                try:
                    resolved.relative_to(bundle)
                except ValueError:
                    external.append(
                        {
                            "path": candidate.relative_to(bundle).as_posix(),
                            "error": "external_symlink",
                        }
                    )
                    continue
                if candidate.is_dir():
                    dirs.remove(name)
                elif resolved.is_file() and is_macho(resolved):
                    files.add(resolved)
            elif candidate.is_file() and is_macho(candidate):
                files.add(candidate)

    rows = []
    errors = []
    for path in sorted(files, key=lambda item: item.relative_to(bundle).as_posix()):
        relative = path.relative_to(bundle).as_posix()
        result = subprocess.run(
            [LIPO, "-archs", str(path)], capture_output=True, text=True, check=False
        )
        architectures = result.stdout.strip().split() if result.returncode == 0 else []
        row = {"path": relative, "sha256": sha256(path), "architectures": architectures}
        rows.append(row)
        if result.returncode != 0:
            errors.append({"path": relative, "error": "lipo_failed"})
        elif "x86_64" not in architectures:
            errors.append({"path": relative, "error": "missing_x86_64"})
    result = {
        "schema": "agent-authority-intel-bundle-v1",
        "scope": "detected_mach_o_architectures",
        "bundle_completeness": "not_checked",
        "bundle": bundle.name,
        "result": "pass" if not errors and not external else "fail",
        "architectures": rows,
        "errors": errors,
        "external_symlinks": external,
    }
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path, help="existing macOS .app bundle")
    args = parser.parse_args()
    try:
        result = verify(args.bundle)
    except (OSError, RuntimeError, ValueError, plistlib.InvalidFileException) as error:
        print(json.dumps({"result": "fail", "error": type(error).__name__}, ensure_ascii=False))
        return 2
    print(json.dumps(result, ensure_ascii=False, indent=2))
    return 0 if result["result"] == "pass" else 2


if __name__ == "__main__":
    raise SystemExit(main())
