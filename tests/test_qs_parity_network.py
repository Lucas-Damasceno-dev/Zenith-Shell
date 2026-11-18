#!/usr/bin/env python3
"""Automated anti-regression tests for Quickshell Parity: Network, Bluetooth & Control Center (AREA=network).

Validates parity of Zenith overlays with Quickshell equivalents:
1. Network.luau:
   - Header with network icon, title "Rede", and dynamic status subtitle.
   - Top control bar: Wi-Fi power toggle, hidden network toggle, rescan button, and advanced settings.
   - Active Wi-Fi hero card with signal icon, percentage, IP, disconnect, forget (2-click confirm), and QR code actions.
   - Hidden Wi-Fi expandable form with SSID field, password field (secret = true), and connect action.
   - Search/filter field for Wi-Fi SSIDs.
   - Inline password input (secret = true) with Enter submit for protected networks.
   - Escape shortcut handling via Keys.on("network", ...) and 'r' for rescan.
   - Ações nativas NetworkManager (Services.WifiDisconnect/WifiForget/WifiRescan/ConnectHiddenWifi), sem nmcli no overlay.
   - Preview mode isolation with realistic mock networks ("Fibra_5G_Home") and inert actions.
2. Bluetooth.luau:
   - Header with Bluetooth icon, title "Bluetooth", and status subtitle.
   - Top control bar: power toggle, scan button, filter toggle (hide unnamed BLE/MAC beacons), and advanced settings.
   - Categorized sections: "Conectados", "Pareados", "Disponíveis" with item counts.
   - Contextual device icons (headset, keyboard, mouse, phone, speaker, watch, gamepad, generic).
   - Battery telemetry display for connected devices with low-battery warning (Theme.warning <= 20%).
   - Pair action workflow (pair -> trust -> connect) and forget device with 2-click confirmation.
   - Lista estruturada do engine (Services.BluetoothScan), sem parse de texto.
   - Escape shortcut handling via Keys.on("bluetooth", ...) and 'r' for scan.
   - Ações nativas BlueZ (Services.BluetoothScan/BluetoothPair/BluetoothRemove), sem bluetoothctl.
   - Preview mode isolation with mock devices ("Headphones HD", "Teclado Sem Fio", "Mouse Bluetooth").
3. ControlCenter.luau:
   - Header with "Central de Controle", subtitle "Ajustes rápidos", and top action buttons (Settings, Lock, Power).
   - 6 Quick Toggles in 2x3 grid: Wi-Fi, Bluetooth, Dark Mode, DND, Night Light (system.night_light), Game Mode (system.game_mode).
   - Volume slider with dynamic mute button, percentage display, and dedicated mixer shortcut (popup:toggle:Audio).
   - Brightness slider with dynamic sun icon and percentage display.
   - Compact MPRIS media card with title, artist, transport buttons (prev, play_pause, next), and click action (popup:toggle:Media).
   - System footer with Battery telemetry (popup:toggle:Battery), System Monitor (popup:toggle:SystemMonitor), and Utility Hub (popup:toggle:Utility).
   - Preview mode isolation with mock data.
4. Strict adherence to design tokens:
   - Strict typing (--!strict).
   - Zero hardcoded hex color literals (#[0-9a-fA-F]{3,8}).
   - Zero hardcoded numeric font sizes (font_size = <digits>).
   - Dynamic height calculations derived from named layout constants (PAD_Y, GAP, etc.).
"""

import os
import re
import unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ZENITH_DIR = os.path.join(ROOT, "config", "zenith")
OVERLAYS_DIR = os.path.join(ZENITH_DIR, "overlays")


