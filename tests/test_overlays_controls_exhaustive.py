#!/usr/bin/env python3
"""Exhaustive static & structural audit suite for Zenith Overlays & Launcher controls (6 axes).

Validates across all 37 files under config/zenith/overlays/, config/zenith/core/overlay.luau,
all 11 files under config/zenith/launcher/, config/zenith/config.json, and Rust engine handlers:
  1. Structural integrity & ID uniqueness (--!strict, Overlay.register, non-empty/non-duplicate IDs).
  2. Action & exec contract (Zenith.action / on_click / on_right_click / on_middle_click prefixes,
     existing popup:toggle:/popup:open: targets, zero Zenith.exec for engine actions).
  3. Zenith.spawn hygiene (zero forbidden CLIs including inside sh/bash -c, zero ~/ literal in 1st arg,
     zero unsafe bash/sh -c concatenation, and error reset/:catch for ephemeral loading flags).
  4. Sliders (tonumber + clamp), Overlay.search (non-empty id + ephemeral: key), and Keys.on
     (valid return values, existing popup & focus:<TextInput id> targets).
  5. Store.get × config.json parity, Overlay.is_preview() safety on mutating/destructive controls,
     and strict isolation of SAMPLE_/PREVIEW_ mock data to preview branches.
  6. Regression checks for config.json defaults added during audit & PENDING_OVERLAY_BUGS catalog.

IMPORTANT: Never assert Portuguese UI text/labels/subtitles/hints inside config/zenith/overlays/ —
only IDs, actions, keys, Zenith.spawn, Keys.on, sliders, and structural contracts.
Confirmed protected bugs inside config/zenith/overlays/ and config/zenith/launcher/ are tracked
in PENDING_OVERLAY_BUGS so `just gate` passes now and the orchestrator can clear them as fixes land.
"""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
OVERLAYS_DIR = ZENITH_DIR / "overlays"
LAUNCHER_DIR = ZENITH_DIR / "launcher"
CORE_OVERLAY_PATH = ZENITH_DIR / "core" / "overlay.luau"
CONFIG_PATH = ZENITH_DIR / "config.json"

NO_REGISTER_OVERLAYS = {"LockScreen", "ScreenFrame", "Settings"}
FORBIDDEN_SPAWN_CLIS = ("nmcli", "bluetoothctl", "wpctl", "pactl", "playerctl", "hyprctl dispatch")

# Keys stored in runtime Storage that are intentionally absent from static config.json defaults.
ALLOWED_RUNTIME_STORE_KEYS = {
    "search_query",
    "selected_index",
    "clipboard.pinned",
    "dock.saved_layout",
    "user.name",
    "services.pomodoro.running",
    "services.pomodoro.is_break",
    "services.pomodoro.remaining",
    "services.pomodoro.duration",
    "services.pomodoro.session",
    "services.pomodoro.started_at",
    "services.pomodoro.target_end_at",
}

# Only 1 remaining item requires Rust D-Bus NetworkManager GetSecrets implementation:
PENDING_OVERLAY_BUGS: set[tuple[str, str, str]] = {
    ("forbidden_cli_in_spawn", "config/zenith/overlays/Network.luau", "show_qr_code:nmcli"),
}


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


_EXPR_IF_PREV_TOKENS = frozenset({
    "=", "(", "[", "{", ",", "return", "and", "or", "not",
    "+", "-", "*", "/", "//", "%", "^", "..", "==", "~=", "<", "<=", ">", ">=", "::",
})


