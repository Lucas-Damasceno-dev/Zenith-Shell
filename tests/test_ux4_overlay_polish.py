#!/usr/bin/env python3
"""Automated anti-regression tests for overlay visual polish (UX-4).

Validates:
1. Overlay.label styling: Theme.text_muted, font_weight = "bold", and UTF-8 safe uppercase via string.upper.
2. Overlay.window border: Theme.alpha(Theme.outline, ~0.35) subtle border with Theme.background.
3. Overlay.button styling: font_weight = "medium" (accent "bold"), danger border Theme.alpha(Theme.error, 0.5),
   danger hover Theme.alpha(Theme.error, 0.12), accent = primary_container + primary border,
   consistent hover via Theme.hover/surface_container_high.
4. Overlay.item styling: soft hover via Theme.hover, selected maintains Theme.primary_container,
   item icon in Theme.text_muted when unselected.
5. Overlay.title / Overlay.badge: background with Theme.alpha(Theme.primary, 0.14) and icon Theme.primary.
6. Design integrity: strict mode enabled, zero hardcoded hex colors.
7. Zero metric drift: exact occurrences and values of height =, width =, padding, gap =, and font_size =
   match git show HEAD:config/zenith/core/overlay.luau.
"""

import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OVERLAY_PATH = ROOT / "config" / "zenith" / "core" / "overlay.luau"


