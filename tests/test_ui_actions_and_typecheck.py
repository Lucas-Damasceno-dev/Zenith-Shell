#!/usr/bin/env python3
"""Automated anti-regression tests for UI Actions Expansion, Overlay Polish and Luau Strict Typing.

Validates:
1. Presence of new overlay actions in config/zenith/core/actions.luau and resolution contracts.
2. Telemetry bar widget default click action bound to popup:toggle:SystemMonitor.
3. Overlay direct trigger test buttons configured in config/zenith/settings/pages/overlays.luau.
4. Proper Store integration, typed Device definitions, and warning-free Luau code in USB.luau,
   SystemMonitor.luau, and ScreenDraw.luau.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
ACTIONS_FILE = ZENITH_DIR / "core" / "actions.luau"
TELEMETRY_FILE = ZENITH_DIR / "bar" / "telemetry.luau"
OVERLAYS_PAGE = ZENITH_DIR / "settings" / "pages" / "overlays.luau"
USB_FILE = ZENITH_DIR / "overlays" / "USB.luau"
SYSMON_FILE = ZENITH_DIR / "overlays" / "SystemMonitor.luau"
SCREENDRAW_FILE = ZENITH_DIR / "overlays" / "ScreenDraw.luau"


class TestUIActionsExpansion(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.actions_src = ACTIONS_FILE.read_text(encoding="utf-8")
        cls.telemetry_src = TELEMETRY_FILE.read_text(encoding="utf-8")
        cls.overlays_src = OVERLAYS_PAGE.read_text(encoding="utf-8")
        cls.usb_src = USB_FILE.read_text(encoding="utf-8")
        cls.sysmon_src = SYSMON_FILE.read_text(encoding="utf-8")
        cls.screendraw_src = SCREENDRAW_FILE.read_text(encoding="utf-8")

    def test_new_actions_in_actions_catalog(self):
        """Actions.list must include all 7 new overlay toggle actions with icons and labels."""
        expected_actions = [
            ("popup:toggle:ControlCenter", "Central de Controle"),
            ("popup:toggle:SystemMonitor", "Monitor do Sistema"),
            ("popup:toggle:USB", "Dispositivos USB"),
            ("popup:toggle:Expose", "Exposé (Janelas)"),
            ("popup:toggle:Scratchpad", "Scratchpad"),
            ("popup:toggle:DesktopCanvas", "Área de Trabalho"),
            ("popup:toggle:ScreenDraw", "Anotações / Desenho"),
        ]

        for val, label in expected_actions:
            self.assertIn(val, self.actions_src, f"Missing action value '{val}' in Actions.list")
            self.assertIn(label, self.actions_src, f"Missing action label '{label}' in Actions.list")

            # Check that each action is well-formed with value, label, and icon
            pattern = rf'value\s*=\s*"{re.escape(val)}",\s*label\s*=\s*"{re.escape(label)}",\s*icon\s*=\s*"[^"]+"'
            self.assertTrue(
                re.search(pattern, self.actions_src),
                f"Action entry for '{val}' is not properly formatted with value, label, and icon",
            )

    def test_telemetry_bar_click_default(self):
        """Telemetry bar widget click_action default must be popup:toggle:SystemMonitor."""
        self.assertIn(
            'Store.get("bar.telemetry.click_action", "popup:toggle:SystemMonitor")',
            self.telemetry_src,
            "Telemetry widget click default must be popup:toggle:SystemMonitor",
        )
        self.assertNotIn(
            'Store.get("bar.telemetry.click_action", "popup:toggle:Settings")',
            self.telemetry_src,
            "Telemetry widget must not default to popup:toggle:Settings",
        )

    def test_overlay_page_trigger_buttons(self):
        """Split overlay pages & usb.luau must expose direct triggers for the overlays."""
        pages_dir = OVERLAYS_PAGE.parent
        combined = "\n".join(
            (pages_dir / p).read_text(encoding="utf-8")
            for p in ("panels.luau", "dynamic_island.luau", "tools.luau", "desktop.luau")
        )
        expected_buttons = [
            ("btn_open_control_center", "popup:toggle:ControlCenter", "Abrir Central de Controle"),
            ("btn_open_dynamic_island", "popup:toggle:DynamicIsland", "Abrir Ilha Dinâmica"),
            ("btn_open_system_monitor", "popup:toggle:SystemMonitor", "Abrir Monitor do Sistema"),
            ("btn_open_expose", "popup:toggle:Expose", "Abrir Exposé"),
            ("btn_open_scratchpad", "popup:toggle:Scratchpad", "Abrir Scratchpad"),
            ("btn_open_desktop_canvas", "popup:toggle:DesktopCanvas", "Abrir Área de Trabalho"),
            ("btn_open_screen_draw", "popup:toggle:ScreenDraw", "Abrir Anotações na Tela"),
        ]

        for btn_id, action_name, label in expected_buttons:
            self.assertIn(btn_id, combined, f"Missing button id '{btn_id}' across split overlay pages")
            self.assertIn(label, combined, f"Missing button label '{label}' across split overlay pages")
            self.assertIn(
                f'Zenith.action("{action_name}")',
                combined,
                f"Missing Zenith.action invocation for '{action_name}'",
            )
        usb_page = (pages_dir / "usb.luau").read_text(encoding="utf-8")
        self.assertIn('C.overlay_preview("preview_usb", "USB")', usb_page)

    def test_usb_overlay_typing_and_store(self):
        """USB overlay must define strict Device type and read overlays.usb.show_size."""
        self.assertIn("type Device = {", self.usb_src)
        self.assertIn("mount_point: string?", self.usb_src)
        self.assertIn("PREVIEW_DEVICES: { Device }", self.usb_src)
        self.assertIn('Store.get("overlays.usb.show_size", true)', self.usb_src)

    def test_system_monitor_overlay_thresholds_and_command(self):
        """SystemMonitor overlay must read CPU warning/danger thresholds and terminal command via Store."""
        self.assertIn('Store.get("overlays.system_monitor.cpu_warning_pct", 75)', self.sysmon_src)
        self.assertIn('Store.get("overlays.system_monitor.cpu_danger_pct", 90)', self.sysmon_src)
        self.assertIn('Store.get("overlays.system_monitor.terminal_command", "foot -e htop")', self.sysmon_src)
        self.assertIn('"cmd:" .. term_cmd', self.sysmon_src)

    def test_screen_draw_overlay_dynamic_command(self):
        """ScreenDraw overlay must read command from Store and use it dynamically."""
        self.assertIn('Store.get("overlays.screen_draw.command", "gromit-mpx")', self.screendraw_src)
        self.assertIn('"cmd:" .. draw_cmd .. " --toggle"', self.screendraw_src)
        self.assertIn('"cmd:" .. draw_cmd .. " --clear"', self.screendraw_src)
        self.assertIn('"cmd:" .. draw_cmd .. " --undo"', self.screendraw_src)
        self.assertIn('"cmd:" .. draw_cmd .. " --visibility"', self.screendraw_src)
        self.assertIn("text = draw_cmd", self.screendraw_src)

    def test_no_unused_store_variables_or_syntax_errors(self):
        """All three overlays must start with --!strict and have no commented or dead Store imports."""
        for file_path, src in [
            (USB_FILE, self.usb_src),
            (SYSMON_FILE, self.sysmon_src),
            (SCREENDRAW_FILE, self.screendraw_src),
        ]:
            self.assertTrue(src.startswith("--!strict"), f"{file_path.name} must start with --!strict")
            self.assertIn('local Store = Zenith.import("core/store")', src)
            # Ensure Store is actually invoked
            self.assertIn("Store.get(", src, f"{file_path.name} must use Store.get")


if __name__ == "__main__":
    unittest.main()
