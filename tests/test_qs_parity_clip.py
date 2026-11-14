#!/usr/bin/env python3
"""Automated Parity Verification Test Suite: Quickshell → Zenith (AREA=clip)

Covers Quickshell parity across:
1. Clipboard.luau:
   - Smart categorization: text, code, url, color, image
   - Live category counter badges in category filter chips row
   - Image preview support via Zenith.Image and cliphist decode by argv
   - Pinning support (clipboard.pinned, toggle_pin, pinned indicator, priority sorting)
   - Color swatches and domain extraction for URL clips (with quick open)
   - Single item deletion (clipboard:delete:<id>) and copy (clipboard:copy:<id>)
   - Two-step wipe confirmation (ui.clipboard.confirm_clear, cliphist wipe)
   - Instant search with Enter to copy first match and close
   - Keyboard navigation via Keys.on("clipboard") (Ctrl+F, Ctrl+L, Escape)
   - Design system compliance: --!strict, zero hardcoded hex colors, Theme tokens

2. Wallpaper.luau:
   - Full gallery integration with random-wallpaper.sh by argv (no sh -c concatenation)
   - Categories with counts: all, favorite, bing, anime, live
   - Hero card: current wallpaper thumb (Zenith.Image), scheme badge, palette swatches, actions
   - Theming controls: Matugen schemes (6 options), contrast chips (3 options), mode chips (auto, dark, light)
   - Multi-column grid: thumbnails (Zenith.Image), active badge (ATIVO), video badge (LIVE), file size, favorite star
   - Keyboard navigation via Keys.on("wallpaper") (Ctrl+F, Ctrl+L, Escape, r, n, p, f, s, arrow keys)
   - Design system compliance: --!strict, zero hardcoded hex colors
"""

import os
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
OVERLAYS_DIR = ZENITH_DIR / "overlays"
CLIPBOARD_PATH = OVERLAYS_DIR / "Clipboard.luau"
WALLPAPER_PATH = OVERLAYS_DIR / "Wallpaper.luau"


