#!/usr/bin/env python3
"""Automated anti-regression tests for ScreenDraw overlay (overlays/ScreenDraw.luau).

Validates:
1. config/zenith/overlays/ScreenDraw.luau exists and uses strict mode (--!strict).
2. ScreenDraw overlay imports Theme, Overlay, Store, and Keys.
3. ScreenDraw overlay uses Overlay.window with side = "center", width = 440, and dynamic height.
4. ScreenDraw overlay registers itself via Overlay.register("ScreenDraw", ...).
5. ScreenDraw overlay supports Overlay.is_preview() to keep actions inert in preview mode.
6. All gromit-mpx actions are present:
   - cmd:gromit-mpx --toggle (Pincel)
   - cmd:gromit-mpx --clear (Limpar)
   - cmd:gromit-mpx --undo (Desfazer)
   - cmd:gromit-mpx --visibility (Visibilidade)
7. Absence of hardcoded font sizes (font_size = <digits>) and hex colors (#[0-9a-fA-F]{3,8}).
8. Keyboard shortcut handling for Escape / Esc via Keys.on("screendraw", ...).
9. Header with "Anotações na Tela" and "Ferramentas de desenho".
10. Layout constants (PAD_Y, GAP, TITLE_H, BTN_H) and dynamic height calculation formula.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestScreenDrawOverlay(unittest.TestCase):
    def setUp(self):
        self.screen_draw_path = ZENITH_DIR / "overlays" / "ScreenDraw.luau"
        self.assertTrue(
            self.screen_draw_path.exists(),
            "config/zenith/overlays/ScreenDraw.luau must exist",
        )
        self.overlay_text = self.screen_draw_path.read_text(encoding="utf-8")

    def test_file_exists_and_strict(self):
        """ScreenDraw overlay file must exist and start with --!strict."""
        self.assertTrue(self.screen_draw_path.is_file())
        self.assertTrue(
            self.overlay_text.startswith("--!strict"),
            "ScreenDraw.luau must begin with --!strict",
        )

    def test_required_imports(self):
        """ScreenDraw overlay must import Theme, Overlay, Store, and Keys."""
        self.assertIn('Zenith.import("core/theme")', self.overlay_text)
        self.assertIn('Zenith.import("core/overlay")', self.overlay_text)
        self.assertIn('Zenith.import("core/store")', self.overlay_text)
        self.assertIn('Zenith.import("core/keys")', self.overlay_text)

    def test_uses_overlay_window(self):
        """ScreenDraw overlay must call Overlay.window with width = 440, side = 'center', and win_height."""
        self.assertIn("Overlay.window(", self.overlay_text)
        self.assertIn('side = "center"', self.overlay_text)
        self.assertIn("width = 440", self.overlay_text)
        self.assertIn("height = win_height", self.overlay_text)

    def test_overlay_registration_and_return(self):
        """ScreenDraw overlay must register via Overlay.register('ScreenDraw', ...) and return ScreenDrawOverlay()."""
        self.assertIn('Overlay.register("ScreenDraw", ScreenDrawOverlay)', self.overlay_text)
        self.assertIn("return ScreenDrawOverlay()", self.overlay_text)

    def test_header_present(self):
        """Header must declare Overlay.title with 'Anotações na Tela' and 'Ferramentas de desenho'."""
        self.assertIn("Overlay.title(", self.overlay_text)
        self.assertIn("Anotações na Tela", self.overlay_text)
        self.assertIn("Ferramentas de desenho", self.overlay_text)

    def test_gromit_mpx_commands_and_buttons(self):
        """Toolbar buttons must configure toggle, clear, undo, and visibility gromit-mpx commands."""
        self.assertIn("draw_toggle", self.overlay_text)
        self.assertIn("Pincel", self.overlay_text)
        self.assertTrue(
            "cmd:gromit-mpx --toggle" in self.overlay_text
            or 'draw_cmd .. " --toggle"' in self.overlay_text,
            "Toolbar button draw_toggle must invoke --toggle"
        )

        self.assertIn("draw_clear", self.overlay_text)
        self.assertIn("Limpar", self.overlay_text)
        self.assertTrue(
            "cmd:gromit-mpx --clear" in self.overlay_text
            or 'draw_cmd .. " --clear"' in self.overlay_text,
            "Toolbar button draw_clear must invoke --clear"
        )

        self.assertIn("draw_undo", self.overlay_text)
        self.assertIn("Desfazer", self.overlay_text)
        self.assertTrue(
            "cmd:gromit-mpx --undo" in self.overlay_text
            or 'draw_cmd .. " --undo"' in self.overlay_text,
            "Toolbar button draw_undo must invoke --undo"
        )

        self.assertIn("draw_vis", self.overlay_text)
        self.assertIn("Visibilidade", self.overlay_text)
        self.assertTrue(
            "cmd:gromit-mpx --visibility" in self.overlay_text
            or 'draw_cmd .. " --visibility"' in self.overlay_text,
            "Toolbar button draw_vis must invoke --visibility"
        )

    def test_preview_mode_handling(self):
        """In Overlay.is_preview(), actions must be inert (not trigger actual terminal commands)."""
        self.assertIn("Overlay.is_preview()", self.overlay_text)
        # Verify preview guards on cmd strings
        self.assertIn("is_preview", self.overlay_text)
        self.assertTrue(
            "if is_preview then nil else" in self.overlay_text
            or "if Overlay.is_preview() then" in self.overlay_text,
            "Actions must be guarded when running in preview mode",
        )

    def test_no_hardcoded_font_sizes_or_hex_colors(self):
        """Overlay must not contain literal font_size = <digits> or hardcoded hex colors."""
        font_size_matches = re.findall(r"font_size\s*=\s*\d+", self.overlay_text)
        self.assertEqual(
            font_size_matches,
            [],
            f"overlays/ScreenDraw.luau must not contain literal font_size = <digits>: {font_size_matches}",
        )

        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", self.overlay_text)
        self.assertEqual(
            hex_matches,
            [],
            f"overlays/ScreenDraw.luau must not contain hardcoded hex colors: {hex_matches}",
        )

    def test_keyboard_shortcuts(self):
        """Overlay must register Escape / Esc shortcut via Keys.on('screendraw', ...)."""
        self.assertIn('Keys.on("screendraw"', self.overlay_text)
        self.assertIn('"Escape"', self.overlay_text)
        self.assertIn('"Esc"', self.overlay_text)
        self.assertIn('"close"', self.overlay_text)

    def test_layout_constants_and_height_formula(self):
        """Overlay must define named layout constants and dynamically compute win_height."""
        self.assertIn("local PAD_Y = 28", self.overlay_text)
        self.assertIn("local GAP = 10", self.overlay_text)
        self.assertIn("local TITLE_H = 30", self.overlay_text)
        self.assertIn("local BTN_H = 32", self.overlay_text)  # Theme.control.height
        self.assertIn("win_height", self.overlay_text)


if __name__ == "__main__":
    unittest.main()
