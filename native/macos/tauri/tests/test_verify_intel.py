"""Exercise Intel bundle inspection without a compiler or installed product."""

import hashlib
import importlib.util
import plistlib
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

SOURCE = Path(__file__).resolve().parents[1] / "verify_intel.py"
SPEC = importlib.util.spec_from_file_location("verify_intel", SOURCE)
intel = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(intel)
MAGIC = bytes.fromhex("cffaedfe")


class IntelBundleTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name).resolve()
        self.app = self.root / "Test.app"
        self.main = self.app / "Contents/MacOS/Host"
        self.main.parent.mkdir(parents=True)
        self.main.write_bytes(MAGIC + b"host")
        self.info = self.app / "Contents/Info.plist"
        self.info.write_bytes(plistlib.dumps({"CFBundleExecutable": "Host"}))
        self.lipo = self.enterContext(patch.object(intel.subprocess, "run"))
        self.lipo.return_value = subprocess.CompletedProcess([], 0, "x86_64 arm64\n", "")

    def test_internal_framework_alias_is_measured_once(self):
        versions = self.app / "Contents/Frameworks/Test.framework/Versions"
        binary = versions / "A/Test"
        binary.parent.mkdir(parents=True)
        binary.write_bytes(MAGIC + b"library")
        (versions / "Current").symlink_to("A")
        (versions.parent / "Test").symlink_to("Versions/Current/Test")
        result = intel.verify(self.app)
        self.assertEqual(result["result"], "pass")
        self.assertEqual(result["scope"], "detected_mach_o_architectures")
        self.assertEqual(result["bundle_completeness"], "not_checked")
        self.assertEqual(self.lipo.call_count, 2)
        for row, path in zip(result["architectures"], [binary, self.main], strict=True):
            self.assertEqual(row["path"], str(path.relative_to(self.app)))
            self.assertEqual(row["sha256"], hashlib.sha256(path.read_bytes()).hexdigest())
            self.assertEqual(row["architectures"], ["x86_64", "arm64"])

    def test_nested_arm_only(self):
        helper = self.app / "Contents/Resources/bin/helper"
        helper.parent.mkdir(parents=True)
        helper.write_bytes(MAGIC)
        self.lipo.side_effect = [
            subprocess.CompletedProcess([], 0, "x86_64\n", ""),
            subprocess.CompletedProcess([], 0, "arm64\n", ""),
        ]
        result = intel.verify(self.app)
        self.assertEqual(result["result"], "fail")
        self.assertEqual(
            result["errors"], [{"path": "Contents/Resources/bin/helper", "error": "missing_x86_64"}]
        )

    def test_external_main_or_plist_never_inspected(self):
        for path in (self.main, self.info):
            with self.subTest(path=path):
                outside = self.root / path.name
                path.rename(outside)
                path.symlink_to(outside)
                with self.assertRaises(ValueError):
                    intel.verify(self.app)
                self.lipo.assert_not_called()
                path.unlink()
                outside.rename(path)

    def test_external_resource_and_loop_are_reported(self):
        outside = self.root / "unrelated"
        outside.write_bytes(MAGIC)
        (self.app / "alias").symlink_to(outside)
        (self.app / "loop").symlink_to("loop")
        result = intel.verify(self.app)
        self.assertEqual(result["result"], "fail")
        self.assertEqual(len(result["external_symlinks"]), 2)
        self.assertNotIn(str(outside), str(result))
        self.lipo.assert_called_once()

    def test_lipo_error(self):
        self.lipo.return_value = subprocess.CompletedProcess([], 1, "", "not a binary")
        result = intel.verify(self.app)
        self.assertEqual(result["result"], "fail")
        self.assertEqual(result["errors"][0]["error"], "lipo_failed")

    def test_main_must_be_mach_o(self):
        self.main.write_bytes(b"#!/bin/sh\n")
        with self.assertRaises(ValueError):
            intel.verify(self.app)
        self.lipo.assert_not_called()
