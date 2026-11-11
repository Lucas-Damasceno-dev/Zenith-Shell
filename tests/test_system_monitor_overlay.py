#!/usr/bin/env python3
"""Automated anti-regression tests for SystemMonitor overlay (overlays/SystemMonitor.luau).

Validates:
1. config/zenith/overlays/SystemMonitor.luau exists.
2. SystemMonitor overlay uses Overlay.window with side = "right" and width = 360.
3. SystemMonitor overlay registers itself via Overlay.register("SystemMonitor", ...).
4. SystemMonitor overlay supports preview mode via Overlay.is_preview().
5. SystemMonitor overlay includes Overlay.meter for CPU, RAM, and Disk telemetry.
6. SystemMonitor overlay configures quick action terminal command with 'foot -e htop' (no kitty).
7. Absence of hardcoded font sizes (font_size = <digits>) and hex colors (#[0-9a-fA-F]{6}).
8. SystemMonitor overlay handles Escape / Esc shortcut via Keys.on("systemmonitor", ...).
9. SystemMonitor overlay includes clean header via Overlay.title with 'Monitor do Sistema'.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestSystemMonitorOverlay(unittest.TestCase):
    def setUp(self):
        self.sysmon_overlay_path = ZENITH_DIR / "overlays" / "SystemMonitor.luau"
        self.assertTrue(
            self.sysmon_overlay_path.exists(),
            "config/zenith/overlays/SystemMonitor.luau must exist",
        )
        self.overlay_text = self.sysmon_overlay_path.read_text(encoding="utf-8")

    def test_file_exists(self):
        """SystemMonitor overlay file must exist in config/zenith/overlays/."""
        self.assertTrue(self.sysmon_overlay_path.is_file())

    def test_uses_overlay_window(self):
        """SystemMonitor overlay must return and use Overlay.window with side = 'right' and width = 360."""
        self.assertIn("Overlay.window(", self.overlay_text)
        self.assertIn('side = "right"', self.overlay_text)
        self.assertIn("width = 360", self.overlay_text)

    def test_overlay_registration_and_preview(self):
        """SystemMonitor overlay must register itself via Overlay.register('SystemMonitor', ...) and support preview mode."""
        self.assertIn('Overlay.register("SystemMonitor",', self.overlay_text)
        self.assertIn("Overlay.is_preview()", self.overlay_text)

    def test_meters_for_cpu_ram_and_disk(self):
        """SystemMonitor overlay must render Overlay.meter for CPU, RAM, and Disk with width 320."""
        self.assertIn("Overlay.meter(", self.overlay_text)
        self.assertIn("Processador (CPU)", self.overlay_text)
        self.assertIn("Memória RAM", self.overlay_text)
        self.assertIn("Armazenamento (/)", self.overlay_text)

        # Ensure all 3 meters are rendered with width 320
        meter_matches = re.findall(r"Overlay\.meter\([^)]+\)", self.overlay_text)
        self.assertGreaterEqual(
            len(meter_matches),
            3,
            f"Expected at least 3 Overlay.meter calls, found: {meter_matches}",
        )
        for m in meter_matches:
            self.assertIn("320", m, f"Overlay.meter call should specify width 320: {m}")

    def test_terminal_htop_action(self):
        """SystemMonitor overlay must call foot -e htop and must not reference kitty."""
        self.assertIn("foot -e htop", self.overlay_text)
        self.assertNotIn("kitty", self.overlay_text.lower())
        self.assertIn("sysmon_htop", self.overlay_text)
        self.assertIn("Abrir Monitor Completo (htop)", self.overlay_text)

    def test_no_hardcoded_font_sizes_or_hex_colors(self):
        """Overlay must not contain literal font_size = <digits> or hardcoded hex colors #rrggbb."""
        font_size_matches = re.findall(r"font_size\s*=\s*\d+", self.overlay_text)
        self.assertEqual(
            font_size_matches,
            [],
            f"overlays/SystemMonitor.luau must not contain literal font_size = <digits>: {font_size_matches}",
        )

        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", self.overlay_text)
        self.assertEqual(
            hex_matches,
            [],
            f"overlays/SystemMonitor.luau must not contain hardcoded hex colors: {hex_matches}",
        )

    def test_keyboard_escape_shortcut(self):
        """SystemMonitor overlay must handle Escape / Esc key to close overlay."""
        self.assertIn('Keys.on("systemmonitor"', self.overlay_text)
        self.assertIn("Escape", self.overlay_text)
        self.assertIn("Esc", self.overlay_text)
        self.assertIn('"close"', self.overlay_text)

    def test_strict_mode_and_imports(self):
        """SystemMonitor overlay must begin with --!strict and import required modules."""
        self.assertTrue(
            self.overlay_text.startswith("--!strict"),
            "SystemMonitor.luau must begin with --!strict",
        )
        self.assertIn('Zenith.import("core/theme")', self.overlay_text)
        self.assertIn('Zenith.import("core/overlay")', self.overlay_text)
        self.assertIn('Zenith.import("core/store")', self.overlay_text)
        self.assertIn('Zenith.import("core/keys")', self.overlay_text)
        self.assertIn('Zenith.import("bar/common")', self.overlay_text)

    def test_header_title_and_subtitle(self):
        """SystemMonitor overlay must configure Overlay.title with 'Monitor do Sistema' and 'Telemetria de hardware'."""
        self.assertIn("Overlay.title(", self.overlay_text)
        self.assertIn("Monitor do Sistema", self.overlay_text)
        self.assertIn("Telemetria de hardware", self.overlay_text)

    def test_telemetry_sources_handled(self):
        """SystemMonitor overlay must handle SystemMonitor service, Cpu fallback, Memory, and Disk."""
        self.assertIn('Common.service("SystemMonitor")', self.overlay_text)
        self.assertIn('Common.service("Cpu")', self.overlay_text)
        self.assertIn('Common.service("Memory")', self.overlay_text)
        self.assertIn('Common.service("Disk"', self.overlay_text)


if __name__ == "__main__":
    unittest.main()
