#!/usr/bin/env python3
"""Automated anti-regression tests for Task 1.1 (settings_gaps_round2: Canonical keys in config.json).

Validates:
1. All 24 keys previously absent from config.json now exist with canonical defaults.
2. Canonical defaults in config.json match the default literals in code (Store.get / DEFAULT_*).
3. config.json formatting is strictly valid JSON, 2-space indented, and sorted alphabetically at all levels.
4. Pre-existing keys and values in config.json remain unaltered (no regressions).
5. Divergent pre-existing values (bar.clock.click_action, launcher.clear_on_close, bar.telemetry.alert_threshold)
   are preserved as required by the non-destructive specification.
"""

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
CONFIG_PATH = ZENITH_DIR / "config.json"


class TestR11ConfigKeys(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.assertTrue(cls, CONFIG_PATH.exists(), "config/zenith/config.json must exist")
        cls.raw_json = CONFIG_PATH.read_text(encoding="utf-8")
        cls.cfg = json.loads(cls.raw_json)

    def _get_nested(self, path: str):
        curr = self.cfg
        for part in path.split("."):
            if not isinstance(curr, dict) or part not in curr:
                return None, False
            curr = curr[part]
        return curr, True

    def test_24_canonical_keys_exist_in_config(self):
        """All 24 keys identified in settings_gaps_round2 §3.1 must exist with canonical defaults."""
        expected_keys = {
            "bar.border_color_custom": "mauve",
            "bar.bluetooth.format": "name",
            "bar.caffeine.duration_min": 0,
            "bar.caffeine.icon_style": "cup",
            "bar.caffeine.notify": False,
            "bar.keyboard.aliases": "",
            "bar.keyboard.format": "short",
            "bar.recorder.audio": False,
            "bar.recorder.dir": "/tmp",
            "bar.recorder.fps": 0,
            "bar.recorder.mode": "fullscreen",
            "dock.pinned": [
                {"class": "brave-browser", "exec": "brave", "icon": "brave-browser", "name": "Navegador"},
                {"class": "footclient", "exec": "footclient", "icon": "foot", "name": "Foot Client"},
            ],
            "overlays.clipboard.max_items": 8,
            "overlays.clipboard.width": 400,
            "overlays.geometry.gap": 6,
            "overlays.geometry.margin_side": 12,
            "overlays.power.confirm_timeout_s": 5,
            "overlays.power.show_lock": True,
            "overlays.power.show_logout": True,
            "overlays.power.show_poweroff": True,
            "overlays.power.show_reboot": True,
            "overlays.power.show_suspend": True,
            "services.bluetoothSettings": "foot -e bluetoothctl",
            "services.networkSettings": "foot -e nmtui",
        }

        for key_path, expected_val in expected_keys.items():
            val, exists = self._get_nested(key_path)
            self.assertTrue(exists, f"Key '{key_path}' missing from config.json")
            self.assertEqual(
                val,
                expected_val,
                f"Key '{key_path}' default mismatch in config.json: expected {expected_val!r}, got {val!r}",
            )

    def test_keys_match_code_literals(self):
        """Defaults in config.json must match literals used by Store.get or constants in the Lua codebase."""
        # 1. bar.border_color_custom
        init_src = (ZENITH_DIR / "bar" / "init.luau").read_text(encoding="utf-8")
        self.assertIn('Store.get("bar.border_color_custom", "mauve")', init_src)

        # 2. bar.bluetooth.format
        bt_page = (ZENITH_DIR / "settings" / "pages" / "bluetooth.luau").read_text(encoding="utf-8")
        self.assertIn('"bar.bluetooth.format", "name"', bt_page)

        # 3, 4, 5. bar.caffeine
        caff_src = (ZENITH_DIR / "bar" / "caffeine.luau").read_text(encoding="utf-8")
        self.assertIn('Store.get("bar.caffeine.duration_min", 0)', caff_src)
        self.assertIn('Store.get("bar.caffeine.icon_style", "cup")', caff_src)
        self.assertIn('Store.get("bar.caffeine.notify", false)', caff_src)

        # 6, 7. bar.keyboard
        kb_src = (ZENITH_DIR / "bar" / "keyboard.luau").read_text(encoding="utf-8")
        self.assertIn('Store.get("bar.keyboard.aliases", "")', kb_src)
        self.assertIn('Store.get("bar.keyboard.format", default_format)', kb_src)

        # 8, 9, 10, 11. bar.recorder
        rec_src = (ZENITH_DIR / "bar" / "recorder.luau").read_text(encoding="utf-8")
        self.assertIn('Store.get("bar.recorder.audio", false)', rec_src)
        self.assertIn('Store.get("bar.recorder.dir", "/tmp")', rec_src)
        self.assertIn('Store.get("bar.recorder.fps", 0)', rec_src)
        self.assertIn('Store.get("bar.recorder.mode", "fullscreen")', rec_src)

        # 12. dock.pinned
        dock_src = (ZENITH_DIR / "overlays" / "Dock.luau").read_text(encoding="utf-8")
        self.assertIn('name = "Terminal", exec = "foot", class = "foot"', dock_src)
        self.assertIn('name = "Navegador", exec = "brave", class = "brave-browser"', dock_src)

        # 13, 14. overlays.clipboard
        clip_src = (ZENITH_DIR / "overlays" / "Clipboard.luau").read_text(encoding="utf-8")
        self.assertIn("DEFAULT_MAX_ITEMS = 8", clip_src)
        self.assertIn("DEFAULT_WIDTH = 400", clip_src)
        self.assertIn('Store.get("overlays.clipboard.max_items", DEFAULT_MAX_ITEMS)', clip_src)
        self.assertIn('Store.get("overlays.clipboard.width", DEFAULT_WIDTH)', clip_src)

        # 15, 16. overlays.geometry
        ovl_src = (ZENITH_DIR / "core" / "overlay.luau").read_text(encoding="utf-8")
        self.assertIn('Store.get("overlays.geometry.gap", 6)', ovl_src)
        self.assertIn('Store.get("overlays.geometry.margin_side", 12)', ovl_src)

        # 17-22. overlays.power
        power_src = (ZENITH_DIR / "overlays" / "Power.luau").read_text(encoding="utf-8")
        self.assertIn("overlays.power.confirm_timeout_s', 5", power_src)
        self.assertIn("overlays.power.show_' .. a.id, true", power_src)
        power_page = (ZENITH_DIR / "settings" / "pages" / "power.luau").read_text(encoding="utf-8")
        for action in ["lock", "suspend", "logout", "reboot", "poweroff"]:
            self.assertIn(f'"overlays.power.show_{action}", true', power_page)

        # 23, 24. services
        bt_ovl = (ZENITH_DIR / "overlays" / "Bluetooth.luau").read_text(encoding="utf-8")
        self.assertIn('Store.get("services.bluetoothSettings", "foot -e bluetoothctl")', bt_ovl)
        net_ovl = (ZENITH_DIR / "overlays" / "Network.luau").read_text(encoding="utf-8")
        self.assertIn('Store.get("services.networkSettings", "foot -e nmtui")', net_ovl)

    def test_alphabetical_sorting_and_indentation(self):
        """config.json must remain alphabetically sorted at all levels with 2-space indentation."""
        def check_sorted(node, path=""):
            if isinstance(node, dict):
                keys = list(node.keys())
                self.assertEqual(keys, sorted(keys), f"Keys at '{path}' are not sorted alphabetically: {keys}")
                for k, v in node.items():
                    check_sorted(v, f"{path}.{k}" if path else k)
            elif isinstance(node, list):
                for idx, item in enumerate(node):
                    check_sorted(item, f"{path}[{idx}]")

        check_sorted(self.cfg)

        # Ensure exact dump match (2 spaces, UTF-8 non-escaped, trailing newline)
        expected_json = json.dumps(self.cfg, indent=2, ensure_ascii=False) + "\n"
        self.assertEqual(self.raw_json, expected_json, "config.json formatting deviates from canonical 2-space JSON")

    def test_preexisting_values_unaltered(self):
        """Existing keys in config.json must not have had their values changed."""
        self.assertEqual(self.cfg["bar"]["clock"]["click_action"], "popup:toggle:Calendar")
        self.assertEqual(self.cfg["launcher"]["clear_on_close"], False)
        self.assertEqual(self.cfg["bar"]["telemetry"]["alert_threshold"], 90)
        self.assertEqual(self.cfg["appearance"]["palette"], "zenith")
        self.assertEqual(self.cfg["appearance"]["tone"], "auto")
        self.assertEqual(self.cfg["appearance"]["surface_style"], "matte_velvet")
        self.assertEqual(self.cfg["bar"]["position"], "top")


if __name__ == "__main__":
    unittest.main()
