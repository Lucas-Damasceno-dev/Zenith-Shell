#!/usr/bin/env python3
"""Automated verification suite for settings sweep:
1. System page sync feedback with ephemeral:system.sync_result and temporary display.
2. System page profile export to ~/Downloads/zenith-profile-<name>.json via cp.
3. System page profile import from .json file into profiles directory.
4. Clipboard overlay search on_submit copying first item and closing overlay.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
SYSTEM_PAGE = ZENITH_DIR / "settings" / "pages" / "system.luau"
CLIPBOARD_PAGE = ZENITH_DIR / "overlays" / "Clipboard.luau"


class TestSettingsSweep(unittest.TestCase):
    def setUp(self):
        self.assertTrue(SYSTEM_PAGE.exists(), f"{SYSTEM_PAGE} must exist")
        self.assertTrue(CLIPBOARD_PAGE.exists(), f"{CLIPBOARD_PAGE} must exist")
        self.system_code = SYSTEM_PAGE.read_text(encoding="utf-8")
        self.clipboard_code = CLIPBOARD_PAGE.read_text(encoding="utf-8")

    def test_system_page_required_tokens(self):
        """Validates requirement 6: system.luau contains sync_result, Downloads, zenith-profile-, .json."""
        self.assertIn("sync_result", self.system_code, "system.luau must contain 'sync_result'")
        self.assertIn("Downloads", self.system_code, "system.luau must contain 'Downloads'")
        self.assertIn("zenith-profile-", self.system_code, "system.luau must contain 'zenith-profile-'")
        self.assertIn(".json", self.system_code, "system.luau must contain '.json'")

    def test_system_page_sync_feedback(self):
        """Validates requirement 1: sync feedback, ephemeral:system.sync_result, Zenith.delay."""
        self.assertIn("ephemeral:system.sync_result", self.system_code, "Must use ephemeral:system.sync_result")
        self.assertIn("Zenith.delay", self.system_code, "Must use Zenith.delay to clear sync feedback")
        self.assertIn("Theme.success", self.system_code, "Must use Theme.success on successful sync")
        self.assertIn("Theme.error", self.system_code, "Must use Theme.error on sync failure")
        self.assertIn("Store.sync_to_config()", self.system_code, "Must call Store.sync_to_config()")

    def test_system_page_profile_export_and_import(self):
        """Validates requirements 2 and 3: export and import controls."""
        self.assertIn("btn_profile_export_", self.system_code, "Must include export button for each profile")
        self.assertIn("btn_profile_import", self.system_code, "Must include import button")
        self.assertIn("input_profile_import_path", self.system_code, "Must include text field for import path")
        self.assertIn("Zenith.spawn", self.system_code, "Must use Zenith.spawn for copying profiles")

    def test_clipboard_search_on_submit(self):
        """Validates requirement 4 & 6: Overlay.search passes a function as 4th argument."""
        pattern = re.compile(r'Overlay\.search\s*\(\s*["\'][^"\']+["\']\s*,\s*[^,]+\s*,\s*["\'][^"\']+["\']\s*,\s*function\b')
        self.assertTrue(pattern.search(self.clipboard_code), "Clipboard.luau must pass a function as 4th argument to Overlay.search")
        self.assertIn("Zenith.close()", self.clipboard_code, "Clipboard on_submit must close overlay via Zenith.close()")
        self.assertIn("clipboard:copy:", self.clipboard_code, "Clipboard on_submit must invoke clipboard:copy:")

    def test_system_page_clean_tokens(self):
        """Validates strict adherence to typography tokens and no raw hex colors."""
        font_pattern = re.compile(r"font_size\s*=\s*\d+")
        self.assertEqual(font_pattern.findall(self.system_code), [], "No literal font_size numbers allowed in system.luau")
        radius_pattern = re.compile(r"border_radius\s*=\s*\d+")
        self.assertEqual(radius_pattern.findall(self.system_code), [], "No literal border_radius numbers allowed in system.luau")
        hex_pattern = re.compile(r'["\']#[0-9a-fA-F]{3,8}["\']')
        self.assertEqual(hex_pattern.findall(self.system_code), [], "No hardcoded hex colors allowed in system.luau")


if __name__ == "__main__":
    unittest.main()
