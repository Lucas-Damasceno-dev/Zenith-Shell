#!/usr/bin/env python3
"""Automated anti-regression tests for UI Polish Wave 2 (Aurora & Hairline overlays).

Validates:
1. Strict typing and presence of all 8 daily overlays.
2. Complete absence of `Theme.border` in border_color declarations across all 8 overlays (favoring Theme.hairline).
3. ControlCenter.luau handles `media_snap.status == "Playing"` for cc_media_play and uses stable numeric formatting.
4. Adoption of `Theme.hairline` and `Theme.mono` across all 8 overlays.
5. Media.luau spectrum visualizer is gated by `is_prev` or `#spectrum_raw > 0`.
6. Zero hardcoded hex colors (#[0-9a-fA-F]{3,8}) and zero literal numeric font sizes (font_size = <digits>).
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OVERLAYS_DIR = ROOT / "config" / "zenith" / "overlays"

TARGET_OVERLAYS = [
    "ControlCenter.luau",
    "Media.luau",
    "Weather.luau",
    "SystemMonitor.luau",
    "Notifications.luau",
    "Audio.luau",
    "Network.luau",
    "Battery.luau",
]


class TestUIPolishWave2Overlays(unittest.TestCase):
    def setUp(self):
        self.sources: dict[str, str] = {}
        for name in TARGET_OVERLAYS:
            file_path = OVERLAYS_DIR / name
            self.assertTrue(file_path.exists(), f"{name} must exist in {OVERLAYS_DIR}")
            self.sources[name] = file_path.read_text(encoding="utf-8")

    def test_all_files_exist_and_use_strict_mode(self):
        """All 8 daily overlays must exist and start with --!strict."""
        for name, src in self.sources.items():
            self.assertTrue(
                src.startswith("--!strict"),
                f"{name} must begin with --!strict mode annotation",
            )

    def test_no_theme_border_used_in_border_colors(self):
        """None of the 8 overlays may use Theme.border (or else Theme.border) in border_color."""
        for name, src in self.sources.items():
            self.assertNotIn(
                "Theme.border",
                src,
                f"{name} must not contain Theme.border, must use Theme.hairline instead",
            )

    def test_control_center_media_playing_check(self):
        """ControlCenter.luau must check `media_snap.status == 'Playing'` for playing state."""
        cc_src = self.sources["ControlCenter.luau"]
        self.assertIn('media_snap.status == "Playing"', cc_src)
        self.assertIn("cc_media_play", cc_src)
        # Stable percentages with width_template and mono font
        self.assertIn("cc_volume_value", cc_src)
        self.assertIn("cc_brightness_value", cc_src)
        self.assertIn('width_template = "100%"', cc_src)

    def test_all_overlays_use_hairline_and_mono(self):
        """All 8 target overlays must use Theme.hairline and Theme.mono."""
        for name, src in self.sources.items():
            self.assertIn(
                "Theme.hairline",
                src,
                f"{name} must adopt Theme.hairline for borders",
            )
            self.assertIn(
                "Theme.mono",
                src,
                f"{name} must adopt Theme.mono for numeric alignment",
            )

    def test_media_cava_spectrum_gating(self):
        """Media.luau must only construct CAVA spectrum when is_prev or #spectrum_raw > 0 with bar radius."""
        media_src = self.sources["Media.luau"]
        self.assertIn("is_prev", media_src)
        self.assertIn("#spectrum_raw > 0", media_src)
        self.assertIn("border_radius = Theme.radius.xs", media_src)

    def test_light_mode_slider_thumb_contrast(self):
        """Sliders in ControlCenter and Audio must keep a light thumb in Light Mode (not dark Theme.text)."""
        for name in ("ControlCenter.luau", "Audio.luau"):
            src = self.sources[name]
            self.assertIn(
                "thumb_color = if Theme.is_dark then Theme.text else Theme.background",
                src,
                f"{name} must keep crisp light slider thumbs on Light Mode",
            )

    def test_zero_hardcoded_font_sizes_and_hex_colors(self):
        """None of the 8 target overlays may contain hardcoded font sizes or hex colors."""
        hex_pattern = re.compile(r"#[0-9a-fA-F]{3,8}\b")
        font_pattern = re.compile(r"font_size\s*=\s*\d+")

        for name, src in self.sources.items():
            hexes = hex_pattern.findall(src)
            self.assertEqual(
                hexes,
                [],
                f"{name} contains hardcoded hex colors: {hexes}",
            )
            fonts = font_pattern.findall(src)
            self.assertEqual(
                fonts,
                [],
                f"{name} contains literal font_size numbers: {fonts}",
            )


if __name__ == "__main__":
    unittest.main()
