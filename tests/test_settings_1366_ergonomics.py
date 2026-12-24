#!/usr/bin/env python3
"""Anti-regression tests for Settings Identity v1.0, Hyprland overrides guard, and 1366x768 ergonomics."""

from __future__ import annotations

import math
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
CORE_ICONS_PATH = ZENITH_DIR / "core" / "icons.luau"
SETTINGS_DIR = ZENITH_DIR / "settings"
GEOMETRY_PATH = SETTINGS_DIR / "geometry.luau"
REGISTRY_PATH = SETTINGS_DIR / "registry.luau"
INIT_PATH = SETTINGS_DIR / "init.luau"
OVERRIDES_PATH = SETTINGS_DIR / "pages" / "hyprland" / "overrides.luau"
OVERLAYS_DIR = ZENITH_DIR / "overlays"

REF_WIDTH = 1366
REF_HEIGHT = 768


def strip_lua_comments(src: str) -> str:
    out: list[str] = []
    i = 0
    n = len(src)
    while i < n:
        ch = src[i]
        if ch in ('"', "'"):
            q = ch
            j = i + 1
            while j < n:
                if src[j] == "\\":
                    j += 2
                    continue
                if src[j] == q:
                    j += 1
                    break
                j += 1
            out.append(src[i:j])
            i = j
            continue
        if src[i : i + 2] == "--":
            j = src.find("\n", i)
            if j == -1:
                break
            out.append("\n")
            i = j + 1
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def find_matching_brace(src: str, open_pos: int) -> int:
    depth = 0
    i = open_pos
    n = len(src)
    while i < n:
        ch = src[i]
        if ch in ('"', "'"):
            q = ch
            i += 1
            while i < n:
                if src[i] == "\\":
                    i += 2
                    continue
                if src[i] == q:
                    i += 1
                    break
                i += 1
            continue
        if ch == "{":
            depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return -1


def top_level_fields(table_src: str) -> str:
    depth = 0
    out: list[str] = []
    i = 0
    n = len(table_src)
    while i < n:
        ch = table_src[i]
        if ch in ('"', "'"):
            q = ch
            start = i
            i += 1
            while i < n:
                if table_src[i] == "\\":
                    i += 2
                    continue
                if table_src[i] == q:
                    i += 1
                    break
                i += 1
            if depth == 1:
                out.append(table_src[start:i])
            continue
        if ch in "{(":
            depth += 1
        elif ch in "})":
            depth -= 1
            if depth == 0:
                break
        elif depth == 1:
            out.append(ch)
        i += 1
    return "".join(out)


def is_pua_char(ch: str) -> bool:
    cp = ord(ch)
    return (0xE000 <= cp <= 0xF8FF) or (0xF0000 <= cp <= 0x10FFFF)


def extract_icon_names(icons_src: str) -> set[str]:
    clean = strip_lua_comments(icons_src)
    m = re.search(r"local\s+GLYPHS\s*:\s*\{[^}]+\}\s*=\s*\{", clean)
    if not m:
        raise AssertionError("GLYPHS table not found in core/icons.luau")
    open_pos = m.end() - 1
    close_pos = find_matching_brace(clean, open_pos)
    if close_pos == -1:
        raise AssertionError("Unclosed GLYPHS table in core/icons.luau")
    body = clean[open_pos : close_pos + 1]
    names = set(re.findall(r'^\s*(?:\["([A-Za-z0-9_]+)"\]|([A-Za-z0-9_]+))\s*=\s*function\(', body, re.M))
    parsed = {a or b for a, b in names}
    parsed.add("sextant")
    return parsed


