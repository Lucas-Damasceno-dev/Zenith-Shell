#!/usr/bin/env python3
r"""Automated anti-regression tests for Media overlay improvements.

Validates:
1. Media.luau reads "overlays.media.player_command" from Store.
2. Media.luau empty state uses Overlay.empty and Overlay.button with "Abrir player".
3. Media.luau uses Overlay.is_preview() to make action inert in preview mode.
4. Media.luau executes player command via "cmd:" prefix.
5. Media.luau maintains Keys.on("media", ...) handlers.
6. Media.luau contains no hardcoded font_size numbers (font_size = \d+).
7. Media.luau contains no hardcoded hex color codes (#...).
8. Settings page overlays.luau contains field_media_player_command and chip_media_player_ options.
9. config.json sets overlays.media.player_command default to "spotify".
"""

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestMediaOverlay(unittest.TestCase):
    def setUp(self):
        self.media_path = ZENITH_DIR / "overlays" / "Media.luau"
        self.overlays_page_path = ZENITH_DIR / "settings" / "pages" / "overlays.luau"
        self.config_path = ZENITH_DIR / "config.json"

        self.media_text = self.media_path.read_text(encoding="utf-8")
        self.overlays_page_text = self.overlays_page_path.read_text(encoding="utf-8")
        self.config_data = json.loads(self.config_path.read_text(encoding="utf-8"))

    def test_media_overlay_empty_state_and_command(self):
        """Media empty state must use Overlay.empty and provide action to launch configured player."""
        self.assertIn("overlays.media.player_command", self.media_text)
        self.assertIn("Overlay.empty", self.media_text)
        self.assertIn("Overlay.is_preview", self.media_text)
        self.assertIn("Abrir player", self.media_text)
        self.assertIn('"cmd:"', self.media_text)

    def test_media_overlay_keys_handlers_preserved(self):
        """Media overlay must maintain keyboard shortcuts registered with Keys.on."""
        self.assertIn('Keys.on("media",', self.media_text)
        self.assertIn('"Escape"', self.media_text)
        self.assertIn('"play_pause"', self.media_text)

    def test_media_overlay_no_literal_font_sizes(self):
        """Media.luau must not contain literal font_size numbers, only Theme.font.* tokens."""
        matches = re.findall(r"font_size\s*=\s*\d+", self.media_text)
        self.assertEqual(matches, [], f"Media.luau must not contain literal font_size: {matches}")

    def test_media_overlay_no_hardcoded_hex_colors(self):
        """Media.luau must not contain hardcoded hex colors, adhering to theme tokens."""
        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", self.media_text)
        self.assertEqual(hex_matches, [], f"Media.luau must not contain hardcoded hex colors: {hex_matches}")

    def test_settings_page_media_section_and_controls(self):
        """Settings page overlays.luau must expose text_field and chips for media player command."""
        self.assertIn('"Mídia"', self.overlays_page_text)
        self.assertIn("field_media_player_command", self.overlays_page_text)
        self.assertIn("chip_media_player_", self.overlays_page_text)
        self.assertIn("overlays.media.player_command", self.overlays_page_text)

        # Check player shortcut chips
        for player in ["spotify", "mpv", "vlc", "rhythmbox"]:
            self.assertIn(f'"{player}"', self.overlays_page_text)

    def test_config_json_default_media_player(self):
        """config.json must specify overlays.media.player_command as 'spotify'."""
        self.assertIn("overlays", self.config_data)
        self.assertIn("media", self.config_data["overlays"])
        self.assertEqual(self.config_data["overlays"]["media"]["player_command"], "spotify")


if __name__ == "__main__":
    unittest.main()
