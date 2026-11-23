#!/usr/bin/env python3
"""Anti-regression tests for the Atelier Pure Settings redesign."""

import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
SETTINGS = ROOT / "config/zenith/settings"


class TestSettingsAtelier(unittest.TestCase):
    def test_settings_init_atelier_identity(self):
        src = (SETTINGS / "init.luau").read_text(encoding="utf-8")
        self.assertIn('text = "Ateliê do sistema"', src)
        self.assertIn('id = "settings_domain_rail"', src)
        self.assertIn('id = "settings_bar_subtabs"', src)
        self.assertIn("border_color = Theme.hairline", src)
        self.assertNotRegex(src, r'"#[0-9a-fA-F]{6}"')

    def test_section_editorial_no_nested_card_box(self):
        src = (SETTINGS / "components.luau").read_text(encoding="utf-8")
        m = re.search(r"function\s+C\.section\s*\([^)]*\)(.*?)\nend", src, re.DOTALL)
        self.assertIsNotNone(m)
        body = m.group(1)
        self.assertIn('background = "transparent"', body)
        self.assertIn("border_width = 0", body)
        self.assertIn("Theme.hairline", body)

    def test_toggle_uses_organic_pill_switch(self):
        src = (SETTINGS / "components.luau").read_text(encoding="utf-8")
        m = re.search(r"function\s+C\.toggle\s*\([^)]*\)(.*?)\nend", src, re.DOTALL)
        self.assertIsNotNone(m)
        body = m.group(1)
        self.assertIn("width = 34", body)
        self.assertIn("height = 18", body)
        self.assertIn("border_radius = Theme.radius.full", body)

    def test_overlay_preview_is_compact_live_launcher(self):
        src = (SETTINGS / "components.luau").read_text(encoding="utf-8")
        m = re.search(r"function\s+C\.overlay_preview\s*\([^)]*\)(.*?)\nend", src, re.DOTALL)
        self.assertIsNotNone(m)
        body = m.group(1)
        self.assertIn("height = 36", body)
        self.assertIn('Zenith.action("popup:toggle:" .. name)', body)
        self.assertNotIn("Overlay.preview", body)


if __name__ == "__main__":
    unittest.main()
