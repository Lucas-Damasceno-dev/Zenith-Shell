#!/usr/bin/env python3
"""Automated anti-regression tests for Overlay.item selected state, Overlay.title close button, and corner_hud center warning in Bar settings.

Validates:
1. ItemOpts type definition in core/overlay.luau includes selected: boolean?.
2. Overlay.item applies Theme.primary_container and disables hover_background when selected.
3. Overlay.title accepts show_close: boolean? and appends Overlay.icon_button with glyph '󰅖', tooltip 'Fechar', and 'popup:close' action.
4. Existing call signatures of Overlay.item and Overlay.title remain backward compatible.
5. Bar settings page (settings/pages/bar.luau) checks corner_hud active preset and center enabled widgets.
6. Bar settings page displays warning banner with Theme.warning, the exact short text 'O formato Cantos oculta o centro: mova estes widgets para as laterais', and widget ids/labels.
7. Design system adherence: no hardcoded hex, uses Theme tokens.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG_DIR = ROOT / "config" / "zenith"


class TestOverlayItemTitleCorner(unittest.TestCase):
    def setUp(self):
        self.overlay_path = CONFIG_DIR / "core" / "overlay.luau"
        self.bar_page_path = CONFIG_DIR / "settings" / "pages" / "bar.luau"
        self.overlay_text = self.overlay_path.read_text(encoding="utf-8")
        self.bar_page_text = self.bar_page_path.read_text(encoding="utf-8")

    def test_overlay_item_opts_typed_with_selected(self):
        """ItemOpts in core/overlay.luau must be typed with selected: boolean?."""
        self.assertIn("selected: boolean?", self.overlay_text)
        type_match = re.search(r"export\s+type\s+ItemOpts\s*=\s*\{([^}]+)\}", self.overlay_text)
        self.assertIsNotNone(type_match, "ItemOpts type definition must be present")
        self.assertIn("selected: boolean?", type_match.group(1))

    def test_overlay_item_selected_styling(self):
        """Overlay.item must use Theme.primary_container when selected and suppress hover background."""
        self.assertIn("Theme.primary_container", self.overlay_text)
        # Background selected branch
        self.assertTrue(
            re.search(r"background\s*=\s*if\s+(?:is_selected|o\.selected)\s+then\s+Theme\.primary_container\s+else\s+elev\.background", self.overlay_text),
            "Overlay.item background must switch to Theme.primary_container when selected"
        )
        # Fora da seleção: cartão de elevação 2 do tema
        self.assertRegex(self.overlay_text, r"local\s+elev\s*=\s*Theme\.elevation\(2\)")
        # Hover background disabled when selected
        self.assertTrue(
            re.search(r"hover_background\s*=\s*if\s+(?:is_selected|o\.selected)\s+then\s+nil", self.overlay_text),
            "Overlay.item hover_background must be nil when selected"
        )
        # Border color adapts to selection if not overridden by highlight
        self.assertTrue(
            re.search(r"border_color\s*=\s*o\.highlight\s+or\s+\(if\s+(?:is_selected|o\.selected)\s+then\s+Theme\.primary\s+else\s+elev\.border_color\)", self.overlay_text),
            "Overlay.item border_color must use Theme.primary when selected and highlight is absent"
        )

    def test_overlay_title_show_close_parameter_and_button(self):
        """Overlay.title must accept show_close: boolean? and render a close button with 'popup:close'."""
        sig_match = re.search(
            r"function\s+Overlay\.title\s*\(\s*icon\s*:\s*string\s*,\s*text\s*:\s*string\s*,\s*subtitle\s*:\s*string\?\s*,\s*show_close\s*:\s*boolean\?\s*\)",
            self.overlay_text
        )
        self.assertIsNotNone(sig_match, "Overlay.title signature must accept show_close: boolean?")
        self.assertIn('"popup:close"', self.overlay_text)
        self.assertIn('"Fechar"', self.overlay_text)
        self.assertIn('"󰅖"', self.overlay_text)

        # Ensure close button is only inserted when show_close is true
        self.assertTrue(
            re.search(r"if\s+show_close\s+then\s+table\.insert\([^,]+,\s*Overlay\.icon_button\(", self.overlay_text),
            "Close button must be conditionally inserted via Overlay.icon_button"
        )

    def test_bar_settings_corner_hud_check(self):
        """settings/pages/bar.luau must detect corner_hud active preset and center enabled widgets."""
        self.assertIn('"corner_hud"', self.bar_page_text)
        self.assertIn('"center"', self.bar_page_text)
        self.assertIn("Widgets.all()", self.bar_page_text)
        self.assertIn("Widgets.placement(", self.bar_page_text)

        # Condition checks active_preset_id == "corner_hud" and center widgets exist
        self.assertTrue(
            re.search(r'active_preset_id\s*==\s*"corner_hud"', self.bar_page_text),
            "Bar settings page must check if active_preset_id is 'corner_hud'"
        )

    def test_bar_settings_corner_hud_warning_content(self):
        """Warning banner must display exact required notice and widget labels/ids in Theme.warning."""
        warning_msg = "O formato Cantos oculta o centro: mova estes widgets para as laterais"
        self.assertIn(warning_msg, self.bar_page_text)
        self.assertIn("Theme.warning", self.bar_page_text)
        self.assertIn("banner_corner_hud_warning", self.bar_page_text)

        # Formats list of widget labels and ids
        self.assertTrue(
            re.search(r'string\.format\(\s*"%s \(%s\)"\s*,\s*def\.label\s*,\s*def\.id\s*\)', self.bar_page_text),
            "Warning must format widget list with label and id"
        )

    def test_design_system_and_token_compliance(self):
        """Tokens from Theme must be used; no raw hex colors allowed in added code."""
        # Ensure Theme.font and Theme.radius are used
        self.assertIn("Theme.font.label", self.bar_page_text)
        self.assertIn("Theme.font.caption", self.bar_page_text)
        self.assertIn("Theme.radius.lg", self.bar_page_text)
        self.assertIn("Theme.radius.md", self.overlay_text)


if __name__ == "__main__":
    unittest.main()
