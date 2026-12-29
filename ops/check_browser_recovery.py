"""One narrow, bounded live recovery exercise; never restores synthetic state."""

import argparse
import hashlib
import importlib.util
import json
import subprocess
from pathlib import Path

ROOT = Path("/opt/agent-authority-browser")
UNIT = "agent-authority-browser.service"


def run(*args):
    return subprocess.run(args, check=True, capture_output=True, text=True).stdout


def active():
    return subprocess.run(["systemctl", "is-active", "--quiet", UNIT], check=False).returncode == 0


def exercise(active_hash):
    if not __debug__:
        raise RuntimeError("Recovery requires verification enabled")
    spec = importlib.util.spec_from_file_location(
        "operations", ROOT / "operations/browser_service.py"
    )
    op = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(op)
    op.rollback_code(active_hash, active_hash)
    hashes = {
        p: hashlib.sha256(p.read_bytes()).hexdigest()
        for p in (
            Path("/opt/4allpass/Caddyfile"),
            Path("/var/lib/agent-authority-browser/data/config.json"),
        )
    }
    before = (ROOT / "current").resolve()
    rows = Path("/var/lib/agent-authority-browser/data/reports.sqlite3").read_bytes()
    assert active() and not (ROOT / "SECURITY-STOP").exists()
    checks = []
    assert active() and (ROOT / "current").resolve() == before
    checks.append("verified_active_package_without_switch")
    # Only verify the existing release. This is not a switch or rollback test.
    op.security_stop()
    try:
        assert not active() and (ROOT / "SECURITY-STOP").is_file()
        checks.append("persistent_security_latch_disables_service")
        run("systemctl", "start", UNIT)
        assert not active()
        checks.append("manual_start_cannot_bypass_latch")
        try:
            op.rollback_code(active_hash, active_hash)
        except ValueError:
            pass
        else:
            raise AssertionError("code_switch_bypassed_security_latch")
        checks.append("code_switch_cannot_clear_latch")
    finally:
        marker = ROOT / "SECURITY-STOP"
        assert (
            marker.read_text()
            == "Operator security stop: explicit operator clearance required before restart.\n"
        )
        marker.unlink()
        run("systemctl", "enable", "--now", UNIT)
        op.wait_ready()
    assert active() and not (ROOT / "SECURITY-STOP").exists()
    assert all(
        hashlib.sha256(path.read_bytes()).hexdigest() == digest for path, digest in hashes.items()
    )
    assert Path("/var/lib/agent-authority-browser/data/reports.sqlite3").read_bytes() == rows
    checks += [
        "explicit_root_recovery_active",
        "caddy_and_account_configuration_retained",
        "database_bytes_retained",
    ]
    print(
        json.dumps(
            {
                "passed": True,
                "checks": checks,
                "code_switched": False,
                "verified_package": active_hash,
                "service_active": active(),
            },
            indent=2,
        )
    )


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--active-sha256", required=True)
    exercise(parser.parse_args().active_sha256)
