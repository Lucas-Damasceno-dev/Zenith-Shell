#!/usr/bin/env python3
"""Deterministic anti-regression tests for P0.2 & P0.3 daily-driver hygiene.

Validates:
1. Zero dead keys across Settings pages (`config/zenith/settings/pages/*.luau`,
   excluding `wallpaper.luau`): every `bar.*`, `dock.*`, `launcher.*`,
   `services.*`, `overlays.*`, `notifications.*`, `system.*`, `appearance.*`
   key referenced in non-comment code has at least one real consumer outside
   `settings/` (`config/zenith/` or `crates/`, excluding `tests.rs` and test dirs),
   supporting dynamic key composition such as `"." .. leaf` or
   `"overlays.power.show_"`.
2. Hygiene of the 7 critical daily-driver overlays (`Audio`, `Network`,
   `Bluetooth`, `Notifications`, `Clipboard`, `Power`, `LockScreen`):
   - All begin with `--!strict`.
   - None use `os.execute`, `io.popen`, `loadstring`, or `dofile`.
   - None pass a literal `~/` path into `Zenith.spawn`.
   - `Network.luau` and `Clipboard.luau` handle `Zenith.spawn` rejections/errors
     via `:catch` and never leave `ephemeral:*.rescanning` stuck on `true`.
   - `Clipboard.luau` dispatches `clipboard:copy:` via `Zenith.action`, not `Zenith.exec`.
   - `Power.luau` keeps `lock_mode` / `lock_command` / `confirm_timeout_s` aligned
     between button clicks and keyboard mnemonics.
   - `LockScreen.luau` preserves `Escape` (clear), `Enter` (submit), lockout
     handling, and masked password dots without plaintext exposure.
3. `Zenith.spawn` coherence across `config/zenith/overlays/*.luau`:
   - No overlay uses `--set` with `random-wallpaper.sh`.
   - No overlay passes a literal `~/` path as the first argument to `Zenith.spawn`.
   - Every boolean scan/fetch/loading/syncing/translating/generating flag reset
     in an overlay is paired with error/rejection handling in the same function.
"""

from __future__ import annotations

import functools
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
CONFIG_DIR = ROOT / "config" / "zenith"
OVERLAYS_DIR = CONFIG_DIR / "overlays"
PAGES_DIR = CONFIG_DIR / "settings" / "pages"
CRATES_DIR = ROOT / "crates"

CRITICAL_OVERLAYS = (
    "Audio.luau",
    "Network.luau",
    "Bluetooth.luau",
    "Notifications.luau",
    "Clipboard.luau",
    "Power.luau",
    "LockScreen.luau",
)

SETTINGS_KEY_RE = re.compile(
    r"""["']((?:bar|dock|launcher|services|overlays|notifications|system|appearance)\.[a-zA-Z0-9_.-]+)["']"""
)
BOOL_LOADING_FLAG_RE = re.compile(r"""Store\.set\(\s*([^,\n]+?)\s*,\s*true\s*\)""")
FORBIDDEN_LUA_IO_RE = re.compile(r"""\b(?:os\.execute|io\.popen|loadstring|dofile)\s*\(""")
SPAWN_CALL_RE = re.compile(r"""Zenith\.spawn\s*\(\s*([^,\n)]+)""")


def strip_luau_comments(src: str) -> str:
    """Strip Luau line and block comments while preserving string literals."""
    out: list[str] = []
    i = 0
    n = len(src)
    while i < n:
        ch = src[i]
        if ch in ('"', "'"):
            quote = ch
            out.append(ch)
            i += 1
            while i < n:
                cur = src[i]
                out.append(cur)
                if cur == "\\" and i + 1 < n:
                    i += 1
                    out.append(src[i])
                elif cur == quote:
                    i += 1
                    break
                i += 1
        elif src.startswith("--[[", i):
            end = src.find("]]", i + 4)
            i = n if end == -1 else end + 2
            out.append(" ")
        elif src.startswith("--", i):
            end = src.find("\n", i)
            i = n if end == -1 else end
        else:
            out.append(ch)
            i += 1
    return "".join(out)


def strip_rust_comments(src: str) -> str:
    """Strip Rust line and block comments while preserving normal string literals."""
    out: list[str] = []
    i = 0
    n = len(src)
    while i < n:
        ch = src[i]
        if ch == '"':
            out.append(ch)
            i += 1
            while i < n:
                cur = src[i]
                out.append(cur)
                if cur == "\\" and i + 1 < n:
                    i += 1
                    out.append(src[i])
                elif cur == '"':
                    i += 1
                    break
                i += 1
        elif src.startswith("//", i):
            end = src.find("\n", i)
            i = n if end == -1 else end
        elif src.startswith("/*", i):
            end = src.find("*/", i + 2)
            i = n if end == -1 else end + 2
            out.append(" ")
        else:
            out.append(ch)
            i += 1
    return "".join(out)


