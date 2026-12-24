#!/usr/bin/env python3
"""Anti-regression tests for Visual Identity v1.0 Wave 2 (core/icons + daily overlays).

Validates:
1. core/icons.luau declares --!strict, Icons.emblem, Icons.node, Icons.resolve, Icons.svg_paint,
   uses viewBox='0 0 24 24' + stroke-width='2.0' + round caps/joins, and contains no direct
   8-digit hex (#rrggbbaa) in SVG fill/stroke attributes.
2. GLYPHS contains all required UI concepts for Wave 2 (including reserved keyword ["repeat"]).
3. GLYPH_BRIDGE has >= 220 entries, every target exists in GLYPHS (or "sextant"), zero dangling names.
4. 100% of PUA glyphs (U+E000..U+F8FF, U+F0000..U+FFFFF) used in code (outside comments)
   across config/zenith/overlays/ and config/zenith/settings/ — including Overlay.* / C.* /
   Registry.general calls — are mapped in GLYPH_BRIDGE.
5. All 12 daily overlays use semantic names from core/icons in Overlay.title/badge/Icons.node/
   Icons.resolve, have no Zenith.Text with a pure PUA glyph string, and have no typo'd icon names.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ICONS_PATH = ROOT / "config" / "zenith" / "core" / "icons.luau"
OVERLAYS_DIR = ROOT / "config" / "zenith" / "overlays"
SETTINGS_DIR = ROOT / "config" / "zenith" / "settings"

DAILY_OVERLAYS = [
    "Media.luau",
    "Audio.luau",
    "Calendar.luau",
    "Network.luau",
    "Bluetooth.luau",
    "Notifications.luau",
    "Power.luau",
    "Clipboard.luau",
    "Weather.luau",
    "SystemMonitor.luau",
    "USB.luau",
    "Battery.luau",
]

SECONDARY_OVERLAYS = [
    "AiChat.luau",
    "CheatSheet.luau",
    "DesktopCanvas.luau",
    "DisplayIdentifier.luau",
    "Dock.luau",
    "DockMenu.luau",
    "DynamicIsland.luau",
    "ErrorLog.luau",
    "Expose.luau",
    "Phone.luau",
    "RecordingHud.luau",
    "Scratchpad.luau",
    "ScreenDraw.luau",
    "Toast.luau",
    "Translator.luau",
    "Utility.luau",
    "Wallpaper.luau",
    "WindowLayout.luau",
    "WorkspaceSwitcher.luau",
]

REQUIRED_GLYPHS = {
    "qr", "pin", "pin_off", "trash", "trash_empty", "filter", "filter_off",
    "skip_back", "skip_forward", "rewind", "fast_forward", "shuffle", "repeat",
    "link", "code", "eye", "eye_off", "heart", "bolt", "mouse", "layers",
    "maximize", "minimize", "mail", "message", "globe", "file", "folder_down",
    "bot", "pencil", "eraser", "eject", "arrow_up", "arrow_down", "copy",
    "check_square", "square", "alert_circle", "timer", "stopwatch", "smartphone",
    "sparkles", "translate", "laptop", "gpu", "wrench",
}


def is_pua(ch: str) -> bool:
    cp = ord(ch)
    return (0xE000 <= cp <= 0xF8FF) or (0xF0000 <= cp <= 0xFFFFF)


def parse_icons(src: str) -> tuple[set[str], dict[str, str]]:
    m_glyphs = re.search(r"local GLYPHS:\s*\{[^}]+\}\s*=\s*\{(.*?)\n\}", src, re.S)
    assert m_glyphs, "GLYPHS table not found in core/icons.luau"
    glyph_names = set(
        re.findall(r'^\s{4}(?:\["([a-z0-9_]+)"\]|([a-z0-9_]+))\s*=\s*function\b', m_glyphs.group(1), re.M)
    )
    glyphs = {a or b for a, b in glyph_names}

    m_bridge = re.search(r"local GLYPH_BRIDGE:\s*\{[^}]+\}\s*=\s*\{(.*?)\n\}", src, re.S)
    assert m_bridge, "GLYPH_BRIDGE table not found in core/icons.luau"
    bridge_pairs = re.findall(r'\["([^"]+)"\]\s*=\s*"([^"]+)"', m_bridge.group(1))
    bridge: dict[str, str] = {}
    for k, v in bridge_pairs:
        assert k not in bridge, f"Duplicate key in GLYPH_BRIDGE: {k!r} (U+{ord(k[0]):04X})"
        bridge[k] = v
    return glyphs, bridge


def strip_comment(line: str) -> str:
    stripped = line.lstrip()
    if stripped.startswith("--"):
        return ""
    return line


class TestIconsV1Coverage(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.icons_src = ICONS_PATH.read_text(encoding="utf-8")
        cls.glyphs, cls.bridge = parse_icons(cls.icons_src)

    def test_icons_module_contracts_and_no_8digit_svg_hex(self) -> None:
        self.assertTrue(self.icons_src.startswith("--!strict"), "core/icons.luau must start with --!strict")
        for sym in ("function Icons.emblem(", "function Icons.node(", "function Icons.resolve(", "function Icons.svg_paint("):
            self.assertIn(sym, self.icons_src, f"Missing {sym}")
        self.assertIn("viewBox='0 0 24 24'", self.icons_src)
        self.assertIn("stroke-width='2.0'", self.icons_src)
        self.assertIn("stroke-linecap='round' stroke-linejoin='round'", self.icons_src)

        bad_hex = re.findall(r"(?:stroke|fill)\s*=\s*['\"]#[0-9a-fA-F]{8}['\"]", self.icons_src)
        self.assertEqual(bad_hex, [], f"Direct 8-digit hex in SVG attribute forbidden: {bad_hex}")

    def test_required_wave2_glyphs_present(self) -> None:
        missing = sorted(REQUIRED_GLYPHS - self.glyphs)
        self.assertEqual(missing, [], f"Missing required GLYPHS builders: {missing}")

    def test_glyph_bridge_size_and_no_dangling_targets(self) -> None:
        self.assertGreaterEqual(
            len(self.bridge),
            220,
            f"GLYPH_BRIDGE must have >= 220 entries, got {len(self.bridge)}",
        )
        valid_targets = self.glyphs | {"sextant"}
        dangling = {f"U+{ord(k[0]):04X}": v for k, v in self.bridge.items() if v not in valid_targets}
        self.assertEqual(dangling, {}, f"Dangling targets in GLYPH_BRIDGE: {dangling}")

    def test_all_pua_glyphs_in_overlays_and_settings_are_bridged(self) -> None:
        unmapped: dict[str, list[str]] = {}
        for root in (OVERLAYS_DIR, SETTINGS_DIR):
            for path in sorted(root.rglob("*.luau")):
                rel = str(path.relative_to(ROOT))
                for lineno, raw_line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                    line = strip_comment(raw_line)
                    if not line:
                        continue
                    for ch in line:
                        if is_pua(ch) and ch not in self.bridge:
                            key = f"U+{ord(ch):04X} ({ch})"
                            unmapped.setdefault(key, []).append(f"{rel}:{lineno}")
        self.assertEqual(
            unmapped,
            {},
            f"Unmapped PUA glyphs found in overlays/settings: {dict(list(unmapped.items())[:20])}",
        )

    def test_overlay_and_settings_api_icon_calls_are_bridged(self) -> None:
        call_patterns = [
            re.compile(r'Overlay\.(?:title|empty|badge)\(\s*"([^"]+)"'),
            re.compile(r'Overlay\.(?:button|icon_button)\(\s*[^,]+,\s*"([^"]+)"'),
            re.compile(r'C\.(?:toggle|button|stepper|slider)\(\s*[^,]+,\s*(?:[^,]+,\s*){0,4}"([^"]+)"'),
            re.compile(r'C\.section\(\s*"([^"]+)"'),
            re.compile(r'icon\s*=\s*"([^"]+)"'),
        ]
        missing: list[str] = []
        for root in (OVERLAYS_DIR, SETTINGS_DIR):
            for path in sorted(root.rglob("*.luau")):
                rel = str(path.relative_to(ROOT))
                for lineno, raw_line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                    line = strip_comment(raw_line)
                    if not line:
                        continue
                    for pat in call_patterns:
                        for m in pat.finditer(line):
                            arg = m.group(1)
                            if len(arg) == 1 and is_pua(arg) and arg not in self.bridge:
                                missing.append(f"{rel}:{lineno} -> U+{ord(arg):04X} ({arg})")
        self.assertEqual(missing, [], f"API calls with unmapped PUA icons: {missing[:20]}")

    def test_daily_overlays_migrated_to_semantic_icons(self) -> None:
        valid_names = self.glyphs | {"sextant"}
        # Zenith.Text cujo literal `text` é exclusivamente um ou mais glifos PUA
        pure_pua_text_re = re.compile(r'Zenith\.Text\(\{[^}]*\btext\s*=\s*"([^"]+)"')
        title_or_badge_arg_re = re.compile(r'Overlay\.(?:title|badge)\(([^,]+),', re.S)
        icons_node_arg_re = re.compile(r'Icons\.node\(([^,]+),', re.S)
        overlay_btn_arg_re = re.compile(
            r'Overlay\.(?:empty)\(\s*([^,]+),|Overlay\.(?:button|icon_button)\(\s*"[^"]+",\s*([^,]+),',
            re.S,
        )
        quoted_ident_re = re.compile(r'"([a-z][a-z0-9_]*)"')

        for name in DAILY_OVERLAYS:
            path = OVERLAYS_DIR / name
            self.assertTrue(path.exists(), f"Missing daily overlay: {name}")
            src = path.read_text(encoding="utf-8")
            self.assertTrue(src.startswith("--!strict"), f"{name} must start with --!strict")

            semantic_found: list[str] = []
            unknown_names: list[str] = []
            for m in title_or_badge_arg_re.finditer(src):
                for icon_name in quoted_ident_re.findall(m.group(1)):
                    semantic_found.append(icon_name)
                    if icon_name not in valid_names:
                        unknown_names.append(icon_name)
            for m in icons_node_arg_re.finditer(src):
                for icon_name in quoted_ident_re.findall(m.group(1)):
                    semantic_found.append(icon_name)
                    if icon_name not in valid_names:
                        unknown_names.append(icon_name)
            for m in overlay_btn_arg_re.finditer(src):
                arg = m.group(1) or m.group(2)
                if arg:
                    for icon_name in quoted_ident_re.findall(arg):
                        if icon_name not in valid_names:
                            unknown_names.append(icon_name)

            self.assertTrue(
                len(semantic_found) > 0,
                f"{name} must use semantic core/icons names in Overlay.title/badge or Icons.node",
            )

            # Zero Zenith.Text nodes whose literal text is exclusively PUA icon glyph(s)
            pure_pua_hits: list[str] = []
            for m in pure_pua_text_re.finditer(src):
                txt = m.group(1)
                if txt and all(is_pua(c) for c in txt):
                    pure_pua_hits.append(f"U+{ord(txt[0]):04X}")
            self.assertEqual(pure_pua_hits, [], f"{name} still has pure-PUA Zenith.Text icons: {pure_pua_hits}")
            self.assertEqual(unknown_names, [], f"{name} references unknown icon names: {unknown_names}")

    def test_secondary_overlays_migrated_to_semantic_icons(self) -> None:
        valid_names = self.glyphs | {"sextant"}
        pure_pua_text_re = re.compile(r'Zenith\.Text\(\{[^}]*\btext\s*=\s*"([^"]+)"')
        title_or_badge_arg_re = re.compile(r'Overlay\.(?:title|badge)\(([^,]+),', re.S)
        icons_node_arg_re = re.compile(r'Icons\.node\(([^,]+),', re.S)
        overlay_btn_arg_re = re.compile(
            r'Overlay\.(?:empty)\(\s*([^,]+),|Overlay\.(?:button|icon_button)\(\s*"[^"]+",\s*([^,]+),',
            re.S,
        )
        quoted_ident_re = re.compile(r'"([a-z][a-z0-9_]*)"')

        for name in SECONDARY_OVERLAYS:
            path = OVERLAYS_DIR / name
            self.assertTrue(path.exists(), f"Missing secondary overlay: {name}")
            src = path.read_text(encoding="utf-8")
            self.assertTrue(src.startswith("--!strict"), f"{name} must start with --!strict")

            unknown_names: list[str] = []
            for m in title_or_badge_arg_re.finditer(src):
                for icon_name in quoted_ident_re.findall(m.group(1)):
                    if icon_name not in valid_names:
                        unknown_names.append(icon_name)
            for m in icons_node_arg_re.finditer(src):
                for icon_name in quoted_ident_re.findall(m.group(1)):
                    if icon_name not in valid_names:
                        unknown_names.append(icon_name)
            for m in overlay_btn_arg_re.finditer(src):
                arg = m.group(1) or m.group(2)
                if arg:
                    for icon_name in quoted_ident_re.findall(arg):
                        if icon_name not in valid_names:
                            unknown_names.append(icon_name)

            pure_pua_hits: list[str] = []
            for m in pure_pua_text_re.finditer(src):
                txt = m.group(1)
                if txt and all(is_pua(c) for c in txt):
                    pure_pua_hits.append(f"U+{ord(txt[0]):04X}")
            self.assertEqual(pure_pua_hits, [], f"{name} still has pure-PUA Zenith.Text icons: {pure_pua_hits}")
            self.assertEqual(unknown_names, [], f"{name} references unknown icon names: {unknown_names}")

    def test_translator_uses_native_copy_action(self) -> None:
        translator_src = (OVERLAYS_DIR / "Translator.luau").read_text(encoding="utf-8")
        self.assertNotIn('Zenith.spawn("wl-copy"', translator_src)
        self.assertIn('Zenith.action("copy:"', translator_src)


if __name__ == "__main__":
    unittest.main()
