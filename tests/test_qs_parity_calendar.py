#!/usr/bin/env python3
"""Automated parity tests for Quickshell -> Zenith migration in AREA=calendar.

Verifies strict parity between Quickshell reference implementations:
- overlays/CalendarPopup.qml (3.6k lines: mês, agenda, eventos, tarefas, pomodoro/foco, cronômetro)
- overlays/BarMediaPopup.qml (977 lines: waveform seek bar, spectrum CAVA, lyrics, volume, copy info)
and the native Zenith Luau implementations:
- config/zenith/overlays/Calendar.luau
- config/zenith/overlays/Media.luau
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
OVERLAYS_DIR = ZENITH_DIR / "overlays"


class TestQSParityCalendarAndMedia(unittest.TestCase):
    def setUp(self):
        self.calendar_path = OVERLAYS_DIR / "Calendar.luau"
        self.media_path = OVERLAYS_DIR / "Media.luau"
        self.calendar_text = self.calendar_path.read_text(encoding="utf-8")
        self.media_text = self.media_path.read_text(encoding="utf-8")

    def test_strict_mode_and_zero_hex_colors(self):
        """Calendar.luau and Media.luau must begin with --!strict and have zero hardcoded hex colors."""
        for name, text in [("Calendar.luau", self.calendar_text), ("Media.luau", self.media_text)]:
            self.assertTrue(text.startswith("--!strict"), f"{name} must start with --!strict")
            hexes = re.findall(r"#[0-9a-fA-F]{3,8}\b", text)
            self.assertEqual(hexes, [], f"{name} must not contain hardcoded hex codes: {hexes}")

    def test_no_numeric_font_size_literals(self):
        """Neither Calendar.luau nor Media.luau may contain hardcoded numeric font_size literals."""
        pattern = re.compile(r"font_size\s*=\s*\d+")
        for name, text in [("Calendar.luau", self.calendar_text), ("Media.luau", self.media_text)]:
            matches = pattern.findall(text)
            self.assertEqual(
                matches,
                [],
                f"{name} has hardcoded numeric font_size literals: {matches}",
            )

    def test_layout_constants_and_window_calls(self):
        """Both overlays must declare named layout constants (PAD_Y, GAP) and return Overlay.window."""
        for name, text in [("Calendar.luau", self.calendar_text), ("Media.luau", self.media_text)]:
            self.assertIn("local PAD_Y = 28", text, f"{name} must declare PAD_Y = 28")
            self.assertIn("local GAP = 10", text, f"{name} must declare GAP = 10")
            self.assertIn("Overlay.window(", text, f"{name} must call Overlay.window")

    def test_calendar_tab_bar_and_navigation(self):
        """Calendar must offer 4 tabs (Quickshell): Mês, Tarefas, Foco (Pomodoro), Crono (Cronômetro) — rótulos curtos cabem em 320 px."""
        self.assertIn("calendar_tab_bar", self.calendar_text)
        self.assertIn('"calendar_tab_"', self.calendar_text)
        self.assertIn('"ui.calendar.tab"', self.calendar_text)
        self.assertIn('"Tarefas"', self.calendar_text)
        self.assertIn('label = "Foco"', self.calendar_text)
        self.assertIn('label = "Crono"', self.calendar_text)

    def test_calendar_month_grid_and_events(self):
        """Calendar month grid must highlight today, selected day, hover, and show event indicators."""
        self.assertIn("calendar_title", self.calendar_text)
        self.assertIn("calendar_prev", self.calendar_text)
        self.assertIn("calendar_next", self.calendar_text)
        self.assertIn("calendar_today", self.calendar_text)
        self.assertIn("Theme.primary_container", self.calendar_text)
        self.assertIn("Theme.on_primary", self.calendar_text)
        self.assertIn("Theme.hover", self.calendar_text)
        self.assertIn("calendar_selected_label", self.calendar_text)
        self.assertIn("calendar_selected_container", self.calendar_text)
        self.assertIn("format_selected", self.calendar_text)
        self.assertIn("greeting", self.calendar_text)
        self.assertIn("refresh_events", self.calendar_text)
        self.assertIn("calendar-events.json", self.calendar_text)

    def test_calendar_tasks_tab(self):
        """Calendar Tarefas tab must provide task input, add button, checkboxes, priorities, and list."""
        self.assertIn("Lista de Tarefas", self.calendar_text)
        self.assertIn("calendar_todo_input", self.calendar_text)
        self.assertIn("calendar_add_todo_btn", self.calendar_text)
        self.assertIn("todo_chk_", self.calendar_text)
        self.assertIn("todo_del_", self.calendar_text)
        self.assertIn("toggle_todo", self.calendar_text)
        self.assertIn("delete_todo", self.calendar_text)
        self.assertIn("Nenhuma tarefa pendente", self.calendar_text)

    def test_calendar_pomodoro_integration(self):
        """Calendar Pomodoro tab must integrate with services.pomodoro.* (bar/pomodoro.luau contract)."""
        self.assertIn("services.pomodoro.running", self.calendar_text)
        self.assertIn("services.pomodoro.is_break", self.calendar_text)
        self.assertIn("services.pomodoro.remaining", self.calendar_text)
        self.assertIn("pomodoro_timer_display", self.calendar_text)
        self.assertIn("pomo_reset", self.calendar_text)
        self.assertIn("pomo_toggle", self.calendar_text)
        self.assertIn("pomo_mode_work", self.calendar_text)
        self.assertIn("pomo_mode_break", self.calendar_text)
        self.assertIn("format_timer", self.calendar_text)
        self.assertIn("Sessão", self.calendar_text)

    def test_calendar_stopwatch_tab(self):
        """Calendar Cronômetro tab must provide timer display, reset, lap, and start/stop controls."""
        self.assertIn("stopwatch_timer_display", self.calendar_text)
        self.assertIn("sw_reset", self.calendar_text)
        self.assertIn("sw_lap", self.calendar_text)
        self.assertIn("sw_toggle", self.calendar_text)
        self.assertIn("format_stopwatch", self.calendar_text)
        self.assertIn("ui.calendar.sw_running", self.calendar_text)
        self.assertIn("ui.calendar.sw_elapsed", self.calendar_text)
        self.assertIn("ui.calendar.sw_laps", self.calendar_text)

    def test_calendar_keyboard_shortcuts(self):
        """Calendar Keys.on must handle Escape, Left, Right, PageUp, PageDown, t, 1-4, and space."""
        self.assertIn('Keys.on("calendar"', self.calendar_text)
        self.assertIn('"Left"', self.calendar_text)
        self.assertIn('"Right"', self.calendar_text)
        self.assertIn('"PageUp"', self.calendar_text)
        self.assertIn('"PageDown"', self.calendar_text)
        self.assertIn('"t"', self.calendar_text)
        self.assertIn('"1"', self.calendar_text)
        self.assertIn('"2"', self.calendar_text)
        self.assertIn('"3"', self.calendar_text)
        self.assertIn('"4"', self.calendar_text)
        self.assertIn('"space"', self.calendar_text)

    def test_media_metadata_and_art(self):
        """Media must support album art (Image or placeholder), track title, artist, and album."""
        self.assertIn("media_art_image", self.media_text)
        self.assertIn("media_art_placeholder", self.media_text)
        self.assertIn("media_overlay_title", self.media_text)
        self.assertIn("Zenith.Image", self.media_text)
        self.assertIn("player_label", self.media_text)

    def test_media_waveform_and_cava_spectrum(self):
        """Media must feature WaveformSeekBar procedural bars and CAVA FFT spectrum visualizer."""
        self.assertIn("generate_waveform", self.media_text)
        self.assertIn("hash_string", self.media_text)
        self.assertIn("media_progress_block", self.media_text)
        self.assertIn("Overlay.meter", self.media_text)
        self.assertIn("fmt_time", self.media_text)
        self.assertIn('"Spectrum"', self.media_text)
        self.assertIn("Hi-Res", self.media_text)
        self.assertIn("media_step_back", self.media_text)
        self.assertIn("media_step_fwd", self.media_text)

    def test_media_playback_controls_and_shortcuts(self):
        """Media must provide shuffle, prev, play/pause, next, loop, copy info, lyrics, and volume."""
        self.assertIn("media_shuffle", self.media_text)
        self.assertIn("media_prev", self.media_text)
        self.assertIn("media_toggle", self.media_text)
        self.assertIn("media_next", self.media_text)
        self.assertIn("media_loop", self.media_text)
        self.assertIn("media_copy_info", self.media_text)
        self.assertIn('Zenith.action("copy:"', self.media_text)
        self.assertIn("media_lyrics_toggle", self.media_text)
        self.assertIn("media_vol_shortcut", self.media_text)
        self.assertIn("media_lyrics_box", self.media_text)
        self.assertIn('Keys.on("media"', self.media_text)
        self.assertIn('"space"', self.media_text)
        self.assertIn('"p"', self.media_text)
        self.assertIn('"c"', self.media_text)
        self.assertIn('"s"', self.media_text)
        self.assertIn('"l"', self.media_text)
        self.assertIn('"Up"', self.media_text)
        self.assertIn('"Down"', self.media_text)
        self.assertIn('"m"', self.media_text)

    def test_pomodoro_and_stopwatch_epoch_progression_contract(self):
        """Pomodoro and Stopwatch must persist real epoch timestamps (target_end_at / sw_started_at) and notify on zero."""
        pomo_engine = (ZENITH_DIR / "core" / "pomodoro.luau").read_text(encoding="utf-8")
        self.assertTrue(pomo_engine.startswith("--!strict"))
        self.assertIn("services.pomodoro.target_end_at", pomo_engine)
        self.assertIn("os.time()", pomo_engine)
        self.assertIn('"notify-send"', pomo_engine)
        self.assertIn('Zenith.import("core/pomodoro")', self.calendar_text)
        self.assertIn("ui.calendar.sw_started_at", self.calendar_text)


if __name__ == "__main__":
    unittest.main()
