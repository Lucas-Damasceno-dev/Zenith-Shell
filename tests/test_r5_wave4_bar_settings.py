#!/usr/bin/env python3
"""Anti-regression tests for Wave 4: PUA -> SVG migration in bar widgets + config coherence.

Verifies:
1. bar/caffeine.luau, bar/power.luau, and bar/custom.luau:
   - start with --!strict
   - import core/icons and render icons via Icons.resolve(...)
   - contain zero Zenith.Text calls rendering PUA glyphs directly
   - contain zero hardcoded hex colors outside comments
   - every PUA glyph in those files is mapped in GLYPH_BRIDGE (core/icons.luau)
2. bar/caffeine.luau keeps all 6 icon-style glyphs (cup/eye/moon) and passes active = active
   to Common.frame("zenith_caffeine_widget", ...).
3. bar/power.luau keeps PROFILE_ICONS, id = "power_widget_profile", and power_widget_icon
   with Theme.text.
4. bar/custom.luau keeps default glyph "󰘦" passed through Icons.resolve.
5. config/zenith/config.json is valid sorted 2-space JSON and bar.telemetry.style.mode
   matches both bar/telemetry.luau and settings/pages/telemetry.luau.
"""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
BAR_DIR = ZENITH_DIR / "bar"
ICONS_PATH = ZENITH_DIR / "core" / "icons.luau"
CONFIG_PATH = ZENITH_DIR / "config.json"

TARGET_WIDGETS = ("caffeine.luau", "power.luau", "custom.luau")


def strip_luau_comments(src: str) -> str:
    """Strip Luau line and block comments while preserving string literals."""
    out: list[str] = []
    i = 0
    n = len(src)
    while i < n:
        ch = src[i]
        if ch in ('"', "'"):
            q = ch
            out.append(ch)
            i += 1
            while i < n:
                cur = src[i]
                out.append(cur)
                if cur == "\\" and i + 1 < n:
                    i += 1
                    out.append(src[i])
                elif cur == q:
                    i += 1
                    break
                i += 1
            continue
        if src.startswith("--", i):
            m = re.match(r"--\[(=*)\[", src[i:])
            if m:
                end_tok = f"]{m.group(1)}]"
                j = src.find(end_tok, i + len(m.group(0)))
                seg = src[i:] if j == -1 else src[i : j + len(end_tok)]
                out.append("".join("\n" if c == "\n" else " " for c in seg))
                if j == -1:
                    break
                i = j + len(end_tok)
                continue
            j = src.find("\n", i)
            if j == -1:
                break
            i = j
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def is_pua(ch: str) -> bool:
    cp = ord(ch)
    return (0xE000 <= cp <= 0xF8FF) or (0xF0000 <= cp <= 0xFFFFD) or (0x100000 <= cp <= 0x10FFFD)


def extract_glyph_bridge() -> dict[str, str]:
    src = strip_luau_comments(ICONS_PATH.read_text(encoding="utf-8"))
    m = re.search(r"local GLYPH_BRIDGE:\s*\{[^}]+\}\s*=\s*\{(.*?)\n\}", src, re.S)
    assert m is not None, "GLYPH_BRIDGE not found in core/icons.luau"
    return dict(re.findall(r'\["([^"]+)"\]\s*=\s*"([^"]+)"', m.group(1)))


def extract_zenith_text_calls(code: str) -> list[str]:
    calls: list[str] = []
    for m in re.finditer(r"Zenith\.Text\s*\(", code):
        depth = 1
        i = m.end()
        n = len(code)
        while i < n and depth > 0:
            ch = code[i]
            if ch in ('"', "'"):
                q = ch
                i += 1
                while i < n:
                    if code[i] == "\\" and i + 1 < n:
                        i += 2
                        continue
                    if code[i] == q:
                        i += 1
                        break
                    i += 1
                continue
            if ch == "(":
                depth += 1
            elif ch == ")":
                depth -= 1
            i += 1
        calls.append(code[m.start() : i])
    return calls


