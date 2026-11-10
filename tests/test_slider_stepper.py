#!/usr/bin/env python3
"""Automated tests for C.slider visible limits and C.stepper enlarged touch targets.

Validates items from docs/audits/audit_settings_theme_ui.md §3.1 A/B:
1. C.slider displays min and max limits formatted via fmt or tostring.
2. C.slider uses space_between, Theme.font.caption, and Theme.text_muted.
3. C.slider preserves existing control and value node ids.
4. C.stepper −/+ buttons have 32x32 touch target and aligned row/miolo height.
5. C.stepper preserves existing button ids (_dec, _inc).
6. components.luau maintains strict type checking and zero hardcoded hex/font_size.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COMPONENTS_PATH = ROOT / "config" / "zenith" / "settings" / "components.luau"


def extract_function_body(source: str, fn_name: str) -> str:
    pattern = rf"function\s+{re.escape(fn_name)}\s*\(.*?\)(.*?)(?=\nfunction|\nlocal function|\Z)"
    match = re.search(pattern, source, re.DOTALL)
    if not match:
        raise ValueError(f"Function {fn_name} not found in source")
    return match.group(1)


class TestSliderStepper(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.source = COMPONENTS_PATH.read_text(encoding="utf-8")
        cls.slider_body = extract_function_body(cls.source, "C.slider")
        cls.stepper_body = extract_function_body(cls.source, "C.stepper")

    def test_strict_mode_enabled(self):
        first_line = self.source.splitlines()[0]
        self.assertEqual(first_line.strip(), "--!strict", "components.luau must start with --!strict")

    def test_slider_visible_limits_and_formatting(self):
        # Body contains space_between for alignment
        self.assertIn("space_between", self.slider_body, "C.slider must use space_between for bounds")

        # Uses fmt for min and max values
        self.assertIn("fmt(min_v)", self.slider_body, "C.slider must format min_v using fmt")
        self.assertIn("fmt(max_v)", self.slider_body, "C.slider must format max_v using fmt")
        self.assertIn("tostring(min_v)", self.slider_body, "C.slider must fallback to tostring for min_v")
        self.assertIn("tostring(max_v)", self.slider_body, "C.slider must fallback to tostring for max_v")

        # Correct design system tokens
        self.assertIn("Theme.font.caption", self.slider_body, "C.slider min/max must use Theme.font.caption")
        self.assertIn("Theme.text_muted", self.slider_body, "C.slider min/max must use Theme.text_muted")

        # Node ids for min and max
        self.assertIn('id .. "_min"', self.slider_body, "C.slider must have id .. '_min'")
        self.assertIn('id .. "_max"', self.slider_body, "C.slider must have id .. '_max'")

    def test_slider_preserves_existing_ids_and_controls(self):
        self.assertIn('id .. "_value"', self.slider_body, "C.slider must keep value id")
        self.assertIn('id .. "_slider"', self.slider_body, "C.slider must keep slider id")
        self.assertIn('id .. "_dec"', self.slider_body, "C.slider must keep decrement button id")
        self.assertIn('id .. "_inc"', self.slider_body, "C.slider must keep increment button id")

    def test_stepper_touch_target_and_alignment(self):
        # Button dimensions 32x32
        self.assertIn("width = 32", self.stepper_body, "C.stepper buttons must have width = 32")
        self.assertIn("height = 32", self.stepper_body, "C.stepper buttons must have height = 32")

        # Row and middle box height aligned
        self.assertRegex(
            self.stepper_body,
            r"Zenith\.Box\(\{\s*width = 46,\s*height = 32",
            "C.stepper miolo must have height = 32 to avoid misalignment",
        )
        self.assertIn("min_height = 32", self.stepper_body, "C.stepper row must have min_height = 32")

    def test_stepper_preserves_button_ids(self):
        self.assertIn('"_dec"', self.stepper_body, "C.stepper must keep _dec suffix")
        self.assertIn('"_inc"', self.stepper_body, "C.stepper must keep _inc suffix")
        self.assertIn('id .. suffix', self.stepper_body, "C.stepper must construct id with suffix")

    def test_no_hardcoded_font_size_or_border_radius(self):
        for name, body in [("C.slider", self.slider_body), ("C.stepper", self.stepper_body)]:
            for line in body.splitlines():
                self.assertNotRegex(
                    line,
                    r"font_size\s*=\s*\d+",
                    f"{name} must not use numeric font_size literal: {line}",
                )
                self.assertNotRegex(
                    line,
                    r"border_radius\s*=\s*[1-9]\d*",
                    f"{name} must not use non-zero numeric border_radius literal: {line}",
                )


if __name__ == "__main__":
    unittest.main()
