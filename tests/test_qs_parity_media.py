#!/usr/bin/env python3
"""
Automated Parity Verification Test Suite: Quickshell → Zenith (AREA=media)
Covers:
1. Media.luau: Real synchronized lyrics fetching replicating fetch_lyrics.py (lrclib.net),
   transient and persistent cache in ephemeral:, real-time active lyric sync via
   Zenith.Services.MediaPosition(), click-to-seek on lyric lines, honest error and
   network-down messages, scrollable container with scroll_id, dynamic album art color
   extraction via matugen/extract_album_colors.sh into ephemeral:media.dynamic_accent,
   tinting waveform, badges and active lyric highlights.
2. DynamicIsland.luau: MPRIS media state with album art, reactive 4-bar mini equalizer
   waveform when playing, mini 2px linear progress line driven by MediaPosition,
   keyboard navigation (Space, Left, Right) in Keys.on, and track-change transient alert.
3. bar/media.luau: Graceful 30s pause retention (retainOnPause) before hiding when idle,
   mini album art thumbnail support (media_widget_art) with icon fallback, configurable
   smart scroll (track vs volume), and right-click action (popup vs focus window).
4. Design tokens compliance: strict typing (--!strict), zero hardcoded hex colors,
   and zero hardcoded font sizes outside Theme.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
MEDIA_OVERLAY_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Media.luau")
ISLAND_OVERLAY_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "DynamicIsland.luau")
BAR_MEDIA_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "bar", "media.luau")


class TestQSParityMedia(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        for path in [MEDIA_OVERLAY_PATH, ISLAND_OVERLAY_PATH, BAR_MEDIA_PATH]:
            cls.assertTrue(cls, os.path.isfile(path), f"Arquivo não encontrado: {path}")

        with open(MEDIA_OVERLAY_PATH, "r", encoding="utf-8") as f:
            cls.media_src = f.read()
        with open(ISLAND_OVERLAY_PATH, "r", encoding="utf-8") as f:
            cls.island_src = f.read()
        with open(BAR_MEDIA_PATH, "r", encoding="utf-8") as f:
            cls.bar_src = f.read()

    def test_strict_mode_enforced(self):
        """All files must enforce strict Luau mode (--!strict)."""
        self.assertTrue(self.media_src.startswith("--!strict"), "Media.luau must start with --!strict")
        self.assertTrue(self.island_src.startswith("--!strict"), "DynamicIsland.luau must start with --!strict")
        self.assertTrue(self.bar_src.startswith("--!strict"), "bar/media.luau must start with --!strict")

    def test_media_overlay_lyrics_integration(self):
        """Media.luau must implement real lyrics fetching via Zenith.spawn, lrclib.net, and ephemeral: cache."""
        self.assertIn("FETCH_LYRICS_PY", self.media_src)
        self.assertIn("lrclib.net", self.media_src)
        self.assertIn("Zenith.spawn", self.media_src)
        self.assertIn("ephemeral:media.lyrics_status", self.media_src)
        self.assertIn("ephemeral:media.lyrics_data", self.media_src)
        self.assertIn("ephemeral:media.lyrics_track", self.media_src)
        self.assertIn("media_lyrics_scroll", self.media_src)
        self.assertIn('overflow = "scroll"', self.media_src)

    def test_media_overlay_lyrics_synchronization_and_seek(self):
        """Media.luau must highlight active lyric line from MediaPosition and allow click-to-seek."""
        self.assertIn("MediaPosition", self.media_src)
        # Seek absoluto pelo MPRIS nativo (SetPosition), sem playerctl
        self.assertIn('Common.service("MediaSeek", line.time)', self.media_src)
        self.assertNotIn("playerctl", self.media_src)
        self.assertIn("active_idx", self.media_src)

    def test_media_overlay_dynamic_album_colors(self):
        """Media.luau must extract dynamic album accent color via matugen into ephemeral:media.dynamic_accent."""
        self.assertIn("EXTRACT_ALBUM_COLOR_PY", self.media_src)
        self.assertIn("matugen", self.media_src)
        self.assertIn("ephemeral:media.dynamic_accent", self.media_src)
        self.assertIn("dynamic_accent", self.media_src)

    def test_media_overlay_honest_error_states(self):
        """Media.luau must provide honest messages for loading, not found, and offline states."""
        self.assertIn("Buscando letras...", self.media_src)
        self.assertIn("Sem conexao de rede", self.media_src)
        self.assertIn("Letra nao encontrada", self.media_src)

    def test_dynamic_island_media_state(self):
        """DynamicIsland.luau must feature reactive mini equalizer, progress line, and transport actions."""
        self.assertIn("is_media_state", self.island_src)
        self.assertIn("island_media_top", self.island_src)
        self.assertIn("island_media_progress", self.island_src)
        self.assertIn("island_media_controls", self.island_src)
        self.assertIn("media:previous", self.island_src)
        self.assertIn("media:play_pause", self.island_src)
        self.assertIn("media:next", self.island_src)
        self.assertIn("popup:toggle:Media", self.island_src)
        self.assertIn("MediaPosition", self.island_src)

    def test_dynamic_island_keys_navigation(self):
        """DynamicIsland.luau must support Space for play/pause and Left/Right for track skipping."""
        self.assertIn('Keys.on("dynamicisland"', self.island_src)
        self.assertIn('"play_pause"', self.island_src)
        self.assertIn('"previous"', self.island_src)
        self.assertIn('"next"', self.island_src)

    def test_bar_media_pause_retention_and_art(self):
        """bar/media.luau must implement 30s pause retention and mini album art thumbnail."""
        self.assertIn("ephemeral:media.paused_at", self.bar_src)
        self.assertIn("retain_on_pause", self.bar_src)
        self.assertIn("media_widget_art", self.bar_src)
        self.assertIn("media_widget_icon", self.bar_src)
        self.assertIn("scroll_action", self.bar_src)
        self.assertIn("Strings.truncate(label, max_chars)", self.bar_src)

    def test_no_hardcoded_font_sizes(self):
        """No file in the media scope may contain hardcoded literal font_size = <digits>."""
        for name, src in [("Media.luau", self.media_src), ("DynamicIsland.luau", self.island_src), ("media.luau", self.bar_src)]:
            matches = re.findall(r"font_size\s*=\s*\d+", src)
            self.assertEqual(matches, [], f"{name} contains literal font_size numbers: {matches}")

    def test_no_hardcoded_hex_colors(self):
        """No file in the media scope may contain literal hex colors (#...) outside theme tokens."""
        for name, src in [("Media.luau", self.media_src), ("DynamicIsland.luau", self.island_src), ("media.luau", self.bar_src)]:
            matches = re.findall(r"#[0-9a-fA-F]{3,8}", src)
            self.assertEqual(matches, [], f"{name} contains literal hex colors: {matches}")


if __name__ == "__main__":
    unittest.main()
