#!/usr/bin/env python3
"""Automated anti-regression tests for Quickshell Parity: Canvas, ScreenDraw & DisplayIdentifier (AREA=canvas).

Validates parity of Zenith canvas and annotation overlays with Quickshell equivalents:
1. DesktopCanvas.luau:
   - DesktopClockWidget parity: Greeting message by hour, large display clock, extended uppercase date with accent pill.
   - DesktopMetricsWidget parity: CPU, RAM, Disk hardware telemetry meters, and click action to open system monitor.
   - DesktopSpectrumWidget parity: Audio-reactive spectrum soundbars via CAVA (16 bars), proportional heights.
   - DesktopNotesWidget parity: Sticky post-it notes block with status indicator, persistence via Store.
   - Weather integration: Preserved weather card with temperature and conditions.
2. ScreenDraw.luau:
   - ScreenDrawOverlay & ScreenDrawUtils parity: 5 tools (Pen, Highlighter, Arrow, Rectangle, Step Stamp with counter).
   - 3 stroke widths (Fine, Medium, Thick).
   - Palette swatches using semantic theme roles.
   - Action buttons (Toggle brush, Clear, Undo, Visibility, Copy screenshot, Save screenshot).
   - Extended keyboard shortcuts (Escape, P, H, A, R/B, S, 1-3, U, C/Delete).
3. DisplayIdentifier.luau:
   - DisplayIdentifierOverlay parity: Giant display number badge, connector name, resolution and refresh rate.
   - Layer overlay, keyboard = "none", auto_close_ms = 2500.
   - Multi-monitor iteration via Zenith.outputs / Zenith.Services.Outputs.
   - Escape / Esc keyboard shortcut and preview isolation.
4. Universal Design System & Theme hygiene:
   - All 3 files must start with --!strict.
   - Zero hardcoded hex colors (#[0-9a-fA-F]{3,8}).
   - Zero hardcoded numeric font sizes (font_size = <digits>).
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
OVERLAYS_DIR = ZENITH_DIR / "overlays"

CANVAS_OVERLAYS = [
    "DesktopCanvas",
    "ScreenDraw",
    "DisplayIdentifier",
]


class TestQSParityCanvas(unittest.TestCase):
    def setUp(self):
        self.contents = {}
        for name in CANVAS_OVERLAYS:
            path = OVERLAYS_DIR / f"{name}.luau"
            self.assertTrue(path.exists(), f"Overlay file {path} must exist")
            self.contents[name] = path.read_text(encoding="utf-8")

    def test_strict_mode_and_theme_hygiene_across_all(self):
        """All canvas overlays must enforce --!strict and zero hardcoded font sizes or hex literals."""
        for name, text in self.contents.items():
            self.assertTrue(
                text.startswith("--!strict"),
                f"Overlay {name}.luau must start with --!strict",
            )

            font_sizes = re.findall(r"font_size\s*=\s*\d+", text)
            self.assertEqual(
                font_sizes,
                [],
                f"Overlay {name}.luau must not contain literal font_size = <digits>: {font_sizes}",
            )

            hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", text)
            self.assertEqual(
                hex_matches,
                [],
                f"Overlay {name}.luau must not contain hardcoded hex colors: {hex_matches}",
            )

    def test_desktop_canvas_parity(self):
        """DesktopCanvas.luau must provide clock, metrics, audio spectrum, weather, and notes widgets."""
        src = self.contents["DesktopCanvas"]

        # 1. DesktopClockWidget parity
        self.assertIn("desktop_canvas_greeting", src)
        self.assertIn("get_greeting", src)
        self.assertIn("desktop_canvas_clock_time", src)
        self.assertIn("desktop_canvas_clock_date", src)
        self.assertIn("format_extended_date", src)

        # 2. DesktopMetricsWidget parity
        self.assertIn("desktop_canvas_metrics", src)
        self.assertIn("CPU", src)
        self.assertIn("RAM", src)
        self.assertIn("DISCO", src)
        self.assertIn("popup:toggle:SystemMonitor", src)

        # 3. DesktopSpectrumWidget parity (CAVA audio spectrum)
        self.assertIn("desktop_canvas_spectrum", src)
        self.assertIn("Spectrum", src)
        self.assertIn("SPECTRUM_H", src)

        # 4. DesktopNotesWidget parity
        self.assertIn("desktop_canvas_notes", src)
        self.assertIn("desktop_canvas_note_content", src)
        self.assertIn("Notas Rápidas", src)
        self.assertIn("ui.desktop_canvas.notes", src)

        # 5. Weather summary integration
        self.assertIn("desktop_canvas_weather", src)
        self.assertIn('Common.service("Weather")', src)

        # 6. Window and registration
        self.assertIn('Overlay.register("DesktopCanvas",', src)
        self.assertIn("return DesktopCanvasOverlay()", src)

    def test_screen_draw_parity(self):
        """ScreenDraw.luau must provide 5 tools, 3 stroke widths, color swatches, actions and hotkeys."""
        src = self.contents["ScreenDraw"]

        # 1. 5 Tools from QS (Pen, Highlighter, Arrow, Rectangle, Step Stamp)
        self.assertIn("draw_tool_pen", src)
        self.assertIn("draw_tool_highlighter", src)
        self.assertIn("draw_tool_arrow", src)
        self.assertIn("draw_tool_rectangle", src)
        self.assertIn("draw_tool_stamp", src)

        # 2. 3 Stroke widths from QS (Fine, Medium, Thick)
        self.assertIn("draw_w_fine", src)
        self.assertIn("draw_w_medium", src)
        self.assertIn("draw_w_thick", src)

        # 3. Canonical actions + QS extras (copy & save screenshot)
        self.assertIn("draw_toggle", src)
        self.assertIn("draw_clear", src)
        self.assertIn("draw_undo", src)
        self.assertIn("draw_vis", src)
        self.assertIn("draw_copy", src)
        self.assertIn("draw_save", src)
        self.assertIn("grim", src)
        self.assertIn("wl-copy", src)

        # 4. Keyboard shortcuts in Keys.on("screendraw", ...)
        self.assertIn('Keys.on("screendraw"', src)
        self.assertIn('"Escape"', src)
        self.assertIn('"p"', src)
        self.assertIn('"h"', src)
        self.assertIn('"a"', src)
        self.assertIn('"s"', src)
        self.assertIn('"1"', src)
        self.assertIn('"2"', src)
        self.assertIn('"3"', src)
        self.assertIn('"u"', src)
        self.assertIn('"c"', src)

        # 5. Window and registration
        self.assertIn('Overlay.register("ScreenDraw",', src)
        self.assertIn("return ScreenDrawOverlay()", src)

    def test_display_identifier_parity(self):
        """DisplayIdentifier.luau must provide giant badge, connector name, resolution/refresh, and auto-close."""
        src = self.contents["DisplayIdentifier"]

        # 1. Layout & Presentation
        self.assertIn("Identificador de Telas", src)
        self.assertIn("display_card_", src)
        self.assertIn("Theme.font.display", src)
        self.assertIn("refresh_rate", src)

        # 2. Layer & Timing configuration
        self.assertIn('keyboard = "none"', src)
        self.assertIn("auto_close_ms = 2500", src)

        # 3. Screen querying & preview handling
        self.assertIn("get_displays", src)
        self.assertIn("eDP-1", src)
        self.assertIn("Outputs", src)

        # 4. Keyboard shortcuts & Registration
        self.assertIn('Keys.on("displayidentifier"', src)
        self.assertIn('"Escape"', src)
        self.assertIn('Overlay.register("DisplayIdentifier",', src)
        self.assertIn("return DisplayIdentifierOverlay()", src)


if __name__ == "__main__":
    unittest.main()
