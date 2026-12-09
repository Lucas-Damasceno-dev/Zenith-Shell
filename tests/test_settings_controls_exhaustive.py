#!/usr/bin/env python3
"""Exhaustive static & structural audit suite for Zenith Settings controls (7 axes).

Validates across all 42 files under config/zenith/settings/, config/zenith/config.json,
and consumers (bar/, overlays/, core/, launcher/, crates/):
  1. Control ID uniqueness (no empty or simultaneously rendered duplicate IDs).
  2. Slider & stepper numeric bounds, step positivity, default bounds, quick presets,
     tonumber guards, and fractional step rounding.
  3. Chips, toggles, color picker, and text/action field coherence with consumers & Theme.
  4. Valid Zenith.action(...) prefixes/overlays, valid ui.settings.category targets,
     and Zenith.spawn hygiene (no forbidden CLIs, no literal ~/).
  5. Consumer existence, config.json root/key parity, and settings/registry.luau prefix coverage.
  6. Regression assertions for fixes applied outside settings/ (bar/weather.luau,
     overlays/Toast.luau, overlays/Utility.luau, config/zenith/config.json).

IMPORTANT: Never assert Portuguese display strings/labels/subtitles/hints inside
config/zenith/settings/ — only IDs, keys, numeric bounds, options, and action targets.
Known protected bugs inside config/zenith/settings/ are tracked in PENDING_SETTINGS_BUGS
so `just gate` passes now and the orchestrator can empty the set after applying the fixes.
"""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
SETTINGS_DIR = ZENITH_DIR / "settings"
CONFIG_PATH = ZENITH_DIR / "config.json"

# All audited settings bugs have been resolved — keep this set empty!
PENDING_SETTINGS_BUGS: set[tuple[str, str, str]] = set()

FORBIDDEN_SPAWN_CLIS = ("nmcli", "bluetoothctl", "wpctl", "pactl", "playerctl", "hyprctl dispatch")


def strip_comments_preserve_lines(src: str) -> str:
    out: list[str] = []
    i = 0
    n = len(src)
    while i < n:
        ch = src[i]
        if ch == "[":
            m = re.match(r"\[(=*)\[", src[i:])
            if m:
                end_tok = f"]{m.group(1)}]"
                j = src.find(end_tok, i + len(m.group(0)))
                if j == -1:
                    out.append(src[i:])
                    break
                out.append(src[i : j + len(end_tok)])
                i = j + len(end_tok)
                continue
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
                out.append(" " * (n - i))
                break
            out.append(" " * (j - i))
            i = j
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def find_matching(src: str, open_pos: int, open_ch: str = "(", close_ch: str = ")") -> int:
    i = open_pos + 1
    n = len(src)
    depth = 1
    while i < n:
        ch = src[i]
        if ch == "[":
            m = re.match(r"\[(=*)\[", src[i:])
            if m:
                end_tok = f"]{m.group(1)}]"
                j = src.find(end_tok, i + len(m.group(0)))
                if j == -1:
                    return -1
                i = j + len(end_tok)
                continue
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
        if ch == open_ch:
            depth += 1
        elif ch == close_ch:
            depth -= 1
            if depth == 0:
                return i
        i += 1
    return -1


def split_top_args(arg_str: str) -> list[str]:
    args: list[str] = []
    cur: list[str] = []
    i = 0
    n = len(arg_str)
    p = b = c = 0
    while i < n:
        ch = arg_str[i]
        if ch == "[":
            m = re.match(r"\[(=*)\[", arg_str[i:])
            if m:
                end_tok = f"]{m.group(1)}]"
                j = arg_str.find(end_tok, i + len(m.group(0)))
                if j == -1:
                    cur.append(arg_str[i:])
                    break
                cur.append(arg_str[i : j + len(end_tok)])
                i = j + len(end_tok)
                continue
        if ch in ('"', "'"):
            q = ch
            start = i
            i += 1
            while i < n:
                if arg_str[i] == "\\":
                    i += 2
                    continue
                if arg_str[i] == q:
                    i += 1
                    break
                i += 1
            cur.append(arg_str[start:i])
            continue
        if ch == "(":
            p += 1
        elif ch == ")":
            p -= 1
        elif ch == "[":
            b += 1
        elif ch == "]":
            b -= 1
        elif ch == "{":
            c += 1
        elif ch == "}":
            c -= 1
        elif ch == "," and p == 0 and b == 0 and c == 0:
            args.append("".join(cur).strip())
            cur = []
            i += 1
            continue
        cur.append(ch)
        i += 1
    last = "".join(cur).strip()
    if last:
        args.append(last)
    return args


