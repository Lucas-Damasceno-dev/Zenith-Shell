#!/usr/bin/env python3
"""Automated anti-regression tests for DesktopCanvas and ScreenDraw Settings Integration.

Validates:
1. config/zenith/config.json declares canonical defaults for desktop_canvas and screen_draw,
   and maintains strict alphabetical ordering across all keys.
2. settings/pages/overlays.luau includes sections and previews for DesktopCanvas and ScreenDraw.
3. settings/pages/shortcuts.luau documents shortcuts for Screen Draw.
4. settings/registry.luau overlays category includes search keywords for canvas and screendraw.
"""

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
CONFIG_PATH = ZENITH_DIR / "config.json"
OVERLAYS_PAGE = ZENITH_DIR / "settings" / "pages" / "overlays.luau"
SHORTCUTS_PAGE = ZENITH_DIR / "settings" / "pages" / "shortcuts.luau"
REGISTRY_FILE = ZENITH_DIR / "settings" / "registry.luau"


class TestSettingsCanvasScreenDraw(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cfg = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
        cls.overlays_src = OVERLAYS_PAGE.read_text(encoding="utf-8")
        cls.shortcuts_src = SHORTCUTS_PAGE.read_text(encoding="utf-8")
        cls.registry_src = REGISTRY_FILE.read_text(encoding="utf-8")

    def test_config_json_keys_and_alphabetical_order(self):
        """config.json must declare canonical defaults for desktop_canvas and screen_draw in sorted order."""
        overlays = self.cfg.get("overlays", {})

        # Assert presence and defaults of desktop_canvas
        self.assertIn("desktop_canvas", overlays)
        dc = overlays["desktop_canvas"]
        self.assertTrue(dc.get("show_clock"))
        self.assertTrue(dc.get("show_notes"))
        self.assertTrue(dc.get("show_weather"))

        # Assert presence and defaults of screen_draw
        self.assertIn("screen_draw", overlays)
        sd = overlays["screen_draw"]
        self.assertEqual(sd.get("command"), "gromit-mpx")

        # Verify alphabetical ordering of overlay keys
        overlay_keys = list(overlays.keys())
        self.assertEqual(overlay_keys, sorted(overlay_keys), "Overlays keys in config.json must be strictly alphabetical")

        # Verify recursive alphabetical ordering across the entire config.json
        def verify_sorted(obj, path=""):
            if isinstance(obj, dict):
                keys = list(obj.keys())
                self.assertEqual(keys, sorted(keys), f"Keys at '{path}' in config.json are not in alphabetical order")
                for k, v in obj.items():
                    subpath = f"{path}.{k}" if path else k
                    verify_sorted(v, subpath)

        verify_sorted(self.cfg)

    def test_overlays_page_has_sections_and_previews(self):
        """desktop.luau and tools.luau must include sections and previews for DesktopCanvas and ScreenDraw."""
        pages_dir = OVERLAYS_PAGE.parent
        combined = (pages_dir / "desktop.luau").read_text(encoding="utf-8") + "\n" + (pages_dir / "tools.luau").read_text(encoding="utf-8")
        # Previews
        self.assertIn("preview_overlay_desktop_canvas", combined)
        self.assertIn('"DesktopCanvas"', combined)
        self.assertIn("preview_overlay_screen_draw", combined)
        self.assertIn('"ScreenDraw"', combined)

        # Section titles
        self.assertIn("Área de Trabalho (Desktop Canvas)", combined)
        self.assertIn("Anotações na Tela (Screen Draw)", combined)

        # Control IDs and store bindings
        self.assertIn("toggle_canvas_clock", combined)
        self.assertIn("overlays.desktop_canvas.show_clock", combined)
        self.assertIn("toggle_canvas_weather", combined)
        self.assertIn("overlays.desktop_canvas.show_weather", combined)
        self.assertIn("toggle_canvas_notes", combined)
        self.assertIn("overlays.desktop_canvas.show_notes", combined)

        self.assertIn("field_screendraw_cmd", combined)
        self.assertIn("overlays.screen_draw.command", combined)

    def test_shortcuts_page_covers_screen_draw(self):
        """settings/pages/shortcuts.luau must document shortcuts for Screen Draw."""
        self.assertIn("Anotações na Tela (Screen Draw)", self.shortcuts_src)
        self.assertIn("Marcações e desenho livre com gromit-mpx.", self.shortcuts_src)
        self.assertIn("Fecha a barra de ferramentas de anotação", self.shortcuts_src)

    def test_registry_keywords_include_canvas_and_screendraw(self):
        """registry.luau overlays category must include canvas and screendraw search keywords."""
        expected_keywords = ["canvas", "desktop", "desenho", "screendraw", "gromit"]
        for kw in expected_keywords:
            self.assertIn(kw, self.registry_src, f"Missing keyword '{kw}' in registry.luau overlays keywords")


if __name__ == "__main__":
    unittest.main()