def calc_geometry_from_source(geom_src: str, mon_w: int, mon_h: int, ui_scale: float) -> dict[str, int | bool]:
    # Verify formulas in settings/geometry.luau match the evaluated model
    m_w = re.search(
        r"w\s*=\s*math\.max\((\d+),\s*math\.min\((\d+),\s*math\.floor\(\(mon\.width\s*/\s*s\)\s*\*\s*([0-9.]+)\)\)\)",
        geom_src,
    )
    m_h = re.search(
        r"h\s*=\s*math\.max\((\d+),\s*math\.min\((\d+),\s*math\.floor\(\(mon\.height\s*/\s*s\)\s*\*\s*([0-9.]+)\)\)\)",
        geom_src,
    )
    m_compact = re.search(r"local\s+is_compact\s*=\s*w\s*<\s*(\d+)", geom_src)
    m_sb = re.search(r"local\s+sb\s*=\s*if\s+is_compact\s+then\s+(\d+)\s+else\s+(\d+)", geom_src)
    m_cw = re.search(
        r"local\s+content_width\s*=\s*if\s+is_compact\s+then\s+w\s*-\s*sb\s*-\s*(\d+)\s*-\s*(\d+)\s+else\s+w\s*-\s*sb\s*-\s*(\d+)",
        geom_src,
    )
    if not all((m_w, m_h, m_compact, m_sb, m_cw)):
        raise AssertionError("Could not parse geometry formulas from settings/geometry.luau")

    w_min, w_max, w_frac = int(m_w.group(1)), int(m_w.group(2)), float(m_w.group(3))
    h_min, h_max, h_frac = int(m_h.group(1)), int(m_h.group(2)), float(m_h.group(3))
    compact_thresh = int(m_compact.group(1))
    sb_compact, sb_normal = int(m_sb.group(1)), int(m_sb.group(2))
    cw_c_pad, cw_c_gap, cw_n_sub = int(m_cw.group(1)), int(m_cw.group(2)), int(m_cw.group(3))

    s = ui_scale if ui_scale > 0 else 1.0
    w = max(w_min, min(w_max, math.floor((mon_w / s) * w_frac)))
    h = max(h_min, min(h_max, math.floor((mon_h / s) * h_frac)))
    is_compact = w < compact_thresh
    sb = sb_compact if is_compact else sb_normal
    content_width = (w - sb - cw_c_pad - cw_c_gap) if is_compact else (w - sb - cw_n_sub)
    return {
        "width": w,
        "height": h,
        "sidebar_width": sb,
        "content_width": content_width,
        "is_compact": is_compact,
    }


