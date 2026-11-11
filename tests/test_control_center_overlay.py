#!/usr/bin/env python3
"""Automated anti-regression tests for Control Center overlay (overlays/ControlCenter.luau).

Validates:
1. config/zenith/overlays/ControlCenter.luau exists.
2. Strict mode annotation (--!strict) is present.
3. Required module imports are declared (core/theme, core/overlay, core/store, core/keys, bar/common).
4. Uses Overlay.window with side = "right" and width = 360.
5. Registers itself via Overlay.register("ControlCenter", ...) and supports preview mode.
6. Handles Escape / Esc keyboard shortcuts via Keys.on("controlcenter", ...).
7. Header title renders "Central de Controle" with subtitle "Ajustes rápidos".
8. Quick toggles present in 2x2 grid (Wi-Fi, Bluetooth, Tema Escuro, Não Perturbe).
9. Control sliders present for Volume (SetVolume) and Brightness (SetBrightness).
10. Dynamic window height calculation derived from real contents and base_h.
11. Absence of hardcoded font sizes (font_size = <digits>) and hex colors (#[0-9a-fA-F]{6}).
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestControlCenterOverlay(unittest.TestCase):
    def setUp(self):
        self.control_center_path = ZENITH_DIR / "overlays" / "ControlCenter.luau"
        self.assertTrue(
            self.control_center_path.exists(),
            "config/zenith/overlays/ControlCenter.luau must exist",
        )
        self.overlay_text = self.control_center_path.read_text(encoding="utf-8")

    def test_file_exists(self):
        """Control Center overlay file must exist in config/zenith/overlays/."""
        self.assertTrue(self.control_center_path.is_file())

    def test_strict_mode(self):
        """Control Center overlay must start with strict mode annotation."""
        self.assertTrue(self.overlay_text.startswith("--!strict"))

    def test_required_imports(self):
        """Control Center overlay must import required core and bar modules."""
        self.assertIn('Zenith.import("core/theme")', self.overlay_text)
        self.assertIn('Zenith.import("core/overlay")', self.overlay_text)
        self.assertIn('Zenith.import("core/store")', self.overlay_text)
        self.assertIn('Zenith.import("core/keys")', self.overlay_text)
        self.assertIn('Zenith.import("bar/common")', self.overlay_text)

    def test_uses_overlay_window(self):
        """Control Center overlay must use Overlay.window with side = 'right' and width = 360."""
        self.assertIn("Overlay.window(", self.overlay_text)
        self.assertIn('side = "right"', self.overlay_text)
        self.assertIn("width = 360", self.overlay_text)
        self.assertIn("height = win_height", self.overlay_text)

    def test_overlay_registration_and_preview(self):
        """Control Center overlay must register via Overlay.register('ControlCenter', ...) and support preview."""
        self.assertIn('Overlay.register("ControlCenter",', self.overlay_text)
        self.assertIn("Overlay.is_preview()", self.overlay_text)

    def test_keys_escape_handling(self):
        """Control Center overlay must handle Escape/Esc via Keys.on('controlcenter', ...)."""
        self.assertIn('Keys.on("controlcenter"', self.overlay_text)
        self.assertIn('"Escape"', self.overlay_text)
        self.assertIn('"Esc"', self.overlay_text)
        self.assertIn('"close"', self.overlay_text)

    def test_header_title_present(self):
        """Control Center overlay must declare Overlay.title with 'Central de Controle' and 'Ajustes rápidos'."""
        self.assertIn("Overlay.title(", self.overlay_text)
        self.assertIn('"Central de Controle"', self.overlay_text)
        self.assertIn('"Ajustes rápidos"', self.overlay_text)

    def test_quick_toggles_present(self):
        """Overlay must render 4 quick toggles: Wi-Fi, Bluetooth, Tema Escuro, and Não Perturbe."""
        # Wi-Fi toggle
        self.assertIn('"cc_wifi"', self.overlay_text)
        self.assertIn('"Wi-Fi"', self.overlay_text)
        self.assertIn('"network:toggle_wifi"', self.overlay_text)
        self.assertIn("accent = wifi_enabled", self.overlay_text)

        # Bluetooth toggle
        self.assertIn('"cc_bt"', self.overlay_text)
        self.assertIn('"Bluetooth"', self.overlay_text)
        self.assertIn('"bluetooth:toggle"', self.overlay_text)
        self.assertIn("accent = bt_enabled", self.overlay_text)

        # Tema Escuro toggle
        self.assertIn('"cc_dark"', self.overlay_text)
        self.assertIn('"Tema Escuro"', self.overlay_text)
        self.assertIn('"appearance.darkMode"', self.overlay_text)
        self.assertIn("accent = is_dark", self.overlay_text)

        # Não Perturbe toggle
        self.assertIn('"cc_dnd"', self.overlay_text)
        self.assertIn('"Não Perturbe"', self.overlay_text)
        self.assertIn('"notifications.dnd"', self.overlay_text)
        self.assertIn("accent = is_dnd", self.overlay_text)

    def test_control_sliders_present(self):
        """Overlay must render sliders for Volume and Brightness."""
        # Volume slider
        self.assertIn('"cc_volume_slider"', self.overlay_text)
        self.assertIn('"SetVolume"', self.overlay_text)

        # Brightness slider
        self.assertIn('"cc_brightness_slider"', self.overlay_text)
        self.assertIn('"SetBrightness"', self.overlay_text)

        # Sliders must use Zenith.Slider
        self.assertIn("Zenith.Slider(", self.overlay_text)

    def test_window_height_calculation(self):
        """Window height must be dynamically calculated from layout constants and base_h."""
        self.assertIn("base_h", self.overlay_text)
        self.assertIn("win_height", self.overlay_text)
        self.assertIn("PAD_Y", self.overlay_text)
        self.assertIn("GAP", self.overlay_text)
        self.assertIn("TITLE_H", self.overlay_text)
        self.assertIn("BTN_H", self.overlay_text)
        self.assertIn("SLIDER_ROW_H", self.overlay_text)

    def test_no_hardcoded_font_sizes_or_hex_colors(self):
        """Overlay must not contain literal font_size = <digits> or hardcoded hex colors #rrggbb."""
        font_size_matches = re.findall(r"font_size\s*=\s*\d+", self.overlay_text)
        self.assertEqual(
            font_size_matches,
            [],
            f"overlays/ControlCenter.luau must not contain literal font_size = <digits>: {font_size_matches}",
        )

        hex_matches = re.findall(r"#[0-9a-fA-F]{6}", self.overlay_text)
        self.assertEqual(
            hex_matches,
            [],
            f"overlays/ControlCenter.luau must not contain hardcoded hex colors: {hex_matches}",
        )


if __name__ == "__main__":
    unittest.main()
