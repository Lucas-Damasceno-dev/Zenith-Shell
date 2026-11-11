#!/usr/bin/env python3
"""Automated anti-regression test suite for the Control Center bar widget and settings page.

Verifies:
1. Structure of config/zenith/bar/control_center.luau (--!strict, root id, Common.frame, on_click).
2. Structure of config/zenith/settings/pages/control_center.luau (--!strict, root id, C.page, C.preview, C.enable_card).
3. Registration in config/zenith/bar/widgets.luau.
4. Canonical defaults and strict alphabetical order in config/zenith/config.json.
5. Luau syntax, strict typing, and design system token compliance (no hardcoded hex colors).
"""

import json
import os
import re
import unittest
from pathlib import Path

WORKSPACE_ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = WORKSPACE_ROOT / "config" / "zenith"


def read_file(rel_path: str) -> str:
    path = ZENITH_DIR / rel_path
    assert path.is_file(), f"File does not exist: {path}"
    return path.read_text(encoding="utf-8")


class TestControlCenterWidget(unittest.TestCase):
    def test_bar_control_center_structure(self):
        """Test bar/control_center.luau component structure and contracts."""
        src = read_file("bar/control_center.luau")

        self.assertTrue(src.startswith("--!strict"), "bar/control_center.luau must start with --!strict")
        self.assertIn('Zenith.import("core/store")', src)
        self.assertIn('Zenith.import("core/theme")', src)
        self.assertIn('Zenith.import("bar/common")', src)

        # Root id and hidden check
        self.assertIn('"zenith_control_center_widget"', src)
        self.assertIn('Store.get("bar.control_center.enabled", true)', src)
        self.assertIn('Common.hidden("zenith_control_center_widget")', src)

        # Styling and label options
        self.assertIn("Common.style(props)", src)
        self.assertIn('Store.get("bar.control_center.show_label", false)', src)
        self.assertIn('"control_center_widget_icon"', src)
        self.assertIn('"control_center_widget_text"', src)
        self.assertIn('"Controles"', src)

        # Common.frame and popup action
        self.assertIn('Common.frame("zenith_control_center_widget", props,', src)
        self.assertIn('"popup:toggle:ControlCenter"', src)
        self.assertIn("Central de Controle", src)

        # Return export
        self.assertRegex(src, r"return\s+ControlCenter\s*$", "Must return ControlCenter function")

    def test_settings_page_structure(self):
        """Test settings/pages/control_center.luau structure and components."""
        src = read_file("settings/pages/control_center.luau")

        self.assertTrue(src.startswith("--!strict"), "settings/pages/control_center.luau must start with --!strict")
        self.assertIn('Zenith.import("settings/components")', src)

        # Page declaration
        self.assertIn('"settings_page_control_center"', src)
        self.assertIn('C.page("settings_page_control_center", "Central de Controle"', src)

        # Showcase preview and enable card
        self.assertIn('C.preview("control_center_showcase_banner", "control_center")', src)
        self.assertIn('C.enable_card("control_center"', src)

        # Widget options section and toggle
        self.assertIn('"Opções do Widget"', src)
        self.assertIn('"toggle_cc_show_label"', src)
        self.assertIn('"bar.control_center.show_label"', src)
        self.assertIn('"Exibir Rótulo"', src)

        # Return export
        self.assertRegex(src, r"return\s+ControlCenterPage\s*$", "Must return ControlCenterPage function")

    def test_bar_widgets_registration(self):
        """Test registration of control_center in bar/widgets.luau."""
        reg = read_file("bar/widgets.luau")

        self.assertIn('id = "control_center"', reg)
        self.assertIn('label = "Central de Controle"', reg)
        self.assertIn('module = "bar/control_center"', reg)
        self.assertIn('default_position = "right"', reg)
        self.assertIn("default_slot = 3", reg)

    def test_config_json_canonical_defaults(self):
        """Test declaration and canonical defaults of bar.control_center in config.json."""
        raw_json = read_file("config.json")
        cfg = json.loads(raw_json)

        bar = cfg.get("bar", {})
        self.assertIn("control_center", bar, "bar.control_center must be declared in config.json")

        cc = bar["control_center"]
        self.assertEqual(cc.get("enabled"), True)
        self.assertEqual(cc.get("order"), 1)
        self.assertEqual(cc.get("position"), "right")
        self.assertEqual(cc.get("show_label"), False)
        self.assertEqual(cc.get("slot"), 3)

        actions = cc.get("actions", {})
        self.assertEqual(actions.get("click"), "default")
        self.assertEqual(actions.get("middle_click"), "default")
        self.assertEqual(actions.get("right_click"), "default")

        style = cc.get("style", {})
        self.assertEqual(style.get("background"), "auto")
        self.assertEqual(style.get("tooltip"), True)

    def test_config_json_alphabetical_order_and_formatting(self):
        """Ensure config.json is strictly sorted alphabetically and conforms to 2-space indentation."""
        raw_json = read_file("config.json")
        cfg = json.loads(raw_json)

        def check_sorted(node, path=""):
            if isinstance(node, dict):
                keys = list(node.keys())
                self.assertEqual(keys, sorted(keys), f"Keys at '{path}' not sorted alphabetically: {keys}")
                for k, v in node.items():
                    check_sorted(v, f"{path}.{k}" if path else k)
            elif isinstance(node, list):
                for idx, item in enumerate(node):
                    check_sorted(item, f"{path}[{idx}]")

        check_sorted(cfg)

        expected_json = json.dumps(cfg, indent=2, ensure_ascii=False) + "\n"
        self.assertEqual(raw_json, expected_json, "config.json formatting deviates from canonical 2-space JSON")

        bar_keys = list(cfg["bar"].keys())
        cc_idx = bar_keys.index("control_center")
        cr_idx = bar_keys.index("cluster_right_visible")
        cw_idx = bar_keys.index("custom_widgets")
        self.assertEqual(cc_idx, cr_idx + 1, "control_center must immediately follow cluster_right_visible")
        self.assertEqual(cw_idx, cc_idx + 1, "custom_widgets must immediately follow control_center")

    def test_no_hardcoded_hex_colors(self):
        """Ensure neither bar/control_center.luau nor settings/pages/control_center.luau have raw hex colors."""
        hex_pattern = re.compile(r'"#[0-9a-fA-F]{3,8}"')
        bar_src = read_file("bar/control_center.luau")
        page_src = read_file("settings/pages/control_center.luau")

        self.assertEqual(hex_pattern.findall(bar_src), [], "Found hardcoded hex color in bar/control_center.luau")
        self.assertEqual(hex_pattern.findall(page_src), [], "Found hardcoded hex color in settings/pages/control_center.luau")


if __name__ == "__main__":
    unittest.main()