class TestQSParityClip(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.assertTrue(CLIPBOARD_PATH.exists(), f"File must exist: {CLIPBOARD_PATH}")
        cls.assertTrue(WALLPAPER_PATH.exists(), f"File must exist: {WALLPAPER_PATH}")
        cls.clip_src = CLIPBOARD_PATH.read_text(encoding="utf-8")
        cls.wp_src = WALLPAPER_PATH.read_text(encoding="utf-8")

    def test_strict_mode_and_zero_hex_colors(self):
        """Clipboard.luau and Wallpaper.luau must use --!strict and contain zero hardcoded hex colors."""
        hex_pattern = re.compile(r"#[0-9a-fA-F]{3,8}\b")
        for name, src in [("Clipboard.luau", self.clip_src), ("Wallpaper.luau", self.wp_src)]:
            self.assertTrue(src.startswith("--!strict"), f"{name} must begin with --!strict")
            hexes = hex_pattern.findall(src)
            self.assertEqual(hexes, [], f"{name} must not contain hardcoded hex colors: {hexes}")

    def test_clipboard_smart_categorization(self):
        """Clipboard must detect categories: text, code, url, color, image."""
        self.assertIn("function detect_category(", self.clip_src)
        self.assertIn('"image"', self.clip_src)
        self.assertIn('"url"', self.clip_src)
        self.assertIn('"color"', self.clip_src)
        self.assertIn('"code"', self.clip_src)
        self.assertIn('"text"', self.clip_src)

        # Category icon function
        self.assertIn("function category_icon(", self.clip_src)

        # Chips row with live counters
        self.assertIn("clipboard_categories_row", self.clip_src)
        for cat_id in ["all", "text", "code", "url", "color", "image"]:
            self.assertIn(f'id = "{cat_id}"', self.clip_src)

    def test_clipboard_image_preview_and_argv_decode(self):
        """Clipboard must support image thumbnails with Zenith.Image and decode via argv without command concatenation."""
        self.assertIn("Zenith.Image(", self.clip_src)
        self.assertIn("cliphist", self.clip_src)
        self.assertIn('"decode"', self.clip_src)
        self.assertIn("ensure_image_preview", self.clip_src)
        # Verify argv isolation: "$1", "$2", "$3" positional parameters
        self.assertIn('"$1"', self.clip_src)
        self.assertIn('"$2"', self.clip_src)
        self.assertIn('"$3"', self.clip_src)
        self.assertFalse(re.search(r'"-c",\s*[^"]*\.\.', self.clip_src), "Must not concatenate bash -c")

    def test_clipboard_pinning_support(self):
        """Clipboard must support pinning items to top with visual badge and toggle action."""
        self.assertIn("clipboard.pinned", self.clip_src)
        self.assertIn("toggle_pin", self.clip_src)
        self.assertIn("is_item_pinned", self.clip_src)
        # Pin and unpin icons
        self.assertIn("󰐃", self.clip_src)
        self.assertIn("󰤱", self.clip_src)

    def test_clipboard_domain_extraction_and_url_open(self):
        """Clipboard must extract domain for URL clips and provide quick browser open."""
        self.assertIn("extract_domain", self.clip_src)
        self.assertIn("xdg-open", self.clip_src)

    def test_clipboard_actions_and_two_step_wipe(self):
        """Clipboard must support single deletion, quick copy, and 2-step wipe confirmation."""
        self.assertIn("clipboard:copy:", self.clip_src)
        self.assertIn("clipboard:delete:", self.clip_src)
        self.assertIn("clipboard_wipe", self.clip_src)
        self.assertIn("ui.clipboard.confirm_clear", self.clip_src)
        self.assertIn('"wipe"', self.clip_src)

    def test_clipboard_search_and_keyboard_shortcuts(self):
        """Clipboard must support instant search and Keys.on shortcuts."""
        self.assertIn("clipboard_search_input", self.clip_src)
        self.assertIn("Zenith.close()", self.clip_src)
        self.assertIn('Keys.on("clipboard"', self.clip_src)
        self.assertIn('"focus:clipboard_search_input"', self.clip_src)
        self.assertIn('"Escape"', self.clip_src)

    def test_wallpaper_gallery_parity(self):
        """Wallpaper.luau must provide full gallery with random-wallpaper.sh by argv."""
        self.assertIn("random-wallpaper.sh", self.wp_src)
        for flag in ["--file", "--next", "--prev", "--fav", "--retheme", "--toggle-fav", "--gen-thumbs"]:
            self.assertIn(f'"{flag}"', self.wp_src, f"Must support script flag {flag}")
        self.assertFalse(re.search(r'"-c",\s*[^"]*\.\.', self.wp_src), "Must not concatenate bash -c")

    def test_wallpaper_theming_and_contrast_chips(self):
        """Wallpaper must provide Matugen palette schemes, contrast levels, and mode options."""
        for scheme in ["scheme-vibrant", "scheme-expressive", "scheme-fruit-salad", "scheme-fidelity", "scheme-neutral", "scheme-monochrome"]:
            self.assertIn(scheme, self.wp_src)
        for contrast in ["0.0", "0.3", "0.6"]:
            self.assertIn(contrast, self.wp_src)
        for mode in ["auto", "dark", "light"]:
            self.assertIn(f'"{mode}"', self.wp_src)

    def test_wallpaper_hero_card_and_grid(self):
        """Wallpaper must provide hero card for current wallpaper and grid with thumbnails, active badge, and metadata."""
        self.assertIn("wallpaper_hero_card", self.wp_src)
        self.assertIn("Zenith.Image(", self.wp_src)
        self.assertIn("ATIVO", self.wp_src)
        self.assertIn("toggle_favorite", self.wp_src)
        self.assertIn("LIVE", self.wp_src)
        self.assertIn("MB", self.wp_src)

    def test_wallpaper_shortcuts(self):
        """Wallpaper must register Keys.on('wallpaper') shortcuts."""
        self.assertIn('Keys.on("wallpaper"', self.wp_src)
        self.assertIn('"focus:wallpaper_search_input"', self.wp_src)
        self.assertIn('"Escape"', self.wp_src)


if __name__ == "__main__":
    unittest.main()
