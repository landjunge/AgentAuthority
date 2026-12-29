import importlib.util
import json
import tempfile
import unittest
from pathlib import Path

TAURI = Path(__file__).resolve().parents[1]
SPEC = importlib.util.spec_from_file_location("release_preflight", TAURI / "release_preflight.py")
PREFLIGHT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PREFLIGHT)


class BundleRoleTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        (self.root / "tauri.conf.json").write_bytes((TAURI / "tauri.conf.json").read_bytes())
        (self.root / "release-contract.json").write_bytes(
            (TAURI / "release-contract.json").read_bytes()
        )

    def test_stage_and_fixture_ids_pass(self):
        PREFLIGHT.bundle_hook(self.root, None)
        PREFLIGHT.bundle_hook(
            self.root, json.dumps({"identifier": "de.agentauthority.tauri-hidden-fixture"})
        )

    def test_bundle_only_merge_blocks_production_identity_and_reserved_names(self):
        for overlay in (
            {"identifier": "de.agentauthority.observer"},
            {"identifier": "de.agentauthority.observer.collector"},
            {"identifier": None},
            {"productName": "Agent Authority"},
            {"mainBinaryName": "AgentAuthorityMac"},
        ):
            with (
                self.subTest(overlay=overlay),
                self.assertRaisesRegex(ValueError, "canonical Agent Authority package is blocked"),
            ):
                PREFLIGHT.bundle_hook(self.root, json.dumps(overlay))

    def test_macos_platform_identity_is_checked_after_native_config_merge(self):
        platform = self.root / "tauri.macos.conf.json"
        platform.write_text('{"identifier":"de.agentauthority.observer"}', encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "canonical Agent Authority package is blocked"):
            PREFLIGHT.bundle_hook(self.root, None)
        PREFLIGHT.bundle_hook(self.root, '{"identifier":"de.agentauthority.tauri-macos-fixture"}')

    def test_alternate_macos_config_is_either_checked_or_fails_closed(self):
        platform = self.root / "Tauri.macos.toml"
        platform.write_text('identifier = "de.agentauthority.observer"', encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "canonical Agent Authority package is blocked"):
            PREFLIGHT.bundle_hook(self.root, None)
        (self.root / "tauri.macos.conf.json5").write_text("{}", encoding="utf-8")
        with self.assertRaisesRegex(ValueError, "JSON5 override needs a bundle-role check"):
            PREFLIGHT.bundle_hook(self.root, None)

    def test_invalid_cli_override_stops_before_packaging(self):
        with self.assertRaises(ValueError):
            PREFLIGHT.bundle_hook(self.root, '[{"identifier":"de.agentauthority.observer"}]')
