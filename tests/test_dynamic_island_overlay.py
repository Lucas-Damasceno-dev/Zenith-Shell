#!/usr/bin/env python3
"""Automated anti-regression tests for Dynamic Island overlay (overlays/DynamicIsland.luau).

Validates:
1. config/zenith/overlays/DynamicIsland.luau exists and is non-empty.
2. File enforces strict Luau typing (--!strict).
3. Core module imports (Theme, Overlay, Store, Keys, Common).
4. Window declaration via Overlay.window with adaptive pill dimensions (width ~380-420 px).
5. Overlay registration via Overlay.register("DynamicIsland", ...) and top-level return.
6. Keyboard shortcuts via Keys.on("dynamicisland", ...) supporting Escape/Esc closing.
7. Support for preview mode via Overlay.is_preview().
8. Dynamic MPRIS media state: play/pause icons, truncated track title & artist, transport buttons.
9. Dynamic alert / OSD / notification state: thematic icons, summary text, contextual badges.
10. Dynamic idle/fallback state: Zenith branding icon and clock status.
11. Absence of literal font sizes (font_size = <digits>).
12. Absence of hardcoded hex colors (#[0-9a-fA-F]{3,8}).
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestDynamicIslandOverlay(unittest.TestCase):
    def setUp(self):
        self.overlay_path = ZENITH_DIR / "overlays" / "DynamicIsland.luau"
        self.assertTrue(
            self.overlay_path.exists(),
            "config/zenith/overlays/DynamicIsland.luau must exist",
        )
        self.overlay_text = self.overlay_path.read_text(encoding="utf-8")

    def test_file_exists_and_strict_mode(self):
        """DynamicIsland overlay must exist and declare strict Luau mode."""
        self.assertTrue(self.overlay_path.is_file())
        self.assertTrue(
            self.overlay_text.startswith("--!strict"),
            "DynamicIsland.luau must start with --!strict",
        )

    def test_core_imports(self):
        """DynamicIsland overlay must import required modules."""
        for mod in ["core/theme", "core/overlay", "core/store", "core/keys", "bar/common"]:
            self.assertIn(
                f'Zenith.import("{mod}")',
                self.overlay_text,
                f"DynamicIsland.luau must import {mod}",
            )

    def test_uses_overlay_window_with_width(self):
        """DynamicIsland overlay must return and use Overlay.window with width ~380-420."""
        self.assertIn("Overlay.window(", self.overlay_text)
        # Check width configuration
        width_match = re.search(r"width\s*=\s*(?:width|ISLAND_WIDTH|380)", self.overlay_text)
        self.assertIsNotNone(width_match, "Overlay.window must configure pill width")
        self.assertIn("ISLAND_WIDTH = 380", self.overlay_text)

    def test_overlay_registration_and_return(self):
        """DynamicIsland overlay must register itself via Overlay.register and return the builder result."""
        self.assertIn('Overlay.register("DynamicIsland",', self.overlay_text)
        self.assertIn("return DynamicIslandOverlay()", self.overlay_text)

    def test_keys_shortcuts(self):
        """DynamicIsland overlay must handle Escape/Esc key events."""
        self.assertIn('Keys.on("dynamicisland",', self.overlay_text)
        self.assertIn('"Escape"', self.overlay_text)
        self.assertIn('"Esc"', self.overlay_text)
        self.assertIn('"close"', self.overlay_text)

    def test_supports_preview_mode(self):
        """DynamicIsland overlay must support Overlay.is_preview()."""
        self.assertIn("Overlay.is_preview()", self.overlay_text)

    def test_mpris_media_state(self):
        """DynamicIsland overlay must include MPRIS media controls, title, artist, and transport actions."""
        # Media icons: play and pause glyphs
        self.assertIn("󰏤", self.overlay_text)  # Pause icon
        self.assertIn("󰐊", self.overlay_text)  # Play icon
        self.assertIn("󰒮", self.overlay_text)  # Previous icon
        self.assertIn("󰒭", self.overlay_text)  # Next icon

        # Transport actions
        self.assertIn("media:previous", self.overlay_text)
        self.assertIn("media:play_pause", self.overlay_text)
        self.assertIn("media:next", self.overlay_text)

        # Truncate enabled for responsive text
        self.assertIn("truncate = true", self.overlay_text)

    def test_alert_osd_notification_state(self):
        """DynamicIsland overlay must handle alert, OSD, or notification states with summary and badge."""
        self.assertIn("ephemeral:dynamic_island.alert", self.overlay_text)
        self.assertIn("ephemeral:dynamic_island.osd", self.overlay_text)
        self.assertIn("island_alert_summary", self.overlay_text)
        self.assertIn("island_alert_badge", self.overlay_text)

    def test_idle_fallback_state(self):
        """DynamicIsland overlay must include idle state with Zenith icon/branding and clock."""
        self.assertTrue(
            "󱄅" in self.overlay_text or "󰣇" in self.overlay_text,
            "DynamicIsland must display Zenith branding icon in idle state",
        )
        self.assertIn('os.date("%H:%M")', self.overlay_text)

    def test_no_hardcoded_font_sizes(self):
        """DynamicIsland.luau must not contain literal font_size numbers, only Theme.font.* tokens."""
        font_size_matches = re.findall(r"font_size\s*=\s*\d+", self.overlay_text)
        self.assertEqual(
            font_size_matches,
            [],
            f"overlays/DynamicIsland.luau must not contain literal font_size = <digits>: {font_size_matches}",
        )

    def test_no_hardcoded_hex_colors(self):
        """DynamicIsland.luau must not contain hardcoded hex colors, adhering to theme tokens."""
        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", self.overlay_text)
        self.assertEqual(
            hex_matches,
            [],
            f"overlays/DynamicIsland.luau must not contain hardcoded hex colors: {hex_matches}",
        )


if __name__ == "__main__":
    unittest.main()
