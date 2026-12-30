"""Offline product wiring and shared Swift behavior. No AppKit windows or product builds."""

import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

TAURI = Path(__file__).resolve().parents[1]
SHARED = TAURI.parent / "Sources/AgentAuthorityMac/FamilyWindowMagnet.swift"
ADAPTER = TAURI / "AuthorityWindowMagnet.swift"


class WindowMagnetTests(unittest.TestCase):
    def test_product_main_window_only(self):
        main = (TAURI / "src/main.rs").read_text()
        handler = main.split(".invoke_handler(", 1)[1].split(".setup(", 1)[0]
        self.assertNotIn("magnet", handler)
        setup = main.split(".setup(", 1)[1].split("if family_menu::", 1)[0]
        block = setup.split('#[cfg(feature = "local-product-testhost")]', 1)[1]
        self.assertLess(block.index("visible(false)"), block.index("family_magnet::install"))
        self.assertLess(block.index("family_magnet::install"), block.index("window.show()"))
        self.assertEqual(main.count("family_magnet::install"), 1)
        binding = (TAURI / "src/family_magnet.rs").read_text()
        for guard in (
            "window.label() != MAIN_WINDOW",
            "MainThreadMarker::new()",
            "launch_owner::family_home()",
            "window.ns_window()?",
        ):
            self.assertIn(guard, binding)
        build = (TAURI / "build.rs").read_text()
        product = build.split("HostRole::LocalProductTestHost =>", 1)[1]
        self.assertIn("../Sources/AgentAuthorityMac/FamilyWindowMagnet.swift", product)
        self.assertIn("AuthorityWindowMagnet.swift", product)

    def test_native_toggle_contract(self):
        text = ADAPTER.read_text()
        for token in (
            "FamilyWindowMagnet.icon",
            "magnet?.toggle()",
            ".systemGreen",
            "setAccessibilityValue",
            "binding.onStateChange",
            "hasRunningPeers()",
        ):
            self.assertIn(token, text)
        catalog = json.loads(
            (TAURI.parent / "Sources/AuthorityCore/Resources/Strings.json").read_text()
        )
        for suffix in ("", "On", "Off", "Enabled", "Disabled", "Unavailable"):
            key = "toolbar.magnet" + suffix
            self.assertIn(key, text)
            self.assertTrue(all(catalog[key][lang] for lang in ("de", "en")))

    @unittest.skipUnless(sys.platform == "darwin", "macOS Swift interpreter required")
    def test_two_synthetic_windows(self):
        # Interpret both production files unchanged. Exercise a second copy of the
        # same controller with a window double and the actual store and notifications.
        shared = SHARED.read_text()
        controller = shared[shared.index("final class FamilyWindowMagnet {") :]
        controller = controller.replace("class FamilyWindowMagnet", "class FixtureMagnet")
        controller = controller.replace("window: NSWindow", "window: FixtureWindow")
        self.assertEqual(controller.count("window: FixtureWindow"), 2)
        fixture = (TAURI / "tests/MagnetFrames.swift").read_text()
        program = f"{shared}\n{ADAPTER.read_text()}\n{controller}\n{fixture}"
        with tempfile.TemporaryDirectory() as scratch:
            scratch = str(Path(scratch).resolve())
            env = {
                "PATH": "/usr/bin:/bin",
                "HOME": scratch,
                "CFFIXED_USER_HOME": scratch,
                "TMPDIR": scratch,
                "KIRABRIDGE_FAMILY_HOME": scratch,
            }
            for key in ("SDKROOT", "DEVELOPER_DIR"):
                if key in os.environ:
                    env[key] = os.environ[key]
            swift = os.environ.get("SWIFT_INTERPRETER", "/usr/bin/swift")
            result = subprocess.run(
                [
                    swift,
                    "-module-cache-path",
                    os.environ.get("SWIFT_MODULECACHE_PATH", scratch),
                    "-",
                ],
                cwd=scratch,
                env=env,
                check=False,
                input=program,
                text=True,
                capture_output=True,
            )
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn("magnet vectors passed", result.stdout)
