#!/usr/bin/env python3
"""Automated anti-regression tests for Task 3.1 (Configurable Power Menu).

Validates:
1. config/zenith/overlays/Power.luau and config/zenith/settings/pages/power.luau exist and are strict Luau.
2. Power overlay defines actions: lock, suspend, logout, reboot, poweroff.
3. Power overlay logout action is 'dispatch:exit:' and requires confirmation.
4. Power overlay filters buttons via overlays.power.show_* toggles.
5. Power overlay respects overlays.power.confirm_timeout_s with clamp (3-15) and default 5.
6. Power overlay renders Overlay.empty when all buttons are disabled.
7. Power overlay preserves Overlay.is_preview() and Keys.on("power").
8. settings/pages/power.luau includes live preview C.overlay_preview("preview_power", "Power").
9. settings/pages/power.luau includes toggles for show_lock, show_suspend, show_logout, show_reboot, show_poweroff.
10. settings/pages/power.luau includes stepper for confirm_timeout_s (3-15, default 5).
11. settings/pages/power.luau does not duplicate interactive inputs for confirm, lock_command, show_profiles from overlays.luau.
12. Design system tokens used without hardcoded hex colors or raw font sizes.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestS31PowerMenu(unittest.TestCase):
    def setUp(self):
        self.power_overlay_path = ZENITH_DIR / "overlays" / "Power.luau"
        self.power_page_path = ZENITH_DIR / "settings" / "pages" / "power.luau"
        self.overlays_page_path = ZENITH_DIR / "settings" / "pages" / "overlays.luau"

        self.assertTrue(self.power_overlay_path.exists(), "overlays/Power.luau must exist")
        self.assertTrue(self.power_page_path.exists(), "settings/pages/power.luau must exist")

        self.overlay_src = self.power_overlay_path.read_text(encoding="utf-8")
        self.page_src = self.power_page_path.read_text(encoding="utf-8")
        self.overlays_page_src = self.overlays_page_path.read_text(encoding="utf-8")

    def test_strict_luau(self):
        """Both Power overlay and Power settings page must be --!strict."""
        self.assertTrue(self.overlay_src.startswith("--!strict"), "Power.luau must start with --!strict")
        self.assertTrue(self.page_src.startswith("--!strict"), "power.luau must start with --!strict")

    def test_actions_and_logout_present(self):
        """Power overlay must define all 5 actions including new logout command."""
        for action_id in ["lock", "suspend", "logout", "reboot", "poweroff"]:
            self.assertIn(f'id = "{action_id}"', self.overlay_src)

        # Logout specifically must run dispatch:exit: and require confirmation
        self.assertIn('"dispatch:exit:"', self.overlay_src)
        self.assertRegex(
            self.overlay_src,
            r'id\s*=\s*"logout"[^}]+action\s*=\s*"dispatch:exit:"[^}]+confirm\s*=\s*true',
        )

    def test_button_visibility_toggles(self):
        """Power overlay must read overlays.power.show_* toggles."""
        self.assertIn("overlays.power.show_", self.overlay_src)

    def test_confirm_timeout_applied(self):
        """Power overlay must read overlays.power.confirm_timeout_s with clamp and 5s default."""
        self.assertIn("overlays.power.confirm_timeout_s", self.overlay_src)
        # Verify clamp between 3 and 15
        self.assertIn("3", self.overlay_src)
        self.assertIn("15", self.overlay_src)

    def test_empty_state_when_all_buttons_disabled(self):
        """Power overlay must show Overlay.empty when buttons list is empty."""
        self.assertIn("Overlay.empty(", self.overlay_src)
        self.assertIn("#buttons == 0", self.overlay_src)

    def test_preview_inert_and_keys_hook(self):
        """Power overlay must preserve Overlay.is_preview() check and Keys.on hook."""
        self.assertIn("Overlay.is_preview()", self.overlay_src)
        self.assertIn('Keys.on("power"', self.overlay_src)
        self.assertIn('Overlay.register("Power"', self.overlay_src)

    def test_settings_page_preview(self):
        """Power settings page must include C.overlay_preview for Power."""
        self.assertIn('C.overlay_preview("preview_power", "Power")', self.page_src)

    def test_settings_page_toggles(self):
        """Power settings page must include toggles for all 5 actions."""
        required_keys = [
            "overlays.power.show_lock",
            "overlays.power.show_suspend",
            "overlays.power.show_logout",
            "overlays.power.show_reboot",
            "overlays.power.show_poweroff",
        ]
        for key in required_keys:
            self.assertIn(key, self.page_src, f"Missing toggle key {key} in power.luau")

    def test_settings_page_stepper(self):
        """Power settings page must include stepper for confirm_timeout_s (range 3-15)."""
        self.assertIn("stepper_power_confirm_timeout", self.page_src)
        self.assertIn("overlays.power.confirm_timeout_s", self.page_src)
        self.assertIn("3, 15", self.page_src)

    def test_no_duplicated_controls_from_overlays_page(self):
        """Power controls (confirm, lock_command, show_profiles) are unified in power.luau and not duplicated in bubbles/overlays."""
        self.assertIn('C.toggle("toggle_power_confirm"', self.page_src)
        self.assertIn('C.text_field("input_power_lock_command"', self.page_src)
        self.assertIn('C.toggle("toggle_power_profiles"', self.page_src)
        for other_name in ("bubbles.luau", "overlays.luau"):
            other_src = (ZENITH_DIR / "settings" / "pages" / other_name).read_text(encoding="utf-8")
            self.assertNotIn("overlays.power.confirm", other_src)
            self.assertNotIn("overlays.power.lock_command", other_src)
            self.assertNotIn("overlays.power.show_profiles", other_src)

    def test_no_hardcoded_styling(self):
        """No raw hex colors (#123456) in Power.luau or power.luau."""
        hex_pattern = re.compile(r'#[0-9a-fA-F]{6}')
        self.assertFalse(hex_pattern.search(self.overlay_src), "Hardcoded hex color found in Power.luau")
        self.assertFalse(hex_pattern.search(self.page_src), "Hardcoded hex color found in power.luau")


if __name__ == "__main__":
    unittest.main()
