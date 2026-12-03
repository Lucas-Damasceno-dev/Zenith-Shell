#!/usr/bin/env python3
"""Automated anti-regression tests for UI critical improvements.

Validates:
1. Truncate = true in all critical widget text nodes.
2. Overlay.list usage in Audio, Bluetooth, and Network overlays.
3. Power overlay Escape key hook via Keys.on.
4. Search on_submit support in Overlay.search and Clipboard overlay.
5. Symmetric margin_bottom = 8 in floating bar presets.
6. Keywords populated in bar/widgets.luau.
7. WCAG 2.1 contrast compliance in core/theme.luau light palette.
8. Precision controls: C.slider step buttons and C.stepper fmt support.
"""

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestUICriticalImprovements(unittest.TestCase):
    def test_widgets_have_truncate_true(self):
        targets = [
            ZENITH_DIR / "bar" / "window.luau",
            ZENITH_DIR / "bar" / "media.luau",
            ZENITH_DIR / "bar" / "network.luau",
            ZENITH_DIR / "bar" / "bluetooth.luau",
            ZENITH_DIR / "bar" / "custom.luau",
            ZENITH_DIR / "bar" / "weather.luau",
            ZENITH_DIR / "bar" / "keyboard.luau",
        ]
        for path in targets:
            text = path.read_text(encoding="utf-8")
            self.assertIn("truncate = true", text, f"{path.name} must specify truncate = true")

    def test_hardware_overlays_use_overlay_list(self):
        for name in ["Audio.luau", "Bluetooth.luau", "Network.luau"]:
            text = (ZENITH_DIR / "overlays" / name).read_text(encoding="utf-8")
            self.assertIn("Overlay.list", text, f"{name} must wrap rows in Overlay.list")
            # Must not contain rigid hardcoded break i > 6
            self.assertNotIn("if i > 6 then\n                break", text)
            self.assertNotIn("if i > MAX_DEVICES then\n                break", text)
            self.assertNotIn("if i > MAX_NETWORKS then\n                break", text)

    def test_power_escape_cleans_confirm(self):
        text = (ZENITH_DIR / "overlays" / "Power.luau").read_text(encoding="utf-8")
        self.assertIn('Keys.on("power"', text)
        self.assertIn('Store.set("ui.power.confirm", "")', text)

    def test_overlay_search_and_clipboard_on_submit(self):
        overlay_text = (ZENITH_DIR / "core" / "overlay.luau").read_text(encoding="utf-8")
        self.assertIn("on_submit: ((string) -> ())?", overlay_text)
        self.assertIn("on_submit = on_submit", overlay_text)

        clip_text = (ZENITH_DIR / "overlays" / "Clipboard.luau").read_text(encoding="utf-8")
        self.assertIn("clipboard:copy:", clip_text)
        self.assertIn("Overlay.search(", clip_text)

    def test_floating_presets_have_symmetric_margins(self):
        formats_text = (ZENITH_DIR / "bar" / "formats.luau").read_text(encoding="utf-8")
        self.assertIn("margin_top = 8,\n        margin_bottom = 8,", formats_text)

    def test_widgets_keywords_populated(self):
        widgets_text = (ZENITH_DIR / "bar" / "widgets.luau").read_text(encoding="utf-8")
        for word in ["wifi", "bateria", "cpu", "som", "clima", "teclado"]:
            self.assertIn(word, widgets_text, f"Missing keyword '{word}' in widgets.luau")

    def test_light_palette_contrast_values(self):
        theme_text = (ZENITH_DIR / "core" / "theme.luau").read_text(encoding="utf-8")
        self.assertIn('text_muted = "#51576d"', theme_text)
        self.assertIn('warning = "#8c5600"', theme_text)
        self.assertIn('success = "#1e6e18"', theme_text)

    def test_slider_has_step_buttons_and_stepper_supports_fmt(self):
        comp_text = (ZENITH_DIR / "settings" / "components.luau").read_text(encoding="utf-8")

        # C.stepper supports optional fmt parameter and formats value when present
        self.assertIn("fmt: ((number) -> string)?", comp_text)
        self.assertIn('local val_str = if fmt then fmt(v) else tostring(v)', comp_text)
        self.assertIn("text = val_str", comp_text)

        # C.slider wraps slider in row with decrement/increment step buttons and flex_grow
        self.assertIn('id .. "_dec"', comp_text)
        self.assertIn('id .. "_inc"', comp_text)
        self.assertIn('text = "−"', comp_text)
        self.assertIn('text = "+"', comp_text)
        self.assertIn("Store.set(key, math.floor(math.max(min_v, v - step) * 1000 + 0.5) / 1000)", comp_text)
        self.assertIn("Store.set(key, math.floor(math.min(max_v, v + step) * 1000 + 0.5) / 1000)", comp_text)
        self.assertIn("flex_grow = 1", comp_text)

    def test_launcher_category_keys_and_hints(self):
        launcher_text = (ZENITH_DIR / "overlays" / "Launcher.luau").read_text(encoding="utf-8")
        # Keys.on hook for launcher
        self.assertIn('Keys.on("launcher"', launcher_text)
        # Category switching key combinations
        self.assertIn("mods.alt", launcher_text)
        self.assertIn('key == "Tab"', launcher_text)
        self.assertIn("ui.launcher.category", launcher_text)
        self.assertIn("selected_index", launcher_text)
        # Atalho da categoria no tooltip (o número no chip foi removido: empurrava os últimos para fora)
        self.assertIn('tooltip = string.format("%s (Alt+%d • Tab)", cat.label, idx)', launcher_text)
        self.assertNotIn("text = tostring(idx)", launcher_text)
        self.assertIn('text = "tab categoria"', launcher_text)

    def test_notification_invoke_and_weather_refresh_actions(self):
        weather_text = (ZENITH_DIR / "bar" / "weather.luau").read_text(encoding="utf-8")
        # Paridade Quickshell: clique abre o popup de clima, botão direito atualiza
        self.assertIn('on_right_click = "weather:refresh"', weather_text)
        self.assertIn('"popup:toggle:Weather"', weather_text)
        self.assertIn("botão direito para atualizar", weather_text)

        actions_text = (ZENITH_DIR / "core" / "actions.luau").read_text(encoding="utf-8")
        self.assertIn('"weather:refresh"', actions_text)

        notif_text = (ZENITH_DIR / "overlays" / "Notifications.luau").read_text(encoding="utf-8")
        self.assertIn('"notification:invoke:" .. tostring(id)', notif_text)

        toast_text = (ZENITH_DIR / "overlays" / "Toast.luau").read_text(encoding="utf-8")
        self.assertIn('"notification:invoke:" .. tostring(id)', toast_text)


if __name__ == "__main__":
    unittest.main()