class TestR5Wave4BarSettings(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.bridge = extract_glyph_bridge()
        cls.cfg_raw = CONFIG_PATH.read_text(encoding="utf-8")
        cls.cfg = json.loads(cls.cfg_raw)

    def test_widgets_use_icons_resolve_and_hygiene(self) -> None:
        for fname in TARGET_WIDGETS:
            raw = (BAR_DIR / fname).read_text(encoding="utf-8")
            self.assertTrue(raw.startswith("--!strict"), f"bar/{fname} must start with --!strict")
            code = strip_luau_comments(raw)

            self.assertIn('Zenith.import("core/icons")', code, f"bar/{fname} must import core/icons")
            self.assertIn("Icons.resolve(", code, f"bar/{fname} must render icon via Icons.resolve")

            hexes = re.findall(r"#[0-9a-fA-F]{3,8}\b", code)
            self.assertEqual(hexes, [], f"bar/{fname} contains hardcoded hex colors: {hexes}")

            # No Zenith.Text directly rendering PUA characters or icon lookup variables
            for call in extract_zenith_text_calls(code):
                pua_in_call = [ch for ch in call if is_pua(ch)]
                self.assertEqual(pua_in_call, [], f"bar/{fname} renders PUA in Zenith.Text: {call}")
                self.assertNotIn("icon_glyph", call, f"bar/{fname} must not pass icon_glyph to Zenith.Text")
                self.assertNotIn("PROFILE_ICONS", call, f"bar/{fname} must not pass PROFILE_ICONS to Zenith.Text")
                self.assertNotIn('.icon"', call, f"bar/{fname} must not pass widget icon setting to Zenith.Text")

            # Every PUA glyph referenced in the widget must resolve via GLYPH_BRIDGE
            unmapped = sorted({f"U+{ord(ch):05X}" for ch in code if is_pua(ch) and ch not in self.bridge})
            self.assertEqual(unmapped, [], f"bar/{fname} has unmapped PUA glyphs: {unmapped}")

    def test_caffeine_preserves_styles_and_active_pill(self) -> None:
        code = strip_luau_comments((BAR_DIR / "caffeine.luau").read_text(encoding="utf-8"))
        for glyph in ("󰅶", "󰾪", "󰈈", "󰈉", "󰖨", "󰖔"):
            self.assertIn(glyph, code, f"bar/caffeine.luau missing icon style glyph U+{ord(glyph):05X}")
            self.assertIn(glyph, self.bridge, f"GLYPH_BRIDGE missing caffeine glyph U+{ord(glyph):05X}")
        self.assertIn(
            'Icons.resolve(icon_glyph, Common.svg_icon_size(compact), if active then Theme.primary else Theme.text_muted, "caffeine_widget_icon")',
            code,
        )
        m = re.search(r'Common\.frame\("zenith_caffeine_widget",\s*props,\s*\{(.*?)\}\)', code, re.S)
        self.assertIsNotNone(m, "bar/caffeine.luau missing Common.frame call")
        self.assertRegex(m.group(1), r"\bactive\s*=\s*active\b")

    def test_power_preserves_profile_icons_and_idle_color(self) -> None:
        code = strip_luau_comments((BAR_DIR / "power.luau").read_text(encoding="utf-8"))
        for glyph in ("󰾆", "󰾅", "󰓅"):
            self.assertIn(glyph, code, f"bar/power.luau missing profile glyph U+{ord(glyph):05X}")
            self.assertIn(glyph, self.bridge, f"GLYPH_BRIDGE missing power glyph U+{ord(glyph):05X}")
        self.assertIn(
            'Icons.resolve(PROFILE_ICONS[profile], Common.svg_icon_size(compact), Theme.text_muted, "power_widget_profile")',
            code,
        )
        self.assertIn(
            'Icons.node("power", Common.svg_icon_size(compact), Theme.text, "power_widget_icon")',
            code,
        )

    def test_custom_keeps_default_glyph_via_icons_resolve(self) -> None:
        code = strip_luau_comments((BAR_DIR / "custom.luau").read_text(encoding="utf-8"))
        self.assertIn("󰘦", self.bridge)
        self.assertIn(
            'Icons.resolve(tostring(Store.get(prefix .. ".icon", "󰘦")), Common.svg_icon_size(compact), Common.icon_color())',
            code,
        )

    def test_config_json_and_telemetry_style_mode_coherence(self) -> None:
        def assert_sorted(node: object, path: str = "") -> None:
            if isinstance(node, dict):
                keys = list(node.keys())
                self.assertEqual(keys, sorted(keys), f"config.json unsorted at '{path}': {keys}")
                for k, v in node.items():
                    assert_sorted(v, f"{path}.{k}" if path else k)
            elif isinstance(node, list):
                for idx, item in enumerate(node):
                    assert_sorted(item, f"{path}[{idx}]")

        assert_sorted(self.cfg)
        self.assertEqual(self.cfg_raw, json.dumps(self.cfg, indent=2, ensure_ascii=False) + "\n")

        style = self.cfg["bar"]["telemetry"].get("style")
        self.assertEqual(style, {"mode": "gauges"})

        telem_bar = strip_luau_comments((BAR_DIR / "telemetry.luau").read_text(encoding="utf-8"))
        self.assertIn('Store.get("bar.telemetry.style.mode", "gauges")', telem_bar)

        telem_page = strip_luau_comments(
            (ZENITH_DIR / "settings" / "pages" / "telemetry.luau").read_text(encoding="utf-8")
        )
        self.assertIn('C.chips("chip_telemetry_style_", "bar.telemetry.style.mode", "gauges"', telem_page)
        self.assertIn('value = "gauges"', telem_page)
        self.assertIn('value = "text"', telem_page)


if __name__ == "__main__":
    unittest.main()
