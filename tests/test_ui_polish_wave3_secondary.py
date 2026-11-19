#!/usr/bin/env python3
"""Automated anti-regression tests for UI Polish Wave 3: Secondary Overlays.

Validates the 'Aurora & Hairline' design system unification across the 12 secondary overlays:
1. Zero usage of `border_color = Theme.border` or `else Theme.border` or `background = Theme.border`.
2. Usage of `Theme.hairline` for fine subtle contours across all 12 secondary overlays.
3. Tactile keycaps and technical labels rendered in `Theme.mono` across specified overlays.
4. Aurora depth via `Theme.gradient(...)` across active selection pills, badges, and cards.
5. All 12 files maintain Luau `--!strict` typing.
"""

from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parent.parent
OVERLAYS_DIR = ROOT / "config" / "zenith" / "overlays"

TARGET_OVERLAYS = [
    "WorkspaceSwitcher.luau",
    "Expose.luau",
    "Wallpaper.luau",
    "Utility.luau",
    "CheatSheet.luau",
    "WindowLayout.luau",
    "Translator.luau",
    "Phone.luau",
    "RecordingHud.luau",
    "Scratchpad.luau",
    "ScreenDraw.luau",
    "AiChat.luau",
]


class TestUIPolishWave3Secondary(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.files_content = {}
        for fname in TARGET_OVERLAYS:
            p = OVERLAYS_DIR / fname
            cls.files_content[fname] = p.read_text(encoding="utf-8")

    def test_all_12_files_use_strict_mode(self):
        """All 12 secondary overlay files must start with --!strict."""
        for fname, content in self.files_content.items():
            self.assertTrue(
                content.startswith("--!strict"),
                f"{fname} must begin with --!strict",
            )

    def test_no_theme_border_in_border_colors_or_dividers(self):
        """Zero border_color = Theme.border, else Theme.border, or background = Theme.border."""
        for fname, content in self.files_content.items():
            for i, line in enumerate(content.splitlines(), 1):
                # Check border_color containing Theme.border
                if "border_color" in line and "Theme.border" in line:
                    self.fail(
                        f"Found Theme.border in border_color at {fname}:{i}: {line.strip()}"
                    )
                # Check 1px fine dividers using Theme.border directly
                if "background = Theme.border" in line:
                    self.fail(
                        f"Found Theme.border divider at {fname}:{i}: {line.strip()}"
                    )

    def test_theme_hairline_usage_across_all_12_files(self):
        """Every target overlay must utilize Theme.hairline for borders/dividers."""
        for fname, content in self.files_content.items():
            self.assertIn(
                "Theme.hairline",
                content,
                f"{fname} must use Theme.hairline for unified subtle contours",
            )

    def test_theme_mono_in_specified_overlays(self):
        """CheatSheet, WindowLayout, RecordingHud, Expose, and WorkspaceSwitcher must use Theme.mono."""
        mono_targets = [
            "CheatSheet.luau",
            "WindowLayout.luau",
            "RecordingHud.luau",
            "Expose.luau",
            "WorkspaceSwitcher.luau",
        ]
        for fname in mono_targets:
            content = self.files_content[fname]
            self.assertIn(
                "Theme.mono",
                content,
                f"{fname} must render tactile keycaps or digits with Theme.mono",
            )

    def test_theme_gradient_in_specified_overlays(self):
        """WorkspaceSwitcher, Wallpaper, Translator, AiChat, and WindowLayout must use Theme.gradient."""
        gradient_targets = [
            "WorkspaceSwitcher.luau",
            "Wallpaper.luau",
            "Translator.luau",
            "AiChat.luau",
            "WindowLayout.luau",
        ]
        for fname in gradient_targets:
            content = self.files_content[fname]
            self.assertIn(
                "Theme.gradient(",
                content,
                f"{fname} must feature Theme.gradient(...) for aurora depth",
            )

    def test_recording_hud_mono_and_width_template(self):
        """RecordingHud.luau must use Theme.mono and width_template on timer labels."""
        content = self.files_content["RecordingHud.luau"]
        self.assertIn("Theme.mono", content)
        self.assertIn("width_template", content)

    def test_wallpaper_hero_and_counters(self):
        """Wallpaper.luau must have Theme.gradient on hero card and Theme.mono in counters."""
        content = self.files_content["Wallpaper.luau"]
        self.assertIn('gradient = Theme.gradient("soft")', content)
        self.assertIn('gradient = Theme.gradient("accent")', content)
        self.assertIn("Theme.mono", content)

    def test_workspace_switcher_hero_and_keycaps(self):
        """WorkspaceSwitcher.luau must have Theme.gradient, Theme.mono keycaps, and on_primary contrast on ATIVO."""
        content = self.files_content["WorkspaceSwitcher.luau"]
        self.assertIn('Theme.gradient("soft")', content)
        self.assertIn('Theme.gradient("accent")', content)
        self.assertIn("Theme.mono", content)
        self.assertIn("color = if is_active_ws then Theme.on_primary else Theme.text_muted", content)


if __name__ == "__main__":
    unittest.main()
