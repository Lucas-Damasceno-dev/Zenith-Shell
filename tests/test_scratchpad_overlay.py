#!/usr/bin/env python3
"""Automated anti-regression tests for Scratchpad overlay (overlays/Scratchpad.luau).

Validates:
1. config/zenith/overlays/Scratchpad.luau exists.
2. Scratchpad overlay uses Overlay.window with side = "right" and width = 400.
3. Scratchpad overlay registers itself via Overlay.register("Scratchpad", ...).
4. Scratchpad overlay supports preview mode via Overlay.is_preview() and sample clients.
5. Scratchpad overlay includes togglespecialworkspace and focus: commands.
6. Scratchpad overlay handles empty state via Overlay.empty with "Nenhuma janela no scratchpad".
7. Absence of hardcoded font sizes (font_size = <digits>) and hex colors (#[0-9a-fA-F]{3,8}).
8. Scratchpad overlay registers Escape shortcut via Keys.on("scratchpad", ...).
9. Scratchpad overlay provides button to restore window via movetoworkspace.
10. Scratchpad overlay calculates dynamic win_height based on real content and layout constants.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestScratchpadOverlay(unittest.TestCase):
    def setUp(self):
        self.scratchpad_path = ZENITH_DIR / "overlays" / "Scratchpad.luau"
        self.assertTrue(self.scratchpad_path.exists(), "config/zenith/overlays/Scratchpad.luau must exist")
        self.overlay_text = self.scratchpad_path.read_text(encoding="utf-8")

    def test_file_exists(self):
        """Scratchpad overlay file must exist in config/zenith/overlays/."""
        self.assertTrue(self.scratchpad_path.is_file())

    def test_uses_overlay_window(self):
        """Scratchpad overlay must return and use Overlay.window with side 'right' and width 400."""
        self.assertIn("Overlay.window(", self.overlay_text)
        self.assertIn('side = "right"', self.overlay_text)
        self.assertIn("width = 400", self.overlay_text)

    def test_overlay_registration_and_preview(self):
        """Scratchpad overlay must register itself via Overlay.register('Scratchpad', ...) and support preview mode."""
        self.assertIn('Overlay.register("Scratchpad",', self.overlay_text)
        self.assertIn("Overlay.is_preview()", self.overlay_text)
        self.assertIn("SAMPLE_CLIENTS", self.overlay_text)
        self.assertIn("Terminal Scratchpad", self.overlay_text)
        self.assertIn("Notas", self.overlay_text)
        self.assertIn("Mensageiro", self.overlay_text)

    def test_commands_and_actions(self):
        """Overlay must contain togglespecialworkspace and focus: and movetoworkspace commands."""
        self.assertIn("togglespecialworkspace", self.overlay_text)
        self.assertIn('"focus:"', self.overlay_text)
        self.assertIn("movetoworkspace", self.overlay_text)
        self.assertIn("scratch_toggle", self.overlay_text)
        self.assertIn("Alternar Visibilidade", self.overlay_text)

    def test_empty_state_handling(self):
        """When no scratchpad windows exist, Overlay.empty must display 'Nenhuma janela no scratchpad'."""
        self.assertIn("Overlay.empty(", self.overlay_text)
        self.assertIn("Nenhuma janela no scratchpad", self.overlay_text)

    def test_keyboard_shortcuts(self):
        """Scratchpad overlay must handle Escape/Esc to close via Keys.on."""
        self.assertIn('Keys.on("scratchpad",', self.overlay_text)
        self.assertIn('"Escape"', self.overlay_text)
        self.assertIn('"close"', self.overlay_text)

    def test_no_hardcoded_font_sizes_or_hex_colors(self):
        """Overlay must not contain literal font_size = <digits> or hardcoded hex colors."""
        font_size_matches = re.findall(r"font_size\s*=\s*\d+", self.overlay_text)
        self.assertEqual(
            font_size_matches,
            [],
            f"overlays/Scratchpad.luau must not contain literal font_size = <digits>: {font_size_matches}",
        )

        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", self.overlay_text)
        self.assertEqual(
            hex_matches,
            [],
            f"overlays/Scratchpad.luau must not contain hardcoded hex colors: {hex_matches}",
        )

    def test_layout_constants_and_height_formula(self):
        """Overlay must define named layout constants and calculate dynamic win_height."""
        self.assertIn("local PAD_Y", self.overlay_text)
        self.assertIn("local GAP", self.overlay_text)
        self.assertIn("local TITLE_H", self.overlay_text)
        self.assertIn("local BTN_H", self.overlay_text)
        self.assertIn("local ITEM_H", self.overlay_text)
        self.assertIn("local LIST_GAP", self.overlay_text)
        self.assertIn("local EMPTY_H", self.overlay_text)
        self.assertIn("base_h", self.overlay_text)
        self.assertIn("win_height", self.overlay_text)


if __name__ == "__main__":
    unittest.main()
