#!/usr/bin/env python3
"""Automated anti-regression tests for Exposé / Window Switcher overlay (overlays/Expose.luau).

Validates:
1. config/zenith/overlays/Expose.luau exists and starts with --!strict.
2. Expose overlay imports Theme, Overlay, Store, Keys, and Common.
3. Expose overlay registers itself via Overlay.register("Expose", ...).
4. Expose overlay returns and uses Overlay.window with side = "center" and width = 480.
5. Expose overlay supports preview mode via Overlay.is_preview() and sample fallback windows.
6. Expose overlay implements window focus dispatch via "focus:" and close dispatch via "dispatch:closewindow:" (traduzido para hl.dsp no Hyprland 0.57).
7. Expose overlay renders empty state via Overlay.empty with "Nenhuma janela aberta".
8. Expose overlay registers keyboard shortcuts via Keys.on("expose", ...) handling Escape / Esc.
9. Expose overlay includes header via Overlay.title with "Janelas Abertas" and "Visão geral do desktop".
10. Expose overlay renders workspace badges using Overlay.badge.
11. Expose overlay implements quick search input via Overlay.search and list via Overlay.list.
12. Expose overlay enforces strict design system compliance: zero hardcoded font sizes (font_size = <digits>)
    and zero hardcoded hex colors (#[0-9a-fA-F]{3,8}).
13. Expose overlay computes win_height dynamically using named layout constants.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestExposeOverlay(unittest.TestCase):
    def setUp(self):
        self.expose_path = ZENITH_DIR / "overlays" / "Expose.luau"
        self.assertTrue(self.expose_path.exists(), "config/zenith/overlays/Expose.luau must exist")
        self.expose_text = self.expose_path.read_text(encoding="utf-8")

    def test_file_exists_and_is_strict(self):
        """Expose overlay file must exist and start with --!strict."""
        self.assertTrue(self.expose_path.is_file())
        self.assertTrue(
            self.expose_text.startswith("--!strict"),
            "config/zenith/overlays/Expose.luau must begin with --!strict",
        )

    def test_required_imports(self):
        """Expose overlay must import core modules: Theme, Overlay, Store, Keys, and Common."""
        self.assertIn('Zenith.import("core/theme")', self.expose_text)
        self.assertIn('Zenith.import("core/overlay")', self.expose_text)
        self.assertIn('Zenith.import("core/store")', self.expose_text)
        self.assertIn('Zenith.import("core/keys")', self.expose_text)
        self.assertIn('Zenith.import("bar/common")', self.expose_text)

    def test_overlay_registration_and_export(self):
        """Expose overlay must register itself via Overlay.register('Expose', ...) and return ExposeOverlay()."""
        self.assertIn('Overlay.register("Expose",', self.expose_text)
        self.assertIn("return ExposeOverlay()", self.expose_text)

    def test_uses_overlay_window(self):
        """Expose overlay must invoke Overlay.window with side = 'center' and width = 480."""
        self.assertIn("Overlay.window(", self.expose_text)
        self.assertIn('side = "center"', self.expose_text)
        self.assertIn("width = DEFAULT_WIDTH", self.expose_text)
        self.assertIn("DEFAULT_WIDTH = 480", self.expose_text)

    def test_preview_mode_and_sample_windows(self):
        """Expose overlay must support Overlay.is_preview() and supply sample windows when previewing or empty."""
        self.assertIn("Overlay.is_preview()", self.expose_text)
        self.assertIn("SAMPLE_WINDOWS", self.expose_text)
        self.assertIn("Alacritty", self.expose_text)
        self.assertIn("firefox", self.expose_text)
        self.assertIn("nvim", self.expose_text)

    def test_window_focus_and_close_dispatch(self):
        """Expose overlay must dispatch window focus via focus:<address> and close via closewindow."""
        self.assertIn('"focus:"', self.expose_text)
        self.assertIn('"dispatch:closewindow:address:"', self.expose_text)

    def test_empty_state_handling(self):
        """Expose overlay must render empty state via Overlay.empty when no windows are open."""
        self.assertIn("Overlay.empty(", self.expose_text)
        self.assertIn("Nenhuma janela aberta", self.expose_text)

    def test_keyboard_shortcuts(self):
        """Expose overlay must register Keys.on('expose', ...) handling Escape and Esc."""
        self.assertIn('Keys.on("expose",', self.expose_text)
        self.assertIn('"Escape"', self.expose_text)
        self.assertIn('"Esc"', self.expose_text)
        self.assertIn('"close"', self.expose_text)

    def test_header_and_badges(self):
        """Expose overlay must include Overlay.title and workspace badges via Overlay.badge."""
        self.assertIn("Overlay.title(", self.expose_text)
        self.assertIn("Janelas Abertas", self.expose_text)
        self.assertIn("Visão geral do desktop", self.expose_text)
        self.assertIn("Overlay.chip(", self.expose_text)  # selo de texto (badge é bloco de ícone)
        self.assertIn('"WS "', self.expose_text)

    def test_search_and_list_containers(self):
        """Expose overlay must support quick search via Overlay.search and list via Overlay.list."""
        self.assertIn("Overlay.search(", self.expose_text)
        self.assertIn("expose_search_input", self.expose_text)
        self.assertIn("Overlay.list(", self.expose_text)
        self.assertIn("expose_list", self.expose_text)
        self.assertIn("Overlay.item(", self.expose_text)

    def test_no_hardcoded_font_sizes(self):
        """Expose.luau must not contain literal font_size numbers, only Theme.font.* tokens."""
        font_size_matches = re.findall(r"font_size\s*=\s*\d+", self.expose_text)
        self.assertEqual(
            font_size_matches,
            [],
            f"overlays/Expose.luau must not contain literal font_size = <digits>: {font_size_matches}",
        )

    def test_no_hardcoded_hex_colors(self):
        """Expose.luau must not contain hardcoded hex colors (#[0-9a-fA-F]{3,8})."""
        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", self.expose_text)
        self.assertEqual(
            hex_matches,
            [],
            f"overlays/Expose.luau must not contain hardcoded hex colors: {hex_matches}",
        )

    def test_named_constants_and_height_formula(self):
        """Expose overlay must declare named layout constants and calculate dynamic win_height."""
        self.assertIn("local PAD_Y", self.expose_text)
        self.assertIn("local GAP", self.expose_text)
        self.assertIn("local LIST_GAP", self.expose_text)
        self.assertIn("local TITLE_H", self.expose_text)
        self.assertIn("local SEARCH_H", self.expose_text)
        self.assertIn("local ITEM_H", self.expose_text)
        self.assertIn("local EMPTY_H", self.expose_text)
        self.assertIn("win_height", self.expose_text)


if __name__ == "__main__":
    unittest.main()