def read_overlay(name: str) -> str:
    path = os.path.join(OVERLAYS_DIR, f"{name}.luau")
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestNetworkParity(unittest.TestCase):
    def setUp(self):
        self.src = read_overlay("Network")

    def test_strict_typing_and_registration(self):
        """Network.luau must use --!strict and register via Overlay.register."""
        self.assertTrue(self.src.startswith("--!strict"), "Network.luau must start with --!strict")
        self.assertIn('Overlay.register("Network",', self.src)
        self.assertIn("return NetworkOverlay()", self.src)

    def test_header_and_controls(self):
        """Network header and control bar must support Wi-Fi toggle, hidden network, rescan, and advanced."""
        self.assertIn('Overlay.title(', self.src)
        self.assertIn('"Rede"', self.src)
        self.assertIn('"network_wifi_toggle"', self.src)
        self.assertIn('"wifi:toggle"', self.src)
        self.assertIn('"network_toggle_hidden"', self.src)
        self.assertIn('"network_quick_rescan"', self.src)
        self.assertIn('"network_advanced"', self.src)
        self.assertIn('Store.get("services.networkSettings", "foot -e nmtui")', self.src)

    def test_active_wifi_hero_card_actions(self):
        """Active Wi-Fi hero card must provide disconnect, forget (with confirmation), and QR code actions."""
        self.assertIn('"network_active_wifi_hero"', self.src)
        self.assertIn('"network_act_disconnect"', self.src)
        self.assertIn('"network_act_forget"', self.src)
        self.assertIn('"network_act_qr"', self.src)
        self.assertIn('"ephemeral:network.forget."', self.src)
        self.assertIn('"Confirmar?"', self.src)
        self.assertIn('"Esquecer"', self.src)
        self.assertIn('"Desconectar"', self.src)
        self.assertIn('"QR Code"', self.src)

    def test_hidden_wifi_form_and_password_security(self):
        """Hidden Wi-Fi form must mask passwords with secret = true and connect via Services.ConnectHiddenWifi."""
        self.assertIn('"network_hidden_form"', self.src)
        self.assertIn('"network_hidden_ssid_input"', self.src)
        self.assertIn('"network_hidden_pass_input"', self.src)
        self.assertIn('"network_hidden_submit"', self.src)
        self.assertIn('"network_hidden_cancel"', self.src)
        self.assertIn('Common.service("ConnectHiddenWifi", ssid', self.src)
        self.assertIn('secret = true', self.src)

    def test_inline_password_and_search(self):
        """Protected networks must render inline password prompt with secret = true, and search input must exist."""
        self.assertIn('"network_password_input"', self.src)
        self.assertIn('"network_search_input"', self.src)
        self.assertIn('"ui.network.password_for"', self.src)
        self.assertIn('"ui.network.search"', self.src)
        self.assertIn('"Enter conecta"', self.src)

    def test_keys_and_rescan(self):
        """Keyboard shortcuts must handle Escape and 'r' for rescan."""
        self.assertIn('Keys.on("network"', self.src)
        self.assertIn('"Escape"', self.src)
        self.assertIn('key == "r"', self.src)
        self.assertIn("rescan_wifi()", self.src)
        self.assertIn('Common.service("WifiRescan")', self.src)
        self.assertIn('Common.service("WifiDisconnect", ssid)', self.src)
        self.assertIn('Common.service("WifiForget", ssid)', self.src)
        self.assertNotIn('Zenith.spawn("nmcli"', self.src)

    def test_preview_mode_isolated(self):
        """Overlay.is_preview() must provide mock data and inert actions without spawn."""
        self.assertIn("Overlay.is_preview()", self.src)
        self.assertIn('"Fibra_5G_Home"', self.src)
        self.assertIn('"Starlink_Guest"', self.src)
        self.assertIn('"CoffeeShop_5G"', self.src)


