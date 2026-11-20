#!/usr/bin/env python3
"""Automated anti-regression tests for overlay fake data elimination, empty states, and safe dispatches.

Validates:
1. SystemMonitor.luau: PREVIEW_PROCESSES and PREVIEW_SERVICES only appear in definitions or preview branches (is_prev/is_preview).
2. Expose.luau: SAMPLE_WINDOWS only appears in definition or preview branch (is_preview); raw_clients == nil yields empty state.
3. Phone.luau: Empty device id outside preview shows Overlay.empty without fake hero card.
4. WindowLayout.luau: No active window outside preview shows Overlay.empty and guards dispatches against nil/empty address.
5. Bluetooth.luau: Powered off state shows Overlay.empty plus turn-on button reusing 'bluetooth:toggle'.
6. Power.luau: Does not contain 'hyprctl dispatch'; logout uses 'dispatch:exit:' with confirm = true.
7. Media.luau & Translator.luau: Do not invoke bash alongside wl-copy; use direct Zenith.spawn("wl-copy", ...).
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OVERLAYS_DIR = ROOT / "config" / "zenith" / "overlays"


class TestOverlayNoFakeData(unittest.TestCase):
    def setUp(self):
        self.sysmon_path = OVERLAYS_DIR / "SystemMonitor.luau"
        self.expose_path = OVERLAYS_DIR / "Expose.luau"
        self.phone_path = OVERLAYS_DIR / "Phone.luau"
        self.winlayout_path = OVERLAYS_DIR / "WindowLayout.luau"
        self.bluetooth_path = OVERLAYS_DIR / "Bluetooth.luau"
        self.power_path = OVERLAYS_DIR / "Power.luau"
        self.media_path = OVERLAYS_DIR / "Media.luau"
        self.translator_path = OVERLAYS_DIR / "Translator.luau"

        for p in [
            self.sysmon_path,
            self.expose_path,
            self.phone_path,
            self.winlayout_path,
            self.bluetooth_path,
            self.power_path,
            self.media_path,
            self.translator_path,
        ]:
            self.assertTrue(p.exists(), f"{p.name} must exist")

        self.sysmon_src = self.sysmon_path.read_text(encoding="utf-8")
        self.expose_src = self.expose_path.read_text(encoding="utf-8")
        self.phone_src = self.phone_path.read_text(encoding="utf-8")
        self.winlayout_src = self.winlayout_path.read_text(encoding="utf-8")
        self.bluetooth_src = self.bluetooth_path.read_text(encoding="utf-8")
        self.power_src = self.power_path.read_text(encoding="utf-8")
        self.media_src = self.media_path.read_text(encoding="utf-8")
        self.translator_src = self.translator_path.read_text(encoding="utf-8")

    def test_system_monitor_no_fake_processes_or_services(self):
        """PREVIEW_PROCESSES and PREVIEW_SERVICES only appear in definitions or preview-gated expressions."""
        for line_no, line in enumerate(self.sysmon_src.splitlines(), start=1):
            if "PREVIEW_PROCESSES" in line:
                is_def = "local PREVIEW_PROCESSES" in line or line.strip().startswith("{ pid =")
                is_gated = "is_prev" in line or "is_preview" in line
                self.assertTrue(
                    is_def or is_gated,
                    f"SystemMonitor.luau:{line_no} PREVIEW_PROCESSES used without preview check: {line.strip()}",
                )
            if "PREVIEW_SERVICES" in line:
                is_def = "local PREVIEW_SERVICES" in line or line.strip().startswith("{ unit =")
                is_gated = "is_prev" in line or "is_preview" in line
                self.assertTrue(
                    is_def or is_gated,
                    f"SystemMonitor.luau:{line_no} PREVIEW_SERVICES used without preview check: {line.strip()}",
                )

        # No blind fallback to preview data outside is_prev
        self.assertNotIn("or PREVIEW_PROCESSES", self.sysmon_src)
        self.assertNotIn("or PREVIEW_SERVICES", self.sysmon_src)

        # Empty states handle loading/empty
        self.assertIn("Carregando processos...", self.sysmon_src)
        self.assertIn("Carregando serviços...", self.sysmon_src)

    def test_expose_no_fake_windows(self):
        """SAMPLE_WINDOWS only appears in definitions or preview-gated expressions."""
        for line_no, line in enumerate(self.expose_src.splitlines(), start=1):
            if "SAMPLE_WINDOWS" in line:
                is_def = "local SAMPLE_WINDOWS" in line or line.strip().startswith("{ title =") or line.strip().startswith("{")
                is_gated = "is_preview" in line or "is_prev" in line
                self.assertTrue(
                    is_def or is_gated,
                    f"Expose.luau:{line_no} SAMPLE_WINDOWS used without preview check: {line.strip()}",
                )

        # raw_clients == nil yields empty table outside preview, not SAMPLE_WINDOWS
        self.assertNotIn("raw_clients == nil then\n        clients = SAMPLE_WINDOWS", self.expose_src)
        self.assertIn('Overlay.empty("󰖲", "Nenhuma janela aberta")', self.expose_src)

    def test_phone_no_fake_device(self):
        """Phone.luau shows Overlay.empty when device id is empty outside preview."""
        self.assertIn("if not is_prev and dev.id == \"\" then", self.phone_src)
        self.assertIn('Overlay.empty("󰄡", "Nenhum smartphone pareado no KDE Connect")', self.phone_src)
        self.assertIn('Overlay.button("phone_action_settings"', self.phone_src)

    def test_window_layout_empty_state_and_safe_dispatch(self):
        """WindowLayout.luau shows Overlay.empty when no active window and prevents null address dispatches."""
        self.assertIn("if not is_prev and active == nil then", self.winlayout_src)
        self.assertIn('Overlay.empty("󰖲", "Foque uma janela para aplicar arranjos e FancyZones")', self.winlayout_src)

        # Check guards against nil/empty address in dispatch functions and key hook
        self.assertIn('if addr == nil or addr == "" then', self.winlayout_src)
        self.assertIn('if addr == "" then\n        return nil', self.winlayout_src)

    def test_bluetooth_powered_off_empty_state_and_action(self):
        """Bluetooth.luau displays Overlay.empty and turn-on button when adapter is powered off."""
        self.assertIn('Overlay.empty("󰂲", "Adaptador Bluetooth desligado")', self.bluetooth_src)
        self.assertIn('"bluetooth:toggle"', self.bluetooth_src)
        self.assertIn('Overlay.button("bluetooth_turn_on"', self.bluetooth_src)

    def test_power_no_hyprctl_dispatch_and_exit_dispatch(self):
        """Power.luau does not use 'hyprctl dispatch' and uses 'dispatch:exit:' for logout."""
        self.assertNotIn("hyprctl dispatch", self.power_src)
        self.assertIn('"dispatch:exit:"', self.power_src)
        self.assertRegex(
            self.power_src,
            r'id\s*=\s*"logout"[^}]+action\s*=\s*"dispatch:exit:"[^}]+confirm\s*=\s*true',
        )

    def test_media_and_translator_safe_clipboard(self):
        """Media.luau and Translator.luau must not execute bash with wl-copy; use direct wl-copy spawn."""
        # Media.luau
        self.assertNotIn('"bash", { "-c", "printf \'%s\' \\"$1\\" | wl-copy"', self.media_src)
        self.assertIn('Zenith.spawn("wl-copy", { "--", text })', self.media_src)
        self.assertIn('Zenith.spawn("wl-copy", { "--", txt })', self.media_src)

        # Configurable player command documented as full user command
        self.assertIn("Comando completo fornecido pelo usuário", self.media_src)

        # Translator.luau
        self.assertNotIn('"bash", { "-c", "printf \'%s\' \\"$1\\" | wl-copy"', self.translator_src)
        self.assertIn('Zenith.spawn("wl-copy", { "--", trimmed }, 2000)', self.translator_src)


if __name__ == "__main__":
    unittest.main()
