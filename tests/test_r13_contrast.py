#!/usr/bin/env python3
"""Automated verification for Task 2.2 (settings_gaps_round2): Light Theme Contrast.

Validates WCAG 2.1 compliance for light mode tokens in config/zenith/core/theme.luau:
1. `border` achieves contrast ratio >= 3.0:1 against `background` and `surface_variant` (WCAG 1.4.11).
2. All 10 named Catppuccin Latte accents achieve contrast ratio >= 3.0:1 against `background`.
3. `text_muted` achieves contrast ratio >= 4.5:1 against `background` (WCAG 1.4.3).
4. Dark mode palette and Mocha accents remain intact and unmodified.
5. `outline` achieves contrast ratio greater than `border` in light mode.
"""

import re
import unittest
from pathlib import Path

WORKSPACE_ROOT = Path(__file__).resolve().parent.parent
THEME_PATH = WORKSPACE_ROOT / "config" / "zenith" / "core" / "theme.luau"


def srgb_lin(c: float) -> float:
    s = c / 255.0
    return s / 12.92 if s <= 0.03928 else ((s + 0.055) / 1.055) ** 2.4


def relative_luminance(hex_str: str) -> float:
    r = int(hex_str[1:3], 16)
    g = int(hex_str[3:5], 16)
    b = int(hex_str[5:7], 16)
    return 0.2126 * srgb_lin(r) + 0.7152 * srgb_lin(g) + 0.0722 * srgb_lin(b)


def contrast_ratio(hex1: str, hex2: str) -> float:
    l1 = relative_luminance(hex1)
    l2 = relative_luminance(hex2)
    lighter = max(l1, l2)
    darker = min(l1, l2)
    return (lighter + 0.05) / (darker + 0.05)


class TestR13LightModeContrast(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.theme_text = THEME_PATH.read_text(encoding="utf-8")

        light_match = re.search(r"light\s*=\s*\{(.*?)\}", cls.theme_text, re.DOTALL)
        assert light_match is not None, "light palette table not found in core/theme.luau"
        cls.light_body = light_match.group(1)

        dark_match = re.search(r"dark\s*=\s*\{(.*?)\}", cls.theme_text, re.DOTALL)
        assert dark_match is not None, "dark palette table not found in core/theme.luau"
        cls.dark_body = dark_match.group(1)

        accent_pattern = re.compile(
            r'\{\s*name\s*=\s*"([^"]+)",\s*label\s*=\s*"([^"]+)",\s*dark\s*=\s*"([^"]+)",\s*light\s*=\s*"([^"]+)"\s*\}'
        )
        cls.accents = accent_pattern.findall(cls.theme_text)

    def _get_role(self, body: str, role: str) -> str:
        m = re.search(rf'{role}\s*=\s*"([^"]+)"', body)
        self.assertIsNotNone(m, f"Role '{role}' not found in palette")
        return m.group(1)

    def test_border_contrast_against_background_and_surface_variant(self):
        bg = self._get_role(self.light_body, "background")
        sv = self._get_role(self.light_body, "surface_variant")
        border = self._get_role(self.light_body, "border")

        cr_bg = contrast_ratio(border, bg)
        cr_sv = contrast_ratio(border, sv)

        self.assertGreaterEqual(
            cr_bg,
            3.0,
            f"Light mode border ({border}) contrast against background ({bg}) must be >= 3.0:1 (WCAG 1.4.11), got {cr_bg:.2f}:1",
        )
        self.assertGreaterEqual(
            cr_sv,
            3.0,
            f"Light mode border ({border}) contrast against surface_variant ({sv}) must be >= 3.0:1 (WCAG 1.4.11), got {cr_sv:.2f}:1",
        )

    def test_all_named_latte_accents_achieve_3_to_1_against_background(self):
        bg = self._get_role(self.light_body, "background")
        self.assertEqual(len(self.accents), 10, "Expected 10 named accents in core/theme.luau")

        for name, label, dark_hex, light_hex in self.accents:
            cr = contrast_ratio(light_hex, bg)
            self.assertGreaterEqual(
                cr,
                3.0,
                f"Named accent '{name}' in light mode ({light_hex}) has contrast {cr:.2f}:1 against background ({bg}), expected >= 3.0:1",
            )

    def test_text_muted_contrast_against_background(self):
        bg = self._get_role(self.light_body, "background")
        text_muted = self._get_role(self.light_body, "text_muted")

        cr = contrast_ratio(text_muted, bg)
        self.assertGreaterEqual(
            cr,
            4.5,
            f"Light mode text_muted ({text_muted}) contrast against background ({bg}) must be >= 4.5:1 (WCAG 1.4.3), got {cr:.2f}:1",
        )

    def test_dark_mode_palette_and_accents_unmodified(self):
        dark_bg = self._get_role(self.dark_body, "background")
        dark_border = self._get_role(self.dark_body, "border")
        dark_outline = self._get_role(self.dark_body, "outline")

        self.assertEqual(dark_bg, "#181825")
        self.assertEqual(dark_border, "#45475a")
        self.assertEqual(dark_outline, "#6c7086")

        expected_dark_accents = {
            "mauve": "#cba6f7",
            "lavender": "#b4befe",
            "blue": "#89b4fa",
            "sapphire": "#74c7ec",
            "teal": "#94e2d5",
            "green": "#a6e3a1",
            "yellow": "#f9e2af",
            "peach": "#fab387",
            "red": "#f38ba8",
            "pink": "#f5c2e7",
        }
        for name, label, dark_hex, light_hex in self.accents:
            self.assertEqual(
                dark_hex,
                expected_dark_accents[name],
                f"Dark accent '{name}' was modified: {dark_hex} != {expected_dark_accents[name]}",
            )

    def test_outline_stronger_than_border_in_light_mode(self):
        bg = self._get_role(self.light_body, "background")
        border = self._get_role(self.light_body, "border")
        outline = self._get_role(self.light_body, "outline")

        cr_border = contrast_ratio(border, bg)
        cr_outline = contrast_ratio(outline, bg)

        self.assertGreater(
            cr_outline,
            cr_border,
            f"Light mode outline ({outline}, {cr_outline:.2f}:1) must have higher contrast than border ({border}, {cr_border:.2f}:1)",
        )


if __name__ == "__main__":
    unittest.main()
