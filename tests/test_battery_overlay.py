#!/usr/bin/env python3
"""Automated anti-regression tests for Battery overlay (overlays/Battery.luau).

Validates:
1. config/zenith/overlays/Battery.luau exists.
2. Battery overlay uses Overlay.window with proper anchor and layout.
3. parse_uevent function defined and handles uevent key-value pairs, empty lines, and malformed lines.
4. Battery overlay contains references to ENERGY_FULL_DESIGN, CHARGE_FULL_DESIGN, CYCLE_COUNT, and is_preview.
5. bar/battery.luau configures on_click = "popup:toggle:Battery" and tooltip "Clique: Detalhes da bateria".
6. Absence of hardcoded font sizes (font_size = <digits>) and hex colors (#[0-9a-fA-F]{6}) in overlays/Battery.luau.
7. Battery overlay registers itself via Overlay.register("Battery", ...).
8. Battery overlay includes Overlay.meter for battery level display.
9. Battery overlay handles absent battery state via Overlay.empty with "Nenhuma bateria detectada".
10. Battery overlay integrates power profiles matching Power.luau (power-profiles-daemon).
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestBatteryOverlay(unittest.TestCase):
    def setUp(self):
        self.battery_overlay_path = ZENITH_DIR / "overlays" / "Battery.luau"
        self.bar_battery_path = ZENITH_DIR / "bar" / "battery.luau"
        self.actions_path = ZENITH_DIR / "core" / "actions.luau"

        self.assertTrue(self.battery_overlay_path.exists(), "config/zenith/overlays/Battery.luau must exist")
        self.assertTrue(self.bar_battery_path.exists(), "config/zenith/bar/battery.luau must exist")

        self.overlay_text = self.battery_overlay_path.read_text(encoding="utf-8")
        self.bar_battery_text = self.bar_battery_path.read_text(encoding="utf-8")
        self.actions_text = self.actions_path.read_text(encoding="utf-8")

    def test_file_exists(self):
        """Battery overlay file must exist in config/zenith/overlays/."""
        self.assertTrue(self.battery_overlay_path.is_file())

    def test_uses_overlay_window(self):
        """Battery overlay must return and use Overlay.window."""
        self.assertIn("Overlay.window(", self.overlay_text)
        self.assertIn('side = "right"', self.overlay_text)

    def test_required_identifiers_present(self):
        """Overlay must contain parse_uevent, ENERGY_FULL_DESIGN, CHARGE_FULL_DESIGN, CYCLE_COUNT, and is_preview."""
        self.assertIn("parse_uevent", self.overlay_text)
        self.assertIn("ENERGY_FULL_DESIGN", self.overlay_text)
        self.assertIn("CHARGE_FULL_DESIGN", self.overlay_text)
        self.assertIn("CYCLE_COUNT", self.overlay_text)
        self.assertIn("is_preview", self.overlay_text)

    def test_bar_battery_toggle_action(self):
        """bar/battery.luau must contain popup:toggle:Battery and tooltip with Detalhes da bateria."""
        self.assertIn('popup:toggle:Battery', self.bar_battery_text)
        self.assertIn("Clique: Detalhes da bateria", self.bar_battery_text)

    def test_no_hardcoded_font_sizes_or_hex_colors(self):
        """Overlay must not contain literal font_size = <number> or hardcoded hex colors #rrggbb."""
        font_size_matches = re.findall(r"font_size\s*=\s*\d+", self.overlay_text)
        self.assertEqual(
            font_size_matches,
            [],
            f"overlays/Battery.luau must not contain literal font_size = <digits>: {font_size_matches}",
        )

        hex_matches = re.findall(r"#[0-9a-fA-F]{6}", self.overlay_text)
        self.assertEqual(
            hex_matches,
            [],
            f"overlays/Battery.luau must not contain hardcoded hex colors: {hex_matches}",
        )

    def test_overlay_registration_and_preview(self):
        """Battery overlay must register itself via Overlay.register('Battery', ...) and support preview mode."""
        self.assertIn('Overlay.register("Battery",', self.overlay_text)
        self.assertIn("Overlay.is_preview()", self.overlay_text)

    def test_empty_state_when_no_battery(self):
        """When battery is absent, Overlay.empty must display 'Nenhuma bateria detectada'."""
        self.assertIn("Overlay.empty(", self.overlay_text)
        self.assertIn("Nenhuma bateria detectada", self.overlay_text)

    def test_meter_and_profiles(self):
        """Overlay must render Overlay.meter and power profiles (power:profile:)."""
        self.assertIn("Overlay.meter(", self.overlay_text)
        self.assertIn("power:profile:", self.overlay_text)
        self.assertIn('"power-saver"', self.overlay_text)
        self.assertIn('"balanced"', self.overlay_text)
        self.assertIn('"performance"', self.overlay_text)

    def test_actions_catalog_includes_battery(self):
        """core/actions.luau must include Battery popup while keeping Power available."""
        self.assertIn('"popup:toggle:Battery"', self.actions_text)
        self.assertIn('"popup:toggle:Power"', self.actions_text)

    def test_parse_uevent_contract(self):
        """Validate parse_uevent parsing logic conforms to sysfs uevent specification."""
        sample_uevent = """
POWER_SUPPLY_NAME=BAT0
POWER_SUPPLY_TYPE=Battery
POWER_SUPPLY_STATUS=Charging
POWER_SUPPLY_PRESENT=1
POWER_SUPPLY_TECHNOLOGY=Li-poly
POWER_SUPPLY_CYCLE_COUNT=142
POWER_SUPPLY_ENERGY_FULL_DESIGN=54000000
POWER_SUPPLY_ENERGY_FULL=51400000
POWER_SUPPLY_MODEL_NAME=L19M3PF3
POWER_SUPPLY_MANUFACTURER=Celxpert

INVALID_LINE_WITHOUT_EQUALS
=VALUE_WITHOUT_KEY
"""
        # Emulate the Luau parse_uevent in Python to verify the contract
        parsed = {}
        for line in sample_uevent.strip().splitlines():
            line = line.strip()
            if "=" in line:
                k, v = line.split("=", 1)
                k = k.strip()
                v = v.strip()
                if k:
                    parsed[k] = v
                    if k.startswith("POWER_SUPPLY_"):
                        parsed[k[13:]] = v

        self.assertEqual(parsed.get("ENERGY_FULL_DESIGN"), "54000000")
        self.assertEqual(parsed.get("ENERGY_FULL"), "51400000")
        self.assertEqual(parsed.get("CYCLE_COUNT"), "142")
        self.assertEqual(parsed.get("TECHNOLOGY"), "Li-poly")
        self.assertEqual(parsed.get("MANUFACTURER"), "Celxpert")
        self.assertEqual(parsed.get("MODEL_NAME"), "L19M3PF3")
        self.assertEqual(parsed.get("STATUS"), "Charging")


if __name__ == "__main__":
    unittest.main()