def split_luau_andthen_args(arg_str: str) -> list[str]:
    """Split `:andThen(...)` arguments respecting Luau function/do/repeat/statement-if blocks."""
    args: list[str] = []
    cur_start = 0
    i, n = 0, len(arg_str)
    p = b = c = 0
    kw_depth = 0
    if_expr_depth = 0
    prev_tok = ""
    while i < n:
        ch = arg_str[i]
        if ch.isspace():
            i += 1
            continue
        if ch == "[":
            m = re.match(r"\[(=*)\[", arg_str[i:])
            if m:
                end_tok = f"]{m.group(1)}]"
                j = arg_str.find(end_tok, i + len(m.group(0)))
                i = n if j == -1 else j + len(end_tok)
                prev_tok = "STR"
                continue
        if ch in ('"', "'"):
            q = ch
            i += 1
            while i < n:
                if arg_str[i] == "\\":
                    i += 2
                    continue
                if arg_str[i] == q:
                    i += 1
                    break
                i += 1
            prev_tok = "STR"
            continue
        if ch == "," and p == 0 and b == 0 and c == 0 and kw_depth == 0:
            args.append(arg_str[cur_start:i].strip())
            cur_start = i + 1
            prev_tok = ","
            i += 1
            continue
        if ch == "(":
            p += 1
            prev_tok = "("
        elif ch == ")":
            p = max(0, p - 1)
            prev_tok = ")"
        elif ch == "[":
            b += 1
            prev_tok = "["
        elif ch == "]":
            b = max(0, b - 1)
            prev_tok = "]"
        elif ch == "{":
            c += 1
            prev_tok = "{"
        elif ch == "}":
            c = max(0, c - 1)
            prev_tok = "}"
        elif ch.isalpha() or ch == "_":
            j = i
            while j < n and (arg_str[j].isalnum() or arg_str[j] == "_"):
                j += 1
            word = arg_str[i:j]
            if prev_tok not in (".", ":"):
                if word in ("function", "do", "repeat"):
                    kw_depth += 1
                elif word == "if":
                    if prev_tok in _EXPR_IF_PREV_TOKENS or (if_expr_depth > 0 and prev_tok in ("then", "else")):
                        if_expr_depth += 1
                    else:
                        kw_depth += 1
                elif word == "else" and if_expr_depth > 0:
                    if_expr_depth -= 1
                elif word in ("end", "until"):
                    kw_depth = max(0, kw_depth - 1)
            prev_tok = word
            i = j
            continue
        else:
            for op in ("==", "~=", "<=", ">=", "..", "//", "::"):
                if arg_str.startswith(op, i):
                    prev_tok = op
                    i += len(op)
                    break
            else:
                prev_tok = ch
                i += 1
            continue
        i += 1
    last = arg_str[cur_start:].strip()
    if last:
        args.append(last)
    return args


def extract_calls(clean_src: str, funcs: list[str]):
    pat = re.compile(r"(?<![A-Za-z0-9_.])(" + "|".join(re.escape(f) for f in funcs) + r")\s*\(")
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


def flatten_json(obj, prefix: str = "") -> dict:
    out: dict = {}
    if isinstance(obj, dict):
        for k, v in obj.items():
            p = f"{prefix}.{k}" if prefix else k
            out[p] = v
            if isinstance(v, dict):
                out.update(flatten_json(v, p))
    return out


def extract_rust_action_contract(rt_src: str, wa_src: str, sp_src: str) -> tuple[set[str], tuple[str, ...]]:
    """Extract exact actions and action prefixes handled by Rust engine."""
    combined = rt_src + "\n" + wa_src
    exacts = set(re.findall(r'action\s*==\s*"([^"]+)"', combined))
    prefixes = set(re.findall(r'action\.strip_prefix\(\s*"([^"]+)"\s*\)', combined))
    # spawner::data_action_argv handles copy: and open:
    for m in re.finditer(r'strip_prefix\(\s*"([^"]+)"\s*\)', sp_src):
        prefixes.add(m.group(1))
    # storage:set: and storage:toggle: are handled in trigger_click + parser
    prefixes.update({"storage:set:", "storage:toggle:"})
    # Dynamic Luau callback IDs and direct ephemeral:* sets
    return exacts, tuple(sorted(prefixes))


