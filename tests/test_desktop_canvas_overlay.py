#!/usr/bin/env python3
"""Automated anti-regression tests for Desktop Canvas overlay (overlays/DesktopCanvas.luau).

Validates:
1. config/zenith/overlays/DesktopCanvas.luau exists and is non-empty.
2. Strict mode annotation (--!strict) is present.
3. Core module imports are declared (core/theme, core/overlay, core/store, core/keys, bar/common).
4. Window declaration uses Overlay.window with side = "center", width = 420, and dynamic height = win_height.
5. Overlay registers itself via Overlay.register("DesktopCanvas", ...) and returns DesktopCanvasOverlay().
6. Handles Escape / Esc keyboard shortcuts via Keys.on("desktopcanvas", ...).
7. Supports preview mode via Overlay.is_preview().
8. Header title renders Overlay.title with "Área de Trabalho" and "Canvas ambiental".
9. Clock and date block with os.date and extended date format using Theme.font.title.
10. Weather summary integrated via Common.service("Weather") with temperature and condition.
11. Quick notes / ambient status block enclosed in Overlay.item.
12. Dynamic window height calculation derived from real contents and layout constants.
13. Absence of hardcoded font sizes (font_size = <digits>) and hex colors (#[0-9a-fA-F]{3,8}).
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"


class TestDesktopCanvasOverlay(unittest.TestCase):
    def setUp(self):
        self.overlay_path = ZENITH_DIR / "overlays" / "DesktopCanvas.luau"
        self.assertTrue(
            self.overlay_path.exists(),
            "config/zenith/overlays/DesktopCanvas.luau must exist",
        )
        self.overlay_text = self.overlay_path.read_text(encoding="utf-8")

    def test_file_exists(self):
        """DesktopCanvas overlay file must exist in config/zenith/overlays/."""
        self.assertTrue(self.overlay_path.is_file())

    def test_strict_mode(self):
        """DesktopCanvas overlay must start with strict mode annotation."""
        self.assertTrue(
            self.overlay_text.startswith("--!strict"),
            "DesktopCanvas.luau must begin with --!strict",
        )

    def test_core_imports(self):
        """DesktopCanvas overlay must import required core and bar modules."""
        for mod in ["core/theme", "core/overlay", "core/store", "core/keys", "bar/common"]:
            self.assertIn(
                f'Zenith.import("{mod}")',
                self.overlay_text,
                f"DesktopCanvas.luau must import {mod}",
            )

    def test_uses_overlay_window(self):
        """DesktopCanvas overlay must use Overlay.window with side = 'center' and width = 420."""
        self.assertIn("Overlay.window(", self.overlay_text)
        self.assertIn('side = "center"', self.overlay_text)
        # Check width configuration (either literal 420 or CANVAS_WIDTH = 420)
        width_match = re.search(r"width\s*=\s*(?:420|CANVAS_WIDTH)", self.overlay_text)
        self.assertIsNotNone(width_match, "Overlay.window must configure width with 420 or CANVAS_WIDTH")
        self.assertIn("420", self.overlay_text)
        self.assertIn("height = win_height", self.overlay_text)

    def test_overlay_registration_and_return(self):
        """DesktopCanvas overlay must register via Overlay.register('DesktopCanvas', ...) and return the builder result."""
        self.assertIn('Overlay.register("DesktopCanvas",', self.overlay_text)
        self.assertIn("return DesktopCanvasOverlay()", self.overlay_text)

    def test_supports_preview_mode(self):
        """DesktopCanvas overlay must support Overlay.is_preview()."""
        self.assertIn("Overlay.is_preview()", self.overlay_text)

    def test_keyboard_shortcuts(self):
        """DesktopCanvas overlay must handle Escape/Esc via Keys.on('desktopcanvas', ...)."""
        self.assertIn('Keys.on("desktopcanvas"', self.overlay_text)
        self.assertIn('"Escape"', self.overlay_text)
        self.assertIn('"Esc"', self.overlay_text)
        self.assertIn('"close"', self.overlay_text)

    def test_header_title_present(self):
        """DesktopCanvas overlay must declare Overlay.title with 'Área de Trabalho' and 'Canvas ambiental'."""
        self.assertIn("Overlay.title(", self.overlay_text)
        self.assertIn('"Área de Trabalho"', self.overlay_text)
        self.assertIn('"Canvas ambiental"', self.overlay_text)

    def test_clock_and_date_display(self):
        """DesktopCanvas overlay must display time and extended date using Theme.font.title."""
        self.assertIn("os.date", self.overlay_text)
        self.assertIn("Theme.font.title", self.overlay_text)
        self.assertIn("desktop_canvas_clock_time", self.overlay_text)
        self.assertIn("desktop_canvas_clock_date", self.overlay_text)

    def test_weather_service_integration(self):
        """DesktopCanvas overlay must integrate with Common.service('Weather')."""
        self.assertIn('Common.service("Weather")', self.overlay_text)
        self.assertIn("desktop_canvas_weather", self.overlay_text)
        self.assertIn("desktop_canvas_weather_icon", self.overlay_text)
        self.assertIn("desktop_canvas_weather_temp", self.overlay_text)

    def test_notes_card_present(self):
        """DesktopCanvas overlay must render a quick notes block in an Overlay.item."""
        self.assertIn("Overlay.item(", self.overlay_text)
        self.assertIn("desktop_canvas_notes", self.overlay_text)
        self.assertIn("desktop_canvas_note_content", self.overlay_text)
        self.assertIn("Notas Rápidas", self.overlay_text)

    def test_dynamic_height_calculation(self):
        """Window height must be dynamically calculated from layout constants and win_height."""
        self.assertIn("win_height", self.overlay_text)
        self.assertIn("PAD_Y", self.overlay_text)
        self.assertIn("GAP", self.overlay_text)
        self.assertIn("TITLE_H", self.overlay_text)
        self.assertIn("CLOCK_BOX_H", self.overlay_text)
        self.assertIn("WEATHER_H", self.overlay_text)
        self.assertIn("NOTES_H", self.overlay_text)

    def test_no_hardcoded_font_sizes_or_hex_colors(self):
        """Overlay must not contain literal font_size = <digits> or hardcoded hex colors #rrggbb."""
        font_size_matches = re.findall(r"font_size\s*=\s*\d+", self.overlay_text)
        self.assertEqual(
            font_size_matches,
            [],
            f"overlays/DesktopCanvas.luau must not contain literal font_size = <digits>: {font_size_matches}",
        )

        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", self.overlay_text)
        self.assertEqual(
            hex_matches,
            [],
            f"overlays/DesktopCanvas.luau must not contain hardcoded hex colors: {hex_matches}",
        )

    def test_no_hardcoded_personal_username(self):
        """DesktopCanvas greeting must use dynamic USER / neutral greeting and never hardcode 'Lucas'."""
        self.assertNotIn("Lucas", self.overlay_text)
        self.assertIn("resolve_user_name", self.overlay_text)


if __name__ == "__main__":
    unittest.main()
