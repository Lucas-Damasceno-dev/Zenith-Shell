#!/usr/bin/env python3
"""Automated anti-regression tests for settings system page grouping and sync feedback.

Validates:
1. Keys grouped by section (bar, appearance, dock, services, overlays, notifications, etc.)
   with readable labels, item counts, and alphabetical ordering.
2. New group container/header IDs strictly prefixed with `system_group_`.
3. Existing control IDs remain intact (btn_system_sync, system_override_row_, etc.).
4. Sync confirmation message via `ephemeral:settings.sync_msg` with Theme.success on
   success and Theme.error on failure.
5. Invalidation/clearing of sync message upon new user actions.
6. Elimination of literal `font_size = 14` in favor of `Theme.font.title`.
7. Zero hardcoded hex colors in system.luau.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SYSTEM_PAGE = ROOT / "config" / "zenith" / "settings" / "pages" / "system.luau"


class TestSystemPageGroups(unittest.TestCase):
    def setUp(self):
        self.assertTrue(SYSTEM_PAGE.exists(), f"{SYSTEM_PAGE} must exist")
        self.code = SYSTEM_PAGE.read_text(encoding="utf-8")

    def test_section_grouping_and_names(self):
        """Validates that keys are grouped by section with readable names and counts."""
        self.assertIn("SECTION_NAMES", self.code, "Must declare SECTION_NAMES mapping")
        for key in ["appearance", "bar", "dock", "launcher", "notifications", "overlays", "services"]:
            self.assertIn(f"{key} =", self.code, f"SECTION_NAMES missing mapping for '{key}'")

        self.assertIn("table.sort(group_names)", self.code, "Group names must be sorted alphabetically")
        self.assertIn('string.format("%s (%d)"', self.code, "Group headers must format readable title and count")

    def test_new_ids_use_system_group_prefix(self):
        """New IDs for groups must start with system_group_."""
        self.assertIn('"system_group_" .. sec', self.code, "Group container id must use 'system_group_' prefix")
        self.assertIn('"system_group_title_" .. sec', self.code, "Group title id must use 'system_group_' prefix")

    def test_existing_ids_preserved(self):
        """Existing control and row IDs must remain intact."""
        required_ids = [
            '"system_override_row_" ..',
            '"btn_system_reset_key_" ..',
            '"system_no_overrides"',
            '"btn_system_sync"',
            '"btn_system_discard_all"',
            '"system_profile_row_" ..',
            '"btn_profile_load_" ..',
            '"btn_profile_delete_" ..',
            '"system_profile_msg"',
            '"input_profile_name"',
            '"settings_page_system"',
            '"input_services_monitor"',
            '"input_services_network"',
            '"input_services_bluetooth"',
            '"input_services_weather_city"',
        ]
        for req_id in required_ids:
            self.assertIn(req_id, self.code, f"Existing control ID '{req_id}' must be preserved")

    def test_sync_confirmation_and_theme_tokens(self):
        """Sync feedback must read/write ephemeral:settings.sync_msg and use Theme.success / Theme.error."""
        self.assertIn('"ephemeral:settings.sync_msg"', self.code, "Must use ephemeral:settings.sync_msg")
        self.assertIn("system_sync_msg", self.code, "Must display message with id system_sync_msg")
        self.assertIn("Theme.success", self.code, "Must use Theme.success for successful sync")
        self.assertIn("Theme.error", self.code, "Must use Theme.error for sync failure")

        # Must clear sync_msg on other actions (discard all, reset key, profile actions)
        self.assertIn('Store.set("ephemeral:settings.sync_msg", "")', self.code, "Must clear sync_msg on subsequent actions")

    def test_font_size_14_tokenized_to_theme_font_title(self):
        """Literal font_size = 14 must be replaced by Theme.font.title."""
        pattern = re.compile(r"font_size\s*=\s*14(?![0-9])")
        matches = [m.group(0) for m in pattern.finditer(self.code)]
        self.assertEqual(len(matches), 0, f"Found hardcoded font_size = 14: {matches}")
        self.assertIn("Theme.font.title", self.code, "Must use Theme.font.title in place of 14")

    def test_no_hardcoded_hex_colors(self):
        """No hardcoded hex strings allowed in system.luau."""
        hex_pattern = re.compile(r'["\']#[0-9a-fA-F]{3,8}["\']')
        matches = hex_pattern.findall(self.code)
        self.assertEqual(matches, [], f"Found hardcoded hex values in system.luau: {matches}")

    def test_grouping_simulation(self):
        """Simulate grouping logic and verify correct section names and ordering."""
        section_names = {
            "appearance": "Aparência",
            "bar": "Barra",
            "dock": "Dock",
            "launcher": "Launcher",
            "notifications": "Notificações",
            "overlays": "Overlays",
            "services": "Serviços",
        }

        sample_keys = [
            "services.weatherCity",
            "bar.battery.enabled",
            "appearance.darkMode",
            "bar.clock.show_seconds",
            "overlays.calendar.week_starts_monday",
        ]

        groups = {}
        group_names = []
        for k in sorted(sample_keys):
            sec = k.split(".")[0]
            if sec not in groups:
                groups[sec] = []
                group_names.append(sec)
            groups[sec].append(k)

        group_names.sort()
        self.assertEqual(group_names, ["appearance", "bar", "overlays", "services"])
        self.assertEqual(len(groups["bar"]), 2)
        self.assertEqual(f"{section_names['bar']} ({len(groups['bar'])})", "Barra (2)")
        self.assertEqual(f"{section_names['appearance']} ({len(groups['appearance'])})", "Aparência (1)")

#!/usr/bin/env python3
"""Automated anti-regression tests for settings system page grouping and sync feedback.

