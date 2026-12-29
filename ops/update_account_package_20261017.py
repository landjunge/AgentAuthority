"""Exact private AA package update; preserves existing data, keys and limits."""

import argparse
import base64
import hashlib
import json
import os
from pathlib import Path

PROGRAM = r"""
import base64,hashlib,json,os,runpy,sys
from pathlib import Path
os.umask(0o077)
data=json.load(sys.stdin)
raw=base64.b64decode(data["package"],validate=True)
digest=hashlib.sha256(raw).hexdigest()
root=Path("/opt/agent-authority-browser")
script=root/"operations/browser_service.py"
if (script.resolve(strict=True)!=script or script.stat().st_uid!=0 or script.stat().st_mode & 0o022
        or hashlib.sha256(script.read_bytes()).hexdigest()!=data["operator"]
        or digest!=data["sha256"] or digest==data["active"]):
    raise ValueError("reviewed operator and distinct package required")
ops=runpy.run_path(str(script))
active=data["active"]
a=Path('/var/lib/ki-hilfezentrum/aa-service.key').read_bytes()
b=Path('/var/lib/agent-authority-browser/help-service.key').read_bytes()
if not a or a!=b:
    raise ValueError("service key mismatch")
import contextlib,io
with contextlib.redirect_stdout(io.StringIO()):
    result=ops["update_package"](raw,digest,active,data["source_commit"])
print(json.dumps(result))
"""


def export_path(path, home):
    parent = home / "Documents/Agent Authority Exports"
    if (
        path.parent != parent
        or path.suffix != ".json"
        or path.name.startswith(".")
        or parent.resolve(strict=True) != parent
        or os.path.lexists(path)
        or parent.stat().st_uid != os.getuid()
        or parent.stat().st_mode & 0o777 != 0o700
        or any(os.path.lexists(folder / ".git") for folder in (home, parent.parent, parent))
    ):
        raise ValueError("use a new private JSON export outside Git")
    return path


if __name__ == "__main__":
    from deploy_browser import remote

    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--package", type=Path, required=True)
    p.add_argument("--evidence", type=Path, required=True)
    p.add_argument("--active-sha256", required=True)
    p.add_argument("--target-sha256", required=True)
    a = p.parse_args()
    raw = a.package.read_bytes()
    manifest = json.loads(a.package.with_name("PACKAGE-MANIFEST.json").read_text())
    operator = Path(__file__).with_name("browser_service.py")
    if not manifest["sourceClean"] or hashlib.sha256(raw).hexdigest() != a.target_sha256:
        raise ValueError("unapproved package")
    payload = json.dumps(
        {
            "operator": hashlib.sha256(operator.read_bytes()).hexdigest(),
            "active": a.active_sha256,
            "package": base64.b64encode(raw).decode(),
            "sha256": hashlib.sha256(raw).hexdigest(),
            "source_commit": manifest["sourceCommit"],
        }
    ).encode()
    target = export_path(a.evidence, Path.home())
    out = remote(PROGRAM, payload)
    export_path(target, Path.home())

    with os.fdopen(
        os.open(a.evidence, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "wb"
    ) as stream:
        stream.write(out)
