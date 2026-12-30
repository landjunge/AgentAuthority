"""Explicit operator preparation, package update or operator restoration."""

import argparse
import base64
import hashlib
import io
import json
import os
import stat
import zipfile
from pathlib import Path

if __package__:
    from .browser_operator import NEW, OLD
else:
    from browser_operator import NEW, OLD

PROGRAM = (
    Path(__file__).with_name("browser_operator.py").read_text()
    + r"""
import base64,contextlib,io,json,runpy,sys
os.umask(0o077)
data=json.load(sys.stdin)
active=data["active"]
action=data["action"]
raw=base64.b64decode(data["payload"],validate=True)
fd=locked_operations()
try:
    if action in ("prepare","restore"):
        result=replace_operator(action,active,raw,fd)
    else:
        require(action=="update" and sha(raw)==data["sha256"] and sha(raw)!=active)
        script=ROOT/"operations/browser_service.py"
        check_evidence()
        checked_file(script,NEW)
        ops=runpy.run_path(str(script))
        a=Path('/var/lib/ki-hilfezentrum/aa-service.key').read_bytes()
        b=Path('/var/lib/agent-authority-browser/help-service.key').read_bytes()
        require(a and a==b)
        with contextlib.redirect_stdout(io.StringIO()):
            result=ops["update_package"](raw,sha(raw),active,data["source_commit"])
        result={"passed":result["passed"], "action":action,"operator":NEW, "active":active,
                "aa_package_sha256":result["aa_package_sha256"],
                "aa_source_commit":result["aa_source_commit"]}
    print(json.dumps(result))
finally:
    os.close(fd)
"""
)


def check_folder(path, private=False):
    st = path.lstat()
    if (
        not stat.S_ISDIR(st.st_mode)
        or st.st_uid != os.getuid()
        or st.st_mode & 0o022
        or (private and stat.S_IMODE(st.st_mode) != 0o700)
        or os.path.lexists(path / ".git")
    ):
        raise ValueError("unsafe evidence directory")


def export_path(path, home):
    if not home.is_absolute() or home.resolve(strict=True) != home:
        raise ValueError("invalid home")
    check_folder(home)
    if path.suffix != ".json" or path.name.startswith(".") or ".." in path.parts:
        raise ValueError("new JSON receipt required")
    if path.parent == home / "Documents/Agent Authority Exports":
        check_folder(home / "Documents")
    elif path.parent != home / "Agent Authority Exports":
        raise ValueError("outside receipt directory")
    path.parent.mkdir(mode=0o700, exist_ok=True)
    check_folder(path.parent, private=True)
    if os.path.lexists(path):
        raise ValueError("receipt already exists")
    return path


def send_once(remote, request, evidence, home):
    target = export_path(evidence, home)
    parent = os.open(target.parent, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        if not os.path.samestat(os.fstat(parent), target.parent.lstat()):
            raise ValueError("changed receipt directory")
        check_folder(target.parent, private=True)
        fd = os.open(
            target.name, os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_NOFOLLOW, 0o600, dir_fd=parent
        )
        with os.fdopen(fd, "wb") as stream:
            # Leave a durable reservation on ambiguous delivery. Never replay.
            stream.write(b'{"status":"unconfirmed"}\n')
            stream.flush()
            os.fsync(fd)
            os.fsync(parent)
            result = json.loads(remote(PROGRAM, json.dumps(request).encode()))
            action = request["action"]
            expected = {
                "passed": True,
                "action": action,
                "operator": OLD if action == "restore" else NEW,
                "active": request["active"],
            }
            if action == "update":
                expected.update(
                    aa_package_sha256=request["sha256"], aa_source_commit=request["source_commit"]
                )
            if result != expected or result["passed"] is not True:
                raise ValueError("unconfirmed result; reconcile before proceeding")
            if not os.path.samestat(os.fstat(fd), target.lstat()) or os.fstat(fd).st_nlink != 1:
                raise ValueError("receipt replaced")
            stream.seek(0)
            stream.write(json.dumps(expected, indent=2).encode())
            stream.truncate()
            stream.flush()
            os.fsync(fd)
    finally:
        os.close(parent)


def request_for(a):
    if len(a.active_sha256) != 64 or any(c not in "0123456789abcdef" for c in a.active_sha256):
        raise ValueError("full active hash required")
    request = {"active": a.active_sha256, "action": a.action}
    if a.action == "update":
        if not a.package or not a.target_sha256 or a.active_sha256 == a.target_sha256:
            raise ValueError("distinct package and target hash required")
        raw = a.package.read_bytes()
        if hashlib.sha256(raw).hexdigest() != a.target_sha256:
            raise ValueError("unapproved package")
        with zipfile.ZipFile(io.BytesIO(raw)) as archive:
            embedded = archive.read("PACKAGE-MANIFEST.json")
        manifest = json.loads(embedded)
        if (
            manifest["sourceClean"] is not True
            or embedded != a.package.with_name("PACKAGE-MANIFEST.json").read_bytes()
        ):
            raise ValueError("unapproved manifest")
        request.update(sha256=a.target_sha256, source_commit=manifest["sourceCommit"])
    else:
        if a.package or a.target_sha256:
            raise ValueError("operator transition must be separate")
        raw = (
            Path(__file__).with_name("browser_service.py").read_bytes()
            if a.action == "prepare"
            else b""
        )
        if a.action == "prepare" and hashlib.sha256(raw).hexdigest() != NEW:
            raise ValueError("unapproved operator")
    request["payload"] = base64.b64encode(raw).decode()
    return request


if __name__ == "__main__":
    from deploy_browser import remote

    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--action", choices=("prepare", "update", "restore"), default="update")
    p.add_argument("--package", type=Path)
    p.add_argument("--evidence", type=Path, required=True)
    p.add_argument("--active-sha256", required=True)
    p.add_argument("--target-sha256")
    a = p.parse_args()
    send_once(remote, request_for(a), a.evidence, Path.home())
