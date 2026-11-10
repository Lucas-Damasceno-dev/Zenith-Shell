#!/usr/bin/env python3
"""Automated anti-regression tests for Task 2.3: Clipboard limits, width, and wipe.

Validates:
1. `overlays/Clipboard.luau` reads `overlays.clipboard.max_items` (default 8) with sane bounds.
2. `overlays/Clipboard.luau` reads `overlays.clipboard.width` (default 400) with sane bounds.
3. `overlays/Clipboard.luau` binds width and dynamic height into Overlay.window.
4. `overlays/Clipboard.luau` preserves search on_submit Enter behavior (Zenith.close, clipboard:copy:).
5. `settings/pages/clipboard.luau` includes C.stepper for max_items and width.
6. `settings/pages/clipboard.luau` includes C.confirm_button for "Limpar histórico".
7. `settings/pages/clipboard.luau` runs `cliphist wipe` via `Zenith.spawn("cliphist", {"wipe"}, 3000)` without shell.
8. Preview and failure handling is silent and records into `ephemeral:`.
9. Strict Luau type annotation (--!strict) and no hardcoded hex color codes.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OVERLAYS_CLIPBOARD = ROOT / "config" / "zenith" / "overlays" / "Clipboard.luau"
SETTINGS_CLIPBOARD = ROOT / "config" / "zenith" / "settings" / "pages" / "clipboard.luau"


class TestS23Clipboard(unittest.TestCase):
    def setUp(self):
        self.assertTrue(OVERLAYS_CLIPBOARD.exists(), f"File must exist: {OVERLAYS_CLIPBOARD}")
        self.assertTrue(SETTINGS_CLIPBOARD.exists(), f"File must exist: {SETTINGS_CLIPBOARD}")
        self.overlay_code = OVERLAYS_CLIPBOARD.read_text(encoding="utf-8")
        self.settings_code = SETTINGS_CLIPBOARD.read_text(encoding="utf-8")

    def test_strict_mode(self):
        """Ensures both files use --!strict mode."""
        self.assertTrue(self.overlay_code.startswith("--!strict"), "Clipboard.luau must start with --!strict")
        self.assertTrue(self.settings_code.startswith("--!strict"), "clipboard.luau must start with --!strict")

    def test_overlay_reads_max_items_and_width_with_defaults_and_bounds(self):
        """Validates that Clipboard.luau reads overlays.clipboard.max_items and overlays.clipboard.width."""
        self.assertIn("overlays.clipboard.max_items", self.overlay_code,
                      "Clipboard.luau must read overlays.clipboard.max_items")
        self.assertIn("overlays.clipboard.width", self.overlay_code,
                      "Clipboard.luau must read overlays.clipboard.width")

        # Checks defaults (8 and 400)
        self.assertTrue(re.search(r'Store\.get\(\s*["\']overlays\.clipboard\.max_items["\']\s*,\s*(?:DEFAULT_MAX_ITEMS|8)\s*\)', self.overlay_code),
                        "Clipboard.luau must provide default 8 for max_items")
        self.assertTrue(re.search(r'Store\.get\(\s*["\']overlays\.clipboard\.width["\']\s*,\s*(?:DEFAULT_WIDTH|400)\s*\)', self.overlay_code),
                        "Clipboard.luau must provide default 400 for width")

        # Sane bounds clamp (math.max and math.min)
        self.assertTrue(re.search(r'math\.max\(\s*5\s*,\s*math\.min\(\s*25', self.overlay_code),
                        "Clipboard.luau must clamp max_items between 5 and 25")
        self.assertTrue(re.search(r'math\.max\(\s*320\s*,\s*math\.min\(\s*600', self.overlay_code),
                        "Clipboard.luau must clamp width between 320 and 600")

    def test_overlay_window_parameters_and_search_behavior(self):
        """Validates that Overlay.window uses width and max_items, and preserves search on_submit."""
        self.assertIn("width = width", self.overlay_code, "Overlay.window must use dynamic width variable")
        self.assertTrue(re.search(r'visible\s*=\s*math\.max\(\s*1\s*,\s*math\.min\(\s*#items\s*,\s*max_items\s*\)\)', self.overlay_code),
                        "Overlay height calculation must bound visible items by max_items")

        # Preserve search on_submit
        self.assertIn("clipboard:copy:", self.overlay_code, "Must preserve clipboard:copy: action")
        self.assertIn("Zenith.close()", self.overlay_code, "Must preserve Zenith.close() on submit")
        self.assertTrue(re.search(r'Overlay\.search\s*\(\s*["\']clipboard_search_input["\']', self.overlay_code),
                        "Must preserve Overlay.search with clipboard_search_input id")

    def test_settings_page_has_steppers(self):
        """Validates that settings/pages/clipboard.luau has steppers for max_items and width."""
        self.assertIn("C.stepper", self.settings_code, "Must contain C.stepper")

        # Stepper for max_items
        self.assertIn("stepper_clipboard_max_items", self.settings_code,
                      "Must have stepper with id 'stepper_clipboard_max_items'")
        self.assertIn("overlays.clipboard.max_items", self.settings_code,
                      "Stepper must bind to 'overlays.clipboard.max_items'")

        # Stepper for width
        self.assertIn("stepper_clipboard_width", self.settings_code,
                      "Must have stepper with id 'stepper_clipboard_width'")
        self.assertIn("overlays.clipboard.width", self.settings_code,
                      "Stepper must bind to 'overlays.clipboard.width'")

    def test_settings_page_has_confirm_button_and_wipe(self):
        """Validates C.confirm_button 'Limpar histórico' and cliphist wipe command."""
        self.assertIn("C.confirm_button", self.settings_code, "Must contain C.confirm_button")
        self.assertIn("Limpar histórico", self.settings_code, "Button label must be 'Limpar histórico'")

        # Direct spawn without shell: Zenith.spawn("cliphist", {"wipe"}, 3000)
        spawn_match = re.search(r'Zenith\.spawn\s*\(\s*["\']cliphist["\']\s*,\s*\{\s*["\']wipe["\']\s*\}\s*,\s*3000\s*\)', self.settings_code)
        self.assertTrue(spawn_match, "Must spawn cliphist with {'wipe'} and timeout 3000 without shell")

    def test_settings_page_preview_and_silent_failure_handling(self):
        """Validates preview guard and silent failure reporting to ephemeral."""
        self.assertIn("Overlay.is_preview", self.settings_code,
                      "Must check Overlay.is_preview for silent no-op in preview")
        self.assertTrue(re.search(r'ephemeral:clipboard\.', self.settings_code),
                        "Must report status/error to an ephemeral:clipboard.* key")
        # Ensure pcall wraps execution to avoid crashing under isolated/missing binaries
        self.assertIn("pcall", self.settings_code, "Must use pcall around process spawning")

    def test_no_hardcoded_hex_colors(self):
        """Ensures design system compliance: zero raw hex color codes."""
        hex_pattern = re.compile(r'#[0-9a-fA-F]{3,8}\b')
        self.assertEqual(hex_pattern.findall(self.settings_code), [],
                         "settings/pages/clipboard.luau must not contain hardcoded hex colors")


if __name__ == "__main__":
    unittest.main()
