#!/usr/bin/env python3
"""Automated anti-regression tests for UI polish wave 1: bar and overlay core primitives.

Validates:
1. config/zenith/bar/common.luau:
   - Common.frame uses Theme.hairline, Theme.gradient("control"), and hover_border_color.
   - Common.badge applies Theme.gradient_for and Theme.mono for tabular digits.
2. config/zenith/bar/init.luau:
   - Subtle border uses Theme.hairline.
   - make_cluster_container reduces c_pad_h for compact mode (8/12) and applies gradient when not is_notch_preset.
   - Strip wrapper applies gap = sc(6) between left, center, and right sections.
3. config/zenith/core/overlay.luau:
   - Overlay.item uses Theme.gradient("soft") when selected and hover_border_color.
   - Overlay.chip uses Theme.gradient("soft"), border_width = 1, and Theme.hairline.
   - Overlay.search uses Theme.surface_container_low, Theme.hairline, and responsive hover_border_color.
   - Overlay.icon_button uses 26x26 (Theme.control.height_sm), Theme.hairline hover_border_color, and Theme.hover.
   - Overlay.empty wraps icon in a tonal circular badge (44x44, Theme.radius.full) with Theme.space.sm gap.
4. No hardcoded hex color codes introduced.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG_DIR = ROOT / "config" / "zenith"
BAR_COMMON_PATH = CONFIG_DIR / "bar" / "common.luau"
BAR_INIT_PATH = CONFIG_DIR / "bar" / "init.luau"
OVERLAY_PATH = CONFIG_DIR / "core" / "overlay.luau"


class TestUIPolishWave1(unittest.TestCase):
    def setUp(self):
        self.bar_common_text = BAR_COMMON_PATH.read_text(encoding="utf-8")
        self.bar_init_text = BAR_INIT_PATH.read_text(encoding="utf-8")
        self.overlay_text = OVERLAY_PATH.read_text(encoding="utf-8")

    def test_no_hardcoded_hex(self):
        """Ensure no raw hex color codes in modified files."""
        for name, text in [
            ("bar/common.luau", self.bar_common_text),
            ("bar/init.luau", self.bar_init_text),
            ("core/overlay.luau", self.overlay_text),
        ]:
            hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", text)
            self.assertEqual(
                hex_matches,
                [],
                f"No raw hex codes allowed in {name}, found: {hex_matches}",
            )

    def test_bar_common_frame_and_badge(self):
        """Common.frame must use hairline border, control gradient, hover border; badge must use mono and gradient."""
        # Common.frame checks
        self.assertIn('Theme.gradient("control")', self.bar_common_text)
        self.assertRegex(
            self.bar_common_text,
            r'border_color\s*=\s*if\s+widget_bg\s+then\s+Theme\.hairline\s+else\s+"transparent"',
        )
        self.assertRegex(
            self.bar_common_text,
            r'gradient\s*=\s*if\s+widget_bg(?:\s+and\s+Theme\.surface_style\s*~=\s*"matte_velvet")?\s+then\s+Theme\.gradient\("control"\)\s+else\s+nil',
        )
        self.assertRegex(
            self.bar_common_text,
            r'hover_border_color\s*=\s*if\s+widget_bg\s+then\s+Theme\.alpha\(Theme\.outline,\s*0\.42\)\s+else\s+nil',
        )

        # Common.badge checks
        self.assertIn("gradient = Theme.gradient_for(color or Theme.error)", self.bar_common_text)
        self.assertIn("font_family = Theme.mono", self.bar_common_text)

    def test_bar_init_subtle_border_and_cluster_spacing(self):
        """bar/init.luau must use Theme.hairline for subtle border, pad adjustments, gradient on clusters, and gap."""
        # Subtle border fallback
        self.assertRegex(
            self.bar_init_text,
            r'custom_border_color\s*=\s*if\s+border_color_choice\s*==\s*"accent"\s+then\s+Theme\.primary\s+'
            r'elseif\s+border_color_choice\s*==\s*"none"\s+then\s+"transparent"\s+'
            r'elseif\s+border_color_choice\s*==\s*"custom"\s+then\s+Theme\.resolve\(.*?\)\s+'
            r'else\s+Theme\.hairline',
        )

        # c_pad_h compact mode reduction
        self.assertRegex(
            self.bar_init_text,
            r'c_pad_h\s*=\s*sc\(if\s+has_bg\s+then\s+\(if\s+is_compact\s+then\s+8\s+else\s+12\)\s+else\s+4\)',
        )

        # Cluster gradient preserving solid ears for notch preset
        self.assertRegex(
            self.bar_init_text,
            r'gradient\s*=\s*if\s+has_bg\s+and\s+not\s+is_notch_preset\s+then\s+'
            r'\{\s*from\s*=\s*Theme\.alpha\(Theme\.surface_container_low,\s*opacity\),\s*'
            r'to\s*=\s*Theme\.alpha\(Theme\.surface,\s*opacity\),\s*angle\s*=\s*90\s*\}\s+else\s+nil',
        )

        # Strip wrapper gap = sc(6)
        self.assertRegex(
            self.bar_init_text,
            r'id\s*=\s*"zenith_bar_strip",\s*'
            r'direction\s*=\s*"row",\s*'
            r'align_items\s*=\s*"center",\s*'
            r'justify_content\s*=\s*"space_between",\s*'
            r'gap\s*=\s*sc\(6\)',
        )

    def test_overlay_item_gradient_and_hover_border(self):
        """Overlay.item must use soft gradient when selected and hover_border_color when interactive."""
        self.assertRegex(
            self.overlay_text,
            r'gradient\s*=\s*if\s+is_selected\s+then\s+Theme\.gradient\("soft"\)\s+else\s+nil',
        )
        self.assertRegex(
            self.overlay_text,
            r'hover_border_color\s*=\s*if\s+is_selected\s+or\s+o\.highlight\s+then\s+nil\s+'
            r'elseif\s+o\.on_click\s+then\s+Theme\.alpha\(Theme\.outline,\s*0\.42\)\s+else\s+nil',
        )

    def test_overlay_chip_styling(self):
        """Overlay.chip must use gradient when accent, border_width = 1, and Theme.hairline."""
        self.assertRegex(
            self.overlay_text,
            r'gradient\s*=\s*if\s+accent\s+then\s+Theme\.gradient\("soft"\)\s+else\s+nil',
        )
        self.assertIn("border_width = 1", self.overlay_text)
        self.assertRegex(
            self.overlay_text,
            r'border_color\s*=\s*if\s+accent\s+then\s+Theme\.alpha\(Theme\.primary,\s*0\.45\)\s+else\s+Theme\.hairline',
        )

    def test_overlay_search_styling(self):
        """Overlay.search must use surface_container_low, hairline border when empty, and proper hover border."""
        start = self.overlay_text.index("function Overlay.search")
        end = self.overlay_text.index("function Overlay.empty")
        search_block = self.overlay_text[start:end]
        self.assertIn("background = Theme.surface_container_low", search_block)
        self.assertRegex(
            search_block,
            r'border_color\s*=\s*if\s+query\s*~=\s*""\s+then\s+Theme\.alpha\(Theme\.primary,\s*0\.7\)\s+else\s+Theme\.hairline',
        )
        self.assertRegex(
            search_block,
            r'hover_border_color\s*=\s*if\s+query\s*~=\s*""\s+then\s+Theme\.primary\s+else\s+Theme\.alpha\(Theme\.outline,\s*0\.45\)',
        )

    def test_overlay_icon_button_dimensions_and_hover(self):
        """Overlay.icon_button must use 26x26 dimensions, hairline hover border, and Theme.hover background."""
        btn_block = self.overlay_text[self.overlay_text.index("function Overlay.icon_button"):]
        btn_block = btn_block[: btn_block.index("\nend")]
        self.assertIn("width = 26", btn_block)
        self.assertIn("height = 26", btn_block)
        self.assertIn("border_radius = Theme.radius.md", btn_block)
        self.assertIn("border_width = 1", btn_block)
        self.assertIn('border_color = "transparent"', btn_block)
        self.assertIn("hover_border_color = Theme.hairline", btn_block)
        self.assertIn("hover_background = Theme.hover", btn_block)

    def test_overlay_empty_tonal_badge(self):
        """Overlay.empty must wrap icon in a 44x44 circular badge (Theme.radius.full) with Theme.space.sm gap."""
        empty_block = self.overlay_text[self.overlay_text.index("function Overlay.empty"):]
        empty_block = empty_block[: empty_block.index("\nend")]
        self.assertIn("gap = Theme.space.sm", empty_block)
        self.assertIn("width = 44", empty_block)
        self.assertIn("height = 44", empty_block)
        self.assertIn("background = Theme.surface_container_low", empty_block)
        self.assertIn("border_width = 1", empty_block)
        self.assertIn("border_color = Theme.hairline", empty_block)
        self.assertIn("border_radius = Theme.radius.full", empty_block)
        self.assertIn("color = Theme.text_muted", empty_block)


if __name__ == "__main__":
    unittest.main()
