#!/usr/bin/env python3
"""Automated anti-regression tests for keyboard shortcuts and font tokens in overlays.

Validates:
1. Audio, Calendar, Media, Clipboard, Network, and Bluetooth overlays register Keys.on("<nome>")
   and import core/keys.
2. The 8 target overlay files (Audio, Calendar, Media, Clipboard, Network, Bluetooth, OSD, Toast)
   have zero numeric font_size literals (all tokenized to Theme.font.*).
3. Calendar treats "Left" and "Right" directional keys for month navigation.
4. Media treats space ("space" / "Space" / " ") and "p" for playback control.
5. Clipboard returns "focus:" to focus the search input via Ctrl+F.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OVERLAYS_DIR = ROOT / "config" / "zenith" / "overlays"

KEY_OVERLAYS = ["Audio", "Calendar", "Media", "Clipboard", "Network", "Bluetooth"]
ALL_TARGET_OVERLAYS = ["Audio", "Calendar", "Media", "Clipboard", "Network", "Bluetooth", "OSD", "Toast"]


class TestOverlayKeysAndFontTokens(unittest.TestCase):
    def setUp(self):
        self.contents = {
            name: (OVERLAYS_DIR / f"{name}.luau").read_text(encoding="utf-8")
            for name in ALL_TARGET_OVERLAYS
        }

    def test_keys_on_registration_and_import(self):
        """Each of the 6 interactive overlays must import core/keys and register Keys.on."""
        for name in KEY_OVERLAYS:
            content = self.contents[name]
            lower_name = name.lower()
            self.assertIn(
                'Zenith.import("core/keys")',
                content,
                f"{name}.luau must import core/keys",
            )
            self.assertTrue(
                re.search(rf'Keys\.on\(\s*"{lower_name}"', content),
                f'{name}.luau must register Keys.on("{lower_name}", ...)',
            )

    def test_no_numeric_font_size_literals(self):
        """None of the 8 overlay files may contain hardcoded numeric font_size literals."""
        pattern = re.compile(r"font_size\s*=\s*\d+")
        for name in ALL_TARGET_OVERLAYS:
            content = self.contents[name]
            matches = pattern.findall(content)
            self.assertEqual(
                matches,
                [],
                f"{name}.luau has hardcoded numeric font_size literals: {matches}",
            )

    def test_calendar_keys_navigation(self):
        """Calendar Keys.on must handle Left and Right for month navigation."""
        cal = self.contents["Calendar"]
        self.assertIn('"Left"', cal)
        self.assertIn('"Right"', cal)
        self.assertIn('"PageUp"', cal)
        self.assertIn('"PageDown"', cal)
        self.assertIn('"t"', cal)
        self.assertIn('"ui.calendar.offset"', cal)

    def test_media_keys_control(self):
        """Media Keys.on must handle space for play/pause toggle and Left/Right tracks."""
        media = self.contents["Media"]
        # Accepts space, Space, or " "
        self.assertTrue(
            'key == "space"' in media or 'key == "Space"' in media or 'key == " "' in media,
            "Media must handle space key",
        )
        self.assertIn('"p"', media)
        self.assertIn('"Left"', media)
        self.assertIn('"Right"', media)
        self.assertIn('"MediaControl"', media)

    def test_clipboard_focus_and_escape(self):
        """Clipboard Keys.on must return focus: on Ctrl+F and clear query on Escape."""
        clip = self.contents["Clipboard"]
        self.assertIn('"focus:', clip)
        self.assertIn('"clipboard_search_input"', clip)
        self.assertIn('"Escape"', clip)
        self.assertIn("mods.ctrl", clip)

    def test_audio_network_bluetooth_keys(self):
        """Audio, Network, and Bluetooth must register expected shortcuts."""
        audio = self.contents["Audio"]
        self.assertIn('"m"', audio)
        self.assertIn('"+"', audio)
        self.assertIn('"-"', audio)

        net = self.contents["Network"]
        self.assertIn('"r"', net)
        self.assertIn("rescan_wifi", net)

        bt = self.contents["Bluetooth"]
        self.assertIn('"r"', bt)
        self.assertIn('"services.bluetoothSettings"', bt)


if __name__ == "__main__":
    unittest.main()
