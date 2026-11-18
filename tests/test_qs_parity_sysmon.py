#!/usr/bin/env python3
"""Automated anti-regression tests for Quickshell Parity: Battery, System Monitor & USB (AREA=sysmon).

Validates parity of Zenith overlays with Quickshell equivalents:
1. Battery.luau (QS BatteryPopup.qml + BatteryStatsService.qml + battery_info.sh):
   - Battery level meter and status subtitle (charging, discharging, time remaining).
   - 6 detailed metrics: Health % (Wh capacity), Cycle count, Consumption (Watts), Voltage (Volts), Tech, Model.
   - Power profiles daemon integration (power-saver, balanced, performance) via power:profile:<id>.
   - Absent battery empty state ("Nenhuma bateria detectada").
   - Escape / Esc shortcut handling via Keys.on("battery", ...).
   - Preview mode isolation (Overlay.is_preview()) with realistic values.
2. SystemMonitor.luau (QS SystemMonitorPopup.qml + SystemMetricsService.qml + system_monitor_*.sh):
   - Header with icon, title "Monitor do Sistema", and htop terminal action (foot -e htop).
   - Tab navigation (overview / processes / services) with Tab/Backtab cycle and Escape dismiss.
   - Thermal alert banner when temp >= 80°C with emergency cooling action.
   - Sparkline history arrays for CPU and RAM stored in ephemeral:sysmon.*_hist.
   - Full hardware metrics with width 320: CPU (usage + cores), RAM, Swap, Disk (/), GPU.
   - Top processes tab with CPU/MEM sort toggle, PID/name/CPU%/MEM% columns.
   - Process kill confirmation in 2 clicks (SIGTERM -15, SIGKILL -9, Cancel).
   - Systemd user services tab with active/sub state and restart/stop actions.
3. USB.luau (QS USBPopup.qml + USBService.qml):
   - Header with title, subtitle, refresh button, and Eject All action.
   - Storage capacity mini usage bar (4px) for mounted media.
   - Open in file manager (xdg-open), mount, unmount, and eject actions.
   - Strict device path regex validation (^/dev/[%w%-_]+$).
   - Empty state ("Nenhum dispositivo USB detectado") and Escape key handling.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestQSParitySysmon(unittest.TestCase):
    def setUp(self):
        self.battery_path = ZENITH_DIR / "overlays" / "Battery.luau"
        self.sysmon_path = ZENITH_DIR / "overlays" / "SystemMonitor.luau"
        self.usb_path = ZENITH_DIR / "overlays" / "USB.luau"

        self.assertTrue(self.battery_path.exists(), "Battery.luau must exist")
        self.assertTrue(self.sysmon_path.exists(), "SystemMonitor.luau must exist")
        self.assertTrue(self.usb_path.exists(), "USB.luau must exist")

        self.battery_src = self.battery_path.read_text(encoding="utf-8")
        self.sysmon_src = self.sysmon_path.read_text(encoding="utf-8")
        self.usb_src = self.usb_path.read_text(encoding="utf-8")

    def test_strict_mode_and_imports(self):
        """All three overlays must begin with --!strict and import core modules."""
        for name, src in [("Battery", self.battery_src), ("SystemMonitor", self.sysmon_src), ("USB", self.usb_src)]:
            self.assertTrue(src.startswith("--!strict"), f"{name}.luau must start with --!strict")
            self.assertIn('Zenith.import("core/theme")', src, f"{name}.luau must import core/theme")
            self.assertIn('Zenith.import("core/overlay")', src, f"{name}.luau must import core/overlay")
            self.assertIn('Zenith.import("core/store")', src, f"{name}.luau must import core/store")
            self.assertIn('Zenith.import("core/keys")', src, f"{name}.luau must import core/keys")

    def test_battery_parity(self):
        """Battery.luau must meet full Quickshell BatteryPopup parity."""
        src = self.battery_src

        # Overlay window and registration
        self.assertIn("Overlay.window(", src)
        self.assertIn('side = "right"', src)
        self.assertIn("width = 360", src)
        self.assertIn('Overlay.register("Battery",', src)
        self.assertIn("Overlay.is_preview()", src)

        # Level meter and status
        self.assertIn("Overlay.meter(", src)
        self.assertIn("parse_uevent", src)

        # 6 Details metrics
        self.assertIn("battery_detail_health", src)
        self.assertIn("battery_detail_cycles", src)
        self.assertIn("battery_detail_power", src)
        self.assertIn("battery_detail_voltage", src)
        self.assertIn("battery_detail_tech", src)
        self.assertIn("battery_detail_model", src)

        # Power profiles
        self.assertIn("battery_profile_", src)
        self.assertIn('"power-saver"', src)
        self.assertIn('"balanced"', src)
        self.assertIn('"performance"', src)
        self.assertIn('"power:profile:"', src)

        # Absent state & Keyboard
        self.assertIn("Nenhuma bateria detectada", src)
        self.assertIn('Keys.on("battery"', src)
        self.assertIn('"Escape"', src)
        self.assertIn('"close"', src)

    def test_system_monitor_tabs_and_navigation(self):
        """SystemMonitor.luau must support tab navigation, cycling and Escape shortcut."""
        src = self.sysmon_src

        # Tab IDs
        self.assertIn('"overview"', src)
        self.assertIn('"processes"', src)
        self.assertIn('"services"', src)

        # Tab switching via Store
        self.assertIn('"ephemeral:sysmon.tab"', src)
        self.assertIn("sysmon_tab_", src)

        # Keyboard shortcuts
        self.assertIn('Keys.on("systemmonitor"', src)
        self.assertIn('"Escape"', src)
        self.assertIn('"close"', src)
        self.assertIn('"Tab"', src)
        self.assertIn('"Backtab"', src)

    def test_system_monitor_hardware_overview_and_sparklines(self):
        """SystemMonitor.luau must provide sparklines, thermal alert, and hardware meters with width 320."""
        src = self.sysmon_src

        # Sparklines and rolling history
        self.assertIn("sysmon_sparklines_card", src)
        self.assertIn('"ephemeral:sysmon.cpu_hist"', src)
        self.assertIn('"ephemeral:sysmon.ram_hist"', src)
        self.assertIn("sparkline_bars", src)

        # Thermal alert
        self.assertIn("sysmon_thermal_alert", src)
        self.assertIn("ALERTA TÉRMICO CRÍTICO", src)
        self.assertIn("sysmon_emergency_cool", src)
        self.assertIn('"power:profile:power-saver"', src)

        # Meters with width 320
        meters = re.findall(r"Overlay\.meter\([^)]+\)", src)
        self.assertGreaterEqual(len(meters), 3, "Must have at least 3 meters in source")
        for m in meters:
            self.assertIn("320", m, f"Overlay.meter call must use width 320: {m}")

        self.assertIn("Processador (CPU)", src)
        self.assertIn("Memória RAM", src)
        self.assertIn("Memória Swap", src)
        self.assertIn("Armazenamento (/)", src)
        self.assertIn("Processador Gráfico", src)

        # Terminal htop action (no kitty)
        self.assertIn("sysmon_htop", src)
        self.assertIn("foot -e htop", src)
        self.assertIn("Abrir Monitor Completo (htop)", src)
        self.assertNotIn("kitty", src.lower())

    def test_system_monitor_processes_and_kill_gate(self):
        """SystemMonitor.luau must provide top processes with 2-click kill confirmation gate."""
        src = self.sysmon_src

        # Processes tab and sort toggle
        self.assertIn('"ephemeral:sysmon.proc_sort"', src)
        self.assertIn("sysmon_sort_btn", src)
        self.assertIn("Ordenar: CPU", src)
        self.assertIn("Ordenar: Memória", src)

        # 2-click confirmation gate
        self.assertIn('"ephemeral:sysmon.kill_confirm_pid"', src)
        self.assertIn("sysmon_kill_arm_", src)
        self.assertIn("kill_sigterm_", src)
        self.assertIn("kill_sigkill_", src)
        self.assertIn("kill_cancel_", src)
        self.assertIn("SIGTERM", src)
        self.assertIn("SIGKILL", src)
        self.assertIn("Confirmar:", src)

        # Safe kill execution
        self.assertIn('pcall(spawn, "kill", { sig, pid }, 1000)', src)

    def test_system_monitor_services_tab(self):
        """SystemMonitor.luau must list systemd user services with restart and stop actions."""
        src = self.sysmon_src

        self.assertIn("Serviços systemd", src)
        self.assertIn('"ephemeral:sysmon.srv_list"', src)
        self.assertIn("srv_restart_", src)
        self.assertIn("srv_stop_", src)
        self.assertIn('pcall(spawn, "systemctl", { "--user", action, unit }, 3000)', src)

    def test_usb_parity(self):
        """USB.luau must meet full Quickshell USBPopup parity."""
        src = self.usb_src

        # Window & Registration
        self.assertIn("Overlay.window(", src)
        self.assertIn('side = "right"', src)
        self.assertIn("width = 360", src)
        self.assertIn('Overlay.register("USB",', src)
        self.assertIn("Overlay.is_preview()", src)

        # Header with Eject All and Refresh
        self.assertIn("usb_eject_all", src)
        self.assertIn("usb_refresh", src)
        self.assertIn("Dispositivos USB", src)
        self.assertIn("Armazenamento removível", src)

        # Storage capacity meter bar
        self.assertIn("Theme.surface_container_high", src)
        self.assertIn("used_pct", src)

        # Action buttons
        self.assertIn("usb_open_", src)
        self.assertIn("usb_mount_", src)
        self.assertIn("usb_unmount_", src)
        self.assertIn("usb_eject_", src)
        self.assertIn('"xdg-open"', src)

        # Safe device regex and udisksctl
        self.assertIn(r"^/dev/[%w%-_]+$", src)
        self.assertIn('Zenith.spawn("udisksctl", { "mount", "-b", dev }, 10000)', src)
        self.assertIn('Zenith.spawn("udisksctl", { "unmount", "-b", dev }, 10000)', src)
        self.assertIn('Zenith.spawn("udisksctl", { "power-off", "-b", dev }, 10000)', src)

        # Absent state & Keys
        self.assertIn("Nenhum dispositivo USB detectado", src)
        self.assertIn('Keys.on("usb"', src)
        self.assertIn('"Escape"', src)
        self.assertIn('"close"', src)

    def test_no_hardcoded_font_sizes_or_hex_colors(self):
        """No overlay in sysmon area may contain literal font_size = <number> or raw hex colors."""
        hex_pattern = re.compile(r"#[0-9a-fA-F]{3,8}")
        font_pattern = re.compile(r"font_size\s*=\s*\d+")

        for name, src in [("Battery", self.battery_src), ("SystemMonitor", self.sysmon_src), ("USB", self.usb_src)]:
            hexes = hex_pattern.findall(src)
            self.assertEqual(hexes, [], f"{name}.luau has hardcoded hex colors: {hexes}")

            fonts = font_pattern.findall(src)
            self.assertEqual(fonts, [], f"{name}.luau has hardcoded font sizes: {fonts}")


if __name__ == "__main__":
    unittest.main()
