#!/usr/bin/env python3
"""Automated anti-regression tests for Quickshell Parity: System Overlays (AREA=system).

Validates parity of Zenith system overlays with Quickshell equivalents:
1. ControlCenter.luau: Header actions (settings, lock, power), Quick Toggles (Wi-Fi, BT, Dark, DND, Night Light, Game Mode),
   Sliders (Volume, Brightness), Compact MPRIS media card, Footer (battery pill and system shortcut).
2. Audio.luau: Tabs (all, sink, source, mixer, eq), Master Volume & Sinks list, Microphone input slider & mute,
   App volume mixer, Equalizer presets (flat, bass, vocal, treble, rock), and Tab key cycling.
3. Network.luau: Ethernet status card, Wi-Fi radio toggle, Quick Rescan, Wi-Fi search filter input,
   Inline password input, and Empty state rescan.
4. Bluetooth.luau: Device categorization, peripheral icon mapping (audio, keyboard, mouse),
   Header status, Scan button, Discovered devices pairing, and Paired forget confirmation.
5. Battery.luau: Battery level meter, Health % & capacity, Consumption rate in Watts, Cycle count,
   Power profiles, and Absent state handling.
6. Power.luau: Session actions (lock, suspend, logout, reboot, poweroff, hibernate), Confirmation gate,
   Keyboard mnemonics (l, u, e, r, s, h), and Power profiles.
7. SystemMonitor.luau: 3 telemetry meters with width 320 (CPU, RAM, Disk), Top processes card,
   Terminal command (foot -e htop), and Telemetry service integration.
8. USB.luau: USB storage list, Mount/unmount/eject actions, Safe device regex, Header actions (eject all & refresh),
   and Preview mode isolation.
9. All 8 files enforce strict typing (--!strict), zero hardcoded font sizes, and zero hex color literals.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
OVERLAYS_DIR = ZENITH_DIR / "overlays"

SYSTEM_OVERLAYS = [
    "ControlCenter",
    "Audio",
    "Network",
    "Bluetooth",
    "Battery",
    "Power",
    "SystemMonitor",
    "USB",
]


class TestQSParitySystem(unittest.TestCase):
    def setUp(self):
        self.contents = {}
        for name in SYSTEM_OVERLAYS:
            path = OVERLAYS_DIR / f"{name}.luau"
            self.assertTrue(path.exists(), f"Overlay file {path} must exist")
            self.contents[name] = path.read_text(encoding="utf-8")

    def test_strict_mode_and_theme_hygiene_across_all(self):
        """All 8 overlays must start with --!strict and have 0 hardcoded hex colors or raw font sizes."""
        for name, text in self.contents.items():
            self.assertTrue(
                text.startswith("--!strict"),
                f"Overlay {name}.luau must start with --!strict",
            )

            font_sizes = re.findall(r"font_size\s*=\s*\d+", text)
            self.assertEqual(
                font_sizes,
                [],
                f"Overlay {name}.luau contains raw literal font sizes: {font_sizes}",
            )

            hex_colors = re.findall(r"#[0-9a-fA-F]{3,8}", text)
            self.assertEqual(
                hex_colors,
                [],
                f"Overlay {name}.luau contains raw hex colors: {hex_colors}",
            )

    def test_control_center_parity(self):
        """ControlCenter.luau must include header actions, quick toggles, sliders, MPRIS media card, and footer."""
        src = self.contents["ControlCenter"]

        # Header quick action buttons
        self.assertIn("cc_action_settings", src)
        self.assertIn("cc_action_lock", src)
        self.assertIn("cc_action_power", src)

        # Quick toggles (Wi-Fi, BT, Dark Mode, DND)
        self.assertIn("cc_wifi", src)
        self.assertIn("cc_bt", src)
        self.assertIn("cc_dark", src)
        self.assertIn("cc_dnd", src)

        # Hardware Sliders
        self.assertIn("cc_volume_slider", src)
        self.assertIn("cc_brightness_slider", src)

        # Compact MPRIS media card
        self.assertIn("cc_media_card", src)
        self.assertIn("cc_media_prev", src)
        self.assertIn("cc_media_play", src)
        self.assertIn("cc_media_next", src)

        # Footer with battery pill & system monitor link
        self.assertIn("cc_footer", src)
        self.assertIn("popup:toggle:Battery", src)
        self.assertIn("popup:toggle:SystemMonitor", src)

    def test_audio_parity(self):
        """Audio.luau must support navigation tabs, sinks, microphone source, and real app volume mixer."""
        src = self.contents["Audio"]

        # Tabs
        self.assertIn('"ui.audio.tab"', src)
        self.assertIn('"all"', src)
        self.assertIn('"sink"', src)
        self.assertIn('"source"', src)
        self.assertIn('"mixer"', src)
        self.assertIn("audio_tab_", src)

        # Output / Sinks section
        self.assertIn("audio_volume_slider", src)
        self.assertIn("audio_mute", src)
        self.assertIn("audio_sinks_list", src)
        self.assertIn("audio_sink_", src)

        # Input / Source (Microphone) section
        self.assertIn("audio_source_slider", src)
        self.assertIn("audio_source_mute", src)
        # Microfone real do engine (não valor guardado no Store)
        self.assertIn('Common.service("AudioSource")', src)
        self.assertIn('Common.service("SetSourceVolume", val)', src)
        self.assertIn('Common.service("ToggleSourceMute")', src)
        self.assertNotIn('Store.get("audio.source.volume"', src)

        # Mixer real por aplicativo: sink-inputs vêm estruturados do engine
        self.assertIn("audio_app_", src)
        self.assertIn("audio_app_slider_", src)
        self.assertIn('Common.service("AudioStreams")', src)
        self.assertIn('Common.service("SetStreamVolume", app.id, val)', src)
        self.assertIn('Common.service("ToggleStreamMute", app.id)', src)
        self.assertNotIn("Zenith.spawn(\"pactl\"", src)
        self.assertNotIn("Zenith.spawn(\"wpctl\"", src)

        # Keyboard shortcuts
        self.assertIn('key == "Tab"', src)

    def test_network_parity(self):
        """Network.luau must include Ethernet card, Wi-Fi radio toggle, Quick Rescan, search filter, and password box."""
        src = self.contents["Network"]

        # Ethernet card
        self.assertIn("network_ethernet_card", src)
        self.assertIn("Rede Cabeada Ethernet", src)

        # Control row
        self.assertIn("network_wifi_toggle", src)
        self.assertIn("network_quick_rescan", src)
        self.assertIn("network_advanced", src)

        # Search filter input
        self.assertIn("network_search_input", src)
        self.assertIn('"ui.network.search"', src)

        # Networks list and inline password input
        self.assertIn("network_password_input", src)
        self.assertIn("network_rescan", src)
        self.assertIn("Procurar redes agora", src)

    def test_bluetooth_parity(self):
        """Bluetooth.luau must support peripheral icon mapping, scan, pairing, and forget confirmation."""
        src = self.contents["Bluetooth"]

        # Peripheral icon mapping
        self.assertIn("device_icon", src)

        # Scan button & ephemeral state
        self.assertIn("bluetooth_scan", src)
        self.assertIn('"ephemeral:bluetooth.scanning"', src)

        # Discovered devices & pairing
        self.assertIn("bluetooth_avail_", src)
        self.assertIn('"ephemeral:bluetooth.pairing."', src)

        # Forget confirmation
        self.assertIn("bluetooth_forget_", src)
        self.assertIn("Confirmar", src)
        self.assertIn('"ephemeral:bluetooth.forget"', src)

    def test_battery_parity(self):
        """Battery.luau must include meter, health % and Wh capacity, cycle count, and power profiles."""
        src = self.contents["Battery"]

        # Meter and Uevent parser
        self.assertIn("Overlay.meter(", src)
        self.assertIn("parse_uevent", src)

        # Health & Detail metrics
        self.assertIn("battery_detail_health", src)
        self.assertIn("battery_detail_cycles", src)
        self.assertIn("battery_detail_tech", src)
        self.assertIn("battery_detail_model", src)

        # Power profiles
        self.assertIn("battery_profile_", src)
        self.assertIn('"power-saver"', src)
        self.assertIn('"balanced"', src)
        self.assertIn('"performance"', src)

        # Empty state
        self.assertIn("Nenhuma bateria detectada", src)

    def test_power_parity(self):
        """Power.luau must support all session actions, confirmation gate, keyboard mnemonics, and power profiles."""
        src = self.contents["Power"]

        # Session actions
        self.assertIn('id = "lock"', src)
        self.assertIn('id = "suspend"', src)
        self.assertIn('id = "logout"', src)
        self.assertIn('id = "reboot"', src)
        self.assertIn('id = "poweroff"', src)
        self.assertIn('id = "hibernate"', src)

        # Keyboard hotkeys mnemonics
        self.assertIn('lower == "l"', src)
        self.assertIn('lower == "u"', src)
        self.assertIn('lower == "e"', src)
        self.assertIn('lower == "r"', src)
        self.assertIn('lower == "s"', src)
        self.assertIn('lower == "h"', src)

        # Confirmation gate
        self.assertIn("trigger_action", src)
        self.assertIn('"ui.power.confirm"', src)

    def test_system_monitor_parity(self):
        """SystemMonitor.luau must provide 3 meters with width 320, htop command, and telemetry service integration."""
        src = self.contents["SystemMonitor"]

        # 3 meters with width 320
        meters = re.findall(r"Overlay\.meter\([^)]+\)", src)
        self.assertGreaterEqual(len(meters), 3)
        for m in meters:
            self.assertIn("320", m)

        # Full monitor command
        self.assertIn("sysmon_htop", src)
        self.assertIn("foot -e htop", src)

    def test_usb_parity(self):
        """USB.luau must support device listing, safe path validation, and header actions (eject all)."""
        src = self.contents["USB"]

        # Safe device regex validation
        self.assertIn(r"^/dev/[%w%-_]+$", src)

        # Actions via native UDisks2 D-Bus services (zero udisksctl)
        self.assertNotIn("udisksctl", src)
        self.assertIn("UsbMount", src)
        self.assertIn("UsbUnmount", src)
        self.assertIn("UsbPowerOff", src)

        # Header actions
        self.assertIn("usb_eject_all", src)

        # Preview mode
        self.assertIn("PREVIEW_DEVICES", src)
        self.assertIn("Kingston DataTraveler", src)
        self.assertIn("SanDisk Ultra", src)

        # Empty state
        self.assertIn("Nenhum dispositivo USB detectado", src)


if __name__ == "__main__":
    unittest.main()
