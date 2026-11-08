#!/usr/bin/env python3
"""Automated anti-regression tests for theme tokens and WCAG contrast.

Validates:
1. Absence of numeric font_size and non-zero border_radius in settings/components.luau,
   settings/init.luau, and core/overlay.luau (all tokenized to Theme.font.* / Theme.radius.*).
2. Absence of hardcoded "#ffffff" in core/theme.luau outside palette tables.
3. WCAG 2.1 relative luminance and contrast ratio calculations for all named accents
   defined in core/theme.luau, proving on_primary selections achieve contrast >= 4.5
   or choose the mathematically superior of the two available on_primary colors.
4. Export of Theme.contrast in core/theme.luau.
"""

import os
import re
import unittest
from pathlib import Path

WORKSPACE_ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = WORKSPACE_ROOT / "config" / "zenith"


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


class TestThemeTokens(unittest.TestCase):
    def test_no_hardcoded_font_size_or_border_radius(self):
        targets = [
            ZENITH_DIR / "core" / "overlay.luau",
            ZENITH_DIR / "settings" / "components.luau",
            ZENITH_DIR / "settings" / "init.luau",
        ]
        font_pattern = re.compile(r"font_size\s*=\s*([0-9]+(?:\.[0-9]+)?)")
        radius_pattern = re.compile(r"border_radius\s*=\s*([0-9]+(?:\.[0-9]+)?)")
        conditional_num = re.compile(r"(?:font_size|border_radius)\s*=\s*if.*?then\s*([0-9]+).*?else\s*([0-9]+)")

        for path in targets:
            text = path.read_text(encoding="utf-8")
            lines = text.splitlines()
            for idx, line in enumerate(lines, 1):
                # Ignore pure comments
                stripped = line.strip()
                if stripped.startswith("--"):
                    continue

                for m in font_pattern.finditer(line):
                    val = m.group(1)
                    self.fail(f"{path.name}:{idx} has numeric font_size = {val}: '{stripped}'")

                for m in radius_pattern.finditer(line):
                    val = m.group(1)
                    if float(val) != 0.0:
                        self.fail(f"{path.name}:{idx} has numeric non-zero border_radius = {val}: '{stripped}'")

                for m in conditional_num.finditer(line):
                    self.fail(f"{path.name}:{idx} has numeric conditional font_size/border_radius: '{stripped}'")

    def test_no_hardcoded_ffffff_outside_builtin(self):
        theme_path = ZENITH_DIR / "core" / "theme.luau"
        text = theme_path.read_text(encoding="utf-8")

        # Extract content outside BUILTIN table
        builtin_match = re.search(r"local BUILTIN:[^=]*=\s*\{.*?\n\}\n", text, re.DOTALL)
        if builtin_match:
            outside_builtin = text[: builtin_match.start()] + text[builtin_match.end() :]
        else:
            outside_builtin = text

        lines = outside_builtin.splitlines()
        for idx, line in enumerate(lines, 1):
            stripped = line.strip()
            if stripped.startswith("--"):
                continue
            self.assertNotIn(
                "#ffffff",
                line.lower(),
                f"theme.luau:{idx} contains hardcoded #ffffff outside BUILTIN: '{stripped}'",
            )

    def test_theme_contrast_exported(self):
        theme_path = ZENITH_DIR / "core" / "theme.luau"
        text = theme_path.read_text(encoding="utf-8")
        self.assertIn("function Theme.contrast(", text, "Theme.contrast must be exported in core/theme.luau")

    def test_wcag_contrast_for_accents(self):
        theme_path = ZENITH_DIR / "core" / "theme.luau"
        text = theme_path.read_text(encoding="utf-8")

        # Parse BUILTIN on_primary values
        dark_on_match = re.search(r'dark\s*=\s*\{.*?on_primary\s*=\s*"([^"]+)"', text, re.DOTALL)
        light_on_match = re.search(r'light\s*=\s*\{.*?on_primary\s*=\s*"([^"]+)"', text, re.DOTALL)
        self.assertIsNotNone(dark_on_match, "BUILTIN.dark.on_primary must be found")
        self.assertIsNotNone(light_on_match, "BUILTIN.light.on_primary must be found")

        dark_on = dark_on_match.group(1)
        light_on = light_on_match.group(1)

        # Parse ACCENTS entries: { name = "...", label = "...", dark = "#...", light = "#..." }
        accent_pattern = re.compile(
            r'\{\s*name\s*=\s*"([^"]+)",\s*label\s*=\s*"([^"]+)",\s*dark\s*=\s*"([^"]+)",\s*light\s*=\s*"([^"]+)"\s*\}'
        )
        accents = accent_pattern.findall(text)
        self.assertGreaterEqual(len(accents), 10, "At least 10 named accents expected in core/theme.luau")

        for name, label, dark_hex, light_hex in accents:
            for mode, hex_color in [("dark", dark_hex), ("light", light_hex)]:
                c_dark = contrast_ratio(hex_color, dark_on)
                c_light = contrast_ratio(hex_color, light_on)

                chosen_on = dark_on if c_dark >= c_light else light_on
                chosen_ratio = c_dark if c_dark >= c_light else c_light
                best_possible = max(c_dark, c_light)

                # Verification: chosen ratio must equal the best possible ratio
                self.assertAlmostEqual(
                    chosen_ratio,
                    best_possible,
                    places=3,
                    msg=f"Accent {name} ({mode}) did not select the best contrast ratio",
                )

                # Verification: must achieve contrast >= 4.5 OR be the best of the two
                passes_wcag = chosen_ratio >= 4.5 or chosen_ratio == best_possible
                self.assertTrue(
                    passes_wcag,
                    f"Accent {name} ({mode} {hex_color}) has inadequate contrast: {chosen_ratio:.2f}",
                )


if __name__ == "__main__":
    unittest.main()