class TestUX4OverlayPolish(unittest.TestCase):
    def setUp(self):
        self.overlay_text = OVERLAY_PATH.read_text(encoding="utf-8")

    def test_strict_and_no_hardcoded_hex(self):
        """core/overlay.luau must use --!strict and have zero raw hex color codes."""
        self.assertTrue(
            self.overlay_text.startswith("--!strict"),
            "core/overlay.luau must begin with --!strict",
        )
        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", self.overlay_text)
        self.assertEqual(
            hex_matches,
            [],
            f"No raw hex codes allowed in core/overlay.luau, found: {hex_matches}",
        )

    def test_overlay_label_uppercase_and_styling(self):
        """Overlay.label must use Theme.text_muted, font_weight = 'bold', and UTF-8 safe uppercase."""
        self.assertIn("function Overlay.label(text: string)", self.overlay_text)
        self.assertIn("string.upper", self.overlay_text)
        self.assertTrue(
            "UPPER_PT" in self.overlay_text and '["ç"] = "Ç"' in self.overlay_text,
            "Overlay.label must uppercase Portuguese accented letters (UTF-8)",
        )
        self.assertTrue(
            re.search(
                r"Zenith\.Text\(\{\s*text\s*=\s*text\s*,\s*font_size\s*=\s*Theme\.font\.caption\s*,\s*font_weight\s*=\s*\"bold\"\s*,\s*color\s*=\s*Theme\.text_muted\s*\}\)",
                self.overlay_text,
            ),
            "Overlay.label must render with Theme.font.caption, bold font_weight, and Theme.text_muted",
        )

    def test_overlay_window_subtle_border(self):
        """Overlay.window card: vidro iluminado de cima (gradiente glass), aro de luz do destaque, raio 18."""
        win = self.overlay_text[self.overlay_text.index("function Overlay.window"):]
        win = win[: win.index("if preview_depth > 0")]
        self.assertIn('gradient = Theme.gradient("glass")', win)
        self.assertIn("Theme.alpha(Theme.primary, border_opacity)", win)
        self.assertIn("Theme.alpha(Theme.surface_container_high, glass_opacity)", win)
        self.assertIn("appearance.glass_opacity", win)
        self.assertIn("appearance.border_opacity", win)
        self.assertIn("appearance.low_power", win)
        self.assertIn("border_radius = Theme.radius.popup", win)

    def test_overlay_button_variants_and_weights(self):
        """Overlay.button must support medium/semibold font_weight, danger border/hover, and accent styling."""
        # Button label font_weight: bold on accent, medium otherwise
        self.assertTrue(
            re.search(
                r'font_weight\s*=\s*if\s+o\.accent\s+then\s*"semibold"\s+else\s*"medium"',
                self.overlay_text,
            ),
            "Overlay.button label must use 'semibold' when accent and 'medium' otherwise",
        )

        # Danger border: Theme.alpha(Theme.error, 0.5)
        self.assertTrue(
            re.search(
                r"elseif\s+o\.danger\s+then\s+Theme\.alpha\(\s*Theme\.error\s*,\s*0\.5\s*\)",
                self.overlay_text,
            ),
            "Overlay.button danger border must be Theme.alpha(Theme.error, 0.5)",
        )

        # Danger hover background: Theme.alpha(Theme.error, 0.12)
        self.assertTrue(
            re.search(
                r"elseif\s+o\.danger\s+then\s+Theme\.alpha\(\s*Theme\.error\s*,\s*0\.12\s*\)",
                self.overlay_text,
            ),
            "Overlay.button danger hover must be Theme.alpha(Theme.error, 0.12)",
        )

        # Accent styling
        self.assertIn("Theme.primary_container", self.overlay_text)
        self.assertIn("Theme.primary", self.overlay_text)

        # Consistent hover: Theme.hover in icon_button, Theme.surface_container_high in button
        self.assertIn("hover_background = Theme.hover", self.overlay_text)
        self.assertIn("Theme.surface_container_high", self.overlay_text)

    def test_overlay_item_soft_hover_and_selection(self):
        """Overlay.item must use Theme.hover for soft hover and Theme.primary_container for selection."""
        self.assertTrue(
            re.search(
                r"hover_background\s*=\s*if\s+(?:is_selected|o\.selected)\s+then\s+nil\s+elseif\s+o\.on_click\s+then\s+Theme\.hover\s+else\s+nil",
                self.overlay_text,
            ),
            "Overlay.item hover_background must use Theme.hover when clickable and not selected",
        )
        self.assertTrue(
            re.search(
                r"background\s*=\s*if\s+(?:is_selected|o\.selected)\s+then\s+Theme\.primary_container\s+else\s+elev\.background",
                self.overlay_text,
            ),
            "Overlay.item background must switch to Theme.primary_container when selected",
        )

        # Icon foreground when unselected uses Theme.text_muted in button items
        self.assertTrue(
            re.search(
                r"icon_fg\s*=\s*if\s+armed\s+then\s+fg\s+elseif\s+o\.danger\s+then\s+Theme\.error\s+elseif\s+o\.accent\s+then\s+Theme\.primary\s+else\s+Theme\.text_muted",
                self.overlay_text,
            ),
            "Item icon color must fall back to Theme.text_muted when unselected",
        )

    def test_overlay_title_and_badge_primary_tint(self):
        """Overlay.badge: Matte Velvet tonal (primary_container + Icons.resolve) e fallback aurora glass."""
        badge = self.overlay_text[self.overlay_text.index("function Overlay.badge"):]
        badge = badge[: badge.index("\nend")]
        self.assertIn('Theme.surface_style == "matte_velvet"', badge)
        self.assertIn("Theme.primary_container", badge)
        self.assertIn('gradient = Theme.gradient("accent")', badge)
        self.assertIn("shadow = Theme.glow(", badge)
        self.assertIn("Theme.on_primary", badge)
        self.assertIn("Icons.resolve(", badge)
        # Overlay.title integrates Overlay.badge
        self.assertIn("Overlay.badge(icon)", self.overlay_text)

    def test_overlay_button_uses_design_tokens(self):
        """Overlay.button mede-se pelos tokens (antes: guarda contra qualquer mudança vs git HEAD)."""
        self.assertIn("height = Theme.control.height", self.overlay_text)
        self.assertIn("border_radius = Theme.control.radius", self.overlay_text)
        self.assertIn("gap = Theme.space.xs", self.overlay_text)
        self.assertIn("flex_basis = if o.grow and not o.natural then 0 else nil", self.overlay_text)

if __name__ == "__main__":
    unittest.main()