class TestBluetoothParity(unittest.TestCase):
    def setUp(self):
        self.src = read_overlay("Bluetooth")

    def test_strict_typing_and_registration(self):
        """Bluetooth.luau must use --!strict and register via Overlay.register."""
        self.assertTrue(self.src.startswith("--!strict"), "Bluetooth.luau must start with --!strict")
        self.assertIn('Overlay.register("Bluetooth",', self.src)
        self.assertIn("return BluetoothOverlay()", self.src)

    def test_no_bluetoothctl_text_parser(self):
        """A lista de dispositivos vem estruturada do BlueZ (sem parse de `bluetoothctl devices`)."""
        self.assertNotIn("local function parse_devices", self.src)
        self.assertIn('"ephemeral:bluetooth.discovered"', self.src)

    def test_control_bar_and_unnamed_filter(self):
        """Control bar must render power, scan, filter toggle for unnamed BLE devices, and advanced settings."""
        self.assertIn('"bluetooth_power"', self.src)
        self.assertIn('"bluetooth_scan"', self.src)
        self.assertIn('"bluetooth_filter"', self.src)
        self.assertIn('"bluetooth_advanced"', self.src)
        self.assertIn('"ephemeral:bluetooth.filter_unnamed"', self.src)
        self.assertIn('"Filtrado"', self.src)
        self.assertIn('"Todos"', self.src)
        self.assertIn('Store.get("services.bluetoothSettings", "foot -e bluetoothctl")', self.src)

    def test_categorized_sections(self):
        """Bluetooth must categorize devices into Conectados, Pareados, and Disponíveis."""
        self.assertIn('"Conectados (%d)"', self.src)
        self.assertIn('"Pareados (%d)"', self.src)
        self.assertIn('"Disponíveis (%d)"', self.src)

    def test_device_icons_and_battery_warning(self):
        """Device icons must be contextual and battery <= 20% must trigger Theme.warning."""
        self.assertIn("device_icon", self.src)
        self.assertIn("Theme.warning", self.src)
        self.assertIn("battery <= 20", self.src)

    def test_native_bluez_actions(self):
        """Scan/pair (pair→trust→connect no engine)/remove pelo BlueZ nativo, sem bluetoothctl nem shell."""
        self.assertIn('Common.service("BluetoothScan"', self.src)
        self.assertIn('Common.service("BluetoothPair", mac)', self.src)
        self.assertIn('Common.service("BluetoothRemove", mac)', self.src)
        self.assertNotIn('Zenith.spawn("bluetoothctl"', self.src)
        self.assertNotIn('sh", { "-c"', self.src)
        self.assertNotIn('bash", { "-c"', self.src)

    def test_keys_and_preview(self):
        """Keys.on must handle Escape and 'r' for scan, and preview mode must be isolated."""
        self.assertIn('Keys.on("bluetooth"', self.src)
        self.assertIn('key == "r"', self.src)
        self.assertIn("scan_devices()", self.src)
        self.assertIn("Overlay.is_preview()", self.src)
        self.assertIn('"Headphones HD"', self.src)
        self.assertIn('"Teclado Sem Fio"', self.src)
        self.assertIn('"Mouse Bluetooth"', self.src)


