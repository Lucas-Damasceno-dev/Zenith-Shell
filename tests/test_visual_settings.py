#!/usr/bin/env python3
"""Anti-regression test suite for the Visual settings domain (Appearance, Wallpaper, Overlays)
and C.color_picker in settings/components.luau.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
SETTINGS_DIR = ZENITH_DIR / "settings"
PAGES_DIR = SETTINGS_DIR / "pages"


class TestVisualSettings(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.appearance_src = (PAGES_DIR / "appearance.luau").read_text(encoding="utf-8")
        cls.wallpaper_src = (PAGES_DIR / "wallpaper.luau").read_text(encoding="utf-8")
        cls.overlays_src = (PAGES_DIR / "overlays.luau").read_text(encoding="utf-8")
        cls.components_src = (SETTINGS_DIR / "components.luau").read_text(encoding="utf-8")

    # 1. Appearance
    def test_appearance_strict_and_tokens(self):
        self.assertTrue(self.appearance_src.startswith("--!strict"))
        self.assertEqual(re.findall(r"font_size\s*=\s*\d+", self.appearance_src), [])
        self.assertEqual(re.findall(r"border_radius\s*=\s*\d+", self.appearance_src), [])
        self.assertEqual(re.findall(r'["\']#[0-9a-fA-F]{3,8}["\']', self.appearance_src), [])

    def test_appearance_font_default_inter_and_chips(self):
        self.assertRegex(
            self.appearance_src,
            r'C\.text_field\(\s*"input_appearance_font_ui"\s*,\s*"appearance\.fontUI"\s*,\s*"Inter"',
        )
        self.assertRegex(
            self.appearance_src,
            r'C\.chips\(\s*"chip_appearance_font_"\s*,\s*"appearance\.fontUI"\s*,\s*"Inter"',
        )
        for font in ("Inter", "JetBrainsMono Nerd Font", "Noto Sans", "Cantarell"):
            self.assertIn(f'value = "{font}"', self.appearance_src)

    def test_appearance_typography_preview_and_contrast(self):
        self.assertIn('"appearance_typography_preview"', self.appearance_src)
        self.assertIn("font_family = current_font", self.appearance_src)
        self.assertIn("font_family = Theme.mono", self.appearance_src)
        self.assertIn("Theme.contrast(Theme.primary, Theme.on_primary)", self.appearance_src)
        self.assertIn("Theme.specular", self.appearance_src)
        self.assertIn('Theme.gradient("accent")', self.appearance_src)
        self.assertIn('"btn_appearance_goto_wallpaper"', self.appearance_src)

    def test_appearance_no_placebo_section_and_palette_outside_closed_accordion(self):
        self.assertNotIn("Efeitos & Contraste", self.appearance_src)
        # appearance.palette must not live inside C.accordion(...)
        for acc_match in re.finditer(r"C\.accordion\((.*?)\n\s*\}\)", self.appearance_src, re.DOTALL):
            self.assertNotIn(
                "appearance.palette",
                acc_match.group(0),
                "appearance.palette must be visible outside any closed C.accordion",
            )
        self.assertIn('"appearance.palette"', self.appearance_src)
        self.assertIn('"chip_appearance_palette_"', self.appearance_src)

    # 2. Wallpaper
    def test_wallpaper_strict_and_tokens(self):
        self.assertTrue(self.wallpaper_src.startswith("--!strict"))
        self.assertEqual(re.findall(r"font_size\s*=\s*\d+", self.wallpaper_src), [])
        self.assertEqual(re.findall(r"border_radius\s*=\s*\d+", self.wallpaper_src), [])
        self.assertEqual(re.findall(r'["\']#[0-9a-fA-F]{3,8}["\']', self.wallpaper_src), [])

    def test_wallpaper_script_flags_contract(self):
        self.assertNotIn('"--set"', self.wallpaper_src)
        self.assertNotIn('"--random"', self.wallpaper_src)
        self.assertIn('"--file"', self.wallpaper_src)
        self.assertIn("expand_home", self.wallpaper_src)
        self.assertIn(".nix-profile/bin", self.wallpaper_src)
        self.assertIn("/run/current-system/sw/bin", self.wallpaper_src)
        for flag in ('"--type"', '"--mode"', '"--contrast"', '"--next"', '"--fav"'):
            self.assertIn(flag, self.wallpaper_src, f"Missing expected script flag {flag}")
        self.assertIn('Store.set("ephemeral:wallpaper.current", img_path)', self.wallpaper_src)

        overlay_src = (ROOT / "config/zenith/overlays/Wallpaper.luau").read_text(encoding="utf-8")
        self.assertIn("expand_home", overlay_src)
        self.assertIn(".nix-profile/bin", overlay_src)
        self.assertIn("/run/current-system/sw/bin", overlay_src)

    def test_wallpaper_directory_cache_invalidation(self):
        self.assertIn('"ephemeral:wallpaper.settings_scanned_dir"', self.wallpaper_src)
        self.assertIn("scanned_dir ~= wp_dir_display", self.wallpaper_src)

    def test_wallpaper_no_dead_placebo_keys(self):
        dead_keys = (
            "wallpaper.backend",
            "wallpaper.transition_type",
            "wallpaper.transition_duration",
            "wallpaper.enable_video",
            "wallpaper.auto_matugen",
            "wallpaper.favorites_directory",
        )
        for key in dead_keys:
            self.assertNotIn(key, self.wallpaper_src, f"Dead key {key} must not be exposed in wallpaper.luau")

    # 3. Split Overlays (panels.luau, tools.luau, desktop.luau, bubbles.luau, dynamic_island.luau)
    def test_overlays_fixes_and_tabs(self):
        panels_src = (PAGES_DIR / "panels.luau").read_text(encoding="utf-8")
        tools_src = (PAGES_DIR / "tools.luau").read_text(encoding="utf-8")
        reg_src = (SETTINGS_DIR / "registry.luau").read_text(encoding="utf-8")

        for name in ("dynamic_island.luau", "desktop.luau", "panels.luau", "bubbles.luau", "tools.luau"):
            src = (PAGES_DIR / name).read_text(encoding="utf-8")
            self.assertTrue(src.startswith("--!strict"), f"{name} must start with --!strict")

        self.assertIn("Seguir o widget", panels_src)
        self.assertIn("Fixo", panels_src)

        # field_screendraw_cmd in tools.luau must have a non-empty Nerd Font icon
        sd_match = re.search(
            r'C\.text_field\(\s*"field_screendraw_cmd"\s*,\s*"overlays\.screen_draw\.command"\s*,\s*"gromit-mpx"\s*,\s*"([^"]*)"',
            tools_src,
        )
        self.assertIsNotNone(sd_match, "field_screendraw_cmd call not found in tools.luau")
        self.assertNotEqual(sd_match.group(1), "", "field_screendraw_cmd icon must not be empty")

        # Cohesive split categories in Registry.general
        for cat_id in ("dynamic_island", "desktop", "panels", "bubbles", "tools"):
            self.assertIn(f'id = "{cat_id}"', reg_src)

    # 4. C.color_picker
    def test_color_picker_empty_options_guard_and_apply_button(self):
        cp_match = re.search(
            r"function C\.color_picker\(.*?\nend\n",
            self.components_src,
            re.DOTALL,
        )
        self.assertIsNotNone(cp_match, "C.color_picker not found in components.luau")
        body = cp_match.group(0)
        self.assertIn("if #options > 0 then", body, "Must not render empty options row when swatches == false")
        self.assertIn('id .. "_apply"', body, "C.color_picker must provide an Aplicar button")
        self.assertIn('text = "Aplicar"', body)
        self.assertIn("Theme.primary", body)
        self.assertIn("Theme.error", body)


if __name__ == "__main__":
    unittest.main()
