#!/usr/bin/env python3
"""Automated anti-regression tests for Calendar and Network overlay improvements.

Validates:
1. Calendar days have on_click handlers storing/clearing "ui.calendar.selected" ("YYYY-MM-DD" or "").
2. Calendar selected day (not today) uses Theme.primary_container background and Theme.text color.
3. Calendar today maintains Theme.primary background and Theme.on_primary color.
4. Calendar non-today non-selected days have hover_background = Theme.hover.
5. Calendar selected date formatted in Portuguese caption below grid ("Theme.font.caption", "Theme.text_muted").
6. Network empty state contains rescan button with id "network_rescan".
7. Network rescan button calls Services.WifiRescan (NetworkManager RequestScan via D-Bus, sem nmcli).
8. Network rescan button displays "Procurando…" during rescan via "ephemeral:network.rescanning".
9. Absence of obsolete "reabra em instantes" message in Network.luau.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestOverlaysCalendarNetwork(unittest.TestCase):
    def setUp(self):
        self.calendar_path = ZENITH_DIR / "overlays" / "Calendar.luau"
        self.network_path = ZENITH_DIR / "overlays" / "Network.luau"
        self.calendar_text = self.calendar_path.read_text(encoding="utf-8")
        self.network_text = self.network_path.read_text(encoding="utf-8")

    def test_calendar_selected_key_usage(self):
        """Calendar must read and write ui.calendar.selected in YYYY-MM-DD format or clear it with empty string."""
        self.assertIn('"ui.calendar.selected"', self.calendar_text)
        self.assertIn('Store.set("ui.calendar.selected", "")', self.calendar_text)
        self.assertIn('Store.set("ui.calendar.selected", target)', self.calendar_text)
        # Check ISO YYYY-MM-DD format pattern
        self.assertIn('"%04d-%02d-%02d"', self.calendar_text)

    def test_calendar_days_have_on_click(self):
        """Valid calendar days must have on_click handler functions and pointer cursor."""
        self.assertIn("on_click = on_click", self.calendar_text)
        self.assertIn('cursor = if valid then "pointer" else nil', self.calendar_text)
        self.assertIn("local on_click = if valid then function()", self.calendar_text)

    def test_calendar_theme_roles_and_hover(self):
        """Calendar must use Theme.primary_container for selected, Theme.primary for today, and Theme.hover."""
        self.assertIn("Theme.primary_container", self.calendar_text)
        self.assertIn("Theme.hover", self.calendar_text)
        self.assertIn("Theme.primary", self.calendar_text)
        self.assertIn("Theme.on_primary", self.calendar_text)

        # Hover background must only apply to non-today non-selected valid days
        self.assertIn(
            "hover_background = if valid and not is_today and not is_selected then Theme.hover else nil",
            self.calendar_text,
        )

        # Background color logic
        self.assertIn(
            "background = if is_today then Theme.primary elseif is_selected then Theme.primary_container else \"transparent\"",
            self.calendar_text,
        )

        # No hardcoded hex colors
        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", self.calendar_text)
        self.assertEqual(hex_matches, [], f"Calendar.luau must not contain hardcoded hex colors: {hex_matches}")

    def test_calendar_selected_label_portuguese(self):
        """A line with Theme.font.caption and Theme.text_muted must show formatted date in Portuguese below grid."""
        self.assertIn("WEEKDAYS_FULL", self.calendar_text)
        self.assertIn('"Domingo"', self.calendar_text)
        self.assertIn('"Segunda"', self.calendar_text)
        self.assertIn('"Quinta"', self.calendar_text)
        self.assertIn("format_selected", self.calendar_text)
        self.assertIn("Theme.font.caption", self.calendar_text)
        self.assertIn("Theme.text_muted", self.calendar_text)
        self.assertIn("calendar_selected_label", self.calendar_text)

    def test_network_rescan_button_properties(self):
        """Network empty state must provide a button with id 'network_rescan' and 'Procurar redes agora' label."""
        self.assertIn('"network_rescan"', self.network_text)
        self.assertIn('"Procurar redes agora"', self.network_text)
        self.assertIn('"Procurando…"', self.network_text)
        self.assertIn('"ephemeral:network.rescanning"', self.network_text)

    def test_network_rescan_native(self):
        """Rescan vai pelo NetworkManager nativo (Services.WifiRescan), nunca por nmcli/shell."""
        self.assertIn('Common.service("WifiRescan")', self.network_text)
        self.assertNotIn('Zenith.spawn("nmcli"', self.network_text)

    def test_network_absence_of_reopen_text(self):
        """The legacy text 'reabra em instantes' must be completely absent."""
        self.assertNotIn("reabra em instantes", self.network_text)

    def test_network_empty_state_present(self):
        """Network empty state must still render Overlay.empty in rows == 0."""
        self.assertIn("Overlay.empty(", self.network_text)
        self.assertIn("Overlay.button(\"network_rescan\"", self.network_text)


if __name__ == "__main__":
    unittest.main()