@functools.lru_cache(maxsize=1)
def collect_consumer_corpus() -> tuple[tuple[Path, str], ...]:
    """Collect non-settings Luau and non-test Rust sources for key consumer lookup."""
    corpus: list[tuple[Path, str]] = []
    for path in sorted(CONFIG_DIR.rglob("*.luau")):
        rel = path.relative_to(CONFIG_DIR)
        if rel.parts[0] == "settings":
            continue
        if path.name == "zenith.d.luau":
            continue
        corpus.append((path, strip_luau_comments(path.read_text(encoding="utf-8"))))

    for path in sorted(CRATES_DIR.rglob("*.rs")):
        rel_parts = path.relative_to(CRATES_DIR).parts
        if path.name == "tests.rs" or "tests" in rel_parts or path.name.endswith("_test.rs"):
            continue
        corpus.append((path, strip_rust_comments(path.read_text(encoding="utf-8"))))

    return tuple(corpus)


def has_real_consumer(key: str, corpus: tuple[tuple[Path, str], ...]) -> bool:
    """Return True if a dotted settings key has a literal or dynamic consumer."""
    parts = key.split(".")
    root_ns = parts[0]
    leaf = parts[-1]
    parent_prefix = ".".join(parts[:-1]) + "."

    for _, code in corpus:
        if key in code:
            return True
        quoted_leaf = f'"{leaf}"' in code or f"'{leaf}'" in code
        if quoted_leaf and (parent_prefix in code or f'"{root_ns}"' in code):
            return True
        if "_" in leaf:
            head, tail = leaf.split("_", 1)
            dyn_prefix = parent_prefix + head + "_"
            quoted_tail = f'"{tail}"' in code or f"'{tail}'" in code
            if dyn_prefix in code and quoted_tail:
                return True
    return False


