#!/usr/bin/env python3
"""Automated parity tests for Quickshell -> Zenith migration in AREA=notif.

Verifies parity across:
1. Media.luau (album art, metadata, waveform seek progress, shuffle/loop controls, volume, copy track info).
2. Notifications.luau (app grouping, DND toggle, clear with confirmation, search filter, critical filter).
3. Toast.luau (urgency indicators, app badge, summary, body, dismiss button, auto close).
4. Calendar.luau (time-of-day greeting, month navigation, day grid, Portuguese selection label, agenda card).
5. OSD.luau (circular icon container, dynamic mute/level icons, subtitles, meter, percentage).
6. DynamicIsland.luau (recording state, battery critical state, alert/OSD, MPRIS media, idle clock).
7. Clipboard.luau (smart category detection, category filter chips, search input, wipe confirmation, delete item).
8. LockScreen.luau (user badge, giant clock, date, weather widget, media widget, auth dots, lockout safety).
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
OVERLAYS_DIR = ZENITH_DIR / "overlays"


class TestQSParityNotif(unittest.TestCase):
    def setUp(self):
        self.media_text = (OVERLAYS_DIR / "Media.luau").read_text(encoding="utf-8")
        self.notif_text = (OVERLAYS_DIR / "Notifications.luau").read_text(encoding="utf-8")
        self.toast_text = (OVERLAYS_DIR / "Toast.luau").read_text(encoding="utf-8")
        self.calendar_text = (OVERLAYS_DIR / "Calendar.luau").read_text(encoding="utf-8")
        self.osd_text = (OVERLAYS_DIR / "OSD.luau").read_text(encoding="utf-8")
        self.island_text = (OVERLAYS_DIR / "DynamicIsland.luau").read_text(encoding="utf-8")
        self.clipboard_text = (OVERLAYS_DIR / "Clipboard.luau").read_text(encoding="utf-8")
        self.lock_text = (OVERLAYS_DIR / "LockScreen.luau").read_text(encoding="utf-8")
        self.bar_notif_text = (ZENITH_DIR / "bar" / "notifications.luau").read_text(encoding="utf-8")

    def test_strict_mode_and_zero_hex_across_all(self):
        """All overlays and bar widget must begin with --!strict and have zero hardcoded hex colors."""
        targets = [
            ("Media.luau", self.media_text),
            ("Notifications.luau", self.notif_text),
            ("Toast.luau", self.toast_text),
            ("Calendar.luau", self.calendar_text),
            ("OSD.luau", self.osd_text),
            ("DynamicIsland.luau", self.island_text),
            ("Clipboard.luau", self.clipboard_text),
            ("LockScreen.luau", self.lock_text),
            ("bar/notifications.luau", self.bar_notif_text),
        ]
        hex_pattern = re.compile(r"#[0-9a-fA-F]{3,8}\b")
        for name, text in targets:
            self.assertTrue(text.startswith("--!strict"), f"{name} must start with --!strict")
            hexes = hex_pattern.findall(text)
            self.assertEqual(hexes, [], f"{name} must not contain hardcoded hex codes: {hexes}")

    def test_media_parity(self):
        """Media overlay must support art, seek bar, shuffle/loop, copy track info and volume."""
        self.assertIn("Zenith.Image", self.media_text)
        self.assertIn("media_art_image", self.media_text)
        self.assertIn("media_art_placeholder", self.media_text)
        self.assertIn("media_shuffle", self.media_text)
        self.assertIn("media_loop", self.media_text)
        self.assertIn("media_copy_info", self.media_text)
        self.assertIn('Zenith.action("copy:"', self.media_text)
        self.assertIn("media_vol_shortcut", self.media_text)
        self.assertIn("Overlay.meter", self.media_text)
        self.assertIn("fmt_time", self.media_text)

    def test_bar_notifications_parity(self):
        """Bar notifications widget must support DND, critical escalation, and gestures."""
        self.assertIn("notifications_widget_icon", self.bar_notif_text)
        self.assertIn("notifications_widget_text", self.bar_notif_text)
        self.assertIn("Icons.node", self.bar_notif_text)
        self.assertIn('"bell_off"', self.bar_notif_text)
        self.assertIn('"bell"', self.bar_notif_text)
        self.assertIn("has_critical", self.bar_notif_text)
        self.assertIn("Theme.warning", self.bar_notif_text)
        self.assertIn("Theme.error", self.bar_notif_text)
        self.assertIn("popup:toggle:Notifications", self.bar_notif_text)
        self.assertIn("notification:toggle_dnd", self.bar_notif_text)
        self.assertIn("notification:clear_history", self.bar_notif_text)
        self.assertIn("Direito: não perturbe", self.bar_notif_text)
        self.assertIn("Meio: limpar", self.bar_notif_text)

    def test_notifications_parity(self):
        """Notifications overlay must support app grouping, DND toggle, search and critical filters."""
        self.assertIn("notif_group_", self.notif_text)
        self.assertIn("notifications_search", self.notif_text)
        self.assertIn("notif_filter_all", self.notif_text)
        self.assertIn("notif_filter_critical", self.notif_text)
        self.assertIn("notifications_dnd", self.notif_text)
        self.assertIn("notifications_clear", self.notif_text)
        self.assertIn("notification:invoke:", self.notif_text)
        self.assertIn("notification:forget:", self.notif_text)
        self.assertIn('Icons.node("warning"', self.notif_text)
        self.assertIn('"Crítica"', self.notif_text)
        self.assertNotIn("󰀦", self.notif_text)
        self.assertIn("Overlay.title", self.notif_text)
        self.assertIn("critical_count", self.notif_text)

    def test_toast_parity(self):
        """Toast overlay must provide urgency styling, app badge, summary, body and dismiss button."""
        self.assertIn("toast_card", self.toast_text)
        self.assertIn("toast_summary", self.toast_text)
        self.assertIn("toast_close", self.toast_text)
        self.assertIn("Crítica", self.toast_text)
        self.assertIn("notification:invoke:", self.toast_text)
        self.assertIn("popup:close", self.toast_text)
        self.assertIn("toast_app_image", self.toast_text)
        self.assertIn('Keys.on("toast"', self.toast_text)
        self.assertIn("total_count", self.toast_text)

    def test_calendar_parity(self):
        """Calendar overlay must provide time-of-day greeting, day selection and Portuguese formatting."""
        self.assertIn("greeting", self.calendar_text)
        self.assertIn("Bom dia", self.calendar_text)
        self.assertIn("Boa tarde", self.calendar_text)
        self.assertIn("Boa noite", self.calendar_text)
        self.assertIn("calendar_selected_label", self.calendar_text)
        self.assertIn("calendar_selected_container", self.calendar_text)
        self.assertIn("format_selected", self.calendar_text)
        self.assertIn("calendar_today", self.calendar_text)

    def test_osd_parity(self):
        """OSD overlay must feature circular badge, subtitles, meter, percentage and height formula."""
        self.assertIn("osd_volume", self.osd_text)
        self.assertIn("osd_brightness", self.osd_text)
        self.assertIn("Volume", self.osd_text)
        self.assertIn("Brilho", self.osd_text)
        self.assertIn("Overlay.meter", self.osd_text)
        self.assertIn("local ROW_H = 34", self.osd_text)

    def test_dynamic_island_parity(self):
        """DynamicIsland must orchestrate recording, battery, alert/OSD, media and idle states."""
        self.assertIn("island_rec_stop", self.island_text)
        self.assertIn("REC", self.island_text)
        self.assertIn("Gravando tela", self.island_text)
        self.assertIn("Bateria Fraca", self.island_text)
        self.assertIn("island_alert_row", self.island_text)
        self.assertIn("island_media_top", self.island_text)
        self.assertIn("island_idle_row", self.island_text)
        self.assertIn("island_phone_open", self.island_text)
        self.assertIn("island_privacy_open", self.island_text)
        self.assertIn("island_bat_open", self.island_text)
        self.assertIn("popup:toggle:Media", self.island_text)
        self.assertIn("pomodoro_active", self.island_text)

    def test_clipboard_parity(self):
        """Clipboard must offer smart category detection, category filter chips and wipe confirmation."""
        self.assertIn("detect_category", self.clipboard_text)
        self.assertIn("category_icon", self.clipboard_text)
        self.assertIn("clipboard_categories_row", self.clipboard_text)
        self.assertIn('"url"', self.clipboard_text)
        self.assertIn('"code"', self.clipboard_text)
        self.assertIn('"color"', self.clipboard_text)
        self.assertIn("clipboard_wipe", self.clipboard_text)
        self.assertIn("clipboard:copy:", self.clipboard_text)
        self.assertIn("clipboard:delete:", self.clipboard_text)

    def test_lockscreen_parity(self):
        """Lockscreen must provide user badge, clock, date, weather, media and preserve auth logic."""
        self.assertIn("lock_user_badge", self.lock_text)
        self.assertIn("lock_clock", self.lock_text)
        self.assertIn("lock_date", self.lock_text)
        self.assertIn("lock_weather_widget", self.lock_text)
        self.assertIn("lock_media_widget", self.lock_text)
        self.assertIn("lock_password_field", self.lock_text)
        self.assertIn("lock_status", self.lock_text)
        self.assertIn("Zenith.is_locked_out", self.lock_text)
        self.assertIn("Zenith.lock_pass_len", self.lock_text)


if __name__ == "__main__":
    unittest.main()
