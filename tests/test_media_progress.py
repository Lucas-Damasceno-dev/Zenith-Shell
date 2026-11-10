#!/usr/bin/env python3
"""Automated tests for MPRIS MediaPosition service integration and media progress display.

Validates:
1. zenith.d.luau declares MediaPosition: () -> number? and keeps Media() free of position.
2. Media.luau contains fmt_time, calls MediaPosition, and uses Overlay.meter for progress.
3. Media.luau uses fixed preview sample (83s / 215s) in Overlay.is_preview().
4. Media.luau contains no hardcoded font_size literals or hex color codes.
5. mpris.rs exposes position_seconds() querying D-Bus MPRIS "Position" property.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
CRATES_DIR = ROOT / "crates"


class TestMediaProgress(unittest.TestCase):
    def setUp(self):
        self.d_luau_path = ZENITH_DIR / "zenith.d.luau"
        self.media_overlay_path = ZENITH_DIR / "overlays" / "Media.luau"
        self.mpris_rs_path = CRATES_DIR / "zenith-services" / "src" / "mpris.rs"

        self.d_luau_text = self.d_luau_path.read_text(encoding="utf-8")
        self.media_overlay_text = self.media_overlay_path.read_text(encoding="utf-8")
        self.mpris_rs_text = self.mpris_rs_path.read_text(encoding="utf-8")

    def test_d_luau_declares_media_position(self):
        """zenith.d.luau must declare MediaPosition: () -> number? and media_position: () -> number?."""
        self.assertIn("MediaPosition: () -> number?", self.d_luau_text)
        self.assertIn("media_position: () -> number?", self.d_luau_text)

        # Media() must NOT have position directly (isolated to MediaPosition)
        media_decl = re.findall(r"Media:\s*\(\)\s*->\s*\{[^}]+\}", self.d_luau_text)
        self.assertTrue(len(media_decl) > 0, "Media type declaration not found in zenith.d.luau")
        self.assertNotIn("position:", media_decl[0], "Media type must not contain position directly")

    def test_media_overlay_queries_media_position_service(self):
        """Media.luau must query MediaPosition service for track progress."""
        self.assertIn("MediaPosition", self.media_overlay_text)

    def test_media_overlay_contains_fmt_time_and_overlay_meter(self):
        """Media.luau must define fmt_time and render progress using Overlay.meter."""
        self.assertIn("fmt_time", self.media_overlay_text, "Media.luau must contain local function fmt_time")
        self.assertIn("Overlay.meter", self.media_overlay_text, "Media.luau must call Overlay.meter")

    def test_media_overlay_preview_sample(self):
        """Media.luau preview sample must use 83s position and 215s length."""
        self.assertIn("Overlay.is_preview", self.media_overlay_text)
        self.assertIn("83", self.media_overlay_text, "Media.luau must include 83s position sample")
        self.assertIn("215", self.media_overlay_text, "Media.luau must include 215s length sample")

    def test_media_overlay_no_hardcoded_styles(self):
        """Media.luau must not contain hardcoded font sizes or hex colors."""
        font_matches = re.findall(r"font_size\s*=\s*\d+", self.media_overlay_text)
        self.assertEqual(font_matches, [], f"Media.luau must not contain literal font_size: {font_matches}")

        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", self.media_overlay_text)
        self.assertEqual(hex_matches, [], f"Media.luau must not contain hardcoded hex colors: {hex_matches}")

    def test_mpris_rs_queries_position_property_and_exposes_function(self):
        """mpris.rs must query the MPRIS 'Position' property and expose position_seconds()."""
        self.assertIn('"Position"', self.mpris_rs_text, 'mpris.rs must query property "Position"')
        self.assertIn("fn position_seconds", self.mpris_rs_text, "mpris.rs must declare fn position_seconds")


if __name__ == "__main__":
    unittest.main()
