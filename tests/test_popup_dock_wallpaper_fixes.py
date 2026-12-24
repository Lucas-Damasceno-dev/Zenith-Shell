#!/usr/bin/env python3
"""Regression guards for popup/dock/wallpaper fixes."""

import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent


class TestPopupDockWallpaperFixes(unittest.TestCase):
    def test_dock_toggle_button_has_icon_label_and_callback(self):
        src = (ROOT / "config/zenith/settings/pages/dock.luau").read_text(encoding="utf-8")
        m = re.search(r'C\.button\(\s*"btn_dock_toggle_enable"\s*,([^)]+)\)', src, re.DOTALL)
        self.assertIsNotNone(m, "btn_dock_toggle_enable não encontrado em dock.luau")
        # Deve separar ícone, rótulo e função callback (4 argumentos = 3 vírgulas no topo)
        snippet = src[m.start():m.start() + 260]
        self.assertIn('"Ocultar"', snippet)
        self.assertIn('"Ativar"', snippet)
        self.assertIn("function()", snippet)

    def test_wallpaper_overlay_reads_configured_directory(self):
        src = (ROOT / "config/zenith/overlays/Wallpaper.luau").read_text(encoding="utf-8")
        self.assertIn('Store.get("wallpaper.directory"', src)
        self.assertIn("ScanWallpapers", src)

    def test_wallpaper_settings_page_displays_real_library_count_banner(self):
        src = (ROOT / "config/zenith/settings/pages/wallpaper.luau").read_text(encoding="utf-8")
        self.assertIn('id = "wallpaper_library_status"', src)
        self.assertIn("ephemeral:wallpaper.settings_count", src)


if __name__ == "__main__":
    unittest.main()
