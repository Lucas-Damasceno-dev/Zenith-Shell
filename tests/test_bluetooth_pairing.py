#!/usr/bin/env python3
"""Automated anti-regression tests for Bluetooth overlay pairing, discovery, and removal.

Validates:
1. Varredura/pareamento/remoção pelo BlueZ D-Bus nativo (Services.BluetoothScan/Pair/Remove);
   o parser Rust de Device1 é testado em crates/zenith-services (test_discovered_from_device1_props).
2. Nenhum Zenith.spawn("bluetoothctl") no overlay.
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


class TestBluetoothPairing(unittest.TestCase):
    def setUp(self):
        self.bt_path = ZENITH_DIR / "overlays" / "Bluetooth.luau"
        self.bt_text = self.bt_path.read_text(encoding="utf-8")

    def test_strict_mode_and_no_text_parser(self):
        """Bluetooth.luau mantém --!strict; a lista vem estruturada do engine (sem parse de bluetoothctl)."""
        self.assertTrue(self.bt_text.startswith("--!strict"), "Bluetooth.luau must start with --!strict")
        self.assertNotIn("local function parse_devices", self.bt_text)

    def test_native_bluez_actions(self):
        """Varredura, pareamento e remoção vão pelos serviços nativos, nunca por bluetoothctl/shell."""
        self.assertIn('Common.service("BluetoothScan"', self.bt_text)
        self.assertIn('Common.service("BluetoothPair", mac)', self.bt_text)
        self.assertIn('Common.service("BluetoothRemove", mac)', self.bt_text)
        self.assertNotIn('Zenith.spawn("bluetoothctl"', self.bt_text)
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
