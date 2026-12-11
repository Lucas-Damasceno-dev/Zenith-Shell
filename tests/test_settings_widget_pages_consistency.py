#!/usr/bin/env python3
"""Anti-regression consistency tests for Zenith Settings widget pages.

Enforces across all widget pages in config/zenith/settings/pages/*.luau
(excluding general/non-widget pages):
  1. Every Store.reset(...) in a button/page must be inside C.confirm_button(...).
  2. Every multi-prefix reset (>= 2 Store.reset(...) calls in the same button/block)
     must wrap all of its Store.reset(...) calls inside Store.batch(label, fn).
  3. No C.grid(..., 2) left with fewer than 2 items after cleanup.
  4. No redundant C.button calling Zenith.action("popup:toggle:<Overlay>") when the
     page already declares C.overlay_preview(..., "<Overlay>") (zero exceptions).
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PAGES_DIR = ROOT / "config" / "zenith" / "settings" / "pages"

GENERAL_OR_EXCLUDED_PAGES = frozenset(
    {
        "appearance",
        "bar",
        "bubbles",
        "custom",
        "desktop",
        "dock",
        "dynamic_island",
        "home",
        "hyprland",
        "launcher",
        "overlays",
        "panels",
        "shortcuts",
        "system",
        "tools",
        "wallpaper",
        "workspaces",
    }
)

EXPECTED_WIDGET_PAGES = frozenset(
    {
        "app_launcher",
        "battery",
        "bluetooth",
        "brightness",
        "caffeine",
        "clipboard",
        "clock",
        "control_center",
        "degraded",
        "disk",
        "kdeconnect",
        "keyboard",
        "media",
        "network",
        "notifications",
        "overview",
        "pomodoro",
        "power",
        "privacy",
        "recorder",
        "taskbar",
        "telemetry",
        "tray",
        "usb",
        "utility",
        "volume",
        "weather",
        "window",
    }
)

# Zero exceptions allowed: C.overlay_preview is the canonical live control for each page's overlay.
QS_PARITY_ALLOWED_OVERLAY_BUTTONS: dict[tuple[str, str], str] = {}


def strip_luau_comments(src: str) -> str:
    """Strip Luau comments while keeping string literals and line count intact."""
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
    """Find matching closing delimiter ignoring Luau strings."""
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
    """Split top-level comma-separated Luau arguments/table entries."""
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


def extract_calls(clean_src: str, funcs: tuple[str, ...]) -> list[tuple[int, str, list[str], int, int]]:
    """Return (line, func_name, top_args, open_paren_pos, close_paren_pos) for calls."""
    pat = re.compile(r"(?<![A-Za-z0-9_.])(" + "|".join(re.escape(f) for f in funcs) + r")\s*\(")
    out: list[tuple[int, str, list[str], int, int]] = []
    for m in pat.finditer(clean_src):
        prefix = clean_src[max(0, m.start() - 12) : m.start()]
        if re.search(r"\bfunction\s+$", prefix):
            continue
        open_p = m.end() - 1
        close_p = find_matching(clean_src, open_p, "(", ")")
        if close_p == -1:
            continue
        args = split_top_args(clean_src[open_p + 1 : close_p])
        line = clean_src.count("\n", 0, m.start()) + 1
        out.append((line, m.group(1), args, open_p, close_p))
    return out


def validate_widget_page_source(page_name: str, src: str) -> list[str]:
    """Return a list of violation descriptions for a single widget page source."""
    errors: list[str] = []
    clean = strip_luau_comments(src)

    confirm_spans: list[tuple[int, int]] = []
    for line, fn, args, open_p, close_p in extract_calls(clean, ("C.confirm_button",)):
        confirm_spans.append((open_p, close_p))
        body = clean[open_p + 1 : close_p]
        reset_positions = [m.start() + open_p + 1 for m in re.finditer(r"\bStore\.reset\s*\(", body)]
        if len(reset_positions) >= 2:
            batch_calls = extract_calls(body, ("Store.batch",))
            if not batch_calls:
                errors.append(
                    f"{page_name}:{line} C.confirm_button has {len(reset_positions)} Store.reset() calls without Store.batch()"
                )
            else:
                batch_spans = [(open_p + 1 + bo, open_p + 1 + bc) for _, _, _, bo, bc in batch_calls]
                for _, _, b_args, _, _ in batch_calls:
                    if not b_args or not re.match(r'^["\'].+["\']$', b_args[0].strip()):
                        errors.append(f"{page_name}:{line} Store.batch() must receive a non-empty string label")
                for rpos in reset_positions:
                    if not any(bs < rpos < be for bs, be in batch_spans):
                        errors.append(
                            f"{page_name}:{line} multi-prefix Store.reset() outside Store.batch() scope"
                        )

    for line, fn, args, open_p, close_p in extract_calls(clean, ("C.button",)):
        body = clean[open_p + 1 : close_p]
        if re.search(r"\bStore\.reset\s*\(", body):
            cid = args[0] if args else "?"
            errors.append(
                f"{page_name}:{line} C.button({cid}) calls Store.reset() without C.confirm_button()"
            )

    for m in re.finditer(r"\bStore\.reset\s*\(", clean):
        pos = m.start()
        if not any(cs < pos < ce for cs, ce in confirm_spans):
            line = clean.count("\n", 0, pos) + 1
            errors.append(f"{page_name}:{line} Store.reset() is not inside C.confirm_button()")

    for line, fn, args, _, _ in extract_calls(clean, ("C.grid",)):
        if len(args) >= 2 and args[1].strip() == "2" and args[0].strip().startswith("{"):
            items = split_top_args(args[0].strip()[1:-1])
            if len(items) < 2:
                errors.append(f"{page_name}:{line} C.grid(..., 2) has only {len(items)} item(s); use C.row")

    overlay_previews = {
        args[1].strip("\"'")
        for _, _, args, _, _ in extract_calls(clean, ("C.overlay_preview",))
        if len(args) >= 2
    }
    for line, fn, args, open_p, close_p in extract_calls(clean, ("C.button",)):
        bid = args[0].strip("\"'") if args else ""
        body = clean[open_p + 1 : close_p]
        for pm in re.finditer(r"popup:toggle:([A-Za-z0-9_]+)", body):
            target = pm.group(1)
            if target in overlay_previews and QS_PARITY_ALLOWED_OVERLAY_BUTTONS.get((page_name, bid)) != target:
                errors.append(
                    f"{page_name}:{line} redundant C.button({bid!r}) toggles {target!r} already shown by C.overlay_preview"
                )

    return errors


class TestSettingsWidgetPagesConsistency(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.widget_pages = sorted(
            p for p in PAGES_DIR.glob("*.luau") if p.stem not in GENERAL_OR_EXCLUDED_PAGES
        )

    def test_expected_widget_pages_present(self):
        discovered = {p.stem for p in self.widget_pages}
        self.assertEqual(discovered, EXPECTED_WIDGET_PAGES)

    def test_all_widget_pages_strict_and_consistent(self):
        all_errors: list[str] = []
        for path in self.widget_pages:
            src = path.read_text(encoding="utf-8")
            self.assertTrue(src.startswith("--!strict"), f"{path.name} must start with --!strict")
            all_errors.extend(validate_widget_page_source(path.stem, src))
        self.assertEqual(all_errors, [], "\n".join(all_errors))

    def test_validator_rejects_unconfirmed_and_unbatched_regressions(self):
        unconfirmed_sample = """
        local function Page()
            return C.page("id", "T", "", {
                C.button("btn_x_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.x")
                end),
            })
        end
        """
        errs = validate_widget_page_source("x", unconfirmed_sample)
        self.assertTrue(any("without C.confirm_button()" in e for e in errs), errs)

        unbatched_sample = """
        local function Page()
            return C.page("id", "T", "", {
                C.confirm_button("btn_x_reset", "󰦛", "Redefinir", function()
                    Store.reset("bar.x")
                    Store.reset("overlays.x")
                end),
            })
        end
        """
        errs2 = validate_widget_page_source("x", unbatched_sample)
        self.assertTrue(any("without Store.batch()" in e for e in errs2), errs2)

        partial_batch_sample = """
        local function Page()
            return C.page("id", "T", "", {
                C.confirm_button("btn_x_reset", "󰦛", "Redefinir", function()
                    Store.batch("Redefinir X", function()
                        Store.reset("bar.x")
                    end)
                    Store.reset("overlays.x")
                end),
            })
        end
        """
        errs3 = validate_widget_page_source("x", partial_batch_sample)
        self.assertTrue(any("outside Store.batch() scope" in e for e in errs3), errs3)

    def test_no_allowed_overlay_button_exceptions_and_rejects_redundant_button(self):
        self.assertEqual(QS_PARITY_ALLOWED_OVERLAY_BUTTONS, {})
        redundant_sample = """
        local function Page()
            return C.page("id", "T", "", {
                C.section("Menu ao clicar", "", {
                    C.overlay_preview("preview_foo", "Foo"),
                }),
                C.button("btn_x_foo", "󰀦", "Abrir Foo", function()
                    Zenith.action("popup:toggle:Foo")
                end),
            })
        end
        """
        errs = validate_widget_page_source("x", redundant_sample)
        self.assertTrue(any("redundant C.button" in e for e in errs), errs)


if __name__ == "__main__":
    unittest.main()
