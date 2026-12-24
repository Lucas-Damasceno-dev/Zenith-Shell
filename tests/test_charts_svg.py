#!/usr/bin/env python3
"""Anti-regression tests for config/zenith/core/charts.luau SVG primitives.

Validates:
1. Strict mode (--!strict), pure Luau module (no spawn/exec), imports core/theme and core/icons.
2. Zero hardcoded hex colors (including comments) anywhere in core/charts.luau.
3. All 9 public APIs exist with expected signatures.
4. resvg 0.48 + image_cache.rs safety: no object_fit = "cover" / "contain", no <text> in SVGs,
   separate stop-opacity / Icons.svg_paint (never #rrggbbaa or stop-color-opacity),
   and matching width/height/viewBox in all 4 SVG builders.
5. Bounded SVG cache (CACHE_LIMIT = 512), integer ring_gauge quantization, 0.02 waveform
   quantization, clamping & division-by-zero guards, deterministic hashing without overflow,
   and native keycap tokens without unsupported position = "absolute".
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CHARTS = ROOT / "config" / "zenith" / "core" / "charts.luau"


def fn_block(src: str, name: str) -> str:
    marker = f"function {name}("
    start = src.index(marker)
    rest = src[start + len(marker) :]
    nxt = rest.find("\nfunction ")
    if nxt == -1:
        nxt = rest.find("\nreturn Charts")
    return src[start:] if nxt == -1 else src[start : start + len(marker) + nxt]


class TestChartsSvgModule(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.assert_exists = CHARTS.exists()
        cls.src = CHARTS.read_text(encoding="utf-8") if cls.assert_exists else ""

    def test_exists_strict_and_pure(self):
        self.assertTrue(self.assert_exists, f"Missing {CHARTS}")
        self.assertTrue(self.src.startswith("--!strict\n"), "charts.luau must start with --!strict")
        self.assertIn('Zenith.import("core/theme")', self.src)
        self.assertIn('Zenith.import("core/icons")', self.src)
        self.assertNotIn("Zenith.spawn", self.src)
        self.assertNotIn("Zenith.exec", self.src)
        self.assertNotIn("position =", self.src)

    def test_zero_hardcoded_hex_colors(self):
        hex_re = re.compile(r"#[0-9a-fA-F]{3,8}\b")
        matches = hex_re.findall(self.src)
        self.assertEqual(matches, [], f"Hardcoded hex colors found in core/charts.luau: {matches}")

    def test_public_api_exports(self):
        expected = [
            "Charts.clear_cache",
            "Charts.ring_gauge_svg",
            "Charts.ring_gauge",
            "Charts.sparkline_svg",
            "Charts.sparkline",
            "Charts.range_bar_svg",
            "Charts.range_bar",
            "Charts.waveform_svg",
            "Charts.waveform",
            "Charts.keycap",
        ]
        for name in expected:
            self.assertIn(f"function {name}(", self.src, f"Missing public function {name}")
        self.assertTrue(self.src.rstrip().endswith("return Charts"))

    def test_resvg_aspect_and_paint_rules(self):
        code = re.sub(r"--[^\n]*", "", self.src)
        # Protects against aspect distortion in crates/zenith-render/src/image_cache.rs:86-94
        self.assertNotIn('object_fit = "cover"', code)
        self.assertNotIn('object_fit = "contain"', code)
        self.assertNotIn("object_fit='cover'", code)
        self.assertNotIn("object_fit='contain'", code)
        # resvg uses Options::default() without system fonts; SVG <text> would render blank
        self.assertNotIn("<text", code)
        # Separate opacity attributes, never stop-color-opacity
        self.assertNotIn("stop-color-opacity", code)
        self.assertIn("Icons.svg_paint(", code)
        self.assertIn("stop-color='%s' stop-opacity='%.2f'", code)

        ring_block = fn_block(self.src, "Charts.ring_gauge_svg")
        self.assertIn(
            "width='%d' height='%d' viewBox='0 0 24 24'",
            ring_block,
            "Charts.ring_gauge_svg must use canonical square viewBox='0 0 24 24' like core/icons.luau",
        )
        for fn_name in [
            "Charts.sparkline_svg",
            "Charts.range_bar_svg",
            "Charts.waveform_svg",
        ]:
            block = fn_block(self.src, fn_name)
            self.assertIn(
                "width='%d' height='%d' viewBox='0 0 %d %d'",
                block,
                f"{fn_name} must emit matching width, height, and viewBox",
            )

    def test_cache_limit_and_reset(self):
        self.assertIn("local CACHE_LIMIT = 512", self.src)
        self.assertIn("if cache_size >= CACHE_LIMIT then", self.src)
        self.assertIn("svg_cache = {}", self.src)
        self.assertIn("cache_size = 0", self.src)

    def test_ring_gauge_quantization_and_arc_safety(self):
        svg_block = fn_block(self.src, "Charts.ring_gauge_svg")
        self.assertIn("clamp(tonumber(pct) or 0, 0, 100) + 0.5", svg_block)
        self.assertIn("if p >= 100 then", svg_block)
        self.assertIn("elseif p > 0 then", svg_block)
        self.assertIn("stroke-dasharray='%.3f %.3f'", svg_block)
        self.assertIn("stroke-dashoffset='%.3f'", svg_block)
        self.assertIn("rotate(-90 %.2f %.2f)", svg_block)
        self.assertIn("stroke-linecap='round'", svg_block)
        self.assertIn("opts.alert_at", svg_block)
        self.assertIn("Theme.error", svg_block)

        node_block = fn_block(self.src, "Charts.ring_gauge")
        self.assertIn("Zenith.Image(", node_block)
        self.assertIn("center_text", node_block)
        self.assertIn("Charts.ring_gauge_svg(", node_block)

    def test_sparkline_edge_cases_and_gradient(self):
        block = fn_block(self.src, "Charts.sparkline_svg")
        self.assertIn("if raw_count == 0 then", block)
        self.assertIn("if raw_count == 1 then", block)
        self.assertIn("pts_val[2] = v", block)
        self.assertIn("if span <= 0 then", block)
        self.assertIn("Q %.2f %.2f %.2f %.2f", block)
        self.assertIn("<linearGradient id='sg' x1='0' y1='0' x2='0' y2='1'>", block)
        self.assertIn("stop_paint(stroke, fill_alpha)", block)
        self.assertIn("stop_paint(stroke, 0)", block)
        self.assertIn("r='2.2'", block)
        self.assertIn("r='3.0'", block)
        self.assertIn("highlight_last", block)

    def test_range_bar_clamping_and_gradient(self):
        block = fn_block(self.src, "Charts.range_bar_svg")
        self.assertIn("if lo > hi then", block)
        self.assertIn("if gmax <= gmin then", block)
        self.assertIn("local min_w = math.min(W, H)", block)
        self.assertIn("if sw < min_w then", block)
        self.assertIn("if sx + sw > W then", block)
        self.assertIn("<linearGradient id='rg' x1='0' y1='0' x2='1' y2='0'>", block)
        self.assertIn("fill='url(#rg)'", block)
        self.assertIn("Theme.secondary", block)
        self.assertIn("Theme.warning", block)

    def test_waveform_quantization_and_determinism(self):
        block = fn_block(self.src, "Charts.waveform_svg")
        self.assertIn("clamp(tonumber(progress) or 0, 0, 1) * 50 + 0.5) / 50", block)
        self.assertIn("or 42", block)
        self.assertIn("0.22 + 0.70 *", block)
        self.assertIn("seed_hash(safe_seed)", block)
        self.assertIn("next_rand(state)", block)
        self.assertIn("Theme.surface_container_high", block)
        # Ensures IEEE-754 double-safe LCG (no FNV 16777619 * 2^31 overflow)
        self.assertIn("48271", self.src)
        self.assertNotIn("16777619", self.src)

    def test_keycap_design_tokens(self):
        block = fn_block(self.src, "Charts.keycap")
        self.assertIn("Zenith.Box(", block)
        self.assertIn("Zenith.Text(", block)
        self.assertIn("Theme.mono", block)
        self.assertIn("Theme.font.caption", block)
        self.assertIn('font_weight = "semibold"', block)
        self.assertIn("Theme.radius.xs", block)
        self.assertIn("border_width = 1", block)
        self.assertIn("Theme.primary_container", block)
        self.assertIn("Theme.surface_container_high", block)
        self.assertIn("Theme.alpha(Theme.primary, 0.45)", block)
        self.assertIn("Theme.border", block)
        self.assertIn("horizontal = 5, vertical = 1", block)

    def test_balanced_luau_syntax_basics(self):
        # Quick sanity check for balanced parens/braces/brackets outside strings & comments
        code = re.sub(r"--[^\n]*", "", self.src)
        code = re.sub(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'', "", code)
        for op, cl in [("(", ")"), ("{", "}"), ("[", "]")]:
            self.assertEqual(code.count(op), code.count(cl), f"Unbalanced {op}{cl} in charts.luau")


if __name__ == "__main__":
    unittest.main()