class TestP0DailyDriverHygiene(unittest.TestCase):
    def test_zero_dead_keys_in_settings_pages(self) -> None:
        """Every Settings page key must be consumed outside settings/ (excluding wallpaper.luau)."""
        pages = sorted(p for p in PAGES_DIR.glob("*.luau") if p.name != "wallpaper.luau")
        self.assertGreaterEqual(len(pages), 30, "Expected at least 30 settings pages to scan")

        corpus = collect_consumer_corpus()
        self.assertTrue(corpus, "Consumer corpus must not be empty")

        dead_keys: list[str] = []
        for page in pages:
            code = strip_luau_comments(page.read_text(encoding="utf-8"))
            keys = sorted(set(SETTINGS_KEY_RE.findall(code)))
            for key in keys:
                if key.endswith(".") or key.endswith("_"):
                    continue
                if not has_real_consumer(key, corpus):
                    dead_keys.append(f"{page.name}: {key}")

        self.assertEqual(dead_keys, [], f"Dead settings keys detected:\n" + "\n".join(dead_keys))

    def test_dynamic_consumer_detector_catches_synthetic_dead_key(self) -> None:
        """Sanity check that dead keys cannot slip past `has_real_consumer`."""
        corpus = collect_consumer_corpus()
        self.assertFalse(has_real_consumer("overlays.power.show_nonexistent_p0_key", corpus))
        self.assertFalse(has_real_consumer("bar.clock.bogus_dead_option", corpus))
        self.assertTrue(has_real_consumer("overlays.power.show_lock", corpus))
        self.assertTrue(has_real_consumer("appearance.fontUI", corpus))

    def test_critical_overlays_strict_and_safe_primitives(self) -> None:
        """All 7 critical overlays must start with --!strict and forbid unsafe Lua I/O or ~/ spawn."""
        for filename in CRITICAL_OVERLAYS:
            path = OVERLAYS_DIR / filename
            self.assertTrue(path.is_file(), f"Missing critical overlay: {path}")
            src = path.read_text(encoding="utf-8")
            self.assertTrue(src.startswith("--!strict"), f"{filename} must start with --!strict")

            code = strip_luau_comments(src)
            self.assertIsNone(
                FORBIDDEN_LUA_IO_RE.search(code),
                f"{filename} must not call os.execute/io.popen/loadstring/dofile",
            )
            for m in SPAWN_CALL_RE.finditer(code):
                arg1 = m.group(1).strip()
                self.assertNotIn("~/", arg1, f"{filename} passes literal ~/ to Zenith.spawn: {arg1}")

            # Ensure no raw ~/ path literal is passed to Zenith.spawn arguments in critical overlays.
            for line_no, line in enumerate(code.splitlines(), 1):
                if "Zenith.spawn" in line:
                    self.assertNotRegex(
                        line,
                        r"""["']~/""",
                        f"{filename}:{line_no} passes unexpanded ~/ in Zenith.spawn",
                    )

    def test_network_and_clipboard_spawn_error_and_action_contracts(self) -> None:
        """Network and Clipboard must catch spawn errors, reset loading flags, and use Zenith.action."""
        net_src = strip_luau_comments((OVERLAYS_DIR / "Network.luau").read_text(encoding="utf-8"))
        self.assertIn(":catch(", net_src, "Network.luau must attach :catch to async spawn/finally promises")
        self.assertIn("Overlay.is_preview()", net_src)
        rescan_block = net_src[net_src.index("local function rescan_wifi") : net_src.index("Keys.on(\"network\"")]
        self.assertIn("if Overlay.is_preview() then", rescan_block)
        self.assertIn("finish()", rescan_block)
        self.assertIn('Store.set("ephemeral:network.rescanning", false)', rescan_block)

        clip_src = strip_luau_comments((OVERLAYS_DIR / "Clipboard.luau").read_text(encoding="utf-8"))
        self.assertIn("local function spawn_safe(", clip_src)
        self.assertIn(":catch(", clip_src, "Clipboard.luau spawn_safe must attach :catch")
        self.assertNotIn('.exec("clipboard:copy:', clip_src, "Clipboard.luau must not invoke Zenith.exec for actions")
        self.assertIn('Zenith.action("clipboard:copy:"', clip_src)

    def test_power_hotkey_and_click_contract_parity(self) -> None:
        """Power.luau must share lock resolution and timeout clamping across clicks and hotkeys."""
        power_src = strip_luau_comments((OVERLAYS_DIR / "Power.luau").read_text(encoding="utf-8"))
        self.assertIn("local function resolve_lock_action()", power_src)
        self.assertIn("local function confirm_timeout_s()", power_src)
        trigger_block = power_src[power_src.index("local function trigger_action") : power_src.index('Keys.on("power"')]
        self.assertIn("resolve_lock_action()", trigger_block)
        self.assertIn("confirm_timeout_s()", trigger_block)

    def test_lockscreen_escape_enter_lockout_and_masking_contracts(self) -> None:
        """LockScreen.luau must preserve Enter/Escape hints, lockout gating, and masked dots."""
        lock_src = (OVERLAYS_DIR / "LockScreen.luau").read_text(encoding="utf-8")
        self.assertIn("Enter desbloqueia · Esc limpa", lock_src)
        self.assertIn("Zenith.is_locked_out()", lock_src)
        self.assertIn("Zenith.lockout_remaining_secs()", lock_src)
        self.assertIn("ephemeral:lock.failures", lock_src)
        self.assertIn("ephemeral:lock.authenticating", lock_src)
        self.assertIn("Zenith.lock_pass_len()", lock_src)
        self.assertIn("MAX_DOTS", lock_src)
        self.assertNotIn("lock_pass_display", lock_src)

    def test_overlays_spawn_coherence(self) -> None:
        """All overlays must avoid --set with random-wallpaper.sh, ~/ cmd args, and unhandled loading flags."""
        overlay_files = sorted(OVERLAYS_DIR.glob("*.luau"))
        self.assertGreater(len(overlay_files), 20)

        for path in overlay_files:
            src = path.read_text(encoding="utf-8")
            code = strip_luau_comments(src)

            if "random-wallpaper.sh" in code:
                self.assertNotRegex(
                    code,
                    r"""random-wallpaper\.sh[^\n]*--set\b|--set\b[^\n]*random-wallpaper\.sh|["']--set["']""",
                    f"{path.name} must not pass --set to random-wallpaper.sh",
                )

            for m in SPAWN_CALL_RE.finditer(code):
                arg1 = m.group(1).strip()
                self.assertNotRegex(
                    arg1,
                    r"""^["']~(?:/|["'])""",
                    f"{path.name} passes literal ~ path as first arg to Zenith.spawn: {arg1}",
                )

            lines = code.splitlines()
            for idx, line in enumerate(lines):
                flag_match = BOOL_LOADING_FLAG_RE.search(line)
                if not flag_match:
                    continue
                flag_expr = flag_match.group(1).strip()
                if not any(
                    tok in flag_expr.lower()
                    for tok in ("fetch", "scan", "load", "sync", "translat", "generat")
                ):
                    continue

                block_lines: list[str] = []
                for j in range(max(0, idx - 20), min(len(lines), idx + 160)):
                    block_lines.append(lines[j])
                    if j > idx and lines[j] == "end":
                        break
                block = "\n".join(block_lines)
                self.assertIn(
                    f"Store.set({flag_expr}, false)",
                    block,
                    f"{path.name}:{idx + 1} sets {flag_expr} = true without resetting to false",
                )
                self.assertTrue(
                    any(tok in block for tok in (":catch(", ":finally(", "end, function(", ", on_fail")),
                    f"{path.name}:{idx + 1} sets {flag_expr} = true without promise error/finally handling",
                )


if __name__ == "__main__":
    unittest.main()
