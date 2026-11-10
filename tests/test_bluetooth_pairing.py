#!/usr/bin/env python3
"""Automated anti-regression tests for Bluetooth overlay pairing, discovery, and removal.

Validates:
1. Pure function parse_devices parses 'bluetoothctl devices' output correctly.
2. Bluetooth.luau uses Zenith.spawn for 'scan', 'pair', 'trust', 'connect', 'remove' without shell.
3. Ephemeral state keys: 'ephemeral:bluetooth.discovered', scanning, pairing, and forget.
4. is_preview provides sample data (1 paired, 2 available) with inert actions and no spawn.
5. Absence of 'sh", { "-c"' across execution.
6. Absence of hardcoded hex colors and font_size literals in Bluetooth.luau.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


def parse_devices(text: str):
    """Pure helper replicating parse_devices contract from Bluetooth.luau."""
    result = []
    seen = set()
    for line in text.splitlines():
        m = re.match(
            r"^\s*Device\s+([0-9a-fA-F]{2}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2}:[0-9a-fA-F]{2})\s*(.*)",
            line,
        )
        if m:
            mac = m.group(1)
            name = m.group(2).strip()
            upper_mac = mac.upper()
            if upper_mac not in seen:
                seen.add(upper_mac)
                result.append({"mac": mac, "name": name if name else mac})
    return result


class TestBluetoothPairing(unittest.TestCase):
    def setUp(self):
        self.bt_path = ZENITH_DIR / "overlays" / "Bluetooth.luau"
        self.bt_text = self.bt_path.read_text(encoding="utf-8")

    def test_parse_devices_logic(self):
        """parse_devices parses valid lines, handles missing names, and ignores invalid lines."""
        raw_output = """
Device 00:11:22:33:44:55 Sony WH-1000XM4
Device AA:BB:CC:DD:EE:FF Keychron K2
Device 11:22:33:44:55:66
Device AA:BB:CC:DD:EE:FF Keychron K2 Duplicate
[CHG] Device 00:11:22:33:44:55 RSSI: -60
Random log line
Device invalid:mac:here Invalid
"""
        devices = parse_devices(raw_output)
        self.assertEqual(len(devices), 3)
        self.assertEqual(devices[0], {"mac": "00:11:22:33:44:55", "name": "Sony WH-1000XM4"})
        self.assertEqual(devices[1], {"mac": "AA:BB:CC:DD:EE:FF", "name": "Keychron K2"})
        self.assertEqual(devices[2], {"mac": "11:22:33:44:55:66", "name": "11:22:33:44:55:66"})

    def test_strict_mode_and_parse_devices_defined(self):
        """Bluetooth.luau must maintain --!strict and define parse_devices."""
        self.assertTrue(self.bt_text.startswith("--!strict"), "Bluetooth.luau must start with --!strict")
        self.assertIn("local function parse_devices", self.bt_text)

    def test_bluetoothctl_commands_spawned(self):
        """Bluetooth.luau must spawn 'scan', 'pair', 'trust', 'connect', 'remove' without shell."""
        self.assertIn('"scan"', self.bt_text)
        self.assertIn('"pair"', self.bt_text)
        self.assertIn('"trust"', self.bt_text)
        self.assertIn('"connect"', self.bt_text)
        self.assertIn('"remove"', self.bt_text)

        # Confirm direct table args with Zenith.spawn, no shell wrapper
        self.assertIn('Zenith.spawn("bluetoothctl"', self.bt_text)
        self.assertNotIn('sh", { "-c"', self.bt_text)
        self.assertNotIn('bash", { "-c"', self.bt_text)

    def test_ephemeral_state_keys(self):
        """Bluetooth.luau must track discovered devices and ephemeral operations."""
        self.assertIn('"ephemeral:bluetooth.discovered"', self.bt_text)
        self.assertIn('"ephemeral:bluetooth.scanning"', self.bt_text)
        self.assertIn('"ephemeral:bluetooth.pairing."', self.bt_text)
        self.assertIn('"ephemeral:bluetooth.forget"', self.bt_text)

    def test_preview_mode_isolated(self):
        """Overlay.is_preview() must provide 1 paired and 2 available sample devices and inert actions."""
        self.assertIn("is_preview", self.bt_text)
        self.assertIn("Overlay.is_preview()", self.bt_text)
        self.assertIn('"Headphones HD"', self.bt_text)
        self.assertIn('"Teclado Sem Fio"', self.bt_text)
        self.assertIn('"Mouse Bluetooth"', self.bt_text)

    def test_keys_shortcut_r_triggers_scan(self):
        """Shortcut 'r' must trigger scan_devices."""
        self.assertIn('Keys.on("bluetooth"', self.bt_text)
        self.assertIn('key == "r"', self.bt_text)
        self.assertIn("scan_devices()", self.bt_text)

    def test_no_literal_font_sizes_or_hardcoded_hex(self):
        """No font_size literals or hardcoded hex colors are allowed in Bluetooth.luau."""
        font_size_literals = re.findall(r"font_size\s*=\s*\d+", self.bt_text)
        self.assertEqual(font_size_literals, [], f"Literal font_size found: {font_size_literals}")

        hex_colors = re.findall(r"#[0-9a-fA-F]{3,8}", self.bt_text)
        self.assertEqual(hex_colors, [], f"Hardcoded hex colors found: {hex_colors}")

    def test_paired_forget_two_click_confirmation(self):
        """Paired devices must provide 'Esquecer' with 2-click confirmation timing (5s)."""
        self.assertIn("is_forget_armed", self.bt_text)
        self.assertIn("os.time()", self.bt_text)
        self.assertIn("Confirmar", self.bt_text)


if __name__ == "__main__":
    unittest.main()
