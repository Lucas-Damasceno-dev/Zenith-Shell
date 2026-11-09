#!/usr/bin/env python3
"""Automated anti-regression tests for settings components polish (audit §3).

Validates:
1. Stepper domain leak removed: "pílula" does not appear in components.luau, but appears in pages/bar.luau.
2. Toggle full hint: C.toggle builds tooltip with label and hint.
3. Slot position: "Posição" appears in C.placement_card.
4. Color picker error feedback: color_error and Theme.error appear in C.color_picker.
5. Typography and corner tokens: bar.luau, appearance.luau, and system.luau have no literal
   font_size = <digits> or border_radius = <digits>.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestSettingsPolish(unittest.TestCase):
    def test_stepper_domain_leak_removed(self):
        comp_text = (ZENITH_DIR / "settings" / "components.luau").read_text(encoding="utf-8")
        bar_text = (ZENITH_DIR / "settings" / "pages" / "bar.luau").read_text(encoding="utf-8")

        self.assertNotIn("pílula", comp_text, "'pílula' must not appear in components.luau")
        self.assertIn("pílula", bar_text, "'pílula' must appear in pages/bar.luau via fmt callback")

    def test_toggle_tooltip_with_hint(self):
        comp_text = (ZENITH_DIR / "settings" / "components.luau").read_text(encoding="utf-8")

        self.assertIn('tooltip = if hint then (label .. "\\n" .. hint) else nil', comp_text)

    def test_placement_card_shows_position(self):
        comp_text = (ZENITH_DIR / "settings" / "components.luau").read_text(encoding="utf-8")

        self.assertIn("Posição", comp_text, "'Posição' must appear in C.placement_card")
        self.assertIn('"Posição " .. tostring(index) .. " de " .. tostring(#members)', comp_text)

    def test_color_picker_error_feedback(self):
        comp_text = (ZENITH_DIR / "settings" / "components.luau").read_text(encoding="utf-8")

        self.assertIn("color_error", comp_text, "color_error key must appear in C.color_picker")
        self.assertIn("Theme.error", comp_text, "Theme.error must be used for error styling in C.color_picker")
        self.assertIn("Hex inválido (#rgb ou #rrggbb)", comp_text)

    def test_pages_have_no_literal_font_size_or_border_radius(self):
        targets = [
            ZENITH_DIR / "settings" / "pages" / "bar.luau",
            ZENITH_DIR / "settings" / "pages" / "appearance.luau",
            ZENITH_DIR / "settings" / "pages" / "system.luau",
        ]
        font_pattern = re.compile(r"font_size\s*=\s*\d")
        radius_pattern = re.compile(r"border_radius\s*=\s*\d")

        for path in targets:
            text = path.read_text(encoding="utf-8")
            font_matches = font_pattern.findall(text)
            radius_matches = radius_pattern.findall(text)
            self.assertEqual(
                font_matches,
                [],
                f"{path.name} contains literal font_size matches: {font_matches}",
            )
            self.assertEqual(
                radius_matches,
                [],
                f"{path.name} contains literal border_radius matches: {radius_matches}",
            )


if __name__ == "__main__":
    unittest.main()
