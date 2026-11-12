#!/usr/bin/env python3
"""Automated anti-regression test suite for the USB bar widget and settings page.

Verifies:
1. Structure of config/zenith/bar/usb.luau (--!strict, root id, Common.frame, popup:toggle:USB).
2. Structure of config/zenith/settings/pages/usb.luau (--!strict, root id, C.page, C.preview, C.enable_card).
3. Registration in config/zenith/bar/widgets.luau.
4. Canonical defaults and strict alphabetical order in config/zenith/config.json.
5. Design system token compliance (no hardcoded hex colors).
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


class TestBarUsbWidget(unittest.TestCase):
    def test_bar_usb_structure(self):
        """Test bar/usb.luau component structure and contracts."""
        src = read_file("bar/usb.luau")

        self.assertTrue(src.startswith("--!strict"), "bar/usb.luau must start with --!strict")
        self.assertIn('Zenith.import("core/store")', src)
        self.assertIn('Zenith.import("core/theme")', src)
        self.assertIn('Zenith.import("bar/common")', src)

        # Root id and hidden check
        self.assertIn('"zenith_usb_widget"', src)
        self.assertIn('Store.get("bar.usb.enabled", true)', src)
        self.assertIn('Common.hidden("zenith_usb_widget")', src)

        # Devices retrieval from Zenith.Storage.get and Common.service("Usb")
        self.assertIn('Zenith.Storage.get("usb_devices"', src)
        self.assertIn('Common.service("Usb")', src)

        # Options: hide_when_empty and show_count
        self.assertIn('Store.get("bar.usb.hide_when_empty", true)', src)
        self.assertIn('Store.get("bar.usb.show_count", false)', src)

        # State and icon codepoints (U+F069E / U+F0339)
        self.assertTrue("U+F069E" in src or "\U000f069e" in src or "\\u{f069e}" in src)
        self.assertTrue("U+F0339" in src or "\U000f0339" in src or "\\u{f0339}" in src)
        self.assertIn("Theme.primary", src)
        self.assertIn("Theme.text_muted", src)

        # Node ids
        self.assertIn('"usb_widget_icon"', src)
        self.assertIn('"usb_widget_text"', src)

        # Common.frame and popup action
        self.assertIn('Common.frame("zenith_usb_widget", props,', src)
        self.assertIn('"popup:toggle:USB"', src)
        self.assertIn("Dispositivos USB", src)

        # Return export
        self.assertRegex(src, r"return\s+USB\s*$", "Must return USB function")

    def test_settings_page_structure(self):
        """Test settings/pages/usb.luau structure and components."""
        src = read_file("settings/pages/usb.luau")

        self.assertTrue(src.startswith("--!strict"), "settings/pages/usb.luau must start with --!strict")
        self.assertIn('Zenith.import("settings/components")', src)

        # Page declaration
        self.assertIn('"settings_page_usb"', src)
        self.assertIn('C.page("settings_page_usb", "Dispositivos USB"', src)

        # Showcase preview and enable card
        self.assertIn('C.preview("usb_showcase_banner", "usb")', src)
        self.assertIn('C.enable_card("usb"', src)

        # Widget options section and toggles
        self.assertIn('"Comportamento na Barra"', src)
        self.assertIn('"toggle_usb_hide_empty"', src)
        self.assertIn('"bar.usb.hide_when_empty"', src)
        self.assertIn('"Ocultar quando Vazio"', src)

        self.assertIn('"toggle_usb_show_count"', src)
        self.assertIn('"bar.usb.show_count"', src)
        self.assertIn('"Exibir Quantidade"', src)

        # Return export
        self.assertRegex(src, r"return\s+USBPage\s*$", "Must return USBPage function")

    def test_bar_widgets_registration(self):
        """Test registration of usb in bar/widgets.luau."""
        reg = read_file("bar/widgets.luau")

        self.assertIn('id = "usb"', reg)
        self.assertIn('label = "Dispositivos USB"', reg)
        self.assertIn('module = "bar/usb"', reg)
        self.assertIn('default_position = "right"', reg)
        self.assertIn("default_slot = 1", reg)
        self.assertIn('"Usb"', reg)
        self.assertIn("pendrive", reg)
        self.assertIn("udisks", reg)

    def test_config_json_canonical_defaults(self):
        """Test declaration and canonical defaults of bar.usb in config.json."""
        raw_json = read_file("config.json")
        cfg = json.loads(raw_json)

        bar = cfg.get("bar", {})
        self.assertIn("usb", bar, "bar.usb must be declared in config.json")

        usb_cfg = bar["usb"]
        self.assertEqual(usb_cfg.get("enabled"), True)
        self.assertEqual(usb_cfg.get("hide_when_empty"), True)
        self.assertEqual(usb_cfg.get("order"), 2)
        self.assertEqual(usb_cfg.get("position"), "right")
        self.assertEqual(usb_cfg.get("show_count"), False)
        self.assertEqual(usb_cfg.get("slot"), 1)

        actions = usb_cfg.get("actions", {})
        self.assertEqual(actions.get("click"), "default")
        self.assertEqual(actions.get("middle_click"), "default")
        self.assertEqual(actions.get("right_click"), "default")

        style = usb_cfg.get("style", {})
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
        usb_idx = bar_keys.index("usb")
        th_idx = bar_keys.index("trigger_height")
        vol_idx = bar_keys.index("volume")
        self.assertEqual(usb_idx, th_idx + 1, "usb must immediately follow trigger_height")
        self.assertEqual(vol_idx, usb_idx + 1, "volume must immediately follow usb")

    def test_no_hardcoded_hex_colors(self):
        """Ensure neither bar/usb.luau nor settings/pages/usb.luau have raw hex colors."""
        hex_pattern = re.compile(r'"#[0-9a-fA-F]{3,8}"')
        bar_src = read_file("bar/usb.luau")
        page_src = read_file("settings/pages/usb.luau")

        self.assertEqual(hex_pattern.findall(bar_src), [], "Found hardcoded hex color in bar/usb.luau")
        self.assertEqual(hex_pattern.findall(page_src), [], "Found hardcoded hex color in settings/pages/usb.luau")


if __name__ == "__main__":
    unittest.main()