class TestControlCenterParity(unittest.TestCase):
    def setUp(self):
        self.src = read_overlay("ControlCenter")

    def test_strict_typing_and_registration(self):
        """ControlCenter.luau must use --!strict and register via Overlay.register."""
        self.assertTrue(self.src.startswith("--!strict"), "ControlCenter.luau must start with --!strict")
        self.assertIn('Overlay.register("ControlCenter",', self.src)
        self.assertIn("return ControlCenterOverlay()", self.src)

    def test_header_and_action_buttons(self):
        """ControlCenter must render title 'Central de Controle', 'Ajustes rápidos', and top action buttons."""
        self.assertIn('"Central de Controle"', self.src)
        self.assertIn('"Ajustes rápidos"', self.src)
        self.assertIn('"cc_action_settings"', self.src)
        self.assertIn('"cc_action_lock"', self.src)
        self.assertIn('"cc_action_power"', self.src)
        self.assertIn('"popup:toggle:Settings"', self.src)
        self.assertIn('"popup:toggle:Power"', self.src)

    def test_six_quick_toggles(self):
        """ControlCenter must render 6 quick toggles including Night Light and Game Mode."""
        # Row 1
        self.assertIn('"cc_wifi"', self.src)
        self.assertIn('"Wi-Fi"', self.src)
        self.assertIn('"network:toggle_wifi"', self.src)
        self.assertIn('"cc_bt"', self.src)
        self.assertIn('"Bluetooth"', self.src)
        self.assertIn('"bluetooth:toggle"', self.src)

        # Row 2
        self.assertIn('"cc_dark"', self.src)
        self.assertIn('"Tema Escuro"', self.src)
        self.assertIn('"appearance.darkMode"', self.src)
        self.assertIn('"cc_dnd"', self.src)
        self.assertIn('"Não Perturbe"', self.src)
        self.assertIn('"notifications.dnd"', self.src)

        # Row 3 (Quickshell parity)
        self.assertIn('"cc_night"', self.src)
        self.assertIn('"Luz Noturna"', self.src)
        self.assertIn('"system.night_light"', self.src)
        self.assertIn('"cc_game"', self.src)
        self.assertIn('"Modo Jogo"', self.src)
        self.assertIn('"system.game_mode"', self.src)

    def test_hardware_sliders_and_mixer_shortcut(self):
        """ControlCenter must render volume and brightness sliders, dynamic icons, and mixer shortcut."""
        self.assertIn('"cc_volume_slider"', self.src)
        self.assertIn('"SetVolume"', self.src)
        self.assertIn('"cc_volume_icon"', self.src)
        self.assertIn('"cc_mixer_btn"', self.src)
        self.assertIn('"popup:toggle:Audio"', self.src)

        self.assertIn('"cc_brightness_slider"', self.src)
        self.assertIn('"SetBrightness"', self.src)
        self.assertIn('"cc_brightness_icon"', self.src)

    def test_mpris_card_and_footer(self):
        """ControlCenter must render compact MPRIS card and system footer with Battery, System, and Utility."""
        self.assertIn('"cc_media_card"', self.src)
        self.assertIn('"media:prev"', self.src)
        self.assertIn('"media:play_pause"', self.src)
        self.assertIn('"media:next"', self.src)
        self.assertIn('"popup:toggle:Media"', self.src)

        self.assertIn('"cc_footer"', self.src)
        self.assertIn('"popup:toggle:Battery"', self.src)
        self.assertIn('"popup:toggle:SystemMonitor"', self.src)
        self.assertIn('"popup:toggle:Utility"', self.src)


class TestDesignTokensAndSecurity(unittest.TestCase):
    TARGETS = ["Network", "Bluetooth", "ControlCenter"]

    def test_zero_hardcoded_hex_colors(self):
        """No target overlay may contain hardcoded hex color literals."""
        hex_pattern = re.compile(r"#[0-9a-fA-F]{3,8}")
        for name in self.TARGETS:
            src = read_overlay(name)
            matches = hex_pattern.findall(src)
            self.assertEqual(matches, [], f"{name}.luau has hardcoded hex colors: {matches}")

    def test_zero_literal_font_sizes(self):
        """No target overlay may contain hardcoded font_size literals."""
        size_pattern = re.compile(r"font_size\s*=\s*\d+")
        for name in self.TARGETS:
            src = read_overlay(name)
            matches = size_pattern.findall(src)
            self.assertEqual(matches, [], f"{name}.luau has literal numeric font_size: {matches}")

    def test_dynamic_window_height_calculation(self):
        """All target overlays must compute window height from named layout constants."""
        for name in self.TARGETS:
            src = read_overlay(name)
            self.assertIn("local PAD_Y", src)
            self.assertIn("local GAP", src)
            self.assertIn("win_height", src)
            self.assertIn("height = win_height", src)


if __name__ == "__main__":
    unittest.main()
