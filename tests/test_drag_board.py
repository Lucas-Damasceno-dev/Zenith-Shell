#!/usr/bin/env python3
"""Automated anti-regression tests for C.drag_board alignment and insertion drop points.

Validates:
1. Grid row alignment with align_items = "stretch" across the 3 sections.
2. Insertion point drop target on chips calling Widgets.place with 4 arguments.
3. Self-drop guard (dragged ~= id).
4. Visual hover feedback on chips (hover_border_color = Theme.primary and hover_background).
5. Empty slot drop to end and hidden slot drop to disable.
6. Click-to-navigate on chips without drag.
7. Design system compliance: no hardcoded hex or raw font/radius literals.
8. Documentation in AGENTS.md §4.2.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
COMPONENTS_PATH = ZENITH_DIR / "settings" / "components.luau"
AGENTS_PATH = ROOT / "AGENTS.md"


def get_drag_board_source() -> str:
    content = COMPONENTS_PATH.read_text(encoding="utf-8")
    start = content.find("function C.drag_board()")
    if start == -1:
        raise AssertionError("function C.drag_board() not found in components.luau")
    # Find next function or end of file
    next_fn = re.search(r"\nfunction\s+", content[start + 1 :])
    if next_fn:
        return content[start : start + 1 + next_fn.start()]
    return content[start:]


class TestDragBoard(unittest.TestCase):
    def setUp(self):
        self.code = get_drag_board_source()

    def test_drag_board_row_grid_alignment_with_stretch(self):
        """Verifies row-based layout with align_items = 'stretch' to guarantee equal slot heights."""
        self.assertIn(
            'align_items = "stretch"',
            self.code,
            "C.drag_board must align slot rows with align_items = 'stretch'",
        )
        self.assertIn("grid_rows", self.code, "C.drag_board must organize slots by row grid")
        # Ensure flex_basis = 0, flex_grow = 1, min_width = 0 are used for equal columns
        self.assertIn("flex_basis = 0", self.code)
        self.assertIn("flex_grow = 1", self.code)
        self.assertIn("min_width = 0", self.code)

    def test_drag_board_chip_drop_target_four_args(self):
        """Verifies on_drop on chips calls Widgets.place with 4 arguments (dragged, pos, slot, id)."""
        pattern = r"Widgets\.place\s*\(\s*dragged\s*,\s*pos\s*,\s*slot\s*,\s*id\s*\)"
        self.assertTrue(
            re.search(pattern, self.code),
            "C.drag_board must call Widgets.place(dragged, pos, slot, id) with 4 arguments on chip on_drop",
        )

    def test_drag_board_guards_against_self_drop(self):
        """Verifies guard against dropping a chip onto itself (dragged ~= id)."""
        self.assertIn(
            "dragged ~= id",
            self.code,
            "C.drag_board chip on_drop must guard against self-drop (dragged ~= id)",
        )

    def test_drag_board_chip_hover_visual_feedback(self):
        """Verifies chip has hover visual feedback via Theme.primary and Theme.primary_container."""
        self.assertIn(
            "hover_border_color = Theme.primary",
            self.code,
            "C.drag_board chip must set hover_border_color = Theme.primary",
        )
        self.assertIn(
            "hover_background = Theme.primary_container",
            self.code,
            "C.drag_board chip must set hover_background = Theme.primary_container",
        )

    def test_drag_board_empty_slot_and_hidden_slot_drop(self):
        """Verifies empty slot drop appends to end, and hidden area disables widget."""
        empty_pattern = r"Widgets\.place\s*\(\s*dragged\s*,\s*sec_id\s*,\s*slot\s*,\s*nil\s*\)"
        self.assertTrue(
            re.search(empty_pattern, self.code),
            "Empty slot on_drop must call Widgets.place(dragged, sec_id, slot, nil)",
        )
        self.assertIn(
            'Store.set("bar." .. dragged .. ".enabled", false)',
            self.code,
            "Dropping onto hidden slot must disable widget",
        )

    def test_drag_board_chip_click_navigation(self):
        """Verifies click without drag continues navigating to widget options page."""
        self.assertIn(
            'Store.set("ui.settings.category", id)',
            self.code,
            "C.drag_board chip on_click must open widget settings page",
        )

    def test_drag_board_no_fixed_hex_or_literal_sizes(self):
        """Ensures compliance with design tokens: no hardcoded hex or raw font_size/border_radius numbers."""
        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", self.code)
        self.assertEqual(hex_matches, [], f"Found hardcoded hex in C.drag_board: {hex_matches}")

        raw_font = re.findall(r"font_size\s*=\s*\d+", self.code)
        self.assertEqual(raw_font, [], f"Found literal font_size in C.drag_board: {raw_font}")

        raw_radius = re.findall(r"border_radius\s*=\s*\d+", self.code)
        self.assertEqual(raw_radius, [], f"Found literal border_radius in C.drag_board: {raw_radius}")

    def test_agents_md_documents_drag_board(self):
        """Verifies that AGENTS.md documents C.drag_board behavior."""
        agents_text = AGENTS_PATH.read_text(encoding="utf-8")
        self.assertIn("Quadro de alocação", agents_text)
        self.assertIn('align_items = "stretch"', agents_text)
        self.assertIn("hover_border_color", agents_text)
        self.assertIn("Widgets.place(id, seção, vaga, antes_de", agents_text)


if __name__ == "__main__":
    unittest.main()