def extract_calls(clean_src: str, funcs: list[str]):
    pat = re.compile(
        r"(?<![A-Za-z0-9_.])(" + "|".join(re.escape(f) for f in funcs) + r")\s*\("
    )
    res = []
    for m in pat.finditer(clean_src):
        prefix = clean_src[max(0, m.start() - 12) : m.start()]
        if re.search(r"\bfunction\s+$", prefix):
            continue
        fname = m.group(1)
        open_p = m.end() - 1
        close_p = find_matching(clean_src, open_p, "(", ")")
        if close_p == -1:
            continue
        arg_str = clean_src[open_p + 1 : close_p]
        line = clean_src.count("\n", 0, m.start()) + 1
        res.append((line, fname, split_top_args(arg_str), m.start(), close_p))
    return res


def unquote(expr: str) -> str | None:
    expr = expr.strip()
    if len(expr) >= 2 and expr[0] == expr[-1] and expr[0] in ('"', "'"):
        inner = expr[1:-1]
        return (
            inner.replace(r'\"', '"')
            .replace(r"\'", "'")
            .replace(r"\\", "\\")
            .replace(r"\n", "\n")
            .replace(r"\t", "\t")
        )
    return None


def parse_num(expr: str):
    expr = expr.strip()
    if re.fullmatch(r"-?\d+(?:\.\d+)?", expr):
        return float(expr) if "." in expr else int(expr)
    return None


def parse_bool(expr: str):
    expr = expr.strip()
    if expr == "true":
        return True
    if expr == "false":
        return False
    return None


def parse_lua_val(expr: str):
    s = unquote(expr)
    if s is not None:
        return s
    n = parse_num(expr)
    if n is not None:
        return n
    b = parse_bool(expr)
    if b is not None:
        return b
    return None


def flatten_json(obj, prefix: str = "") -> dict:
    out: dict = {}
    if isinstance(obj, dict):
        for k, v in obj.items():
            p = f"{prefix}.{k}" if prefix else k
            out[p] = v
            if isinstance(v, dict):
                out.update(flatten_json(v, p))
    return out


def top_level_table_fields(tbl_str: str) -> str:
    i = 1
    n = len(tbl_str)
    depth = 1
    cur: list[str] = []
    while i < n:
        ch = tbl_str[i]
        if ch in ('"', "'"):
            q = ch
            start = i
            i += 1
            while i < n:
                if tbl_str[i] == "\\":
                    i += 2
                    continue
                if tbl_str[i] == q:
                    i += 1
                    break
                i += 1
            if depth == 1:
                cur.append(tbl_str[start:i])
            continue
        if ch in "{(":
            depth += 1
        elif ch in "})":
            depth -= 1
            if depth == 0:
                break
        elif depth == 1:
            cur.append(ch)
        i += 1
    return "".join(cur)


