#!/usr/bin/env python3
"""Automated anti-regression tests for bar format presets stabilization.

Validates:
1. All 15 bar presets are defined in config/zenith/bar/formats.luau and registered in FormatsList.
2. No bar preset has status = "construction".
3. The 4 promoted presets (caelestia, split_notches, bezel_concave, bezel_rails)
   have status = "stable" and correct shapes (flush, split_notches, bezel_concave, bezel_rails).
4. formats.luau header comment reflects 15 stable formats without mentioning construction status.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

WORKSPACE_ROOT = Path(__file__).resolve().parent.parent
FORMATS_PATH = WORKSPACE_ROOT / "config" / "zenith" / "bar" / "formats.luau"

EXPECTED_PRESETS = [
    "quickshell",
    "continuous",
    "floating",
    "island",
    "compact",
    "split_islands",
    "segmented",
    "corner_hud",
    "notch_hugger",
    "asymmetric",
    "autohide_dock",
    "caelestia",
    "split_notches",
    "bezel_concave",
    "bezel_rails",
]

PROMOTED_PRESETS = {
    "caelestia": {"shape": "flush", "status": "stable"},
    "split_notches": {"shape": "split_notches", "status": "stable"},
    "bezel_concave": {"shape": "bezel_concave", "status": "stable"},
    "bezel_rails": {"shape": "bezel_rails", "status": "stable"},
}


class TestBarFormatsStable(unittest.TestCase):
    def setUp(self) -> None:
        self.assertTrue(FORMATS_PATH.exists(), f"formats.luau missing at {FORMATS_PATH}")
        self.content = FORMATS_PATH.read_text(encoding="utf-8")
        # Extract preset blocks
        pattern = r'Formats\["([a-zA-Z0-9_]+)"\]\s*=\s*\{(.*?)\n\}'
        self.blocks = {m.group(1): m.group(2) for m in re.finditer(pattern, self.content, re.DOTALL)}

    def test_all_15_presets_defined(self) -> None:
        """All 15 presets must exist in Formats table."""
        self.assertEqual(len(EXPECTED_PRESETS), 15)
        for preset_id in EXPECTED_PRESETS:
            self.assertIn(
                preset_id,
                self.blocks,
                f"Preset '{preset_id}' must be defined in Formats map in formats.luau",
            )

    def test_all_15_presets_in_formats_list(self) -> None:
        """All 15 presets must be registered in FormatsList."""
        list_match = re.search(r"local FormatsList:\s*\{[^\}]*\}\s*=\s*\{([^}]+)\}", self.content)
        self.assertIsNotNone(list_match, "FormatsList must be defined in formats.luau")
        list_body = list_match.group(1)
        for preset_id in EXPECTED_PRESETS:
            self.assertIn(
                f'Formats["{preset_id}"]',
                list_body,
                f"FormatsList must include Formats['{preset_id}']",
            )

    def test_no_preset_has_construction_status(self) -> None:
        """No preset in formats.luau should have status = 'construction'."""
        self.assertNotIn(
            'status = "construction"',
            self.content,
            "formats.luau must not contain any preset with status = 'construction'",
        )
        for preset_id, block in self.blocks.items():
            status_match = re.search(r'status\s*=\s*"([^"]+)"', block)
            if status_match:
                status = status_match.group(1)
                self.assertNotEqual(
                    status,
                    "construction",
                    f"Preset '{preset_id}' must not have status 'construction'",
                )

    def test_promoted_presets_are_stable_with_correct_shapes(self) -> None:
        """The 4 promoted presets must have status = 'stable' and expected shapes."""
        for preset_id, expected in PROMOTED_PRESETS.items():
            self.assertIn(preset_id, self.blocks, f"Promoted preset '{preset_id}' missing")
            block = self.blocks[preset_id]

            # Verify shape
            shape_match = re.search(r'shape\s*=\s*"([^"]+)"', block)
            self.assertIsNotNone(shape_match, f"Preset '{preset_id}' must specify shape")
            self.assertEqual(
                shape_match.group(1),
                expected["shape"],
                f"Preset '{preset_id}' shape mismatch",
            )

            # Verify status is stable
            status_match = re.search(r'status\s*=\s*"([^"]+)"', block)
            self.assertIsNotNone(status_match, f"Preset '{preset_id}' must specify status")
            self.assertEqual(
                status_match.group(1),
                expected["status"],
                f"Preset '{preset_id}' status must be '{expected['status']}'",
            )

    def test_header_comment_reflects_15_stable_formats(self) -> None:
        """Header comment should mention 15 stable formats and not mention experimental/construction."""
        header_lines = self.content.splitlines()[:10]
        header_text = "\n".join(header_lines)
        self.assertIn("15 formatos estáveis", header_text)
        self.assertNotIn("experimentais", header_text)
        self.assertNotIn("construction", header_text)


if __name__ == "__main__":
    unittest.main()
