#!/usr/bin/env python3
"""
Test suite for Task D12: Dock Page Reorder Pinned & Middle Click Action.
Verifies compliance with items 3.1.3 and 3.2.3 from docs/audits/dock_launcher_gaps_2026-11.md:
1. Pinned apps in config/zenith/settings/pages/dock.luau gain Up/Down buttons (btn_dock_pin_up_<i>, btn_dock_pin_down_<i>).
2. Up/Down buttons are disabled at edges (top item cannot move up, bottom item cannot move down).
3. Reordering uses Store.batch for a single undo step.
4. Unpinning the last item leaves dock.pinned = {} (empty list is valid and gracefully handled).
5. Middle click action section with C.chips for dock.middle_click_action ("new_instance" | "close_window" | "none"), default "new_instance".
6. Strict adherence to design tokens: no fixed hex, no literal font_size/border_radius, --!strict, and preserved existing control ids.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DOCK_PAGE_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "settings", "pages", "dock.luau")


class TestD12DockPage(unittest.TestCase):
    def setUp(self):
        self.assertTrue(os.path.isfile(DOCK_PAGE_PATH), f"File not found: {DOCK_PAGE_PATH}")
        with open(DOCK_PAGE_PATH, "r", encoding="utf-8") as f:
            self.content = f.read()

    def test_strict_mode_and_module_export(self):
        """Must have --!strict header and export DockPage function."""
        lines = self.content.strip().splitlines()
        self.assertTrue(lines[0].startswith("--!strict"), "dock.luau must start with --!strict")
        self.assertIn("return DockPage", self.content, "dock.luau must export DockPage")

    def test_no_hardcoded_hex_colors(self):
        """No raw hex colors allowed outside core/theme."""
        hex_matches = re.findall(r'#[0-9a-fA-F]{3,8}\b', self.content)
        self.assertEqual(hex_matches, [], f"Hardcoded hex colors found in dock.luau: {hex_matches}")

    def test_no_literal_font_size_or_radius(self):
        """All font_size and border_radius must use Theme tokens, not raw numbers."""
        literal_fonts = re.findall(r'font_size\s*=\s*\d+', self.content)
        literal_radius = re.findall(r'border_radius\s*=\s*\d+', self.content)
        self.assertEqual(literal_fonts, [], f"Literal font_size values found: {literal_fonts}")
        self.assertEqual(literal_radius, [], f"Literal border_radius values found: {literal_radius}")

    def test_pinned_reorder_buttons_and_ids(self):
        """Pinned apps must have Up/Down buttons with exact required ids."""
        self.assertIn('"btn_dock_pin_up_"', self.content, "Missing up button id prefix btn_dock_pin_up_")
        self.assertIn('"btn_dock_pin_down_"', self.content, "Missing down button id prefix btn_dock_pin_down_")
        self.assertIn('"dock_unpin_"', self.content, "Missing existing unpin button id prefix dock_unpin_")
        self.assertIn('"dock_pin_row_"', self.content, "Missing existing row id prefix dock_pin_row_")

    def test_pinned_edge_disabling_logic(self):
        """Up button must be disabled at index 1; Down button disabled at last index."""
        # Check boundary condition checks in code
        self.assertTrue(
            re.search(r'can_up\s*=\s*i\s*>\s*1', self.content) or re.search(r'i\s*>\s*1', self.content),
            "Up button must check if i > 1"
        )
        self.assertTrue(
            re.search(r'can_down\s*=\s*i\s*<\s*total', self.content) or re.search(r'i\s*<\s*#', self.content),
            "Down button must check if i < total"
        )
        # Check that disabled state prevents click action or sets on_click to nil
        self.assertIn("if can then", self.content, "Action buttons must be guarded with can condition")

    def test_store_batch_for_reorder_and_unpin(self):
        """Must use Store.batch when reordering to keep single undo step."""
        self.assertIn("Store.batch", self.content, "dock.luau must use Store.batch for atomic changes")
        self.assertIn('"dock.pinned"', self.content, "dock.luau must update dock.pinned key")

    def test_unpin_allows_empty_list(self):
        """Unpinning the last app leaves dock.pinned = {} and handles empty list gracefully."""
        self.assertIn("table.remove", self.content, "Unpin must remove from pinned list")
        self.assertIn("#rows == 0", self.content, "dock.luau must handle empty pinned rows")

    def test_middle_click_action_chips(self):
        """Must provide C.chips for dock.middle_click_action with new_instance as default."""
        self.assertIn('"dock.middle_click_action"', self.content, "Missing dock.middle_click_action key")
        self.assertIn('"new_instance"', self.content, "Missing new_instance option")
        self.assertIn('"close_window"', self.content, "Missing close_window option")
        self.assertIn('"none"', self.content, "Missing none option")
        self.assertIn('"chip_dock_middle_click_"', self.content, "Missing chip_dock_middle_click_ prefix")
        self.assertIn("Nova janela", self.content, "Missing 'Nova janela' label")
        self.assertIn("Fechar janela", self.content, "Missing 'Fechar janela' label")
        self.assertIn("Nada", self.content, "Missing 'Nada' label")

    def test_preserves_existing_dock_settings(self):
        """Preserves existing settings ids and controls."""
        existing_ids = [
            "settings_page_dock",
            "preview_dock",
            "toggle_dock_enabled",
            "toggle_dock_autohide",
            "toggle_dock_magnification",
            "toggle_dock_running",
            "stepper_dock_icon",
            "stepper_dock_height",
        ]
        for eid in existing_ids:
            self.assertIn(f'"{eid}"', self.content, f"Existing control ID '{eid}' missing from dock.luau")


if __name__ == "__main__":
    unittest.main()
