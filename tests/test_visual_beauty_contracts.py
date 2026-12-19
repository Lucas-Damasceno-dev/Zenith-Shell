#!/usr/bin/env python3
"""Automated anti-regression tests for Shell Atelier Pure visual polish & contracts.

Validates:
1. zenith.d.luau exposes object_fit, inner_highlight, letter_spacing, pressed_background,
   and gradient kind ("linear" | "radial") / cx / cy / radius.
2. core/theme.luau defines Theme.specular and Theme.radial_gradient, and no hardcoded hex
   colors leak into core/overlay.luau or target overlays.
3. core/overlay.luau applies inner_highlight = Theme.specular on Overlay.window,
   Inter Display + letter_spacing on Overlay.title, letter_spacing on Overlay.label,
   and pressed_background + inner_highlight on Overlay.button.
4. bar/init.luau and bar/common.luau apply inner_highlight = Theme.specular on bar/islands
   and framed widgets (not on separators or hidden boxes).
5. overlays/OSD.luau uses sleek capsule/pill radii (Theme.radius.full / Theme.radius.xl),
   Theme.specular highlight, Theme.mono with letter_spacing, and preserves height contracts.
6. overlays/Wallpaper.luau, settings/pages/wallpaper.luau, overlays/Clipboard.luau,
   overlays/Media.luau, overlays/DynamicIsland.luau, and launcher/preview.luau set
   object_fit = "cover" on Zenith.Image thumbnails/artwork.
7. overlays/Media.luau, overlays/ControlCenter.luau, and overlays/DynamicIsland.luau
   use Theme.radial_gradient for dynamic ambient media tinting.
8. Precision typography across LockScreen.luau, Weather.luau, Notifications.luau, and
   specular glass on Launcher.luau.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH = ROOT / "config" / "zenith"


def read(rel: str) -> str:
    return (ZENITH / rel).read_text(encoding="utf-8")


class TestVisualBeautyContracts(unittest.TestCase):
    def test_zenith_d_luau_exposes_new_engine_properties(self):
        defs = read("zenith.d.luau")
        self.assertIn("inner_highlight: string?", defs)
        self.assertIn("pressed_background: string?", defs)
        self.assertIn("letter_spacing: number?", defs)
        self.assertIn('object_fit: ("fill" | "cover" | "contain")?', defs)
        self.assertIn('kind: ("linear" | "radial")?', defs)
        self.assertIn("cx: number?", defs)
        self.assertIn("cy: number?", defs)
        self.assertIn("radius: number?", defs)

    def test_theme_exposes_specular_and_radial_gradient_without_hex_leaks(self):
        theme = read("core/theme.luau")
        self.assertIn("Theme.specular =", theme)
        self.assertIn("function Theme.radial_gradient(", theme)
        self.assertIn('kind == "radial_ambient"', theme)

        hex_re = re.compile(r"#[0-9a-fA-F]{3,8}\b")
        targets = [
            "core/overlay.luau",
            "bar/init.luau",
            "bar/common.luau",
            "overlays/OSD.luau",
            "overlays/ControlCenter.luau",
            "overlays/Media.luau",
            "overlays/DynamicIsland.luau",
            "overlays/Launcher.luau",
            "overlays/Wallpaper.luau",
            "overlays/Clipboard.luau",
            "overlays/LockScreen.luau",
            "overlays/Weather.luau",
            "overlays/Notifications.luau",
            "launcher/preview.luau",
            "launcher/view.luau",
            "settings/pages/wallpaper.luau",
        ]
        for rel in targets:
            src = read(rel)
            self.assertEqual(hex_re.findall(src), [], f"Hardcoded hex leaked into {rel}")

    def test_core_overlay_atelier_pure_and_specular_glass(self):
        overlay = read("core/overlay.luau")
        win_block = overlay[overlay.index("function Overlay.window") : overlay.index("function Overlay.badge")]
        self.assertIn("inner_highlight = Theme.specular", win_block)

        title_block = overlay[overlay.index("function Overlay.title") : overlay.index("local UPPER_PT")]
        self.assertIn('font_family = "Inter Display"', title_block)
        self.assertIn("letter_spacing = -0.015", title_block)

        label_block = overlay[overlay.index("function Overlay.label") : overlay.index("export type ItemOpts")]
        self.assertIn("letter_spacing = 0.06", label_block)

        btn_block = overlay[overlay.index("function Overlay.button") : overlay.index("function Overlay.meter")]
        self.assertIn("pressed_background =", btn_block)
        self.assertIn("inner_highlight =", btn_block)

    def test_bar_specular_glass_on_containers_only(self):
        bar_init = read("bar/init.luau")
        bar_common = read("bar/common.luau")
        self.assertIn("inner_highlight = Theme.specular", bar_init)
        self.assertIn("inner_highlight = if has_bg then Theme.specular else nil", bar_init)
        self.assertIn("inner_highlight = if effective_root_bg then Theme.specular else nil", bar_init)
        self.assertIn("inner_highlight = if widget_bg then Theme.specular else nil", bar_common)
        sep_block = bar_common[bar_common.index("function Common.separator") : bar_common.index("local function pick_action")]
        self.assertNotIn("inner_highlight", sep_block)

    def test_osd_sleek_pill_design(self):
        osd = read("overlays/OSD.luau")
        self.assertIn("Theme.radius.full", osd)
        self.assertIn("Theme.radius.xl", osd)
        self.assertIn("Theme.specular", osd)
        self.assertIn("letter_spacing = -0.02", osd)
        self.assertIn("local ROW_H = 34", osd)
        self.assertIn('"osd_volume"', osd)
        self.assertIn('"osd_brightness"', osd)

    def test_images_use_object_fit_cover(self):
        for rel in [
            "overlays/Wallpaper.luau",
            "overlays/Clipboard.luau",
            "overlays/Media.luau",
            "overlays/DynamicIsland.luau",
            "launcher/preview.luau",
            "launcher/view.luau",
            "settings/pages/wallpaper.luau",
        ]:
            src = read(rel)
            self.assertIn("Zenith.Image(", src, f"{rel} should render Zenith.Image")
            self.assertIn('object_fit = "cover"', src, f"{rel} must set object_fit = 'cover' on images")

    def test_dynamic_ambient_media_gradients(self):
        for rel in [
            "overlays/Media.luau",
            "overlays/ControlCenter.luau",
            "overlays/DynamicIsland.luau",
        ]:
            src = read(rel)
            self.assertIn("Theme.radial_gradient(", src, f"{rel} must use Theme.radial_gradient for ambient media")
        self.assertIn("ephemeral:media.dynamic_accent", read("overlays/ControlCenter.luau"))
        self.assertIn("ephemeral:media.dynamic_accent", read("overlays/DynamicIsland.luau"))

    def test_precision_typography_and_launcher_specular(self):
        lock = read("overlays/LockScreen.luau")
        self.assertIn("letter_spacing = -0.03", lock)

        weather = read("overlays/Weather.luau")
        self.assertIn("letter_spacing = -0.02", weather)
        self.assertIn("letter_spacing = 0.06", weather)

        notif = read("overlays/Notifications.luau")
        self.assertIn("line_height = 1.35", notif)
        self.assertIn("wrap = true", notif)

        launcher = read("overlays/Launcher.luau")
        self.assertIn('Theme.surface_style == "matte_velvet"', launcher)
        self.assertIn("Theme.specular", launcher)


if __name__ == "__main__":
    unittest.main()
