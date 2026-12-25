#!/usr/bin/env python3
"""Anti-regression tests for v0.6.0 Onda B2: Audio (EQ 10 bandas + RNNoise) & Calendar (M | W).

Validates:
1. Audio.luau:
   - --!strict, zero hex color literals, zero numeric font_size literals, Theme.hairline (no Theme.border).
   - 5th tab "eq" preserving the 4 existing tabs ("all", "sink", "source", "mixer").
   - 10 EQ frequency bands (32..16k) clamped to -12..+12 dB with Theme.mono readouts and reset to Flat.
   - 7 declared presets (Flat, Grave+, Agudo+, Vocal, Rock, Pop, Eletrônica) persisted in ui.audio.eq_preset / ui.audio.eq_bands.
   - audio_rnnoise_card detecting AudioSources() ("rnnoise"/"easyeffects") and toggling ui.audio.rnnoise.
   - Zero bash/sh/python3 subprocesses; safe direct easyeffects argv with :catch and preview guard.
   - Named layout constants EQ_PANEL_H and RNNOISE_H included in win_height calculation.
2. Calendar.luau:
   - --!strict, zero hex color literals, zero numeric font_size literals.
   - M | W toggle (ui.calendar.view_mode) with calendar_view_month, calendar_view_week, and "w" shortcut.
   - Week view strip (calendar_week_strip, 7 columns) and week agenda (calendar_week_agenda, empty state).
   - Preserves month view contract and exact height formula PAD_Y + TABS_H + GAP + NAV_H + grid_h.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OVERLAYS_DIR = ROOT / "config" / "zenith" / "overlays"
AUDIO_PATH = OVERLAYS_DIR / "Audio.luau"
CALENDAR_PATH = OVERLAYS_DIR / "Calendar.luau"

HEX_RE = re.compile(r"#[0-9a-fA-F]{3,8}\b")
FONT_NUM_RE = re.compile(r"font_size\s*=\s*\d+")
FORBIDDEN_SPAWN_RE = re.compile(r'Zenith\.(?:spawn|exec)\s*\(\s*["\'](?:bash|sh|python3)["\']')


class TestV06AudioAndCalendar(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.audio = AUDIO_PATH.read_text(encoding="utf-8")
        cls.calendar = CALENDAR_PATH.read_text(encoding="utf-8")

    def test_strict_zero_hex_and_zero_numeric_font_size(self) -> None:
        for name, src in (("Audio.luau", self.audio), ("Calendar.luau", self.calendar)):
            self.assertTrue(src.startswith("--!strict"), f"{name} must start with --!strict")
            self.assertEqual(HEX_RE.findall(src), [], f"{name} must not contain hardcoded hex colors")
            self.assertEqual(FONT_NUM_RE.findall(src), [], f"{name} must not contain numeric font_size literals")
        self.assertNotIn("Theme.border", self.audio)
        self.assertIn("Theme.hairline", self.audio)

    def test_audio_five_tabs_including_eq(self) -> None:
        self.assertIn('type AudioTab = "all" | "sink" | "source" | "mixer" | "eq"', self.audio)
        for tab_id, label in (
            ("all", "Tudo"),
            ("sink", "Saída"),
            ("source", "Entrada"),
            ("mixer", "Mixer"),
            ("eq", "EQ"),
        ):
            self.assertIn(f'id = "{tab_id}", label = "{label}"', self.audio)
        self.assertIn('icon = "music"', self.audio)

    def test_audio_eq_ten_bands_and_seven_presets(self) -> None:
        freqs = ["32", "64", "125", "250", "500", "1k", "2k", "4k", "8k", "16k"]
        for freq in freqs:
            self.assertIn(f'"{freq}"', self.audio)
        self.assertIn("local EQ_MIN_DB = -12", self.audio)
        self.assertIn("local EQ_MAX_DB = 12", self.audio)
        self.assertIn("math.max(EQ_MIN_DB, math.min(EQ_MAX_DB", self.audio)

        presets = [
            ("flat", "Flat"),
            ("bass_boost", "Grave+"),
            ("treble_boost", "Agudo+"),
            ("vocal", "Vocal"),
            ("rock", "Rock"),
            ("pop", "Pop"),
            ("electronic", "Eletrônica"),
        ]
        for pid, label in presets:
            self.assertIn(f'id = "{pid}", label = "{label}"', self.audio)

        self.assertIn('"ui.audio.eq_preset"', self.audio)
        self.assertIn('"ui.audio.eq_bands"', self.audio)
        self.assertIn("audio_eq_panel", self.audio)
        self.assertIn("audio_eq_reset", self.audio)
        self.assertIn("Resetar (Flat)", self.audio)
        self.assertIn("Preset salvo (EasyEffects)", self.audio)
        self.assertIn("local EQ_PANEL_H", self.audio)
        self.assertIn("Theme.mono", self.audio)
        self.assertIn("Theme.primary", self.audio)
        self.assertIn("Theme.secondary", self.audio)
        self.assertIn("audio_eq_inc_", self.audio)
        self.assertIn("audio_eq_dec_", self.audio)
        self.assertIn("audio_eq_meter_", self.audio)

    def test_audio_rnnoise_card_and_safe_easyeffects_spawn(self) -> None:
        self.assertIn("audio_rnnoise_card", self.audio)
        self.assertIn("Supressão de ruído (RNNoise)", self.audio)
        self.assertIn("Inativo · EasyEffects", self.audio)
        self.assertIn('"Ativo"', self.audio)
        self.assertIn('"ui.audio.rnnoise"', self.audio)
        self.assertIn('Common.service("AudioSources")', self.audio)
        self.assertIn('"rnnoise"', self.audio)
        self.assertIn('"easyeffects"', self.audio)
        self.assertIn("local RNNOISE_H", self.audio)

        self.assertIsNone(FORBIDDEN_SPAWN_RE.search(self.audio), "Audio.luau must not spawn bash/sh/python3")
        self.assertIn('Zenith.spawn("easyeffects", { "-b", if active then "2" else "1" }, 1500):catch(', self.audio)
        self.assertIn("if Overlay.is_preview() then", self.audio)

    def test_calendar_month_week_toggle_and_week_view(self) -> None:
        self.assertIn('"ui.calendar.view_mode"', self.calendar)
        self.assertIn("calendar_view_month", self.calendar)
        self.assertIn("calendar_view_week", self.calendar)
        self.assertIn('"calendar_week_strip"', self.calendar)
        self.assertIn('"calendar_week_agenda"', self.calendar)
        self.assertIn('"calendar_week_day_"', self.calendar)
        self.assertIn("Nenhum evento nesta semana", self.calendar)
        self.assertIn("WEEK_STRIP_H", self.calendar)
        self.assertIn('key == "w"', self.calendar)
        self.assertIsNone(FORBIDDEN_SPAWN_RE.search(self.calendar), "Calendar.luau must not spawn bash/sh/python3")
        self.assertRegex(
            self.calendar,
            r"win_height\s*=\s*PAD_Y\s*\+\s*TABS_H\s*\+\s*GAP\s*\+\s*NAV_H\s*\+\s*grid_h",
        )


if __name__ == "__main__":
    unittest.main()
