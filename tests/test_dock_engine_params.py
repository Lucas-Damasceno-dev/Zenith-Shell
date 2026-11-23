#!/usr/bin/env python3
"""
Test suite for dock engine parameters and settings exposure:
1. Verifies dock.autohide_delay_ms and dock.autohide_mode in settings and Rust engine.
2. Verifies dock collapsed indicator dynamic primary theme color with fallback.
3. Verifies dock.magnification_scale and dock.magnification_radius in settings and Rust engine.
4. Enforces strict design tokens, strict typing, and backward compatibility.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DOCK_PAGE_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "settings", "pages", "dock.luau")
THEME_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "core", "theme.luau")
WAYLAND_LIB_PATH = os.path.join(WORKSPACE_ROOT, "crates", "zenith-wayland", "src", "lib.rs")
WAYLAND_TESTS_PATH = os.path.join(WORKSPACE_ROOT, "crates", "zenith-wayland", "src", "tests.rs")
MAGNIFICATION_PATH = os.path.join(WORKSPACE_ROOT, "crates", "zenith-core", "src", "magnification.rs")


class TestDockEngineParams(unittest.TestCase):
    def setUp(self):
        for path in [DOCK_PAGE_PATH, THEME_PATH, WAYLAND_LIB_PATH, WAYLAND_TESTS_PATH, MAGNIFICATION_PATH]:
            self.assertTrue(os.path.isfile(path), f"File not found: {path}")

        with open(DOCK_PAGE_PATH, "r", encoding="utf-8") as f:
            self.dock_page = f.read()
        with open(THEME_PATH, "r", encoding="utf-8") as f:
            self.theme = f.read()
        # O impl de WaylandApp é repartido por área (M35: dock.rs, autohide.rs...): lê o crate inteiro
        src_dir = os.path.dirname(WAYLAND_LIB_PATH)
        self.wayland_lib = "\n".join(
            open(os.path.join(src_dir, n), "r", encoding="utf-8").read()
            for n in sorted(os.listdir(src_dir)) if n.endswith(".rs") and n != "tests.rs"
        )
        with open(WAYLAND_TESTS_PATH, "r", encoding="utf-8") as f:
            self.wayland_tests = f.read()
        with open(MAGNIFICATION_PATH, "r", encoding="utf-8") as f:
            self.magnification = f.read()

    def test_dock_page_strict_and_clean_tokens(self):
        """dock.luau must maintain strict Luau and use Theme tokens without hardcoded values."""
        self.assertTrue(self.dock_page.strip().startswith("--!strict"), "dock.luau must start with --!strict")
        self.assertIn("return DockPage", self.dock_page, "dock.luau must export DockPage")

        hex_matches = re.findall(r'#[0-9a-fA-F]{3,8}\b', self.dock_page)
        self.assertEqual(hex_matches, [], f"Hardcoded hex colors found in dock.luau: {hex_matches}")

        literal_fonts = re.findall(r'font_size\s*=\s*\d+', self.dock_page)
        literal_radius = re.findall(r'border_radius\s*=\s*\d+', self.dock_page)
        self.assertEqual(literal_fonts, [], f"Literal font_size values found: {literal_fonts}")
        self.assertEqual(literal_radius, [], f"Literal border_radius values found: {literal_radius}")

    def test_dock_page_autohide_controls(self):
        """dock.luau must expose dock.autohide_mode and dock.autohide_delay_ms with correct controls."""
        self.assertIn('"dock.autohide_mode"', self.dock_page)
        self.assertIn('"chip_dock_autohide_mode_"', self.dock_page)
        self.assertIn('"intellihide"', self.dock_page)
        self.assertTrue("Inteligente" in self.dock_page or "Com janelas" in self.dock_page)
        self.assertIn('"always"', self.dock_page)
        self.assertIn("Sempre", self.dock_page)

        self.assertIn('"dock.autohide_delay_ms"', self.dock_page)
        self.assertIn('"stepper_dock_autohide_delay"', self.dock_page)
        self.assertIn("350", self.dock_page)

    def test_dock_page_magnification_controls(self):
        """dock.luau must expose dock.magnification_scale and dock.magnification_radius in Aparência."""
        self.assertIn('"dock.magnification_scale"', self.dock_page)
        self.assertIn('"slider_dock_magnification_scale"', self.dock_page)
        self.assertIn("1.55", self.dock_page)

        self.assertIn('"dock.magnification_radius"', self.dock_page)
        self.assertIn('"slider_dock_magnification_radius"', self.dock_page)
        self.assertIn("130", self.dock_page)

    def test_theme_publishes_primary_to_storage(self):
        """theme.luau must publish ephemeral:theme.primary on Theme.refresh."""
        self.assertIn('"ephemeral:theme.primary"', self.theme)
        self.assertIn('"ephemeral:theme.focus"', self.theme)

    def test_wayland_engine_dock_autohide_delay(self):
        """zenith-wayland must read dock.autohide_delay_ms with default 350 and clamp 0..=3000."""
        self.assertIn("fn get_dock_autohide_delay", self.wayland_lib)
        self.assertIn('"dock.autohide_delay_ms"', self.wayland_lib)
        self.assertIn("350", self.wayland_lib)
        self.assertIn(".clamp(0, 3000)", self.wayland_lib)

    def test_wayland_engine_dock_autohide_mode(self):
        """zenith-wayland should_dock_hide must evaluate dock.autohide_mode (always vs intellihide)."""
        self.assertIn("fn should_dock_hide", self.wayland_lib)
        self.assertIn('"dock.autohide_mode"', self.wayland_lib)
        self.assertIn('"always"', self.wayland_lib)
        self.assertIn("get_dock_autohide_delay", self.wayland_lib)
        self.assertIn("eval_should_dock_hide", self.wayland_lib)

    def test_wayland_engine_dock_indicator_color(self):
        """zenith-wayland must dynamically resolve collapsed indicator color from theme with fallback."""
        self.assertIn("fn get_dock_indicator_color", self.wayland_lib)
        self.assertIn("fn parse_color_with_alpha", self.wayland_lib)
        self.assertIn('"ephemeral:theme.primary"', self.wayland_lib)
        self.assertIn('"ephemeral:theme.focus"', self.wayland_lib)
        self.assertIn("zenith_layout::Color::rgba(130, 170, 255, 120)", self.wayland_lib)

    def test_wayland_engine_dock_magnification_sync(self):
        """zenith-wayland must synchronize dock.magnification_scale and dock.magnification_radius."""
        self.assertIn("fn sync_dock_magnification", self.wayland_lib)
        self.assertIn('"dock.magnification_scale"', self.wayland_lib)
        self.assertIn('"dock.magnification_radius"', self.wayland_lib)

    def test_magnification_config_defaults_and_clamping(self):
        """zenith-core MagnificationConfig must have matching defaults and clamping helpers."""
        self.assertIn("max_scale: 1.55", self.magnification)
        self.assertIn("influence_radius: 130.0", self.magnification)
        self.assertIn("fn update_clamped", self.magnification)

    def test_rust_unit_tests_present(self):
        """crates/zenith-wayland/src/tests.rs must contain unit tests for all required dock behaviors."""
        self.assertIn("test_dock_indicator_color_parse_and_fallback", self.wayland_tests)
        self.assertIn("test_dock_magnification_clamp_and_defaults", self.wayland_tests)
        self.assertIn("test_should_dock_hide_respects_mode_always_and_delay", self.wayland_tests)


if __name__ == "__main__":
    unittest.main()
