#!/usr/bin/env python3
"""Anti-regression tests for Fine Audit Fix B (11 UI/UX/contrast/contract fixes)."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
BAR_DIR = ZENITH_DIR / "bar"
OVERLAYS_DIR = ZENITH_DIR / "overlays"
PAGES_DIR = ZENITH_DIR / "settings" / "pages"

MODIFIED_OVERLAYS = [
    "Clipboard.luau",
    "Power.luau",
    "Weather.luau",
    "Media.luau",
    "Notifications.luau",
    "SystemMonitor.luau",
    "Calendar.luau",
    "DesktopCanvas.luau",
    "LockScreen.luau",
]


def read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def strip_luau_comments(src: str) -> str:
    lines: list[str] = []
    for line in src.splitlines():
        if line.lstrip().startswith("--"):
            continue
        lines.append(line)
    return "\n".join(lines)


class TestFineAuditFixes(unittest.TestCase):
    def test_strict_no_hex_and_no_literal_font_size_on_modified_overlays(self) -> None:
        hex_re = re.compile(r"#[0-9a-fA-F]{3,8}\b")
        font_lit_re = re.compile(r"\bfont_size\s*=\s*\d+")
        for name in MODIFIED_OVERLAYS:
            src = read(OVERLAYS_DIR / name)
            self.assertTrue(src.startswith("--!strict"), f"{name} deve começar com --!strict")
            code = strip_luau_comments(src)
            self.assertEqual(hex_re.findall(code), [], f"{name} contém hex literal")
            self.assertEqual(font_lit_re.findall(code), [], f"{name} contém font_size literal")

    def test_01_clipboard_keyboard_navigation_and_selection(self) -> None:
        src = read(OVERLAYS_DIR / "Clipboard.luau")
        code = strip_luau_comments(src)
        self.assertIn('"ephemeral:clipboard.selected_idx"', code)
        self.assertIn('"ephemeral:clipboard.visible_ids"', code)
        self.assertIn('"ephemeral:clipboard.filter_sig"', code)

        keys_block = code[code.index('Keys.on("clipboard"') : code.index("local ACCENTS")]
        self.assertIn('key == "Down"', keys_block)
        self.assertIn('key == "j" and not (mods and mods.input)', keys_block)
        self.assertIn('key == "Up"', keys_block)
        self.assertIn('key == "k" and not (mods and mods.input)', keys_block)
        self.assertIn('key == "Return"', keys_block)
        self.assertIn('key == "KP_Enter"', keys_block)
        self.assertIn('Zenith.action("clipboard:copy:" .. id)', keys_block)
        self.assertIn('return "close"', keys_block)
        self.assertNotIn("Zenith.exec", code)

        self.assertIn("if filter_changed then", code)
        self.assertIn("Store.set(SELECTED_IDX_KEY, 1)", code)
        self.assertIn("Store.set(VISIBLE_IDS_KEY, visible_ids)", code)
        self.assertIn("highlight = if is_selected then Theme.primary", code)
        self.assertIn('object_fit = "cover"', code)
        self.assertIn(":catch(", code)

    def test_02_power_actions_order_matches_footer_keycaps(self) -> None:
        src = read(OVERLAYS_DIR / "Power.luau")
        code = strip_luau_comments(src)
        actions_match = re.search(r"local ACTIONS = \{(.*?)\n\}", code, re.S)
        self.assertIsNotNone(actions_match)
        hotkeys = re.findall(r'hotkey\s*=\s*"([a-z])"', actions_match.group(1))
        self.assertEqual(hotkeys, ["l", "u", "h", "e", "r", "s"])
        ids = re.findall(r'id\s*=\s*"([a-z]+)"', actions_match.group(1))
        self.assertEqual(ids, ["lock", "suspend", "hibernate", "logout", "reboot", "poweroff"])
        self.assertIn('Charts.keycap("L U H E R S")', code)
        self.assertRegex(actions_match.group(1), r'id = "logout".*action = "dispatch:exit:",\s*confirm = true')

    def test_03_weather_feels_like_short_label(self) -> None:
        src = read(OVERLAYS_DIR / "Weather.luau")
        self.assertNotIn('"SENSAÇÃO"', src)
        self.assertIn(
            'metric_pill("weather_pill_feels", "thermometer", "TÉRMICA", fl_val, Theme.primary, "Sensação térmica: " .. fl_val)',
            src,
        )

    def test_04_bar_common_active_alpha_and_media_icon_contrast(self) -> None:
        common = read(BAR_DIR / "common.luau")
        self.assertIn(
            "background = Theme.alpha(Theme.primary_container, if Theme.is_dark then 0.28 else 0.26)",
            common,
        )
        self.assertIn(
            "hover_background = Theme.alpha(Theme.primary_container, if Theme.is_dark then 0.40 else 0.38)",
            common,
        )
        self.assertIn(
            "border_color = Theme.alpha(Theme.primary, if Theme.is_dark then 0.36 else 0.42)",
            common,
        )
        self.assertIn(
            "hover_border_color = Theme.alpha(Theme.primary, if Theme.is_dark then 0.50 else 0.56)",
            common,
        )
        self.assertIn("inner_highlight = if widget_bg then Theme.specular else nil", common)

        media = read(BAR_DIR / "media.luau")
        self.assertIn(
            "if playing then (if Theme.is_dark then Theme.primary else Theme.text) else Theme.text_muted",
            media,
        )

    def test_05_notifications_no_pua_critical_glyph(self) -> None:
        src = read(OVERLAYS_DIR / "Notifications.luau")
        code = strip_luau_comments(src)
        self.assertNotIn("󰀦", code)
        self.assertGreaterEqual(code.count('Icons.node("warning", Theme.font.caption'), 2)
        self.assertIn('text = "Críticas"', code)
        self.assertIn('text = "Crítica"', code)
        # Ensure we use a real glyph registered in core/icons.luau (not dangling "alert")
        icons_src = read(ZENITH_DIR / "core" / "icons.luau")
        self.assertIsNotNone(re.search(r"^\s{4}warning\s*=\s*function\b", icons_src, re.M), "warning deve existir em GLYPHS")
        self.assertNotIn('Icons.node("alert"', code)

    def test_06_media_spectrum_energy_guard_and_play_contrast(self) -> None:
        src = read(OVERLAYS_DIR / "Media.luau")
        code = strip_luau_comments(src)
        self.assertIn("local has_energy = false", code)
        self.assertIn("> 0.02 then", code)
        self.assertIn("has_spectrum = playing and (is_prev or has_energy)", code)
        self.assertIn("Theme.contrast(dynamic_accent, Theme.on_primary)", code)
        self.assertIn("Theme.contrast(dynamic_accent, Theme.text)", code)

    def test_07_system_monitor_terminal_icon_and_honest_temp(self) -> None:
        src = read(OVERLAYS_DIR / "SystemMonitor.luau")
        code = strip_luau_comments(src)
        self.assertIn('Overlay.button("sysmon_htop", "terminal", "Abrir Monitor Completo (htop)"', code)
        self.assertIn('Common.service("Cpu")', code)
        self.assertIn("cpu_snap.temp or cpu_snap.temperature", code)
        self.assertIn("sysmon_snap.temp_c", code)
        self.assertNotIn("else 42", code)
        self.assertIn('else "Temp: --"', code)
        self.assertIn("local is_thermal_alert = has_temp and temp_c >= 80", code)

    def test_08_desktop_canvas_empty_note_guard_and_calendar_contrast(self) -> None:
        dc = read(OVERLAYS_DIR / "DesktopCanvas.luau")
        self.assertIn('string.match(note_str, "^%s*$") ~= nil', dc)
        self.assertIn("then default_note else note_str", dc)

        cal = read(OVERLAYS_DIR / "Calendar.luau")
        self.assertIn(
            "color = if is_chip_active then (if Theme.is_dark then Theme.primary else Theme.text) else Theme.text_muted",
            cal,
        )

    def test_09_lockscreen_clock_uses_theme_token(self) -> None:
        src = read(OVERLAYS_DIR / "LockScreen.luau")
        self.assertIn("font_size = Theme.font.display * 4 + 4", src)
        self.assertIn("letter_spacing = -0.03", src)
        self.assertIsNone(re.search(r"\bfont_size\s*=\s*84\b", src))

    def test_10_telemetry_page_exposes_style_mode_chips(self) -> None:
        src = read(PAGES_DIR / "telemetry.luau")
        self.assertIn('C.chips("chip_telemetry_style_", "bar.telemetry.style.mode", "gauges"', src)
        self.assertIn('{ value = "gauges", label = "Anéis"', src)
        self.assertIn('{ value = "text", label = "Texto"', src)

    def test_11_bar_page_preset_description_wraps(self) -> None:
        src = read(PAGES_DIR / "bar.luau")
        self.assertIn(
            "Zenith.Text({ text = p.description, font_size = Theme.font.caption, color = Theme.text_muted, wrap = true, line_height = 1.3 })",
            src,
        )


if __name__ == "__main__":
    unittest.main()
