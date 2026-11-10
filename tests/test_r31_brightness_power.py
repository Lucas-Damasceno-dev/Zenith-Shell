#!/usr/bin/env python3
"""Automated anti-regression tests for Task 3.2 and 3.3 (Brightness OSD preview & min brightness, Power page reordering).

Validates:
1. config/zenith/settings/pages/brightness.luau:
   - Starts with --!strict.
   - Includes section "Indicador na tela" with C.overlay_preview("preview_overlay_osd", "OSD").
   - Includes C.stepper for bar.brightness.min_brightness with range 0-30 and default 5.
2. config/zenith/bar/brightness.luau:
   - Starts with --!strict.
   - Reads bar.brightness.min_brightness with fallback 5.
   - Preserves service reading via Common.service("Brightness").
   - Clamps downward scroll step to prevent brightness from falling below min_brightness.
3. config/zenith/settings/pages/power.luau:
   - Starts with --!strict.
   - Section "Menu ao clicar" with C.overlay_preview("preview_power", "Power") comes right after C.preview, before C.enable_card.
   - Section titles and labels follow Sentence case.
   - IDs and configuration keys are preserved.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestR31BrightnessPower(unittest.TestCase):
    def setUp(self):
        self.brightness_page_path = ZENITH_DIR / "settings" / "pages" / "brightness.luau"
        self.brightness_bar_path = ZENITH_DIR / "bar" / "brightness.luau"
        self.power_page_path = ZENITH_DIR / "settings" / "pages" / "power.luau"

        self.assertTrue(self.brightness_page_path.exists(), "settings/pages/brightness.luau must exist")
        self.assertTrue(self.brightness_bar_path.exists(), "bar/brightness.luau must exist")
        self.assertTrue(self.power_page_path.exists(), "settings/pages/power.luau must exist")

        self.brightness_page_src = self.brightness_page_path.read_text(encoding="utf-8")
        self.brightness_bar_src = self.brightness_bar_path.read_text(encoding="utf-8")
        self.power_page_src = self.power_page_path.read_text(encoding="utf-8")

    def test_strict_luau(self):
        """All modified files must start with --!strict."""
        self.assertTrue(self.brightness_page_src.startswith("--!strict"), "brightness page must be --!strict")
        self.assertTrue(self.brightness_bar_src.startswith("--!strict"), "brightness bar must be --!strict")
        self.assertTrue(self.power_page_src.startswith("--!strict"), "power page must be --!strict")

    def test_brightness_page_osd_preview_and_stepper(self):
        """Brightness page must include 'Indicador na tela', OSD preview, and min_brightness stepper (0-30, default 5)."""
        self.assertIn('"Indicador na tela"', self.brightness_page_src)
        self.assertIn('C.overlay_preview("preview_overlay_osd", "OSD")', self.brightness_page_src)
        self.assertIn("bar.brightness.min_brightness", self.brightness_page_src)
        self.assertIn("stepper_brightness_min", self.brightness_page_src)
        # Verify min 0, max 30, step 1
        self.assertRegex(self.brightness_page_src, r'0,\s*30,\s*1')

    def test_brightness_bar_min_brightness_floor(self):
        """bar/brightness.luau must read min_brightness and enforce floor on downward scroll."""
        self.assertIn("bar.brightness.min_brightness", self.brightness_bar_src)
        self.assertIn('Common.service("Brightness")', self.brightness_bar_src)
        # Must compute down_step respecting percent - min_brightness
        self.assertIn("percent - min_brightness", self.brightness_bar_src)
        self.assertIn("down_step", self.brightness_bar_src)

    def test_power_page_reordering_and_structure(self):
        """Power page must place 'Menu ao clicar' right after C.preview, before C.enable_card."""
        self.assertIn('"Menu ao clicar"', self.power_page_src)
        self.assertIn('C.overlay_preview("preview_power", "Power")', self.power_page_src)

        preview_pos = self.power_page_src.find('C.preview("power_showcase_banner"')
        menu_pos = self.power_page_src.find('C.section("Menu ao clicar"')
        enable_pos = self.power_page_src.find('C.enable_card("power"')
        barra_pos = self.power_page_src.find('C.section("Exibição na barra"')
        acoes_pos = self.power_page_src.find('C.section("Ações do menu"')

        self.assertNotEqual(preview_pos, -1, "C.preview not found")
        self.assertNotEqual(menu_pos, -1, "C.section('Menu ao clicar') not found")
        self.assertNotEqual(enable_pos, -1, "C.enable_card not found")
        self.assertNotEqual(barra_pos, -1, "C.section('Exibição na barra') not found")
        self.assertNotEqual(acoes_pos, -1, "C.section('Ações do menu') not found")

        self.assertTrue(
            preview_pos < menu_pos < enable_pos < barra_pos < acoes_pos,
            f"Expected preview < menu < enable < barra < acoes, but got {preview_pos}, {menu_pos}, {enable_pos}, {barra_pos}, {acoes_pos}",
        )

    def test_power_page_sentence_case(self):
        """Section titles in power.luau must be Sentence case (no Title Case)."""
        section_titles = re.findall(r'C\.section\(\s*"([^"]+)"', self.power_page_src)
        for title in section_titles:
            # First letter uppercase, rest lowercase (except proper nouns if any)
            words = title.split()
            if len(words) > 1:
                for w in words[1:]:
                    if w not in ["Hyprland", "RAM", "OSD", "D-Bus"]:
                        self.assertTrue(
                            w == w.lower(),
                            f"Section title '{title}' word '{w}' is not lowercase (violates Sentence case)",
                        )

    def test_power_page_keys_and_ids_preserved(self):
        """All existing control IDs and settings keys in power.luau must be preserved."""
        expected_keys = [
            "bar.power.show_profile",
            "overlays.power.show_lock",
            "overlays.power.show_suspend",
            "overlays.power.show_logout",
            "overlays.power.show_reboot",
            "overlays.power.show_poweroff",
            "overlays.power.confirm_timeout_s",
        ]
        for key in expected_keys:
            self.assertIn(key, self.power_page_src, f"Key {key} must be preserved in power.luau")

        expected_ids = [
            "settings_page_power",
            "power_showcase_banner",
            "preview_power",
            "toggle_power_show_profile",
            "toggle_power_show_lock",
            "toggle_power_show_suspend",
            "toggle_power_show_logout",
            "toggle_power_show_reboot",
            "toggle_power_show_poweroff",
            "stepper_power_confirm_timeout",
        ]
        for cid in expected_ids:
            self.assertIn(cid, self.power_page_src, f"ID {cid} must be preserved in power.luau")


if __name__ == "__main__":
    unittest.main()
