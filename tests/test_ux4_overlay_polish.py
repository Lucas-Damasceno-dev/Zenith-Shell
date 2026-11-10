#!/usr/bin/env python3
"""Automated anti-regression tests for overlay visual polish (UX-4).

Validates:
1. Overlay.label styling: Theme.text_muted, font_weight = "bold", and UTF-8 safe uppercase via string.upper.
2. Overlay.window border: Theme.alpha(Theme.outline, ~0.35) subtle border with Theme.background.
3. Overlay.button styling: font_weight = "medium" (accent "bold"), danger border Theme.alpha(Theme.error, 0.5),
   danger hover Theme.alpha(Theme.error, 0.12), accent = primary_container + primary border,
   consistent hover via Theme.hover/surface_container_high.
4. Overlay.item styling: soft hover via Theme.hover, selected maintains Theme.primary_container,
   item icon in Theme.text_muted when unselected.
5. Overlay.title / Overlay.badge: background with Theme.alpha(Theme.primary, 0.14) and icon Theme.primary.
6. Design integrity: strict mode enabled, zero hardcoded hex colors.
7. Zero metric drift: exact occurrences and values of height =, width =, padding, gap =, and font_size =
   match git show HEAD:config/zenith/core/overlay.luau.
"""

import re
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OVERLAY_PATH = ROOT / "config" / "zenith" / "core" / "overlay.luau"