Validates:
1. Keys grouped by section (bar, appearance, dock, services, overlays, notifications, etc.)
   with readable labels, item counts, and alphabetical ordering.
2. New group container/header IDs strictly prefixed with `system_group_`.
3. Existing control IDs remain intact (btn_system_sync, system_override_row_, etc.).
4. Sync confirmation message via `ephemeral:settings.sync_msg` with Theme.success on
   success and Theme.error on failure.
5. Invalidation/clearing of sync message upon new user actions.
6. Elimination of literal `font_size = 14` in favor of `Theme.font.title`.
7. Zero hardcoded hex colors in system.luau.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
SYSTEM_PAGE = ROOT / "config" / "zenith" / "settings" / "pages" / "system.luau"


class TestSystemPageGroups(unittest.TestCase):
    def setUp(self):
        self.assertTrue(SYSTEM_PAGE.exists(), f"{SYSTEM_PAGE} must exist")
        self.code = SYSTEM_PAGE.read_text(encoding="utf-8")

    def test_section_grouping_and_names(self):
        """Validates that keys are grouped by section with readable names and counts."""
        self.assertIn("SECTION_NAMES", self.code, "Must declare SECTION_NAMES mapping")
        for key in ["appearance", "bar", "dock", "launcher", "notifications", "overlays", "services"]:
            self.assertIn(f"{key} =", self.code, f"SECTION_NAMES missing mapping for '{key}'")

        self.assertIn("table.sort(group_names)", self.code, "Group names must be sorted alphabetically")
        self.assertIn('string.format("%s (%d)"', self.code, "Group headers must format readable title and count")

    def test_new_ids_use_system_group_prefix(self):
        """New IDs for groups must start with system_group_."""
        self.assertIn('"system_group_" .. sec', self.code, "Group container id must use 'system_group_' prefix")
        self.assertIn('"system_group_title_" .. sec', self.code, "Group title id must use 'system_group_' prefix")

    def test_existing_ids_preserved(self):
        """Existing control and row IDs must remain intact."""
        required_ids = [
            '"system_override_row_" ..',
            '"btn_system_reset_key_" ..',
            '"system_no_overrides"',
            '"btn_system_sync"',
            '"btn_system_discard_all"',
            '"system_profile_row_" ..',
            '"btn_profile_load_" ..',
            '"btn_profile_delete_" ..',
            '"system_profile_msg"',
            '"input_profile_name"',
            '"settings_page_system"',
            '"input_services_monitor"',
            '"input_services_network"',
            '"input_services_bluetooth"',
            '"input_services_weather_city"',
        ]
        for req_id in required_ids:
            self.assertIn(req_id, self.code, f"Existing control ID '{req_id}' must be preserved")

    def test_sync_confirmation_and_theme_tokens(self):
        """Sync feedback must read/write ephemeral:settings.sync_msg and use Theme.success / Theme.error."""
        self.assertIn('"ephemeral:settings.sync_msg"', self.code, "Must use ephemeral:settings.sync_msg")
        self.assertIn("system_sync_msg", self.code, "Must display message with id system_sync_msg")
        self.assertIn("Theme.success", self.code, "Must use Theme.success for successful sync")
        self.assertIn("Theme.error", self.code, "Must use Theme.error for sync failure")

        # Must clear sync_msg on other actions (discard all, reset key, profile actions)
        self.assertIn('Store.set("ephemeral:settings.sync_msg", "")', self.code, "Must clear sync_msg on subsequent actions")

    def test_font_size_14_tokenized_to_theme_font_title(self):
        """Literal font_size = 14 must be replaced by Theme.font.title."""
        pattern = re.compile(r"font_size\s*=\s*14(?![0-9])")
        matches = [m.group(0) for m in pattern.finditer(self.code)]
        self.assertEqual(len(matches), 0, f"Found hardcoded font_size = 14: {matches}")
        self.assertIn("Theme.font.title", self.code, "Must use Theme.font.title in place of 14")

    def test_no_hardcoded_hex_colors(self):
        """No hardcoded hex strings allowed in system.luau."""
        hex_pattern = re.compile(r'["\']#[0-9a-fA-F]{3,8}["\']')
        matches = hex_pattern.findall(self.code)
        self.assertEqual(matches, [], f"Found hardcoded hex values in system.luau: {matches}")

    def test_grouping_simulation(self):
        """Simulate grouping logic and verify correct section names and ordering."""
        section_names = {
            "appearance": "Aparência",
            "bar": "Barra",
            "dock": "Dock",
            "launcher": "Launcher",
            "notifications": "Notificações",
            "overlays": "Overlays",
            "services": "Serviços",
        }

        sample_keys = [
            "services.weatherCity",
            "bar.battery.enabled",
            "appearance.darkMode",
            "bar.clock.show_seconds",
            "overlays.calendar.week_starts_monday",
        ]

        groups = {}
        group_names = []
        for k in sorted(sample_keys):
            sec = k.split(".")[0]
            if sec not in groups:
                groups[sec] = []
                group_names.append(sec)
            groups[sec].append(k)

        group_names.sort()
        self.assertEqual(group_names, ["appearance", "bar", "overlays", "services"])
        self.assertEqual(len(groups["bar"]), 2)
        self.assertEqual(f"{section_names['bar']} ({len(groups['bar'])})", "Barra (2)")
        self.assertEqual(f"{section_names['appearance']} ({len(groups['appearance'])})", "Aparência (1)")


    def test_sync_failure_reaches_page(self):
        store = (ROOT / "config" / "zenith" / "core" / "store.luau").read_text(encoding="utf-8")
        self.assertIn("function Store.sync_to_config(): (boolean, string?)", store)
        self.assertIn("return false, tostring(err)", store)
        page = (ROOT / "config" / "zenith" / "settings" / "pages" / "system.luau").read_text(encoding="utf-8")
        self.assertIn("local ok, err = Store.sync_to_config()", page)


if __name__ == "__main__":
    unittest.main()

    unittest.main()
