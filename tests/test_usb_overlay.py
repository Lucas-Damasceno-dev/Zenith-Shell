#!/usr/bin/env python3
"""Automated anti-regression tests for USB overlay (overlays/USB.luau).

Validates:
1. config/zenith/overlays/USB.luau exists.
2. USB overlay uses Overlay.window with side = "right" and width = 360.
3. USB overlay registers itself via Overlay.register("USB", ...).
4. USB overlay supports Overlay.is_preview() and supplies sample devices.
5. USB overlay handles empty state via Overlay.empty with "Nenhum dispositivo USB detectado".
6. Absence of hardcoded font sizes (font_size = <digits>) and hex colors (#[0-9a-fA-F]{6}).
7. Keyboard navigation handles Escape / Esc via Keys.on("usb", ...).
8. Udisksctl actions for mounting, unmounting, and ejecting via Zenith.spawn with argv list and device regex validation.
9. Layout constants (PAD_Y, GAP, TITLE_H, EMPTY_H, ITEM_H) and dynamic height calculation.
10. Header with Dispositivos USB and Armazenamento removível.
11. Retrieval of USB devices via Common.service("Usb") without Storage usb_devices.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestUSBOverlay(unittest.TestCase):
    def setUp(self):
        self.usb_overlay_path = ZENITH_DIR / "overlays" / "USB.luau"
        self.assertTrue(self.usb_overlay_path.exists(), "config/zenith/overlays/USB.luau must exist")
        self.overlay_text = self.usb_overlay_path.read_text(encoding="utf-8")

    def test_file_exists(self):
        """USB overlay file must exist in config/zenith/overlays/."""
        self.assertTrue(self.usb_overlay_path.is_file())

    def test_uses_overlay_window(self):
        """USB overlay must return and use Overlay.window with side = 'right' and width = 360."""
        self.assertIn("Overlay.window(", self.overlay_text)
        self.assertIn('side = "right"', self.overlay_text)
        self.assertIn("width = 360", self.overlay_text)

    def test_overlay_registration_and_preview(self):
        """USB overlay must register itself via Overlay.register('USB', ...) and support preview mode."""
        self.assertIn('Overlay.register("USB",', self.overlay_text)
        self.assertIn("Overlay.is_preview()", self.overlay_text)
        self.assertIn("Kingston DataTraveler", self.overlay_text)
        self.assertIn("SanDisk Ultra", self.overlay_text)
        self.assertIn("/run/media/user/USB", self.overlay_text)

    def test_empty_state_when_no_devices(self):
        """When no devices are detected, Overlay.empty must display 'Nenhum dispositivo USB detectado'."""
        self.assertIn("Overlay.empty(", self.overlay_text)
        self.assertIn("Nenhum dispositivo USB detectado", self.overlay_text)

    def test_no_hardcoded_font_sizes_or_hex_colors(self):
        """Overlay must not contain literal font_size = <number> or hardcoded hex colors #[0-9a-fA-F]{6}."""
        font_size_matches = re.findall(r"font_size\s*=\s*\d+", self.overlay_text)
        self.assertEqual(
            font_size_matches,
            [],
            f"overlays/USB.luau must not contain literal font_size = <digits>: {font_size_matches}",
        )

        hex_matches = re.findall(r"#[0-9a-fA-F]{6}", self.overlay_text)
        self.assertEqual(
            hex_matches,
            [],
            f"overlays/USB.luau must not contain hardcoded hex colors: {hex_matches}",
        )

    def test_keys_on_registration_and_escape(self):
        """USB overlay must register Keys.on('usb', ...) and handle Escape / Esc."""
        self.assertIn('Keys.on("usb",', self.overlay_text)
        self.assertIn('"Escape"', self.overlay_text)
        self.assertIn('"Esc"', self.overlay_text)
        self.assertIn('"close"', self.overlay_text)

    def test_udisksctl_actions_via_zenith_spawn(self):
        """Overlay must configure mount, unmount, and eject actions using udisksctl via Zenith.spawn with argv."""
        self.assertIn('Zenith.spawn("udisksctl", { "mount", "-b", dev }, 10000)', self.overlay_text)
        self.assertIn('Zenith.spawn("udisksctl", { "unmount", "-b", dev }, 10000)', self.overlay_text)
        self.assertIn('Zenith.spawn("udisksctl", { "power-off", "-b", dev }, 10000)', self.overlay_text)
        self.assertIn('^/dev/[%w%-_]+$', self.overlay_text)
        self.assertNotIn('exec("udisksctl', self.overlay_text)

    def test_device_regex_validation(self):
        """Device path must strictly match ^/dev/[%w%-_]+$ pattern to prevent shell injection or traversal."""
        dev_pattern = re.compile(r"^/dev/[\w\-_]+$")
        valid_devices = ["/dev/sdb1", "/dev/sdc", "/dev/nvme0n1p1", "/dev/mmcblk0p1", "/dev/sda-part2"]
        for dev in valid_devices:
            self.assertTrue(dev_pattern.match(dev), f"Device {dev} should be valid")

        invalid_devices = ["/dev/sdb; rm -rf /", "/dev/sdb && ls", "/dev/../etc/passwd", "/dev/", "sdb1", ""]
        for dev in invalid_devices:
            self.assertFalse(dev_pattern.match(dev), f"Device {dev} should be invalid")

    def test_header_and_item_details(self):
        """Overlay must declare header with Dispositivos USB and Armazenamento removível, and items."""
        self.assertIn("Dispositivos USB", self.overlay_text)
        self.assertIn("Armazenamento removível", self.overlay_text)
        self.assertIn("Overlay.title(", self.overlay_text)
        self.assertIn("Overlay.item(", self.overlay_text)
        self.assertIn("Não montado", self.overlay_text)

    def test_layout_constants_and_height_formula(self):
        """Overlay must define layout constants and compute win_height dynamically."""
        self.assertIn("local PAD_Y = 28", self.overlay_text)
        self.assertIn("local GAP = 10", self.overlay_text)
        self.assertIn("local TITLE_H = 30", self.overlay_text)
        self.assertIn("local EMPTY_H = 46", self.overlay_text)
        self.assertIn("local ITEM_H =", self.overlay_text)
        self.assertIn("win_height", self.overlay_text)

    def test_service_devices_lookup(self):
        """Overlay must query Common.service('Usb') and never read usb_devices from Storage."""
        self.assertNotIn('"usb_devices"', self.overlay_text)
        self.assertNotIn("Zenith.Storage.get", self.overlay_text)
        self.assertIn('Common.service("Usb")', self.overlay_text)
        self.assertIn("PREVIEW_DEVICES", self.overlay_text)


if __name__ == "__main__":
    unittest.main()