class TestSettings1366Ergonomics(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.icons_src = CORE_ICONS_PATH.read_text(encoding="utf-8")
        cls.valid_icons = extract_icon_names(cls.icons_src)
        cls.geom_src = GEOMETRY_PATH.read_text(encoding="utf-8")
        cls.reg_src = REGISTRY_PATH.read_text(encoding="utf-8")
        cls.init_src = INIT_PATH.read_text(encoding="utf-8")
        cls.overrides_src = OVERRIDES_PATH.read_text(encoding="utf-8")

    def test_geometry_1366x768_and_compact_threshold(self) -> None:
        for scale in (1.0, 1.25):
            g = calc_geometry_from_source(self.geom_src, REF_WIDTH, REF_HEIGHT, scale)
            self.assertLessEqual(g["width"], REF_WIDTH, f"width overflow at scale={scale}: {g}")
            self.assertLessEqual(g["height"], REF_HEIGHT, f"height overflow at scale={scale}: {g}")
            self.assertGreaterEqual(g["content_width"], 480, f"content_width < 480 at scale={scale}: {g}")
            self.assertFalse(g["is_compact"], f"expected normal mode at 1366x768 scale={scale}: {g}")

        # Compact mode activates when logical width < 900
        self.assertIn("local is_compact = w < 900", self.geom_src)
        for mon_w, scale in ((899, 1.0), (1366, 1.5), (1080, 1.25)):
            g = calc_geometry_from_source(self.geom_src, mon_w, REF_HEIGHT, scale)
            self.assertLess(g["width"], 900, f"expected window width < 900 for {mon_w}@{scale}: {g}")
            self.assertTrue(g["is_compact"], f"expected is_compact=True for {mon_w}@{scale}: {g}")
            self.assertGreater(g["content_width"], 0)

        # Boundary where computed window width hits 900 exactly (979 * 0.92 = 900.68 -> 900)
        g_normal = calc_geometry_from_source(self.geom_src, 979, REF_HEIGHT, 1.0)
        self.assertEqual(g_normal["width"], 900)
        self.assertFalse(g_normal["is_compact"])

    def test_registry_general_icons_are_semantic_ascii(self) -> None:
        clean = strip_lua_comments(self.reg_src)
        m = re.search(r"Registry\.general\s*=\s*\{", clean)
        self.assertIsNotNone(m, "Registry.general not found in settings/registry.luau")
        open_pos = m.end() - 1
        close_pos = find_matching_brace(clean, open_pos)
        self.assertNotEqual(close_pos, -1, "Unclosed Registry.general table")
        block = clean[open_pos : close_pos + 1]

        icons = re.findall(r'\bicon\s*=\s*"([^"]*)"', block)
        self.assertGreaterEqual(len(icons), 15, f"Expected >= 15 Registry.general icons, got {len(icons)}")
        for icon in icons:
            self.assertRegex(icon, r"^[a-z0-9_]+$", f"Non-ASCII/non-semantic icon in Registry.general: {icon!r}")
            self.assertFalse(any(is_pua_char(c) for c in icon), f"PUA glyph in Registry.general: {icon!r}")
            self.assertIn(icon, self.valid_icons, f"Unknown icon {icon!r} not in core/icons.luau GLYPHS")

    def test_settings_init_domains_and_header_icons_are_semantic(self) -> None:
        clean = strip_lua_comments(self.init_src)
        m = re.search(r"local\s+DOMAINS\s*:\s*\{\s*DomainDef\s*\}\s*=\s*\{", clean)
        self.assertIsNotNone(m, "DOMAINS table not found in settings/init.luau")
        open_pos = m.end() - 1
        close_pos = find_matching_brace(clean, open_pos)
        self.assertNotEqual(close_pos, -1, "Unclosed DOMAINS table")
        domain_icons = re.findall(r'\bicon\s*=\s*"([^"]*)"', clean[open_pos : close_pos + 1])
        self.assertEqual(len(domain_icons), 6, f"Expected 6 domain icons, got {domain_icons}")
        for icon in domain_icons:
            self.assertRegex(icon, r"^[a-z0-9_]+$", f"Non-semantic domain icon: {icon!r}")
            self.assertIn(icon, self.valid_icons, f"Unknown domain icon {icon!r} not in core/icons.luau")

        pua_hits = [
            (ln, line.strip())
            for ln, line in enumerate(clean.splitlines(), 1)
            if any(is_pua_char(c) for c in line)
        ]
        self.assertEqual(pua_hits, [], f"Raw PUA glyphs remain in settings/init.luau: {pua_hits}")

    def test_hyprland_overrides_guards_supports_hypr_config(self) -> None:
        clean = strip_lua_comments(self.overrides_src)
        self.assertIn("Shared.compositor().supports_hypr_config", clean)
        for btn_id, guarded_call in (
            ("btn_hypr_apply_all", "HyprApply.apply_all()"),
            ("btn_hypr_reload_comp", "HyprApply.reload()"),
        ):
            m = re.search(rf'C\.button\(\s*"{btn_id}"[\s\S]*?\)\s*,', clean)
            self.assertIsNotNone(m, f"{btn_id} not found in overrides.luau")
            snippet = m.group(0)
            self.assertIn("hypr_enabled", snippet, f"{btn_id} must be gated by hypr_enabled")
            self.assertIn(guarded_call, snippet, f"{btn_id} missing {guarded_call}")
            self.assertIn("else function() end", snippet, f"{btn_id} must pass inert callback when disabled")

    def test_overlays_fit_within_1366x768(self) -> None:
        overlay_files = sorted(OVERLAYS_DIR.glob("*.luau"))
        self.assertGreater(len(overlay_files), 0, "No overlay files found")

        checked_windows = 0
        for path in overlay_files:
            clean = strip_lua_comments(path.read_text(encoding="utf-8"))
            num_consts = {
                name: float(val)
                for name, val in re.findall(r"local\s+([A-Z_][A-Z0-9_]*)\s*=\s*(\d+(?:\.\d+)?)\b", clean)
            }
            for m in re.finditer(r"(?:Overlay\.window|Zenith\.Window)\s*\(\s*\{", clean):
                open_pos = m.end() - 1
                close_pos = find_matching_brace(clean, open_pos)
                if close_pos == -1:
                    continue
                checked_windows += 1
                fields = top_level_fields(clean[open_pos : close_pos + 1])
                line = clean.count("\n", 0, m.start()) + 1
                for dim, limit in (("width", REF_WIDTH), ("height", REF_HEIGHT)):
                    dm = re.search(rf"\b{dim}\s*=\s*([A-Za-z_][A-Za-z0-9_]*|\d+(?:\.\d+)?)\b", fields)
                    if not dm:
                        continue
                    token = dm.group(1)
                    val: float | None = None
                    if re.fullmatch(r"\d+(?:\.\d+)?", token):
                        val = float(token)
                    elif token in num_consts:
                        val = num_consts[token]
                    if val is not None:
                        self.assertLessEqual(
                            val,
                            limit,
                            f"{path.name}:{line} declares {dim}={token} ({val}) > {limit}",
                        )

        self.assertGreater(checked_windows, 10, f"Too few overlay windows inspected: {checked_windows}")


if __name__ == "__main__":
    unittest.main()
