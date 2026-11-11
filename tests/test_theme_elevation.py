#!/usr/bin/env python3
"""Automated anti-regression tests for theme elevation levels and collapsible experimental section.

Validates:
1. Theme.elevation(level) definition in core/theme.luau with 4 levels (0–3),
   clamping, and correct tokens for background, border_color (Theme.alpha(Theme.outline, ...)),
   and shadow for level 3.
2. Overlay.item in core/overlay.luau uses Theme.elevation(2) for background/border_color
   when unselected and without highlight.
3. C.section in settings/components.luau uses Theme.elevation(2) for background/border_color
   without adding shadow.
4. Bar settings page (settings/pages/bar.luau) implements collapsible 'Experimentais' section
   using 'ui.settings.bar.show_experimental' (default false), showing 'Mostrar (N)' when closed
   and 'Ocultar' + grid when open, staying open if active format is experimental.
5. No new hardcoded hex colors outside core/theme.luau.
"""

import re
import unittest
from pathlib import Path

WORKSPACE_ROOT = Path(__file__).resolve().parent.parent
CONFIG_DIR = WORKSPACE_ROOT / "config" / "zenith"


class TestThemeElevation(unittest.TestCase):
    def setUp(self):
        self.theme_path = CONFIG_DIR / "core" / "theme.luau"
        self.overlay_path = CONFIG_DIR / "core" / "overlay.luau"
        self.components_path = CONFIG_DIR / "settings" / "components.luau"
        self.bar_page_path = CONFIG_DIR / "settings" / "pages" / "bar.luau"

        self.theme_text = self.theme_path.read_text(encoding="utf-8")
        self.overlay_text = self.overlay_path.read_text(encoding="utf-8")
        self.components_text = self.components_path.read_text(encoding="utf-8")
        self.bar_page_text = self.bar_page_path.read_text(encoding="utf-8")

    def test_theme_elevation_definition(self):
        """core/theme.luau must define Theme.elevation(level: number) with levels 0-3 and clamp."""
        self.assertIn("function Theme.elevation(", self.theme_text)

        # Elevation type or signature check
        self.assertTrue(
            re.search(r"function\s+Theme\.elevation\s*\(\s*level\s*:\s*number\s*\)", self.theme_text),
            "Theme.elevation must accept level: number",
        )

        # Clamping check (math.max and math.min with 0 and 3)
        self.assertTrue(
            re.search(r"math\.max\s*\(\s*0\s*,\s*math\.min\s*\(\s*3\s*,", self.theme_text),
            "Theme.elevation must clamp level between 0 and 3",
        )

        # Level 0: background and alpha 0 outline
        self.assertIn("Theme.background", self.theme_text)
        self.assertTrue(
            re.search(r"border_color\s*=\s*Theme\.alpha\(\s*Theme\.outline\s*,\s*0\s*\)", self.theme_text),
            "Level 0 must use Theme.alpha(Theme.outline, 0)",
        )

        # Level 1: surface_container_low and 0.18 outline
        self.assertIn("Theme.surface_container_low", self.theme_text)
        self.assertTrue(
            re.search(r"border_color\s*=\s*Theme\.alpha\(\s*Theme\.outline\s*,\s*0\.18\s*\)", self.theme_text),
            "Level 1 must use Theme.alpha(Theme.outline, 0.18)",
        )

        # Level 2: surface_variant and 0.28 outline
        self.assertIn("Theme.surface_variant", self.theme_text)
        self.assertTrue(
            re.search(r"border_color\s*=\s*Theme\.alpha\(\s*Theme\.outline\s*,\s*0\.28\s*\)", self.theme_text),
            "Level 2 must use Theme.alpha(Theme.outline, 0.28)",
        )

        # Level 3: surface_container_high, 0.40 outline, shadow with #000000, 0.28, blur 10, offset_y 3
        self.assertIn("Theme.surface_container_high", self.theme_text)
        self.assertTrue(
            re.search(r"border_color\s*=\s*Theme\.alpha\(\s*Theme\.outline\s*,\s*0\.40?\s*\)", self.theme_text),
            "Level 3 must use Theme.alpha(Theme.outline, 0.40)",
        )
        self.assertTrue(
            re.search(r'color\s*=\s*Theme\.alpha\(\s*"#000000"\s*,\s*0\.28\s*\)', self.theme_text),
            "Level 3 shadow color must be Theme.alpha('#000000', 0.28)",
        )
        self.assertTrue(
            re.search(r"blur\s*=\s*10", self.theme_text),
            "Level 3 shadow blur must be 10",
        )
        self.assertTrue(
            re.search(r"offset_y\s*=\s*3", self.theme_text),
            "Level 3 shadow offset_y must be 3",
        )

    def test_overlay_item_uses_elevation_2(self):
        """core/overlay.luau Overlay.item must use Theme.elevation(2)."""
        self.assertIn("Theme.elevation(2)", self.overlay_text)
        self.assertTrue(
            re.search(r"local\s+(\w+)\s*=\s*Theme\.elevation\(2\)", self.overlay_text),
            "Overlay.item must call Theme.elevation(2)",
        )
        # Background uses elevation background when unselected
        self.assertTrue(
            re.search(r"background\s*=\s*if\s+is_selected\s+then\s+Theme\.primary_container\s+else\s+\w+\.background", self.overlay_text),
            "Overlay.item must use elevation.background when not selected",
        )
        # Border uses elevation border_color when not selected/highlighted
        self.assertTrue(
            re.search(r"border_color\s*=\s*o\.highlight\s+or\s+\(if\s+is_selected\s+then\s+Theme\.primary\s+else\s+\w+\.border_color\)", self.overlay_text),
            "Overlay.item must use elevation.border_color when unselected without highlight",
        )

    def test_components_section_uses_elevation_2(self):
        """settings/components.luau C.section must use Theme.elevation(2)."""
        self.assertIn("Theme.elevation(2)", self.components_text)
        # C.section function body check
        section_match = re.search(r"function\s+C\.section\s*\([^)]*\)(.*?)\nend", self.components_text, re.DOTALL)
        self.assertIsNotNone(section_match, "C.section definition must be present")
        section_body = section_match.group(1)

        self.assertIn("Theme.elevation(2)", section_body)
        self.assertTrue(
            re.search(r"background\s*=\s*\w+\.background", section_body),
            "C.section must use elevation.background",
        )
        self.assertTrue(
            re.search(r"border_color\s*=\s*\w+\.border_color", section_body),
            "C.section must use elevation.border_color",
        )
        # No shadow in C.section
        self.assertNotIn("shadow", section_body, "C.section must not contain shadow")

    def test_bar_page_collapsible_experimental_section(self):
        """settings/pages/bar.luau must handle collapsible experimental section via ui.settings.bar.show_experimental."""
        self.assertIn('"ui.settings.bar.show_experimental"', self.bar_page_text)

        # Check default value is false
        self.assertTrue(
            re.search(r'Store\.get\(\s*"ui\.settings\.bar\.show_experimental"\s*,\s*false\s*\)', self.bar_page_text),
            "show_experimental must default to false",
        )

        # Check active format status construction check
        self.assertTrue(
            re.search(r'status\s*==\s*"construction"', self.bar_page_text),
            "bar.luau must check if active format has status == 'construction'",
        )

        # Toggle button check: Mostrar with count and Ocultar
        self.assertIn("Ocultar", self.bar_page_text)
        self.assertTrue(
            re.search(r'Mostrar\s*\([^)]*%d[^)]*\)', self.bar_page_text) or 'Mostrar (' in self.bar_page_text,
            "bar.luau must format 'Mostrar (N)' button label with count of experimental formats",
        )
        self.assertIn("btn_toggle_experimental", self.bar_page_text)

    def test_no_hardcoded_hex_outside_theme(self):
        """No raw hex colors allowed in modified files outside core/theme.luau."""
        hex_pattern = re.compile(r'"#[0-9a-fA-F]{3,8}"')
        targets = [
            ("core/overlay.luau", self.overlay_text),
            ("settings/components.luau", self.components_text),
            ("settings/pages/bar.luau", self.bar_page_text),
        ]
        for name, text in targets:
            matches = hex_pattern.findall(text)
            self.assertEqual(matches, [], f"Hardcoded hex colors found in {name}: {matches}")


if __name__ == "__main__":
    unittest.main()
