"""Filesystem rehearsal. No remote, root, product process or service manager."""

import os
import sqlite3
import tempfile
import unittest
from pathlib import Path
from types import SimpleNamespace
from unittest.mock import patch

from test_browser_repository import payload, principal

from agent_authority.browser_contracts import Problem
from agent_authority.browser_repository import LocalReportRepository, initialize_database
from ops import browser_service as ops


class Rehearsal(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.base = Path(temp.name).resolve()
        self.root = self.base / "program"
        self.state = self.base / "service"
        self.data = self.state / "data"
        self.current = self.root / "current"
        self.user = SimpleNamespace(
            pw_dir=str(self.state),
            pw_shell="/usr/sbin/nologin",
            pw_uid=os.getuid(),
            pw_gid=os.getgid(),
        )
        self.enterContext(
            patch.multiple(
                ops,
                ROOT=self.root,
                STATE=self.state,
                CONFIG=self.base / "config",
                UNIT=self.base / "unit",
                SLICE=self.base / "slice",
                SOCKET=self.base / "socket",
                BACKUP=self.base / "backup/day",
                PROGRAM_UID=os.getuid(),
            )
        )
        self.account = self.enterContext(patch.object(ops.pwd, "getpwnam", return_value=self.user))
        self.run = self.enterContext(patch.object(ops, "run"))
        self.ready = self.enterContext(patch.object(ops, "wait_ready"))
        self.system = self.enterContext(patch.object(ops.subprocess, "run"))

    def write(self, path, raw, mode=0o600):
        path.write_bytes(raw)
        path.chmod(mode)

    def provision(self):
        self.data.mkdir(parents=True)
        for folder in (self.state, self.data):
            folder.chmod(0o700)
        self.write(self.data / "config.json", b'{"accounts":["alice","bob"]}')
        self.write(self.state / "proxy.token", b"fixture")
        initialize_database(self.data)
        self.repo = LocalReportRepository(self.data)
        self.addCleanup(self.repo.close)
        self.pins = []
        for raw in (b"installed", b"update", b"second"):
            pin = ops.hashlib.sha256(raw).hexdigest()
            release = self.root / "releases" / pin[:20]
            release.mkdir(parents=True)
            for path in (release, release.parent, self.root):
                path.chmod(0o750)
            self.write(release / "browser.pyz", raw, 0o640)
            if not self.pins:
                self.current.symlink_to(release)
            self.pins.append(pin)
        self.evidence = self.root / "evidence/aa/original"
        self.evidence.parent.mkdir(parents=True)
        self.write(self.evidence, b"original", 0o444)

    def test_first_install(self):
        with self.assertRaises(ValueError):
            ops.fresh_install()
        self.account.side_effect = KeyError
        ops.fresh_install()
        self.state.symlink_to(self.base / "missing")
        with self.assertRaises(ValueError):
            ops.fresh_install()
        self.run.assert_not_called()

    def test_update_and_restore(self):
        self.provision()
        first, second, third = self.pins
        a, b = principal(), principal("bob", "source-b", "job-b")
        self.repo.db.execute("PRAGMA journal_mode=WAL")
        self.repo.insert(a, payload())
        self.repo.insert(b, payload(2, "source-b", "job-b"))
        restored = self.base / "isolated"
        restored.mkdir(mode=0o700)
        snapshot = restored / "reports.sqlite3"
        self.write(snapshot, b"")
        backup = sqlite3.connect(snapshot)
        try:
            self.repo.db.backup(backup)
            self.assertEqual(backup.execute("PRAGMA integrity_check").fetchall(), [("ok",)])
            self.assertEqual(
                backup.execute("SELECT owner FROM reports ORDER BY owner").fetchall(),
                [("alice",), ("bob",)],
            )
        finally:
            backup.close()
        self.repo.close()
        inode = (self.data / "reports.sqlite3").stat().st_ino
        for old, new in ((first, second), (second, third), (third, first), (first, first)):
            ops.rollback_code(new, old)
            self.assertEqual(ops.digest(self.current / "browser.pyz"), new)
            self.assertEqual((self.data / "reports.sqlite3").stat().st_ino, inode)
        self.assertEqual(self.evidence.read_bytes(), b"original")
        for directory in (self.data, restored):
            repo = LocalReportRepository(directory)
            try:
                for who, n in ((a, 1), (b, 2)):
                    self.assertEqual(repo.get(who, f"{n:032x}")["metadata"]["id"], f"{n:032x}")
                    with self.assertRaises(Problem):
                        repo.get(who, f"{3 - n:032x}")
                with self.assertRaises(Problem):
                    repo.get(principal("alice", "source-b", "job-b"), f"{1:032x}")
            finally:
                repo.close()

    def test_failed_start(self):
        self.provision()
        a, b, _ = self.pins
        self.ready.side_effect = [RuntimeError(), None]
        with self.assertRaises(RuntimeError):
            ops.rollback_code(b, a)
        self.assertEqual(ops.digest(self.current / "browser.pyz"), a)
        self.assertEqual(self.ready.call_count, 2)
        self.ready.side_effect = RuntimeError()
        with self.assertRaises(RuntimeError):
            ops.rollback_code(b, a)
        self.assertTrue((self.root / "SECURITY-STOP").is_file())
        self.system.assert_called_once()

    def test_wrong_owner_pin_or_alias(self):
        self.provision()
        a, b, c = self.pins
        with self.assertRaises(ValueError):
            ops.rollback_code(b, c)
        self.user.pw_uid += 1
        with self.assertRaises(ValueError):
            ops.rollback_code(b, a)
        self.user.pw_uid -= 1
        data = self.data.rename(self.state / "old")
        self.data.symlink_to(data)
        with self.assertRaises(ValueError):
            ops.rollback_code(b, a)
        with self.assertRaises(ValueError):
            LocalReportRepository(self.data)
        self.run.assert_not_called()

    def test_tamper(self):
        self.provision()
        a, b, _ = self.pins
        self.write(self.root / "releases" / b[:20] / "browser.pyz", b"modified", 0o640)
        with self.assertRaises(ValueError):
            ops.rollback_code(b, a)
        self.run.assert_not_called()

    def test_account_update_receipt(self):
        self.provision()
        active = self.pins[0]
        raw = b"account-update"
        pin = ops.hashlib.sha256(raw).hexdigest()
        with self.assertRaises(ValueError):
            ops.update_package(raw, self.pins[1], active, "a" * 40)
        with patch.object(ops.os, "chown"):
            result = ops.update_package(raw, pin, active, "a" * 40)
        self.assertEqual(ops.digest(self.current / "browser.pyz"), pin)
        receipt = self.evidence.parent / ("aa-package-update-" + pin + ".json")
        self.assertEqual(ops.json.loads(receipt.read_bytes()), result)
        ops.rollback_code(active, pin)
        with self.assertRaises(ValueError):
            ops.update_package(raw, pin, active, "a" * 40)
        self.assertEqual(ops.digest(self.current / "browser.pyz"), active)

    def test_export_and_dangling_sidecar(self):
        from ops.update_account_package_20261017 import PROGRAM, export_path

        compile(PROGRAM, "operator", "exec")
        folder = self.base / "Documents/Agent Authority Exports"
        folder.mkdir(parents=True, mode=0o700)
        target = folder / "report.json"
        self.assertEqual(export_path(target, self.base), target)
        (folder / ".git").touch()
        with self.assertRaises(ValueError):
            export_path(target, self.base)
        self.provision()
        (self.data / "reports.sqlite3-wal").symlink_to(self.base / "missing")
        with self.assertRaises(ValueError):
            LocalReportRepository(self.data)
        with self.assertRaises(ValueError):
            ops.rollback_code(self.pins[1], self.pins[0])
        self.run.assert_not_called()

    def test_missing_database_does_not_initialise(self):
        from agent_authority.browser_repository import require_database

        self.provision()
        self.repo.close()
        require_database(self.data)
        db = self.data / "reports.sqlite3"
        db.rename(self.base / "original")
        with self.assertRaises(FileNotFoundError):
            require_database(self.data)
        self.assertFalse(db.exists())
        self.write(db, b"")
        with self.assertRaises(ValueError):
            require_database(self.data)
        self.assertEqual(db.stat().st_size, 0)

    def test_normal_entrypoints_preserve_foreign_or_missing_database(self):
        import contextlib
        import io

        from agent_authority.browser import main
        from agent_authority.browser_auth import init_synthetic
        from agent_authority.browser_service import Store
        from agent_authority.browser_wsgi import create_app

        state = self.base / "profile"
        init_synthetic(state)
        db = state / "reports.sqlite3"
        if db.exists():
            db.rename(self.base / "original")
        transport = self.base / "fixture"
        self.write(transport, b"x" * 48)
        environment = {
            "AA_BROWSER_ORIGIN": "https://example.test",
            "AA_BROWSER_PREFIX": "/authority/",
            "AA_BROWSER_PROXY_TOKEN_FILE": str(transport),
            "AA_BROWSER_PROXY_TRANSPORT": "unix",
            "AA_BROWSER_STATE": str(state),
        }
        self.enterContext(patch.dict(os.environ, environment, clear=True))
        self.addCleanup(os.umask, os.umask(0o077))

        def contents():
            return {p.name: p.read_bytes() for p in state.iterdir()}

        for schema in (None, "CREATE TABLE unrelated(n INTEGER)", "CREATE TABLE reports(id TEXT)"):
            with self.subTest(schema=schema):
                if schema:
                    with contextlib.closing(sqlite3.connect(db)) as conn:
                        conn.execute(schema)
                    db.chmod(0o600)
                before = contents()
                with self.assertRaises((ValueError, FileNotFoundError)):
                    create_app()
                self.assertEqual(contents(), before)
                with self.assertRaises((ValueError, FileNotFoundError)):
                    Store(state)
                self.assertEqual(contents(), before)
                with contextlib.redirect_stderr(io.StringIO()):
                    result = main(
                        [
                            "import-directory",
                            "--state",
                            str(state),
                            "--user",
                            "alice",
                            "--source-id",
                            "synthetic-alice",
                            "--job-id",
                            "test-alice",
                            "--input",
                            str(self.base / "unused"),
                        ]
                    )
                self.assertEqual(result, 2)
                self.assertEqual(contents(), before)
                db.unlink(missing_ok=True)

    def test_existing_v1_database_is_preserved_and_pending_wal_blocks_open(self):
        import contextlib

        from agent_authority.browser_repository import require_database

        self.data.mkdir(parents=True, mode=0o700)
        db = self.data / "reports.sqlite3"
        self.write(db, b"")
        with contextlib.closing(sqlite3.connect(db)) as conn:
            conn.execute(
                "CREATE TABLE IF NOT EXISTS reports (owner TEXT NOT NULL, id TEXT NOT NULL, "
                "source TEXT NOT NULL, job TEXT NOT NULL, created TEXT NOT NULL, "
                "adapter TEXT NOT NULL, payload BLOB NOT NULL, PRIMARY KEY(owner,id))"
            )
        before = db.read_bytes()
        require_database(self.data)
        LocalReportRepository(self.data).close()
        with self.assertRaises(FileExistsError):
            initialize_database(self.data)
        self.assertEqual(db.read_bytes(), before)
        wal = self.data / "reports.sqlite3-wal"
        self.write(wal, b"pending")
        with self.assertRaises(ValueError):
            LocalReportRepository(self.data)
        self.assertEqual(wal.read_bytes(), b"pending")
        self.assertEqual(db.read_bytes(), before)


class OperatorTransition(unittest.TestCase):
    def setUp(self):
        from ops import browser_operator as op

        self.op = op
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.folder = self.root / "operations"
        self.folder.mkdir(mode=0o700)
        (self.root / "evidence/aa").mkdir(parents=True, mode=0o700)
        self.script = self.folder / "browser_service.py"
        self.script.write_bytes(b"old operator")
        self.script.chmod(0o600)
        self.new = (Path(op.__file__).parent / "browser_service.py").read_bytes()
        self.assertEqual(op.sha(self.new), op.NEW)
        self.active = op.sha(b"active")
        self.release = self.root / "releases" / self.active[:20]
        self.release.mkdir(parents=True)
        (self.release / "browser.pyz").write_bytes(b"active")
        (self.root / "current").symlink_to(self.release)
        self.enterContext(
            patch.multiple(
                op,
                ROOT=self.root,
                OWNER=os.getuid(),
                GROUP=os.getgid(),
                OLD=op.sha(b"old operator"),
            )
        )

    def transition(self, action="prepare", raw=None):
        fd = self.op.locked_operations()
        try:
            return self.op.replace_operator(
                action, self.active, self.new if raw is None else raw, fd
            )
        finally:
            os.close(fd)

    def test_operator_roundtrip_and_no_replay(self):
        self.assertEqual(self.transition()["operator"], self.op.NEW)
        self.assertEqual(self.script.read_bytes(), self.new)
        with self.assertRaises(ValueError):
            self.transition()
        self.assertEqual(self.transition("restore")["operator"], self.op.OLD)
        self.assertEqual(self.script.read_bytes(), b"old operator")
        self.assertEqual((self.root / "current").resolve(), self.release)
        self.assertEqual(self.script.stat().st_mode & 0o777, 0o600)

    def test_operator_integrity_and_recovery(self):
        with self.assertRaises(ValueError):
            self.transition(raw=b"tampered")
        with patch.object(os, "replace", side_effect=OSError), self.assertRaises(OSError):
            self.transition()
        self.assertEqual(self.script.read_bytes(), b"old operator")
        self.transition()
        backup = next(self.folder.glob("*.before-*"))
        backup.write_bytes(b"wrong")
        with self.assertRaises(ValueError):
            self.transition("restore")
        self.assertEqual(self.script.read_bytes(), self.new)

    def test_operator_rejects_alias_drift_and_concurrent_operation(self):
        fd = self.op.locked_operations()
        try:
            with self.assertRaises(BlockingIOError):
                self.transition()
        finally:
            os.close(fd)
        self.script.write_bytes(b"unknown")
        with self.assertRaises(ValueError):
            self.transition()
        self.script.unlink()
        self.script.symlink_to(self.folder / "missing")
        with self.assertRaises(ValueError):
            self.transition()
        self.script.unlink()
        self.script.write_bytes(b"old operator")
        self.script.chmod(0o600)
        (self.release / "browser.pyz").write_bytes(b"changed")
        with self.assertRaises(ValueError):
            self.transition()

    def test_private_receipt_and_uncertain_delivery(self):
        import json
        from unittest.mock import Mock

        from ops import update_account_package_20261017 as updater

        docs = self.root / "Documents"
        docs.mkdir()
        docs.chmod(0o707)
        target = self.root / "Agent Authority Exports" / "prepare.json"
        request = updater.request_for(
            SimpleNamespace(
                action="prepare", active_sha256=self.active, package=None, target_sha256=None
            )
        )
        response = {
            "passed": True,
            "operator": updater.NEW,
            "action": "prepare",
            "active": self.active,
        }
        remote = Mock(return_value=json.dumps(response).encode())
        with self.assertRaises(ValueError):
            updater.send_once(remote, request, docs / target.parent.name / target.name, self.root)
        remote.assert_not_called()
        updater.send_once(remote, request, target, self.root)
        self.assertEqual(json.loads(target.read_bytes()), response)
        self.assertEqual(target.stat().st_mode & 0o777, 0o600)
        self.assertEqual(target.parent.stat().st_mode & 0o777, 0o700)
        self.assertEqual(docs.stat().st_mode & 0o777, 0o707)
        self.assertEqual(list(docs.iterdir()), [])
        with self.assertRaises(ValueError):
            updater.send_once(remote, request, target, self.root)
        remote.assert_called_once()
        remote.reset_mock()
        remote.side_effect = TimeoutError
        pending = target.with_name("pending.json")
        with self.assertRaises(TimeoutError):
            updater.send_once(remote, request, pending, self.root)
        self.assertEqual(json.loads(pending.read_bytes()), {"status": "unconfirmed"})
        with self.assertRaises(ValueError):
            updater.send_once(remote, request, pending, self.root)
        remote.assert_called_once()

    def test_receipt_rejects_links_and_wrong_result(self):
        from unittest.mock import Mock

        from ops import update_account_package_20261017 as updater

        folder = self.root / "Agent Authority Exports"
        folder.symlink_to(self.folder)
        target = folder / "report.json"
        request = {"action": "restore", "active": self.active}
        remote = Mock(return_value=b'{"passed":true,"unexpected":"private"}')
        with self.assertRaises(ValueError):
            updater.send_once(remote, request, target, self.root)
        folder.unlink()
        folder.mkdir(mode=0o700)
        target.symlink_to(folder / "missing")
        with self.assertRaises(ValueError):
            updater.send_once(remote, request, target, self.root)
        remote.assert_not_called()
        target.unlink()
        with self.assertRaises(ValueError):
            updater.send_once(remote, request, target, self.root)
        self.assertNotIn(b"private", target.read_bytes())

    def test_operator_requires_safe_server_receipt_tree_before_prepare(self):
        evidence = self.root / "evidence/aa"
        evidence.rmdir()
        with self.assertRaises(FileNotFoundError):
            self.transition()
        evidence.symlink_to(self.folder)
        with self.assertRaises(ValueError):
            self.transition()
        evidence.unlink()
        evidence.mkdir(mode=0o700)
        evidence.chmod(0o755)
        with self.assertRaises(ValueError):
            self.transition()
        self.assertEqual(self.script.read_bytes(), b"old operator")
        self.assertEqual(list(self.folder.glob("*.before-*")), [])

    def test_restore_bound_to_preparation_package(self):
        self.transition()
        self.active = self.op.sha(b"other")
        other = self.root / "releases" / self.active[:20]
        other.mkdir()
        (other / "browser.pyz").write_bytes(b"other")
        (self.root / "current").unlink()
        (self.root / "current").symlink_to(other)
        with self.assertRaises(FileNotFoundError):
            self.transition("restore")
        self.assertEqual(self.script.read_bytes(), self.new)
