"""Server-side primitives for the reviewed browser operator transition."""

import fcntl
import hashlib
import os
import stat
import tempfile
from pathlib import Path

ROOT = Path("/opt/agent-authority-browser")
OLD = "483f93b2a2729cb9056934d8687cca177b353f7c58c11209eed8b29000e1d078"
NEW = "6352e75405bb2dcfb3f7a83ff950e3300896eb51704b16c3f0d5aea89e9a8830"
OWNER = 0
GROUP = 0


def require(ok):
    if not ok:
        raise ValueError("unapproved operator transition")


def sha(raw):
    return hashlib.sha256(raw).hexdigest()


def trusted(path, directory=False):
    st = path.lstat()
    require(st.st_uid == OWNER and not st.st_mode & 0o022)
    if directory:
        require(stat.S_ISDIR(st.st_mode))
    else:
        require(stat.S_ISREG(st.st_mode) and st.st_nlink == 1)
    return st


def locked_operations():
    require(os.geteuid() == OWNER)
    folder = ROOT / "operations"
    require(folder.resolve(strict=True) == folder)
    trusted(ROOT, True)
    trusted(folder, True)
    for name in ("SECURITY-STOP", "current.next", "current.account-update"):
        require(not os.path.lexists(ROOT / name))
    fd = os.open(folder, os.O_DIRECTORY | os.O_NOFOLLOW)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BaseException:
        os.close(fd)
        raise
    return fd


def checked_file(path, pin):
    st = trusted(path)
    require(st.st_gid == GROUP and stat.S_IMODE(st.st_mode) == 0o600)
    raw = path.read_bytes()
    require(sha(raw) == pin)
    return raw


def check_active(active):
    require(len(active) == 64 and all(c in "0123456789abcdef" for c in active))
    release = ROOT / "releases" / active[:20]
    trusted(ROOT / "releases", True)
    trusted(release, True)
    link = ROOT / "current"
    require(link.is_symlink() and link.lstat().st_uid == OWNER)
    require(link.readlink() in (release, release.relative_to(ROOT)))
    package = release / "browser.pyz"
    trusted(package)
    require(sha(package.read_bytes()) == active)


def check_evidence():
    trusted(ROOT / "evidence", True)
    st = trusted(ROOT / "evidence/aa", True)
    require(stat.S_IMODE(st.st_mode) == 0o700)


def replace_operator(action, active, replacement, fd):
    """Run only under locked_operations. Never stop or restart a service."""
    require(action in ("prepare", "restore"))
    check_active(active)
    script = ROOT / "operations/browser_service.py"
    backup = script.with_name("browser_service.py.before-" + OLD + "-" + active)
    preparing = action == "prepare"
    before, after = (OLD, NEW) if preparing else (NEW, OLD)
    original = checked_file(script, before)
    if preparing:
        check_evidence()
        require(sha(replacement) == NEW)
        if not os.path.lexists(backup):
            with backup.open("xb") as stream:
                os.fchmod(stream.fileno(), 0o600)
                stream.write(original)
                stream.flush()
                os.fsync(stream.fileno())
            os.fsync(fd)
        checked_file(backup, OLD)
    else:
        replacement = checked_file(backup, OLD)
    with tempfile.NamedTemporaryFile(dir=script.parent, delete=False) as stream:
        staged = Path(stream.name)
        try:
            stream.write(replacement)
            stream.flush()
            os.fsync(stream.fileno())
            checked_file(staged, after)
            check_active(active)
            checked_file(script, before)
            os.replace(staged, script)
            os.fsync(fd)
        finally:
            staged.unlink(missing_ok=True)
    checked_file(script, after)
    return {"passed": True, "action": action, "operator": after, "active": active}