class TestSettingsControlsExhaustive(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.settings_files = sorted(SETTINGS_DIR.rglob("*.luau"))
        cls.settings_clean = {
            f: strip_comments_preserve_lines(f.read_text(encoding="utf-8"))
            for f in cls.settings_files
        }
        cls.config = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
        cls.config_flat = flatten_json(cls.config)
        cls.overlays = {p.stem for p in (ZENITH_DIR / "overlays").glob("*.luau")}
        cls.overlays_lower = {o.lower() for o in cls.overlays}

        reg_clean = cls.settings_clean[SETTINGS_DIR / "registry.luau"]
        widgets_clean = strip_comments_preserve_lines(
            (ZENITH_DIR / "bar" / "widgets.luau").read_text(encoding="utf-8")
        )
        cls.widget_ids = set(re.findall(r'\bid\s*=\s*"([^"]+)"', widgets_clean))
        cls.reg_categories: dict[str, dict] = {}
        for m in re.finditer(
            r'\{\s*id\s*=\s*"([^"]+)"[^}]*?module\s*=\s*"([^"]+)"', reg_clean, re.S
        ):
            cid, mod = m.group(1), m.group(2)
            end = find_matching(reg_clean, m.start(), "{", "}")
            blk = reg_clean[m.start() : end + 1]
            pm = re.search(r"prefixes\s*=\s*\{([^}]*)\}", blk)
            em = re.search(r"exclude_prefixes\s*=\s*\{([^}]*)\}", blk)
            cls.reg_categories[cid] = {
                "module": mod,
                "prefixes": re.findall(r'"([^"]+)"', pm.group(1)) if pm else [],
                "exclude_prefixes": re.findall(r'"([^"]+)"', em.group(1)) if em else [],
            }
        cls.extra_prefixes: dict[str, list[str]] = {}
        m_ep = re.search(r"EXTRA_PREFIXES[^=]*=\s*\{", reg_clean)
        if m_ep:
            ep_end = find_matching(reg_clean, m_ep.end() - 1, "{", "}")
            ep_blk = reg_clean[m_ep.end() - 1 : ep_end + 1]
            for em in re.finditer(r"([A-Za-z0-9_]+)\s*=\s*\{([^}]*)\}", ep_blk):
                cls.extra_prefixes[em.group(1)] = re.findall(r'"([^"]+)"', em.group(2))

        cls.consumer_files = []
        for pat in (
            "bar/*.luau",
            "overlays/*.luau",
            "core/*.luau",
            "launcher/*.luau",
            "init.luau",
            "bar.luau",
            "settings.luau",
        ):
            cls.consumer_files.extend(sorted(ZENITH_DIR.glob(pat)))
        cls.consumer_raw = {
            f: f.read_text(encoding="utf-8") for f in cls.consumer_files
        }
        cls.crate_raw = {
            f: f.read_text(encoding="utf-8")
            for f in sorted((ROOT / "crates").rglob("*.rs"))
        }

    def _rel(self, path: Path) -> str:
        return path.relative_to(ROOT).as_posix()

    def test_axis1_unique_non_empty_control_ids(self):
        """Axis 1: Zero empty or duplicate static IDs across settings/ controls."""
        funcs = [
            "C.toggle",
            "C.slider",
            "C.stepper",
            "C.chips",
            "C.text_field",
            "C.action_field",
            "C.color_picker",
            "C.button",
            "C.icon_button",
            "C.confirm_button",
            "C.accordion",
            "C.enable_card",
            "C.preview",
            "C.overlay_preview",
        ]
        for f, clean in self.settings_clean.items():
            if f.name == "components.luau":
                continue
            rel = self._rel(f)
            stem = f.stem
            reserved = set()
            if "/pages/" in rel and stem in self.widget_ids:
                reserved.update(
                    {
                        f"card_{stem}_widget_options",
                        f"toggle_{stem}_tooltip",
                        f"chip_{stem}_bg_auto",
                        f"chip_{stem}_bg_on",
                        f"chip_{stem}_bg_off",
                    }
                )
            seen: dict[str, int] = {}
            for line, fn, args, _, _ in extract_calls(clean, funcs):
                if fn == "C.enable_card":
                    wid = unquote(args[0]) if args else None
                    if wid:
                        for auto_id in (f"toggle_{wid}_enabled", f"btn_{wid}_goto_placement"):
                            self.assertNotIn(
                                auto_id,
                                seen,
                                f"{rel}:{line} duplicate C.enable_card id {auto_id!r}",
                            )
                            seen[auto_id] = line
                    continue
                if fn == "C.chips":
                    id_prefix = unquote(args[0]) if args else None
                    opts_expr = args[3] if len(args) > 3 else ""
                    if opts_expr.startswith("{"):
                        for item in split_top_args(opts_expr[1:-1]):
                            m_id = re.search(r"\bid\s*=\s*([^,}]+)", item)
                            m_val = re.search(r"\bvalue\s*=\s*([^,}]+)", item)
                            oi = unquote(m_id.group(1)) if m_id else None
                            if oi is None and id_prefix is not None and m_val:
                                val = parse_lua_val(m_val.group(1))
                                if val is not None:
                                    oi = f"{id_prefix}{val}"
                            if oi is not None:
                                self.assertNotEqual(oi, "", f"{rel}:{line} empty C.chips id")
                                self.assertNotIn(oi, seen, f"{rel}:{line} duplicate chip id {oi!r}")
                                seen[oi] = line
                    continue
                cid = unquote(args[0]) if args else None
                if cid is not None:
                    self.assertNotEqual(cid, "", f"{rel}:{line} empty id in {fn}")
                    self.assertNotIn(cid, reserved, f"{rel}:{line} id {cid!r} collides with C.widget_options")
                    # Allow mutually exclusive `if ... else ...` button branches (e.g. bar.luau btn_toggle_experimental)
                    if cid in seen:
                        prev_line = seen[cid]
                        between = "\n".join(clean.splitlines()[prev_line - 1 : line])
                        self.assertRegex(
                            between,
                            r"\belse\b",
                            f"{rel}:{line} duplicate id {cid!r} (prev L{prev_line}) outside if/else",
                        )
                    else:
                        seen[cid] = line

            for m in re.finditer(r"\b(Zenith\.(?:Box|Slider|TextInput))\s*\(\s*\{", clean):
                open_b = m.end() - 1
                close_b = find_matching(clean, open_b, "{", "}")
                if close_b == -1:
                    continue
                top = top_level_table_fields(clean[open_b : close_b + 1])
                line = clean.count("\n", 0, m.start()) + 1
                is_inter = (
                    any(k in top for k in ("on_click", "on_drop", "on_change", "on_submit"))
                    or m.group(1) != "Zenith.Box"
                )
                if not is_inter:
                    continue
                m_id = re.search(r'\bid\s*=\s*("[^"]*"|\'[^\']*\'|[^\s,}]+)', top)
                self.assertIsNotNone(m_id, f"{rel}:{line} interactive {m.group(1)} missing id")
                static_id = unquote(m_id.group(1))
                if static_id is not None:
                    self.assertNotEqual(static_id, "", f"{rel}:{line} empty id in {m.group(1)}")
                    if static_id in seen:
                        prev_line = seen[static_id]
                        between = "\n".join(clean.splitlines()[prev_line - 1 : line])
                        self.assertRegex(
                            between,
                            r"\belse\b",
                            f"{rel}:{line} duplicate id {static_id!r} (prev L{prev_line}) outside if/else",
                        )
                    else:
                        seen[static_id] = line

    def test_axis2_sliders_and_steppers(self):
        """Axis 2: Slider/stepper bounds, step > 0, defaults, quick presets, and runtime guards."""
        comp_src = self.settings_clean[SETTINGS_DIR / "components.luau"]
        # C.slider must parse string on_change values, clamp, and snap
        self.assertIn("tonumber(new_value)", comp_src)
        self.assertIn("math.max(min_v, math.min(max_v, snapped))", comp_src)

        found_bugs: set[tuple[str, str, str]] = set()
        # Check C.slider _dec/_inc fractional rounding
        m_slider = re.search(r"function C\.slider\b([\s\S]+?)\nend\n", comp_src)
        self.assertIsNotNone(m_slider)
        slider_body = m_slider.group(1)
        if "v - step" in slider_body and "math.floor((v - step)" not in slider_body and "round" not in slider_body:
            found_bugs.add(("slider_inc_dec_float_rounding", "config/zenith/settings/components.luau", "C.slider"))

        # Check C.stepper tonumber guard & fractional rounding
        m_stepper = re.search(r"function C\.stepper\b([\s\S]+?)\nend\n", comp_src)
        self.assertIsNotNone(m_stepper)
        stepper_body = m_stepper.group(1)
        if "tonumber(value)" not in stepper_body:
            found_bugs.add(("stepper_missing_tonumber_guard", "config/zenith/settings/components.luau", "C.stepper"))
        if "v - step" in stepper_body and "math.floor((v - step)" not in stepper_body and "round" not in stepper_body:
            found_bugs.add(("stepper_inc_dec_float_rounding", "config/zenith/settings/components.luau", "C.stepper"))

        for f, clean in self.settings_clean.items():
            if f.name == "components.luau":
                continue
            rel = self._rel(f)
            for line, fn, args, _, _ in extract_calls(clean, ["C.slider", "C.stepper", "hypr_stepper"]):
                cid = unquote(args[0]) if args else "?"
                if fn == "C.slider":
                    dval = parse_num(args[2]) if len(args) > 2 else None
                    min_v = parse_num(args[3]) if len(args) > 3 else None
                    max_v = parse_num(args[4]) if len(args) > 4 else None
                    step = parse_num(args[5]) if len(args) > 5 else None
                    self.assertIsNotNone(min_v, f"{rel}:{line} C.slider {cid} non-numeric min_v")
                    self.assertIsNotNone(max_v, f"{rel}:{line} C.slider {cid} non-numeric max_v")
                    self.assertIsNotNone(step, f"{rel}:{line} C.slider {cid} non-numeric step")
                    self.assertLess(min_v, max_v, f"{rel}:{line} C.slider {cid} min >= max")
                    self.assertGreater(step, 0, f"{rel}:{line} C.slider {cid} step <= 0")
                    if dval is not None:
                        self.assertTrue(min_v <= dval <= max_v, f"{rel}:{line} C.slider {cid} default out of bounds")
                else:
                    if fn == "C.stepper" and len(args) > 4 and args[4].strip() == "min_v":
                        # Forwarding wrapper inside local function hypr_stepper(...)
                        continue
                    if fn == "C.stepper":
                        val_expr = args[3] if len(args) > 3 else ""
                        min_v = parse_num(args[4]) if len(args) > 4 else None
                        max_v = parse_num(args[5]) if len(args) > 5 else None
                        step = parse_num(args[6]) if len(args) > 6 else None
                        quick_expr = args[7] if len(args) > 7 else ""
                        if "Store.get" in val_expr and "tonumber" not in val_expr:
                            found_bugs.add(("bar_stepper_raw_store_get", rel, str(cid)))
                    else:
                        min_v = parse_num(args[5]) if len(args) > 5 else None
                        max_v = parse_num(args[6]) if len(args) > 6 else None
                        step = parse_num(args[7]) if len(args) > 7 else None
                        quick_expr = args[8] if len(args) > 8 else ""
                        dval = parse_num(args[4]) if len(args) > 4 else None
                        if dval is not None and min_v is not None and max_v is not None:
                            self.assertTrue(min_v <= dval <= max_v, f"{rel}:{line} hypr_stepper {cid} default out of bounds")
                    self.assertIsNotNone(min_v, f"{rel}:{line} {fn} {cid} non-numeric min_v")
                    self.assertIsNotNone(max_v, f"{rel}:{line} {fn} {cid} non-numeric max_v")
                    self.assertIsNotNone(step, f"{rel}:{line} {fn} {cid} non-numeric step")
                    self.assertLess(min_v, max_v, f"{rel}:{line} {fn} {cid} min >= max")
                    self.assertGreater(step, 0, f"{rel}:{line} {fn} {cid} step <= 0")
                    if quick_expr and quick_expr != "nil" and quick_expr.startswith("{"):
                        for q_raw in split_top_args(quick_expr[1:-1]):
                            qn = parse_num(q_raw)
                            self.assertIsNotNone(qn, f"{rel}:{line} {fn} {cid} non-numeric quick {q_raw}")
                            self.assertTrue(min_v <= qn <= max_v, f"{rel}:{line} {fn} {cid} quick {qn} out of [{min_v}, {max_v}]")
                            if cid != "stepper_bar_radius":
                                steps = (qn - min_v) / step
                                if abs(steps - round(steps)) > 1e-6:
                                    found_bugs.add(("stepper_quick_off_grid", rel, str(cid)))

        unexpected = found_bugs - PENDING_SETTINGS_BUGS
        self.assertEqual(unexpected, set(), f"Unexpected slider/stepper bugs: {sorted(unexpected)}")

    def test_axis3_chips_toggles_color_pickers(self):
        """Axis 3: Chips defaults in options, toggle custom callbacks, color_picker coherence."""
        theme_src = (ZENITH_DIR / "core" / "theme.luau").read_text(encoding="utf-8")
        self.assertIn('accent == "auto"', theme_src)
        self.assertIn("ACCENTS", theme_src)

        for f, clean in self.settings_clean.items():
            if f.name == "components.luau":
                continue
            rel = self._rel(f)
            for line, fn, args, _, _ in extract_calls(clean, ["C.chips", "hypr_chips", "C.toggle", "C.color_picker"]):
                cid = unquote(args[0]) if args else "?"
                if fn in ("C.chips", "hypr_chips"):
                    dval = parse_lua_val(args[2]) if len(args) > 2 else None
                    opts_expr = args[3] if len(args) > 3 else ""
                    if opts_expr.startswith("{"):
                        opt_vals = []
                        for item in split_top_args(opts_expr[1:-1]):
                            m_val = re.search(r"\bvalue\s*=\s*([^,}]+)", item)
                            if m_val:
                                pv = parse_lua_val(m_val.group(1))
                                opt_vals.append(pv if pv is not None else m_val.group(1).strip())
                        if dval is not None and opt_vals:
                            self.assertIn(
                                dval,
                                opt_vals,
                                f"{rel}:{line} {fn} {cid} default={dval!r} not in {opt_vals!r}",
                            )
                        self.assertEqual(
                            len(opt_vals),
                            len(set(repr(x) for x in opt_vals)),
                            f"{rel}:{line} {fn} {cid} duplicate option values: {opt_vals!r}",
                        )
                elif fn == "C.toggle":
                    key = unquote(args[1]) if len(args) > 1 else None
                    on_chg = args[6] if len(args) > 6 else None
                    if key and on_chg:
                        self.assertTrue(
                            "Store.set" in on_chg or "HyprApply" in on_chg,
                            f"{rel}:{line} C.toggle {cid} custom on_change does not persist",
                        )
                elif fn == "C.color_picker":
                    dval = unquote(args[2]) if len(args) > 2 else None
                    if dval is not None:
                        is_ok = (
                            dval == "auto"
                            or re.fullmatch(r"#[0-9a-fA-F]{6}([0-9a-fA-F]{2})?", dval) is not None
                            or f'name = "{dval}"' in theme_src
                        )
                        self.assertTrue(is_ok, f"{rel}:{line} C.color_picker {cid} invalid default {dval!r}")

    def test_axis4_actions_navigation_and_spawn_hygiene(self):
        """Axis 4: Valid Zenith.action targets, category navigation, and spawn hygiene."""
        rt_src = self.crate_raw[ROOT / "crates" / "zenith-runtime" / "src" / "lib.rs"]
        wa_src = self.crate_raw[ROOT / "crates" / "zenith-wayland" / "src" / "actions.rs"]
        sp_src = self.crate_raw[ROOT / "crates" / "zenith-runtime" / "src" / "spawner.rs"]
        handlers_txt = rt_src + "\n" + wa_src + "\n" + sp_src

        found_bugs: set[tuple[str, str, str]] = set()
        valid_categories = set(self.reg_categories.keys()) | self.widget_ids

        for f, clean in self.settings_clean.items():
            rel = self._rel(f)
            for line, fn, args, _, _ in extract_calls(
                clean, ["Zenith.action", "Zenith.spawn", "C.button", "C.icon_button", "C.overlay_preview", "Store.set"]
            ):
                if fn == "Zenith.action" and args:
                    act = unquote(args[0])
                    if act:
                        if act.startswith(("popup:toggle:", "popup:open:")):
                            target = act.split(":", 2)[2]
                            self.assertIn(
                                target.lower(),
                                self.overlays_lower,
                                f"{rel}:{line} unknown overlay {target!r}",
                            )
                        elif act == "notification:clear_all":
                            found_bugs.add(("notification_clear_all_unhandled", rel, "btn_notif_clear"))
                        elif not act.startswith(("cmd:", "media:", "idle:toggle_inhibit:")):
                            self.assertIn(
                                f'"{act}"',
                                handlers_txt,
                                f"{rel}:{line} unhandled Zenith.action {act!r}",
                            )
                elif fn in ("C.button", "C.icon_button") and len(args) > 3:
                    cid = unquote(args[0]) or "?"
                    self.assertNotEqual(args[3].strip(), "nil", f"{rel}:{line} {fn} {cid} nil on_click")
                    s_act = unquote(args[3])
                    if s_act:
                        if s_act.startswith(("popup:toggle:", "popup:open:")):
                            target = s_act.split(":", 2)[2]
                            self.assertIn(target.lower(), self.overlays_lower, f"{rel}:{line} unknown overlay {target!r}")
                        elif not s_act.startswith(("cmd:", "media:", "copy:")):
                            self.assertIn(f'"{s_act}"', handlers_txt, f"{rel}:{line} unhandled action {s_act!r}")
                elif fn == "C.overlay_preview" and len(args) > 1:
                    ov = unquote(args[1])
                    if ov:
                        self.assertIn(ov.lower(), self.overlays_lower, f"{rel}:{line} C.overlay_preview unknown {ov!r}")
                elif fn == "Zenith.spawn" and args:
                    cmd = args[0]
                    self.assertNotIn("~/", cmd, f"{rel}:{line} Zenith.spawn contains literal ~/")
                    for cli in FORBIDDEN_SPAWN_CLIS:
                        self.assertNotRegex(
                            cmd,
                            r"\b" + re.escape(cli) + r"\b",
                            f"{rel}:{line} Zenith.spawn uses forbidden CLI {cli!r}",
                        )
                elif fn == "Store.set" and len(args) >= 2:
                    k = unquote(args[0])
                    if k == "ui.settings.category":
                        cat = unquote(args[1])
                        if cat and cat not in valid_categories:
                            if rel == "config/zenith/settings/pages/custom.luau" and cat == "custom":
                                found_bugs.add(("custom_catalog_invalid_category", rel, "btn_custom_catalog"))
                            else:
                                self.fail(f"{rel}:{line} invalid category {cat!r}")

            if f.name != "registry.luau":
                # Zero hyprctl dispatch anywhere in settings/
                self.assertNotIn("hyprctl dispatch", clean, f"{rel} contains forbidden 'hyprctl dispatch'")

        unexpected = found_bugs - PENDING_SETTINGS_BUGS
        self.assertEqual(unexpected, set(), f"Unexpected action/nav bugs: {sorted(unexpected)}")

    def test_axis5_consumers_config_roots_and_registry_prefixes(self):
        """Axis 5: Every written key has a real consumer, root in config.json, and registry prefix."""
        hypr_apply_txt = self.consumer_raw[ZENITH_DIR / "core" / "hypr_apply.luau"]
        non_settings_blob = "\n".join(self.consumer_raw.values()) + "\n" + "\n".join(self.crate_raw.values())
        found_bugs: set[tuple[str, str, str]] = set()

        write_funcs = ["C.toggle", "C.slider", "C.chips", "C.text_field", "C.color_picker", "Store.set", "hypr_toggle", "hypr_chips", "hypr_stepper", "C.stepper"]
        for f, clean in self.settings_clean.items():
            if f.name == "components.luau":
                continue
            rel = self._rel(f)
            stem = f.stem
            is_page = "/pages/" in rel
            page_stem = f.parent.name if f.parent.parent == SETTINGS_DIR / "pages" else stem

            if is_page and page_stem in self.reg_categories:
                prefixes = self.reg_categories[page_stem]["prefixes"]
                excludes = self.reg_categories[page_stem]["exclude_prefixes"]
            elif is_page and page_stem in self.widget_ids:
                prefixes = [f"bar.{page_stem}"] + self.extra_prefixes.get(page_stem, [])
                excludes = []
            else:
                prefixes, excludes = [], []

            page_keys: list[tuple[int, str]] = []
            for line, fn, args, _, _ in extract_calls(clean, write_funcs):
                if fn == "C.stepper":
                    val_expr = args[3] if len(args) > 3 else ""
                    m_k = re.search(r'Store\.get\(\s*"([^"]+)"', val_expr)
                    key = m_k.group(1) if m_k else None
                else:
                    key = unquote(args[0] if fn == "Store.set" else (args[1] if len(args) > 1 else ""))
                if not key or key.startswith(("ephemeral:", "ui.", "temp:")):
                    continue
                page_keys.append((line, key))

                root = key.split(".")[0]
                self.assertIn(
                    root,
                    self.config,
                    f"{rel}:{line} key {key!r} has root {root!r} missing from config.json (breaks Store.sync_to_config)",
                )

                # Consumer verification
                if key.startswith("hyprland."):
                    short = key[len("hyprland.") :]
                    if short not in hypr_apply_txt and key not in hypr_apply_txt:
                        if key == "hyprland.animations.speed":
                            found_bugs.add(("hypr_anim_speed_no_consumer", rel, key))
                        else:
                            self.fail(f"{rel}:{line} hyprland key {key!r} missing from core/hypr_apply.luau")
                elif re.match(r"^overlays\.power\.show_", key):
                    self.assertIn("overlays.power.show_", non_settings_blob)
                else:
                    self.assertIn(key, non_settings_blob, f"{rel}:{line} key {key!r} has no consumer outside settings/")

                # Registry prefix coverage for pages
                if is_page and stem != "custom":
                    def matches(k: str, p: str) -> bool:
                        return k == p or k.startswith(p + ".")

                    covered = any(matches(key, p) for p in prefixes)
                    excluded = any(matches(key, p) for p in excludes)
                    if not covered:
                        if rel == "config/zenith/settings/pages/utility.luau" and key == "bar.recorder.fps":
                            found_bugs.add(
                                ("utility_missing_recorder_prefix", "config/zenith/settings/registry.luau", "EXTRA_PREFIXES.utility")
                            )
                        else:
                            self.fail(f"{rel}:{line} key {key!r} not covered by registry prefixes {prefixes}")
                    if excluded:
                        # Intentional exclusion only for shared services edited in system.luau
                        self.assertEqual(stem, "system", f"{rel}:{line} key {key!r} unexpectedly excluded")

        # Check known settings/ architectural bugs deterministically
        comp_src = self.settings_clean[SETTINGS_DIR / "components.luau"]
        m_ec = re.search(r"function C\.enable_card\b([\s\S]+?)\nend\n", comp_src)
        if m_ec and "default_enabled" not in m_ec.group(1):
            found_bugs.add(("enable_card_ignores_default_enabled", "config/zenith/settings/components.luau", "C.enable_card"))

        reg_src = self.settings_clean[SETTINGS_DIR / "registry.luau"]
        if re.search(r'enabled_badge\("bar\." \.\. def\.id \.\. "\.enabled",\s*true\)', reg_src):
            found_bugs.add(("registry_badge_ignores_default_enabled", "config/zenith/settings/registry.luau", "Registry.widgets"))

        init_src = self.settings_clean[SETTINGS_DIR / "init.luau"]
        m_hs = re.search(r"local HYPR_SUBITEMS[^=]*=\s*\{([\s\S]+?)\n\}", init_src)
        if m_hs and '"regras"' not in m_hs.group(1):
            found_bugs.add(("hypr_subitems_missing_regras", "config/zenith/settings/init.luau", "HYPR_SUBITEMS"))

        clip_src = self.settings_clean[SETTINGS_DIR / "pages" / "clipboard.luau"]
        if 'Store.reset("overlays.clipboard")' not in clip_src:
            found_bugs.add(("clipboard_reset_misses_overlays_prefix", "config/zenith/settings/pages/clipboard.luau", "btn_clipboard_reset"))

        deg_src = self.settings_clean[SETTINGS_DIR / "pages" / "degraded.luau"]
        if 'Store.reset("system.degraded")' not in deg_src:
            found_bugs.add(("degraded_reset_misses_system_prefix", "config/zenith/settings/pages/degraded.luau", "btn_degraded_reset"))

        sys_src = self.settings_clean[SETTINGS_DIR / "pages" / "system.luau"]
        if 'get_input_text("input_profile_import_path")' not in sys_src:
            found_bugs.add(("system_import_button_ignores_live_input", "config/zenith/settings/pages/system.luau", "btn_profile_import"))

        unexpected = found_bugs - PENDING_SETTINGS_BUGS
        self.assertEqual(unexpected, set(), f"Unexpected consumer/registry bugs: {sorted(unexpected)}")

    def test_axis6_fixes_outside_settings_applied(self):
        """Verify surgical fixes applied in bar/weather, overlays/Toast, overlays/Utility, and config.json."""
        # 1. bar/weather.luau respects click_action == "none"
        weather_bar = (ZENITH_DIR / "bar" / "weather.luau").read_text(encoding="utf-8")
        self.assertIn('if click_action == "none"', weather_bar)

        # 2. overlays/Toast.luau urgent timeout default unified to 10000
        toast = (ZENITH_DIR / "overlays" / "Toast.luau").read_text(encoding="utf-8")
        self.assertIn('Store.get("notifications.toast_urgent_timeout_ms", 10000)', toast)

        # 3. overlays/Utility.luau full parity with settings/pages/utility.luau
        utility = (ZENITH_DIR / "overlays" / "Utility.luau").read_text(encoding="utf-8")
        self.assertIn('Store.get("bar.recorder.fps", 0)', utility)
        self.assertIn('"webm"', utility)
        self.assertIn('"spa"', utility)
        self.assertIn('"yandex"', utility)
        self.assertIn('Store.get("overlays.utility.records_dir"', utility)
        self.assertIn("hyprpicker -a -f", utility)
        self.assertIn("if rec_fps == 0 then 30 elseif rec_fps == 30 then 60 else 0", utility)

        # 4. config.json has system & wallpaper root sections and new static keys
        self.assertIn("system", self.config)
        self.assertIn("wallpaper", self.config)
        self.assertEqual(self.config["system"].get("degraded"), False)
        self.assertEqual(self.config["wallpaper"].get("scheme_type"), "scheme-vibrant")
        self.assertEqual(self.config["services"].get("pomodoro"), {"break_duration_min": 5, "work_duration_min": 25})
        self.assertEqual(self.config["bar"]["weather"].get("click_action"), "popup:toggle:Weather")
        for runtime_key in ("running", "is_break", "remaining", "duration", "session", "started_at", "target_end_at"):
            self.assertNotIn(runtime_key, self.config["services"]["pomodoro"])


if __name__ == "__main__":
    unittest.main()