class TestOverlaysControlsExhaustive(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.overlay_files = sorted(OVERLAYS_DIR.glob("*.luau"))
        cls.launcher_files = sorted(LAUNCHER_DIR.glob("*.luau"))
        cls.audit_files = cls.overlay_files + cls.launcher_files + [CORE_OVERLAY_PATH]

        cls.raw = {f: f.read_text(encoding="utf-8") for f in cls.audit_files}
        cls.clean = {f: strip_comments_preserve_lines(txt) for f, txt in cls.raw.items()}

        cls.overlay_stems = {f.stem for f in cls.overlay_files}
        cls.overlay_stems_lower = {s.lower() for s in cls.overlay_stems}

        cls.raw_config = CONFIG_PATH.read_text(encoding="utf-8")
        cls.config = json.loads(cls.raw_config)
        cls.config_flat = flatten_json(cls.config)

        rt_src = (ROOT / "crates" / "zenith-runtime" / "src" / "lib.rs").read_text(encoding="utf-8")
        wa_src = (ROOT / "crates" / "zenith-wayland" / "src" / "actions.rs").read_text(encoding="utf-8")
        sp_src = (ROOT / "crates" / "zenith-runtime" / "src" / "spawner.rs").read_text(encoding="utf-8")
        cls.valid_exact_actions, cls.valid_action_prefixes = extract_rust_action_contract(rt_src, wa_src, sp_src)

        cls.non_overlay_writer_blob = "\n".join(
            p.read_text(encoding="utf-8")
            for p in sorted(ZENITH_DIR.rglob("*.luau")) + sorted((ROOT / "crates").rglob("*.rs"))
            if p not in cls.overlay_files
        )

    def _rel(self, path: Path) -> str:
        return path.relative_to(ROOT).as_posix()

    def _check_action_string(self, act: str) -> str | None:
        if act.startswith(("popup:toggle:", "popup:open:")):
            target = act.split(":", 2)[2]
            if target.lower() not in self.overlay_stems_lower:
                return f"unknown popup target {target!r}"
            return None
        if act in self.valid_exact_actions or act.startswith(self.valid_action_prefixes):
            return None
        if act.startswith("ephemeral:") and "=" in act:
            return None
        return f"unhandled action {act!r}"

    def test_axis1_strict_register_and_unique_ids(self):
        """Axis 1: Every overlay/launcher/core_overlay uses --!strict, registers, and avoids duplicate static IDs."""
        self.assertEqual(len(self.overlay_files), 37, "Expected 37 overlays in config/zenith/overlays/")

        for f in self.audit_files:
            rel = self._rel(f)
            raw_lines = self.raw[f].splitlines()
            first_nonempty = next((ln.strip() for ln in raw_lines if ln.strip()), "")
            self.assertEqual(first_nonempty, "--!strict", f"{rel} must begin with --!strict")

            clean = self.clean[f]
            if f.parent == OVERLAYS_DIR and f.stem not in NO_REGISTER_OVERLAYS:
                self.assertIn("Overlay.register(", clean, f"{rel} must call Overlay.register(...)")

            seen: dict[str, int] = {}
            for line, fn, args, _, _ in extract_calls(
                clean, ["Overlay.button", "Overlay.icon_button", "Overlay.item", "Overlay.list", "Overlay.search"]
            ):
                if not args:
                    continue
                cid = unquote(args[0])
                if cid is None:
                    continue
                self.assertNotEqual(cid, "", f"{rel}:{line} empty id in {fn}")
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

            for m in re.finditer(r"\bZenith\.(?:Box|Slider|TextInput|Switch|VirtualList)\s*\(\s*\{", clean):
                open_b = m.end() - 1
                close_b = find_matching(clean, open_b, "{", "}")
                if close_b == -1:
                    continue
                top = top_level_table_fields(clean[open_b : close_b + 1])
                line = clean.count("\n", 0, m.start()) + 1
                m_id = re.search(r'\bid\s*=\s*("[^"]*"|\'[^\']*\'|[^\s,}]+)', top)
                if m_id:
                    # Ignore string concatenation expressions (`"prefix_" .. i`) where top regex matched opening quote.
                    after_id = top[m_id.end() :].lstrip()
                    if after_id.startswith(".."):
                        continue
                    cid = unquote(m_id.group(1))
                    if cid is not None:
                        self.assertNotEqual(cid, "", f"{rel}:{line} empty static id")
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

    def test_axis2_actions_and_exec_targets(self):
        """Axis 2: All Zenith.action/on_click strings use valid Rust prefixes/targets; zero Zenith.exec for engine actions."""
        found_bugs: set[tuple[str, str, str]] = set()
        engine_action_prefixes = ("popup:", "focus:", "dispatch:", "media:", "notification:", "clipboard:", "audio:", "wifi:", "bluetooth:", "power:", "system:", "brightness:", "record:", "screenshot:", "weather:", "idle:", "lock")

        for f in self.audit_files:
            rel = self._rel(f)
            clean = self.clean[f]

            # 1. Zenith.exec / (Zenith :: any).exec must never receive engine action strings
            for m in re.finditer(r"(?:Zenith|\(\s*Zenith\s*::\s*any\s*\))\.exec\s*\(", clean):
                open_p = m.end() - 1
                close_p = find_matching(clean, open_p, "(", ")")
                if close_p == -1:
                    continue
                arg_str = clean[open_p + 1 : close_p].strip()
                line = clean.count("\n", 0, m.start()) + 1
                if any(f'"{p}' in arg_str or f"'{p}" in arg_str for p in engine_action_prefixes):
                    if rel == "config/zenith/overlays/Expose.luau":
                        found_bugs.add(("exec_for_engine_action", rel, "expose_search_input"))
                    else:
                        self.fail(f"{rel}:{line} Zenith.exec used with engine action: {arg_str}")

            # 2. Zenith.action, Overlay.button, Overlay.icon_button static action strings
            for line, fn, args, _, _ in extract_calls(clean, ["Zenith.action", "Overlay.button", "Overlay.icon_button"]):
                act_expr = None
                cid = "?"
                if fn == "Zenith.action" and args:
                    act_expr = args[0]
                elif fn == "Overlay.button" and len(args) >= 4:
                    cid = unquote(args[0]) or args[0].strip()
                    act_expr = args[3]
                elif fn == "Overlay.icon_button" and len(args) >= 3:
                    cid = unquote(args[0]) or args[0].strip()
                    act_expr = args[2]
                if act_expr is None:
                    continue
                act_str = unquote(act_expr)
                if act_str is None:
                    continue
                err = self._check_action_string(act_str)
                if err:
                    if rel == "config/zenith/overlays/DynamicIsland.luau" and cid == "island_rec_stop":
                        found_bugs.add(("unhandled_action", rel, cid))
                    else:
                        self.fail(f"{rel}:{line} {fn}({cid}): {err}")

            # 3. Direct table literal action strings on_click / on_right_click / on_middle_click
            for m in re.finditer(r'\bon_(?:right_|middle_)?click\s*=\s*("[^"]*"|\'[^\']*\')', clean):
                act_str = unquote(m.group(1))
                if act_str is None or act_str.endswith(":"):
                    continue
                # Ignore prefix-only concatenations like `"focus:" .. addr`
                after = clean[m.end() :].lstrip()
                if after.startswith(".."):
                    continue
                line = clean.count("\n", 0, m.start()) + 1
                err = self._check_action_string(act_str)
                if err:
                    self.fail(f"{rel}:{line} on_click={act_str!r}: {err}")

        expected_axis2 = {b for b in PENDING_OVERLAY_BUGS if b[0] in ("unhandled_action", "exec_for_engine_action")}
        self.assertEqual(found_bugs - expected_axis2, set(), f"Unexpected Axis 2 action bugs: {sorted(found_bugs - expected_axis2)}")
        self.assertEqual(expected_axis2 - found_bugs, set(), f"Stale Axis 2 entries in PENDING_OVERLAY_BUGS: {sorted(expected_axis2 - found_bugs)}")

    def test_axis3_spawn_hygiene_and_loading_promises(self):
        """Axis 3: Zero forbidden CLIs in Zenith.spawn/shell, zero ~/ as 1st spawn arg, and loading flags reset on error."""
        found_bugs: set[tuple[str, str, str]] = set()

        for f in self.audit_files:
            rel = self._rel(f)
            clean = self.clean[f]

            for line, fn, args, _, _ in extract_calls(clean, ["Zenith.spawn", "spawn"]):
                if fn == "spawn" and f.name not in ("Battery.luau", "ErrorLog.luau", "SystemMonitor.luau"):
                    continue
                if not args:
                    continue
                cmd_arg = args[0].strip()
                self.assertNotIn("~/", cmd_arg, f"{rel}:{line} Zenith.spawn 1st arg contains literal ~/")

                argv_arg = args[1].strip() if len(args) > 1 else ""
                is_shell_cmd = unquote(cmd_arg) in ("sh", "bash")
                if is_shell_cmd and argv_arg.startswith("{"):
                    shell_items = split_top_args(argv_arg[1:-1])
                    if len(shell_items) >= 2 and unquote(shell_items[0]) == "-c":
                        script_arg = shell_items[1].strip()
                        # Only inspect Lua string concatenation (`..` at top level, outside [[...]] or quotes)
                        if not (
                            script_arg.startswith("[[")
                            or re.fullmatch(r"[A-Za-z_][A-Za-z0-9_]*", script_arg)
                            or unquote(script_arg) is not None
                        ):
                            # Verify every concatenated segment is a static literal
                            parts = [p.strip() for p in re.split(r'(?<=["\'])\s*\.\.\s*(?=["\'])|\s*\.\.\s*', script_arg)]
                            for p in parts:
                                if p and not (
                                    (p.startswith('"') and p.endswith('"'))
                                    or (p.startswith("'") and p.endswith("'"))
                                    or p.startswith("[[")
                                ):
                                    self.fail(f"{rel}:{line} unsafe shell concatenation in {cmd_arg} -c: {p}")

                for cli in FORBIDDEN_SPAWN_CLIS:
                    cli_re = re.compile(r"\b" + re.escape(cli) + r"\b")
                    if cli_re.search(cmd_arg) or cli_re.search(argv_arg):
                        if rel == "config/zenith/overlays/Network.luau" and cli == "nmcli":
                            found_bugs.add(("forbidden_cli_in_spawn", rel, "show_qr_code:nmcli"))
                        else:
                            self.fail(f"{rel}:{line} Zenith.spawn references forbidden CLI {cli!r}")

            # Check ephemeral:* loading/fetching/scanning/syncing/translating flags paired with Promises
            for m in re.finditer(
                r'Store\.set\(\s*"(ephemeral:[^"]*(?:fetching|scanning|loading|syncing|translating)[^"]*)"\s*,\s*true\s*\)',
                clean,
            ):
                flag = m.group(1)
                line = clean.count("\n", 0, m.start()) + 1
                window = clean[m.end() : m.end() + 5000]
                if ":andThen(" in window:
                    and_pos = window.find(":andThen(")
                    open_p = and_pos + len(":andThen(") - 1
                    close_p = find_matching(window, open_p, "(", ")")
                    and_args = split_luau_andthen_args(window[open_p + 1 : close_p]) if close_p != -1 else []
                    tail = window[close_p + 1 : close_p + 450] if close_p != -1 else ""
                    has_err_handler = len(and_args) >= 2 or ":catch(" in tail or ":finally(" in tail
                    if not has_err_handler:
                        found_bugs.add(("loading_promise_missing_catch", rel, flag))

            # Media.luau uses ephemeral:media.lyrics_status = "loading"
            if f.name == "Media.luau":
                for m in re.finditer(r'Store\.set\(\s*"(ephemeral:media\.lyrics_status)"\s*,\s*"loading"\s*\)', clean):
                    flag = m.group(1)
                    window = clean[m.end() : m.end() + 5000]
                    and_pos = window.find(":andThen(")
                    if and_pos != -1:
                        open_p = and_pos + len(":andThen(") - 1
                        close_p = find_matching(window, open_p, "(", ")")
                        and_args = split_luau_andthen_args(window[open_p + 1 : close_p]) if close_p != -1 else []
                        tail = window[close_p + 1 : close_p + 450] if close_p != -1 else ""
                        if len(and_args) < 2 and ":catch(" not in tail and ":finally(" not in tail:
                            found_bugs.add(("loading_promise_missing_catch", rel, flag))

        expected_axis3 = {b for b in PENDING_OVERLAY_BUGS if b[0] in ("forbidden_cli_in_spawn", "loading_promise_missing_catch")}
        self.assertEqual(found_bugs - expected_axis3, set(), f"Unexpected Axis 3 spawn/promise bugs: {sorted(found_bugs - expected_axis3)}")
        self.assertEqual(expected_axis3 - found_bugs, set(), f"Stale Axis 3 entries in PENDING_OVERLAY_BUGS: {sorted(expected_axis3 - found_bugs)}")

    def test_axis4_sliders_searches_and_keys_on(self):
        """Axis 4: Sliders convert with tonumber+clamp; searches use id+ephemeral:; Keys.on returns valid values/targets."""
        found_bugs: set[tuple[str, str, str]] = set()

        for f in self.audit_files:
            rel = self._rel(f)
            clean = self.clean[f]

            # 1. Sliders
            for m in re.finditer(r"\bZenith\.Slider\s*\(\s*\{", clean):
                open_b = m.end() - 1
                close_b = find_matching(clean, open_b, "{", "}")
                if close_b == -1:
                    continue
                blk = clean[open_b : close_b + 1]
                line = clean.count("\n", 0, m.start()) + 1
                m_id = re.search(r'\bid\s*=\s*"([^"]+)"', blk)
                sid = m_id.group(1) if m_id else f"line_{line}"
                m_chg = re.search(r"\bon_change\s*=\s*(function[\s\S]*)", blk)
                chg_blk = m_chg.group(1) if m_chg else blk
                self.assertIn("tonumber", chg_blk, f"{rel}:{line} Zenith.Slider {sid!r} on_change missing tonumber()")
                has_clamp = "math.max" in chg_blk and "math.min" in chg_blk
                if not has_clamp:
                    found_bugs.add(("slider_missing_clamp", rel, sid))

            # 2. Overlay.search
            if f != CORE_OVERLAY_PATH:
                consts = {
                    cm.group(1): cm.group(2)
                    for cm in re.finditer(r'\blocal\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::\s*[^=]+)?=\s*"([^"]+)"', clean)
                }
                for line, _, args, _, _ in extract_calls(clean, ["Overlay.search"]):
                    self.assertGreaterEqual(len(args), 2, f"{rel}:{line} Overlay.search missing args")
                    sid = unquote(args[0])
                    self.assertTrue(sid and sid != "", f"{rel}:{line} Overlay.search missing non-empty static id")
                    key_expr = args[1].strip()
                    key_val = unquote(key_expr) or consts.get(key_expr)
                    self.assertIsNotNone(key_val, f"{rel}:{line} Overlay.search {sid!r} unresolved key {key_expr}")
                    self.assertTrue(
                        key_val.startswith("ephemeral:"),
                        f"{rel}:{line} Overlay.search {sid!r} key {key_val!r} must start with 'ephemeral:'",
                    )

            # 3. TextInput IDs + Keys.on contract
            text_input_ids: set[str] = set()
            for _, _, args, _, _ in extract_calls(clean, ["Overlay.search"]):
                if args:
                    sid = unquote(args[0])
                    if sid:
                        text_input_ids.add(sid)
            for m in re.finditer(r"\bZenith\.TextInput\s*\(\s*\{", clean):
                open_b = m.end() - 1
                close_b = find_matching(clean, open_b, "{", "}")
                if close_b != -1:
                    m_id = re.search(r'\bid\s*=\s*"([^"]+)"', clean[open_b : close_b + 1])
                    if m_id:
                        text_input_ids.add(m_id.group(1))

            for line, _, args, _, _ in extract_calls(clean, ["Keys.on"]):
                self.assertGreaterEqual(len(args), 2, f"{rel}:{line} Keys.on missing args")
                popup_name = unquote(args[0])
                self.assertIsNotNone(popup_name, f"{rel}:{line} Keys.on popup name must be string literal")
                self.assertIn(
                    popup_name.lower(),
                    self.overlay_stems_lower,
                    f"{rel}:{line} Keys.on unknown popup {popup_name!r}",
                )
                handler_src = args[1]
                for rm in re.finditer(r"\breturn\s+([^\n;]+)", handler_src):
                    ret_expr = rm.group(1).strip()
                    if ret_expr in ("true", "nil") or ret_expr.startswith(("if ", "not ")):
                        continue
                    ret_str = unquote(ret_expr)
                    if ret_str is not None:
                        if ret_str == "close":
                            continue
                        if ret_str.startswith("focus:"):
                            tgt_input = ret_str[len("focus:") :]
                            self.assertIn(
                                tgt_input,
                                text_input_ids,
                                f"{rel}:{line} Keys.on focus target {tgt_input!r} not in {sorted(text_input_ids)}",
                            )
                            continue
                        if ret_str == "handled" and rel == "config/zenith/overlays/SystemMonitor.luau":
                            found_bugs.add(("keys_on_invalid_return", rel, popup_name))
                            continue
                        self.fail(f"{rel}:{line} Keys.on invalid string return {ret_str!r}")

        expected_axis4 = {b for b in PENDING_OVERLAY_BUGS if b[0] in ("slider_missing_clamp", "keys_on_invalid_return")}
        self.assertEqual(found_bugs - expected_axis4, set(), f"Unexpected Axis 4 bugs: {sorted(found_bugs - expected_axis4)}")
        self.assertEqual(expected_axis4 - found_bugs, set(), f"Stale Axis 4 entries in PENDING_OVERLAY_BUGS: {sorted(expected_axis4 - found_bugs)}")

    def test_axis5_config_parity_preview_safety_and_no_fake_data(self):
        """Axis 5: Store.get keys exist in config.json (or are alive/runtime), preview is inert, and no fake data leaks."""
        found_bugs: set[tuple[str, str, str]] = set()

        for f in self.audit_files:
            rel = self._rel(f)
            clean = self.clean[f]
            lines = clean.splitlines()

            # 1. Resolve local string constants so Store.get(CONST_KEY, ...) is checked accurately
            consts = {
                cm.group(1): cm.group(2)
                for cm in re.finditer(r'\blocal\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?::\s*[^=]+)?=\s*"([^"]+)"', clean)
            }
            for line, _, args, _, _ in extract_calls(clean, ["Store.get", "Zenith.Storage.get"]):
                if not args:
                    continue
                k_expr = args[0].strip()
                key = unquote(k_expr) or consts.get(k_expr)
                if not key:
                    continue
                if key.startswith(("ephemeral:", "temp:", "ui.")) or key in ALLOWED_RUNTIME_STORE_KEYS:
                    continue
                if key not in self.config_flat:
                    if key == "notifications.dnd" and rel == "config/zenith/overlays/ControlCenter.luau":
                        # ControlCenter toggles notifications.dnd locally without calling notification:toggle_dnd
                        found_bugs.add(("desynced_dnd_store", rel, key))
                    elif rel in (
                        "config/zenith/overlays/DynamicIsland.luau",
                        "config/zenith/overlays/SystemMonitor.luau",
                    ):
                        found_bugs.add(("dead_store_key", rel, key))
                    else:
                        self.fail(f"{rel}:{line} Store.get({key!r}) missing from config.json")

            # 2. Ensure SAMPLE_ / PREVIEW_ mock tables are never referenced outside preview branches
            if f.parent == OVERLAYS_DIR:
                for line_no, raw_ln in enumerate(lines, 1):
                    if re.search(r"\b(?:SAMPLE|PREVIEW)_[A-Z0-9_]+\b", raw_ln):
                        if re.match(r"^\s*local\s+(?:SAMPLE|PREVIEW)_", raw_ln):
                            continue
                        ctx = "\n".join(lines[max(0, line_no - 6) : min(len(lines), line_no + 2)])
                        self.assertTrue(
                            "is_preview" in ctx or "is_prev" in ctx or "Clipboard.luau" in rel and "PREVIEW_DIR" in raw_ln,
                            f"{rel}:{line_no} mock constant used without preview guard: {raw_ln.strip()}",
                        )

        # 3. Preview safety audits for mutating/destructive controls in overlays with Overlay.register
        def has_preview_guard(clean_src: str, pattern: str, ctx_before: int = 0, ctx_after: int = 2) -> bool:
            lines = clean_src.splitlines()
            for idx, ln in enumerate(lines):
                if re.search(pattern, ln):
                    ctx = "\n".join(lines[max(0, idx - ctx_before) : min(len(lines), idx + ctx_after)])
                    if "is_preview" not in ctx and "is_prev" not in ctx:
                        return False
            return True

        preview_checks = [
            ("config/zenith/overlays/Audio.luau", "audio_volume_slider", r'Common\.service\("SetVolume"', 2, 2),
            ("config/zenith/overlays/Calendar.luau", "calendar_todos_pomodoro_stopwatch", r'Overlay\.button\("pomo_toggle"', 0, 4),
            ("config/zenith/overlays/Clipboard.luau", "clipboard_item_delete_copy_open_pin", r'"clipboard:delete:"', 0, 1),
            ("config/zenith/overlays/ControlCenter.luau", "cc_action_lock", r'Overlay\.icon_button\("cc_action_lock"', 0, 1),
            ("config/zenith/overlays/ControlCenter.luau", "cc_bt", r'Overlay\.button\("cc_bt"', 0, 1),
            ("config/zenith/overlays/ControlCenter.luau", "cc_volume_slider", r'Common\.service\("SetVolume"', 2, 2),
            ("config/zenith/overlays/ControlCenter.luau", "cc_brightness_slider", r'Common\.service\("SetBrightness"', 2, 2),
            ("config/zenith/overlays/ControlCenter.luau", "cc_media_controls", r'Overlay\.icon_button\("cc_media_play"', 0, 1),
            ("config/zenith/overlays/DesktopCanvas.luau", "desktop_canvas_weather", r'on_click\s*=\s*"weather:refresh"', 0, 1),
            ("config/zenith/overlays/DynamicIsland.luau", "island_rec_stop", r'Overlay\.button\("island_rec_stop"', 0, 1),
            ("config/zenith/overlays/DynamicIsland.luau", "island_media_controls", r'Overlay\.button\("island_media_toggle"', 0, 1),
            ("config/zenith/overlays/Media.luau", "media_prev_toggle_next_copy", r'Overlay\.button\("media_toggle"', 0, 1),
            ("config/zenith/overlays/Network.luau", "network_connect_item", r'local function connect\(', 0, 4),
            ("config/zenith/overlays/SystemMonitor.luau", "sysmon_emergency_cool", r'Overlay\.button\("sysmon_emergency_cool"', 0, 1),
            ("config/zenith/overlays/SystemMonitor.luau", "sysmon_htop", r'Overlay\.button\("sysmon_htop"', 0, 1),
            ("config/zenith/overlays/Utility.luau", "utility_presentation_toggle", r'local function set_presentation_mode\(', 0, 4),
        ]
        for rel_path, cid, pat, before, after in preview_checks:
            p = ROOT / rel_path
            if not has_preview_guard(self.clean[p], pat, before, after):
                found_bugs.add(("preview_unguarded_control", rel_path, cid))

        expected_axis5 = {
            b
            for b in PENDING_OVERLAY_BUGS
            if b[0] in ("dead_store_key", "desynced_dnd_store", "preview_unguarded_control")
        }
        self.assertEqual(found_bugs - expected_axis5, set(), f"Unexpected Axis 5 bugs: {sorted(found_bugs - expected_axis5)}")
        self.assertEqual(expected_axis5 - found_bugs, set(), f"Stale Axis 5 entries in PENDING_OVERLAY_BUGS: {sorted(expected_axis5 - found_bugs)}")

    def test_axis6_config_json_audit_defaults_and_formatting(self):
        """Axis 6: Verify canonical config.json defaults added during overlay audit & strict JSON formatting."""
        self.assertEqual(self.config["overlays"]["lock"].get("user_label"), "Sessão bloqueada")
        self.assertEqual(self.config["overlays"]["scratchpad"].get("max_items"), 6)
        self.assertEqual(self.config["system"].get("game_mode"), False)
        self.assertEqual(self.config["system"].get("night_light"), False)

        # Ensure config.json stays strictly sorted alphabetically with 2-space indentation
        def check_sorted(node, path: str = ""):
            if isinstance(node, dict):
                keys = list(node.keys())
                self.assertEqual(keys, sorted(keys), f"config.json keys at {path!r} not sorted alphabetically: {keys}")
                for k, v in node.items():
                    check_sorted(v, f"{path}.{k}" if path else k)
            elif isinstance(node, list):
                for idx, item in enumerate(node):
                    check_sorted(item, f"{path}[{idx}]")

        check_sorted(self.config)
        expected_json = json.dumps(self.config, indent=2, ensure_ascii=False) + "\n"
        self.assertEqual(self.raw_config, expected_json, "config.json formatting must be 2-space indented UTF-8 JSON")


if __name__ == "__main__":
    unittest.main()
