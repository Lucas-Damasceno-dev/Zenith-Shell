#!/usr/bin/env python3
"""Static and structural audit tests for config/zenith/settings/components.luau."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COMPONENTS_PATH = ROOT / "config" / "zenith" / "settings" / "components.luau"


def extract_function_body(src: str, name: str) -> str:
    pattern = re.compile(
        rf"function\s+{re.escape(name)}\s*\([^\n]*\)\n(.*?)\nend\b",
        re.DOTALL,
    )
    match = pattern.search(src)
    if not match:
        raise AssertionError(f"Function {name} not found in components.luau")
    return match.group(1)


class TestSettingsComponentsAudit(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.src = COMPONENTS_PATH.read_text(encoding="utf-8")

    def test_page_uses_theme_font_with_fallback(self) -> None:
        """C.page must not hardcode 'Inter Display' as the sole font family."""
        body = extract_function_body(self.src, "C.page")
        self.assertNotRegex(body, r'font_family\s*=\s*"Inter Display"')
        self.assertIn("(Theme :: any).display_font", body)
        self.assertIn("Theme.font_ui", body)
        self.assertIn('"Inter Display"', body)

    def test_placement_card_responsive_compact_branch(self) -> None:
        """C.placement_card switches to 2-row column layout when content_width() < 620."""
        body = extract_function_body(self.src, "C.placement_card")
        self.assertIn("content_width() < 620", body)
        self.assertIn('direction = "column"', body)
        self.assertIn('direction = "row"', body)
        self.assertIn("flex_grow = if is_compact then width else nil", body)
        self.assertIn("flex_basis = if is_compact then 0 else nil", body)
        self.assertIn("min_width = if is_compact then 0 else nil", body)
        # height = 40 appears only on the wide single-row branch
        self.assertEqual(len(re.findall(r"\bheight\s*=\s*40\b", body)), 1)
        self.assertIn('width = "100%"', body)
        self.assertIn("max_width = content_width()", body)

        # Stable IDs preserved
        for required_id in (
            '"card_clusters_" .. widget_id .. "_widget"',
            '"btn_" .. widget_id .. "_visible"',
            '"btn_" .. widget_id .. "_pos_"',
            '"btn_" .. widget_id .. "_slot_"',
            '"btn_" .. widget_id .. "_order_"',
            '"btn_goto_" .. widget_id .. "_settings"',
        ):
            self.assertIn(required_id, body)
        self.assertIn('order_btn("up"', body)
        self.assertIn('order_btn("down"', body)

    def test_widget_options_adaptive_grid_columns(self) -> None:
        """C.widget_options adapts action grid between 3 and 6 columns based on width."""
        body = extract_function_body(self.src, "C.widget_options")
        self.assertIn("if content_width() < 600 then 3 else 6", body)
        self.assertIn("C.grid(chips, cols)", body)
        self.assertNotIn("C.grid(chips, 6)", body)

    def test_slider_label_truncation_and_mono_numbers(self) -> None:
        """C.slider truncates long labels and uses Theme.mono for numeric readouts."""
        body = extract_function_body(self.src, "C.slider")
        self.assertIn("flex_grow = 1, flex_basis = 0, min_width = 0", body)
        self.assertIn("text = label", body)
        self.assertRegex(
            body,
            r"Zenith\.Text\(\{\s*text\s*=\s*label[^}]*truncate\s*=\s*true",
        )
        for suffix in ("_value", "_min", "_max"):
            self.assertRegex(
                body,
                rf'id\s*=\s*id\s*\.\.\s*"{suffix}"[^}}]*font_family\s*=\s*Theme\.mono',
            )

    def test_text_field_draft_tracking_and_apply_hint(self) -> None:
        """C.text_field tracks dirty drafts in ephemeral storage and shows clickable '↵' button."""
        sig = re.search(
            r"function C\.text_field\s*\(([^\n]+)\)",
            self.src,
        )
        self.assertIsNotNone(sig)
        self.assertEqual(
            sig.group(1).strip(),
            "id: string, key: string, default_val: string, icon: string, label: string, placeholder: string, on_submit: ((string) -> ())?",
        )
        action_sig = re.search(
            r"function C\.action_field\s*\(([^\n]+)\)",
            self.src,
        )
        self.assertIsNotNone(action_sig)
        self.assertEqual(
            action_sig.group(1).strip(),
            "id: string, icon: string, label: string, placeholder: string, on_submit: (string) -> ()",
        )

        body = extract_function_body(self.src, "C.text_field")
        self.assertIn('"ephemeral:settings.tf_draft." .. id', body)
        self.assertIn("id = id,", body)
        self.assertIn("on_change = function(", body)
        self.assertIn("on_submit = function(", body)
        self.assertIn("Store.set(draft_key, nil)", body)
        self.assertIn("Theme.alpha(Theme.primary, 0.7)", body)
        self.assertIn('id = id .. "_apply"', body)
        self.assertIn('tooltip = "Aplicar (Enter)"', body)
        self.assertIn('text = "↵"', body)
        self.assertIn("on_click = function()", body)

    def test_control_heights_use_theme_control_tokens(self) -> None:
        """Button/picker/enable_card heights use Theme.control.height_sm and Theme.control.height."""
        btn_body = extract_function_body(self.src, "C.button")
        self.assertIn("height = Theme.control.height_sm", btn_body)
        self.assertNotRegex(btn_body, r"\bheight\s*=\s*24\b")

        icon_btn_body = extract_function_body(self.src, "C.icon_button")
        self.assertIn("width = Theme.control.height_sm", icon_btn_body)
        self.assertIn("height = Theme.control.height_sm", icon_btn_body)
        self.assertNotRegex(icon_btn_body, r"\b(?:width|height)\s*=\s*24\b")

        confirm_body = extract_function_body(self.src, "C.confirm_button")
        self.assertIn("height = Theme.control.height_sm", confirm_body)
        self.assertNotRegex(confirm_body, r"\bheight\s*=\s*26\b")

        enable_body = extract_function_body(self.src, "C.enable_card")
        self.assertEqual(
            len(re.findall(r"height\s*=\s*Theme\.control\.height\b", enable_body)),
            2,
        )
        self.assertNotRegex(enable_body, r"\bheight\s*=\s*34\b")

        picker_body = extract_function_body(self.src, "C.color_picker")
        self.assertGreaterEqual(
            len(re.findall(r"height\s*=\s*Theme\.control\.height\b", picker_body)),
            3,
        )
        self.assertIn("width = Theme.control.height", picker_body)
        self.assertIn("height = Theme.control.height_sm", picker_body)
        self.assertNotRegex(picker_body, r"\b(?:width|height)\s*=\s*34\b")

    def test_strict_mode_and_no_raw_font_or_radius_tokens(self) -> None:
        """components.luau remains --!strict with no raw numeric font_size or border_radius."""
        self.assertTrue(self.src.startswith("--!strict"))
        self.assertEqual(re.findall(r"\bfont_size\s*=\s*\d+", self.src), [])
        self.assertEqual(re.findall(r"\bborder_radius\s*=\s*\d+", self.src), [])


if __name__ == "__main__":
    unittest.main()
