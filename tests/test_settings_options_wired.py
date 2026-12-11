#!/usr/bin/env python3
"""Automated anti-regression tests for Settings Options wired to consumers and Registry prefixes.

Validates:
1. ControlCenter.luau reads all control_center toggles via Store.get:
   - overlays.control_center.show_wifi
   - overlays.control_center.show_bluetooth
   - overlays.control_center.show_dark_mode
   - overlays.control_center.show_dnd
   - overlays.control_center.show_volume
   - overlays.control_center.show_brightness
2. DynamicIsland.luau reads dynamic_island toggles via Store.get:
   - overlays.dynamic_island.show_media
   - overlays.dynamic_island.show_alerts
3. DesktopCanvas.luau reads desktop_canvas toggles via Store.get:
   - overlays.desktop_canvas.show_clock
   - overlays.desktop_canvas.show_weather
   - overlays.desktop_canvas.show_notes
4. Expose.luau reads default filter preference via Store.get:
   - overlays.expose.default_filter
5. Translator.luau reads default target lang via Store.get:
   - overlays.translator.target_lang
6. settings/pages/overlays.luau contains no 'hyprctl dispatch' placeholders.
7. settings/registry.luau contains 'bar.icon_tint' in bar prefixes and 'overlays.usb' in EXTRA_PREFIXES.
8. bar.recorder.fps default is unified to 0 in settings/pages/utility.luau and bar/recorder.luau.
"""

import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"

CONTROL_CENTER_LUAU = ZENITH_DIR / "overlays" / "ControlCenter.luau"
DYNAMIC_ISLAND_LUAU = ZENITH_DIR / "overlays" / "DynamicIsland.luau"
DESKTOP_CANVAS_LUAU = ZENITH_DIR / "overlays" / "DesktopCanvas.luau"
EXPOSE_LUAU = ZENITH_DIR / "overlays" / "Expose.luau"
TRANSLATOR_LUAU = ZENITH_DIR / "overlays" / "Translator.luau"

OVERLAYS_PAGE = ZENITH_DIR / "settings" / "pages" / "overlays.luau"
UTILITY_PAGE = ZENITH_DIR / "settings" / "pages" / "utility.luau"
RECORDER_PAGE = ZENITH_DIR / "settings" / "pages" / "recorder.luau"
BAR_RECORDER_LUAU = ZENITH_DIR / "bar" / "recorder.luau"
REGISTRY_LUAU = ZENITH_DIR / "settings" / "registry.luau"


class TestSettingsOptionsWired(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cc_src = CONTROL_CENTER_LUAU.read_text(encoding="utf-8")
        cls.di_src = DYNAMIC_ISLAND_LUAU.read_text(encoding="utf-8")
        cls.dc_src = DESKTOP_CANVAS_LUAU.read_text(encoding="utf-8")
        cls.exp_src = EXPOSE_LUAU.read_text(encoding="utf-8")
        cls.trans_src = TRANSLATOR_LUAU.read_text(encoding="utf-8")
        cls.overlays_src = OVERLAYS_PAGE.read_text(encoding="utf-8")
        cls.utility_src = UTILITY_PAGE.read_text(encoding="utf-8")
        cls.recorder_src = RECORDER_PAGE.read_text(encoding="utf-8")
        cls.bar_recorder_src = BAR_RECORDER_LUAU.read_text(encoding="utf-8")
        cls.registry_src = REGISTRY_LUAU.read_text(encoding="utf-8")

    def test_control_center_options_wired(self):
        """ControlCenter.luau must consume all 6 toggles via Store.get."""
        cc_keys = [
            "overlays.control_center.show_wifi",
            "overlays.control_center.show_bluetooth",
            "overlays.control_center.show_dark_mode",
            "overlays.control_center.show_dnd",
            "overlays.control_center.show_volume",
            "overlays.control_center.show_brightness",
        ]
        for key in cc_keys:
            pattern = f'Store.get("{key}"'
            self.assertIn(pattern, self.cc_src, f"ControlCenter.luau missing Store.get for '{key}'")

    def test_dynamic_island_options_wired(self):
        """DynamicIsland.luau must consume show_media and show_alerts via Store.get."""
        di_keys = [
            "overlays.dynamic_island.show_media",
            "overlays.dynamic_island.show_alerts",
        ]
        for key in di_keys:
            pattern = f'Store.get("{key}"'
            self.assertIn(pattern, self.di_src, f"DynamicIsland.luau missing Store.get for '{key}'")

    def test_desktop_canvas_options_wired(self):
        """DesktopCanvas.luau must consume show_clock, show_weather and show_notes via Store.get."""
        dc_keys = [
            "overlays.desktop_canvas.show_clock",
            "overlays.desktop_canvas.show_weather",
            "overlays.desktop_canvas.show_notes",
        ]
        for key in dc_keys:
            pattern = f'Store.get("{key}"'
            self.assertIn(pattern, self.dc_src, f"DesktopCanvas.luau missing Store.get for '{key}'")

    def test_desktop_canvas_toggles_have_icons(self):
        """pages/desktop.luau DesktopCanvas toggles must have non-empty Nerd Font icons."""
        desktop_src = (ZENITH_DIR / "settings" / "pages" / "desktop.luau").read_text(encoding="utf-8")
        self.assertIn('C.toggle("toggle_canvas_clock", "overlays.desktop_canvas.show_clock", true, "󰅐"', desktop_src)
        self.assertIn('C.toggle("toggle_canvas_weather", "overlays.desktop_canvas.show_weather", true, "󰖐"', desktop_src)
        self.assertIn('C.toggle("toggle_canvas_notes", "overlays.desktop_canvas.show_notes", true, "󰠮"', desktop_src)

    def test_expose_default_filter_wired(self):
        """Expose.luau must consume overlays.expose.default_filter via Store.get."""
        self.assertIn('Store.get("overlays.expose.default_filter"', self.exp_src)

    def test_translator_target_lang_wired(self):
        """Translator.luau must consume overlays.translator.target_lang via Store.get."""
        self.assertIn('Store.get("overlays.translator.target_lang"', self.trans_src)

    def test_no_hyprctl_dispatch_in_overlays_page(self):
        """pages/overlays.luau must not contain any 'hyprctl dispatch' string."""
        self.assertNotIn("hyprctl dispatch", self.overlays_src)

    def test_registry_contains_icon_tint_and_usb_prefix(self):
        """registry.luau must declare bar.icon_tint in bar prefixes and overlays.usb in EXTRA_PREFIXES."""
        self.assertIn('"bar.icon_tint"', self.registry_src)
        self.assertIn('usb = { "overlays.usb" }', self.registry_src)

    def test_recorder_fps_default_unified(self):
        """bar.recorder.fps default must be 0 in utility page and bar/recorder.luau."""
        self.assertIn('C.chips("chip_util_recorder_fps_", "bar.recorder.fps", 0,', self.utility_src)
        self.assertIn('Store.get("bar.recorder.fps", 0)', self.bar_recorder_src)


if __name__ == "__main__":
    unittest.main()
