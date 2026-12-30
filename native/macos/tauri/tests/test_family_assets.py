"""Offline checks for the original KirOS menu asset and the existing header set."""

import hashlib
import struct
import unittest
from pathlib import Path

TAURI = Path(__file__).resolve().parents[1]
HEADER = TAURI.parent / "Sources/AgentAuthorityMac/Resources/ProductHeader"


class FamilyAssets(unittest.TestCase):
    def test_original_kiros_menu_source(self):
        image = HEADER / "np-appbar-kiros-dark-128.png"
        data = image.read_bytes()
        self.assertEqual(
            hashlib.sha256(data).hexdigest(),
            "d756cfe171c8ff7ad9e324974171c04e32824a1991d5dba4dafa48a59de786c4",
        )
        self.assertEqual(struct.unpack(">IIBB", data[16:26]), (128, 128, 8, 6))
        menu = (TAURI / "src/family_menu.rs").read_text(encoding="utf-8")
        self.assertIn(f'"../../{image.relative_to(TAURI.parent).as_posix()}"', menu)

    def test_existing_header_icons_keep_their_checksums(self):
        manifest = (HEADER / "networkpunkt-appbar-SHA256SUMS").read_text(encoding="utf-8")
        icons = {}
        for line in manifest.splitlines():
            if line.endswith(".png"):
                digest, name = line.split()
                icons[name] = digest
        self.assertEqual(len(icons), 5)
        for name, digest in icons.items():
            with self.subTest(name=name):
                self.assertEqual(hashlib.sha256((HEADER / name).read_bytes()).hexdigest(), digest)