class TestUX4OverlayPolish(unittest.TestCase):
    def setUp(self):
        self.overlay_text = OVERLAY_PATH.read_text(encoding="utf-8")

    def test_strict_and_no_hardcoded_hex(self):
        """core/overlay.luau must use --!strict and have zero raw hex color codes."""
        self.assertTrue(
            self.overlay_text.startswith("--!strict"),
            "core/overlay.luau must begin with --!strict",
        )
        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}", self.overlay_text)
        self.assertEqual(
            hex_matches,
            [],
            f"No raw hex codes allowed in core/overlay.luau, found: {hex_matches}",
        )

    def test_overlay_label_uppercase_and_styling(self):
        """Overlay.label must use Theme.text_muted, font_weight = 'bold', and UTF-8 safe uppercase."""
        self.assertIn("function Overlay.label(text: string)", self.overlay_text)
        self.assertIn("string.upper", self.overlay_text)
        self.assertTrue(
            re.search(r"string\.find\(\s*text\s*,\s*\"\[\\128-\\255\]\"\s*\)", self.overlay_text),
            "Overlay.label must check ASCII/UTF-8 before uppercase",
        )
        self.assertTrue(
            re.search(
                r"Zenith\.Text\(\{\s*text\s*=\s*text\s*,\s*font_size\s*=\s*Theme\.font\.caption\s*,\s*font_weight\s*=\s*\"bold\"\s*,\s*color\s*=\s*Theme\.text_muted\s*\}\)",
                self.overlay_text,
            ),
            "Overlay.label must render with Theme.font.caption, bold font_weight, and Theme.text_muted",
        )

    def test_overlay_window_subtle_border(self):
        """Overlay.window card must use Theme.alpha(Theme.outline, ~0.35) border and Theme.background."""
        self.assertTrue(
            re.search(
                r"border_color\s*=\s*Theme\.alpha\(\s*Theme\.outline\s*,\s*0\.35\s*\)",
                self.overlay_text,
            ),
            "Overlay.window card border_color must be Theme.alpha(Theme.outline, 0.35)",
        )
        self.assertIn("background = Theme.background", self.overlay_text)
        self.assertIn("border_radius = Theme.radius.xl", self.overlay_text)

    def test_overlay_button_variants_and_weights(self):
        """Overlay.button must support medium/bold font_weight, danger border/hover, and accent styling."""
        # Button label font_weight: bold on accent, medium otherwise
        self.assertTrue(
            re.search(
                r'font_weight\s*=\s*if\s+o\.accent\s+then\s*"bold"\s+else\s*"medium"',
                self.overlay_text,
            ),
            "Overlay.button label must use 'bold' when accent and 'medium' otherwise",
        )

        # Danger border: Theme.alpha(Theme.error, 0.5)
        self.assertTrue(
            re.search(
                r"elseif\s+o\.danger\s+then\s+Theme\.alpha\(\s*Theme\.error\s*,\s*0\.5\s*\)",
                self.overlay_text,
            ),
            "Overlay.button danger border must be Theme.alpha(Theme.error, 0.5)",
        )

        # Danger hover background: Theme.alpha(Theme.error, 0.12)
        self.assertTrue(
            re.search(
                r"elseif\s+o\.danger\s+then\s+Theme\.alpha\(\s*Theme\.error\s*,\s*0\.12\s*\)",
                self.overlay_text,
            ),
            "Overlay.button danger hover must be Theme.alpha(Theme.error, 0.12)",
        )

        # Accent styling
        self.assertIn("Theme.primary_container", self.overlay_text)
        self.assertIn("Theme.primary", self.overlay_text)

        # Consistent hover: Theme.hover in icon_button, Theme.surface_container_high in button
        self.assertIn("hover_background = Theme.hover", self.overlay_text)
        self.assertIn("Theme.surface_container_high", self.overlay_text)

    def test_overlay_item_soft_hover_and_selection(self):
        """Overlay.item must use Theme.hover for soft hover and Theme.primary_container for selection."""
        self.assertTrue(
            re.search(
                r"hover_background\s*=\s*if\s+(?:is_selected|o\.selected)\s+then\s+nil\s+elseif\s+o\.on_click\s+then\s+Theme\.hover\s+else\s+nil",
                self.overlay_text,
            ),
            "Overlay.item hover_background must use Theme.hover when clickable and not selected",
        )
        self.assertTrue(
            re.search(
                r"background\s*=\s*if\s+(?:is_selected|o\.selected)\s+then\s+Theme\.primary_container\s+else\s+Theme\.surface_variant",
                self.overlay_text,
            ),
            "Overlay.item background must switch to Theme.primary_container when selected",
        )

        # Icon foreground when unselected uses Theme.text_muted in button items
        self.assertTrue(
            re.search(
                r"icon_fg\s*=\s*if\s+armed\s+then\s+fg\s+elseif\s+o\.danger\s+then\s+Theme\.error\s+elseif\s+o\.accent\s+then\s+Theme\.primary\s+else\s+Theme\.text_muted",
                self.overlay_text,
            ),
            "Item icon color must fall back to Theme.text_muted when unselected",
        )

    def test_overlay_title_and_badge_primary_tint(self):
        """Overlay.badge must use background Theme.alpha(Theme.primary, 0.14) and icon Theme.primary."""
        self.assertTrue(
            re.search(
                r"background\s*=\s*Theme\.alpha\(\s*Theme\.primary\s*,\s*0\.14\s*\)",
                self.overlay_text,
            ),
            "Overlay.badge background must be Theme.alpha(Theme.primary, 0.14)",
        )
        self.assertTrue(
            re.search(
                r"Zenith\.Text\(\{\s*text\s*=\s*icon\s*,\s*font_size\s*=\s*math\.floor\(s\s*\*\s*0\.5\s*\+\s*0\.5\)\s*,\s*color\s*=\s*Theme\.primary\s*\}\)",
                self.overlay_text,
            ),
            "Overlay.badge icon must have color = Theme.primary",
        )
        # Overlay.title integrates Overlay.badge
        self.assertIn("Overlay.badge(icon)", self.overlay_text)

    def test_zero_metric_drift_vs_git_head(self):
        """Exact count and values of height =, width =, padding, gap =, and font_size = must match git HEAD."""
        head_src = subprocess.check_output(
            ["git", "show", "HEAD:config/zenith/core/overlay.luau"],
            text=True,
            cwd=ROOT,
        )

        metric_keys = ["height =", "width =", "padding", "gap =", "font_size ="]
        for key in metric_keys:
            pattern = re.compile(rf"{re.escape(key)}\s*([^,\n]+)")
            head_matches = pattern.findall(head_src)
            curr_matches = pattern.findall(self.overlay_text)

            self.assertEqual(
                len(head_matches),
                len(curr_matches),
                f"Occurrence count of '{key}' altered: HEAD has {len(head_matches)}, working tree has {len(curr_matches)}",
            )
            self.assertEqual(
                head_matches,
                curr_matches,
                f"Values for '{key}' altered between HEAD and working copy:\nHEAD: {head_matches}\nCURR: {curr_matches}",
            )

        # Validate git diff contains no metric line alterations
        diff_output = subprocess.check_output(
            ["git", "diff", "HEAD", "--", "config/zenith/core/overlay.luau"],
            text=True,
            cwd=ROOT,
        )
        for line in diff_output.splitlines():
            if line.startswith(("+", "-")) and not line.startswith(("+++", "---")):
                for metric in ["height =", "width =", "padding", "gap ="]:
                    self.assertNotIn(
                        metric,
                        line,
                        f"Metric line unexpectedly altered in git diff: '{line}'",
                    )


if __name__ == "__main__":
    unittest.main()
