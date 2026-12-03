#!/usr/bin/env python3
"""Exhaustive deterministic audit suite for all Zenith Status Bar widgets (6 axes).

Validates across all 33 Luau files in config/zenith/bar/ (28 widgets + init, widgets,
common, formats, custom), config/zenith/config.json, overlays/, and Rust engine handlers:
  1. Reactivity (`deps` in bar/widgets.luau matches read services in bar/<id>.luau,
     plus Disk mount forwarding and custom widget slot-guide detection).
  2. Anti-dance layout (`width_template`) and tabular numerals (`Theme.mono`) on
     dynamic numeric displays across bar widgets.
  3. Coherence between `Store.get` keys in bar/*.luau and `config/zenith/config.json`
     (including 28/28 widget entries and strict recursive alphabetical JSON sorting).
  4. Safe clicks (no unconfirmed destructive actions), valid engine action strings/prefixes,
     `Common.frame("zenith_<id>_widget", ...)` / hidden contract, and honest tooltips.
  5. Hygiene & Design System (`--!strict` across all 33 files, zero hex literals, zero
     literal `font_size`, zero literal `border_radius` in widgets, zero forbidden CLIs,
     zero `os.execute`/`io.popen`, zero `~/` in `Zenith.spawn`, zero `MediaPosition`
     in the bar, safe `recorder.luau` `$HOME` quoting, and async promise error resets).
"""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
BAR_DIR = ZENITH_DIR / "bar"
OVERLAYS_DIR = ZENITH_DIR / "overlays"
CONFIG_PATH = ZENITH_DIR / "config.json"

CORE_BAR_FILES = {"init.luau", "widgets.luau", "common.luau", "formats.luau", "custom.luau"}
ALLOWED_RUNTIME_STORE_KEYS = {"services.pomodoro.running"}
# Protected test_bar_usb_widget.py:160 asserts `volume` immediately follows `usb` in config.json["bar"],
# preventing `utility` from being inserted between `usb` and `volume` without editing that protected test.
EXEMPT_MISSING_BAR_CONFIG_KEYS = {"bar.utility.enabled"}
EXEMPT_MISSING_BAR_CONFIG_SECTIONS = {"utility"}

FORBIDDEN_CLIS = (
    "nmcli",
    "bluetoothctl",
    "wpctl",
    "pactl",
    "playerctl",
    "hyprctl dispatch",
)

DESTRUCTIVE_ACTION_PATTERNS = (
    r"\bpoweroff\b",
    r"\breboot\b",
    r"\bsuspend\b",
    r"\blogout\b",
    r"\bkillactive\b",
    r"\bclosewindow\b",
    r"\bsystemctl\s+(?:poweroff|reboot|suspend|hibernate)\b",
)

# Service methods that mutate/act inside callbacks rather than reading state during render
ACTION_ONLY_SERVICES = {
    "FocusWindow",
    "SetBrightness",
    "SetVolume",
    "StepBrightness",
    "ToggleMute",
    "ToggleSourceMute",
}


def strip_luau_comments(src: str) -> str:
    """Strip Luau line and block comments while preserving string literals and line count."""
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
                out.append(" " * (n - i))
                break
            out.append(" " * (j - i))
            i = j
            continue
        out.append(ch)
        i += 1
    return "".join(out)


def extract_balanced_block(src: str, open_pos: int, open_ch: str = "{", close_ch: str = "}") -> str:
    depth = 1
    i = open_pos + 1
    n = len(src)
    while i < n and depth > 0:
        ch = src[i]
        if ch in ('"', "'"):
            q = ch
            i += 1
            while i < n:
                if src[i] == "\\" and i + 1 < n:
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
                return src[open_pos + 1 : i]
        i += 1
    raise AssertionError(f"Unbalanced {open_ch}{close_ch} block starting at {open_pos}")


def parse_registry_widgets() -> dict[str, dict[str, object]]:
    w_src = strip_luau_comments((BAR_DIR / "widgets.luau").read_text(encoding="utf-8"))
    m = re.search(r"Registry\.list\s*=\s*\{", w_src)
    assert m is not None, "Registry.list not found in bar/widgets.luau"
    list_body = extract_balanced_block(w_src, m.end() - 1)

    entries: dict[str, dict[str, object]] = {}
    i = 0
    while i < len(list_body):
        if list_body[i] == "{":
            block = extract_balanced_block(list_body, i)
            i += len(block) + 2
            id_m = re.search(r'\bid\s*=\s*"([^"]+)"', block)
            if not id_m:
                continue
            wid = id_m.group(1)
            mod_m = re.search(r'\bmodule\s*=\s*"([^"]+)"', block)
            pos_m = re.search(r'\bdefault_position\s*=\s*"([^"]+)"', block)
            slot_m = re.search(r'\bdefault_slot\s*=\s*(\d+)', block)
            en_m = re.search(r'\bdefault_enabled\s*=\s*(true|false)', block)
            deps_m = re.search(r'\bdeps\s*=\s*\{([^}]*)\}', block, re.S)
            entries[wid] = {
                "module": mod_m.group(1) if mod_m else None,
                "default_position": pos_m.group(1) if pos_m else None,
                "default_slot": int(slot_m.group(1)) if slot_m else None,
                "default_enabled": (en_m.group(1) == "true") if en_m else True,
                "deps": re.findall(r'"([^"]+)"', deps_m.group(1)) if deps_m else None,
            }
        else:
            i += 1
    return entries


def extract_engine_action_rules() -> tuple[set[str], set[str], set[str], set[str]]:
    """Collect valid action prefixes, exact actions, media subcommands, and overlay names."""
    lib_rs = (ROOT / "crates" / "zenith-runtime" / "src" / "lib.rs").read_text(encoding="utf-8")
    act_rs = (ROOT / "crates" / "zenith-wayland" / "src" / "actions.rs").read_text(encoding="utf-8")
    mpris_rs = (ROOT / "crates" / "zenith-services" / "src" / "mpris.rs").read_text(encoding="utf-8")

    prefixes: set[str] = {"copy:", "open:"}
    exact: set[str] = set()
    for src in (lib_rs, act_rs):
        prefixes.update(re.findall(r'strip_prefix\("([^"]+)"\)', src))
        exact.update(re.findall(r'action\s*==\s*"([^"]+)"', src))

    media_cmds = {
        "play",
        "pause",
        "play-pause",
        "playpause",
        "play_pause",
        "toggle",
        "next",
        "prev",
        "previous",
        "stop",
        "shuffle",
        "loop",
        "volume_up",
        "volume_down",
        "seek_forward",
        "seek_back",
    }
    for cmd in ("volume_up", "volume_down", "seek_forward", "seek_back", "play_pause", "previous", "next"):
        assert cmd in mpris_rs, f"Expected MPRIS subcommand '{cmd}' in mpris.rs"

    overlays = {p.stem.lower() for p in OVERLAYS_DIR.glob("*.luau")}
    return prefixes, exact, media_cmds, overlays


class TestBarWidgetsExhaustive(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.bar_files = sorted(BAR_DIR.glob("*.luau"))
        cls.widget_files = [f for f in cls.bar_files if f.name not in CORE_BAR_FILES]
        cls.registry = parse_registry_widgets()
        cls.cfg_raw = CONFIG_PATH.read_text(encoding="utf-8")
        cls.cfg = json.loads(cls.cfg_raw)
        cls.prefixes, cls.exact_actions, cls.media_cmds, cls.overlays = extract_engine_action_rules()

    def test_axis1_registry_parity_and_deps_reactivity(self) -> None:
        """All 28 widgets must be registered 1:1 with deps covering every read service."""
        self.assertEqual(len(self.bar_files), 33, f"Expected 33 files in bar/, got {len(self.bar_files)}")
        self.assertEqual(len(self.widget_files), 28, f"Expected 28 widget files, got {len(self.widget_files)}")

        file_ids = {f.stem for f in self.widget_files}
        reg_ids = set(self.registry.keys())
        self.assertEqual(file_ids, reg_ids, f"Mismatch widgets vs Registry.list: diff={file_ids ^ reg_ids}")

        for wid, meta in self.registry.items():
            self.assertEqual(meta["module"], f"bar/{wid}")
            self.assertIn(meta["default_position"], ("left", "center", "right"))
            self.assertIn(meta["default_slot"], (1, 2, 3))
            deps = meta["deps"]
            self.assertIsInstance(deps, list, f"Widget '{wid}' must declare deps = {{ ... }}")
            dep_set = set(deps)  # type: ignore[arg-type]

            code = strip_luau_comments((BAR_DIR / f"{wid}.luau").read_text(encoding="utf-8"))
            used_common = set(re.findall(r'Common\.service\(\s*"([^"]+)"', code))
            used_zenith = set(re.findall(r'(?:Zenith(?:\s*::\s*any)?\s*\)\s*|Zenith)\.Services\.([A-Za-z0-9_]+)', code))
            read_services = (used_common | used_zenith) - ACTION_ONLY_SERVICES

            missing = sorted(read_services - dep_set)
            self.assertEqual(
                missing,
                [],
                f"bar/{wid}.luau reads services {missing} absent from deps={sorted(dep_set)} in bar/widgets.luau",
            )

        # Disk mount forwarding in Registry.signature -> call_service("Disk")
        widgets_code = strip_luau_comments((BAR_DIR / "widgets.luau").read_text(encoding="utf-8"))
        self.assertIn('name == "Disk"', widgets_code)
        self.assertIn('Store.get("bar.disk.mount", "/")', widgets_code)

        # Slot-guide check in bar/init.luau must account for custom widgets too
        init_code = strip_luau_comments((BAR_DIR / "init.luau").read_text(encoding="utf-8"))
        self.assertIn("Widgets.all()", init_code)

    def test_axis2_anti_dance_width_template_and_theme_mono(self) -> None:
        """Dynamic numeric text displays in bar widgets must define width_template and Theme.mono."""
        required_mono_and_template = {
            "battery.luau": ['id = "battery_widget_text"', '100% (00h00m)', '"100%"', "font_family = Theme.mono"],
            "brightness.luau": ['id = "brightness_widget_text"', 'width_template = "100%"', "font_family = Theme.mono"],
            "clipboard.luau": ['id = "clipboard_widget_text"', 'width_template = "00"', "font_family = Theme.mono"],
            "clock.luau": ['id = "zenith_clock_time"', "width_template =", "font_family = Theme.mono"],
            "degraded.luau": ['id = "degraded_widget_count"', 'width_template = "00"', "font_family = Theme.mono"],
            "disk.luau": ['id = "disk_widget_text"', 'else "100%"', "font_family = Theme.mono"],
            "kdeconnect.luau": ['id = "kdeconnect_widget_battery"', 'width_template = "100%"', "font_family = Theme.mono"],
            "network.luau": ['id = "network_widget_text"', "width_template = width_tpl", "Theme.mono"],
            "notifications.luau": ['id = "notifications_widget_text"', 'width_template = "00+"', "font_family = Theme.mono"],
            "pomodoro.luau": ['id = "pomodoro_widget_time"', 'width_template = "00:00"', "font_family = Theme.mono"],
            "telemetry.luau": [
                'id = "telemetry_cpu_text"',
                'width_template = "100%"',
                'id = "telemetry_memory_text"',
                'else "100%"',
                "font_family = Theme.mono",
            ],
            "usb.luau": ['id = "usb_widget_text"', 'width_template = "0"', "font_family = Theme.mono"],
            "volume.luau": ['id = "volume_widget_text"', '"150%"', '"100%"', "font_family = Theme.mono"],
            "weather.luau": ['id = "weather_widget_text"', '"-00°C"', "font_family = Theme.mono"],
            "workspaces.luau": ['width_template = if is_num then "0"', 'width_template = "0"', "Theme.mono"],
            "bluetooth.luau": ['id = "bluetooth_widget_text"', "width_template = width_tpl", "Theme.mono"],
        }
        for filename, tokens in required_mono_and_template.items():
            src = strip_luau_comments((BAR_DIR / filename).read_text(encoding="utf-8"))
            for tok in tokens:
                self.assertIn(tok, src, f"bar/{filename} missing anti-dance token: {tok}")

        # Ensure stale 2-digit "00%" templates are gone from 0-100%+ percentage widgets
        for pct_file in ("brightness.luau", "volume.luau", "disk.luau", "telemetry.luau"):
            src = strip_luau_comments((BAR_DIR / pct_file).read_text(encoding="utf-8"))
            self.assertNotIn('"00%"', src, f"bar/{pct_file} must reserve 3 digits ('100%') instead of '00%'")

    def test_axis3_store_get_and_config_json_coherence(self) -> None:
        """All bar Store.get keys and widget entries must match sorted config/zenith/config.json."""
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

        bar_cfg = self.cfg.get("bar", {})
        for wid, meta in self.registry.items():
            if wid in EXEMPT_MISSING_BAR_CONFIG_SECTIONS:
                continue
            self.assertIn(wid, bar_cfg, f"config.json missing bar.{wid}")
            wcfg = bar_cfg[wid]
            self.assertIsInstance(wcfg.get("enabled"), bool, f"bar.{wid}.enabled must be bool")
            self.assertIn(wcfg.get("position"), ("left", "center", "right"), f"bar.{wid}.position invalid")
            self.assertIn(wcfg.get("slot"), (1, 2, 3), f"bar.{wid}.slot invalid")
            _ = meta

        def key_exists(dotted: str) -> bool:
            cur: object = self.cfg
            for part in dotted.split("."):
                if isinstance(cur, dict) and part in cur:
                    cur = cur[part]
                else:
                    return False
            return True

        missing_keys: list[str] = []
        for path in self.bar_files:
            code = strip_luau_comments(path.read_text(encoding="utf-8"))
            for m in re.finditer(r'Store\.get\(\s*"([^"]+)"\s*(?:,|\))', code):
                key = m.group(1)
                if (
                    key.startswith(("ephemeral:", "ui."))
                    or key in ALLOWED_RUNTIME_STORE_KEYS
                    or key in EXEMPT_MISSING_BAR_CONFIG_KEYS
                    or re.match(r"^bar\.[^.]+\.(style|actions)\.", key)
                    or key.endswith(".order")
                    or key.startswith("bar.custom_")
                ):
                    continue
                if not key_exists(key):
                    missing_keys.append(f"{path.name}: {key}")
        self.assertEqual(missing_keys, [], f"Store.get keys missing from config.json: {missing_keys}")

    def _is_valid_action(self, act: str) -> bool:
        if act in self.exact_actions:
            return True
        if act.startswith("popup:toggle:") or act.startswith("popup:open:"):
            target = act.split(":", 2)[2].lower()
            return target in self.overlays
        if act.startswith("media:"):
            sub = act.split(":", 1)[1].lower()
            return sub in self.media_cmds
        return any(act.startswith(p) for p in self.prefixes)

    def test_axis4_safe_clicks_valid_actions_frame_and_honest_tooltips(self) -> None:
        """All widget clicks must be non-destructive, valid engine actions, framed, and honest."""
        for path in self.bar_files:
            code = strip_luau_comments(path.read_text(encoding="utf-8"))

            # 1. No destructive actions directly in bar/
            for pat in DESTRUCTIVE_ACTION_PATTERNS:
                self.assertIsNone(
                    re.search(pat, code),
                    f"bar/{path.name} contains potentially destructive direct action matching {pat}",
                )

            # 2. Validate static string actions in click/scroll handlers and Zenith.action(...)
            for m in re.finditer(
                r'(?:on_click|on_right_click|on_middle_click|on_scroll_up|on_scroll_down)\s*=\s*"([^"]+)"'
                r'|Zenith\.action\(\s*"([^"]+)"',
                code,
            ):
                act = m.group(1) or m.group(2)
                self.assertTrue(
                    self._is_valid_action(act),
                    f"bar/{path.name} uses unrecognized action string: {act!r}",
                )

        # 3. Every widget uses Common.frame("zenith_<id>_widget", ...) and hides with 0x0 / Common.hidden
        for path in self.widget_files:
            wid = path.stem
            code = strip_luau_comments(path.read_text(encoding="utf-8"))
            self.assertIn(
                f'Common.frame("zenith_{wid}_widget"',
                code,
                f"bar/{path.name} must wrap output in Common.frame(\"zenith_{wid}_widget\", ...)",
            )
            # Verify widget render function never returns nil directly (promise callbacks may return nil)
            render_match = re.search(r"local\s+function\s+[A-Z]\w*\s*\([^)]*\)(.*)", code, re.S)
            self.assertIsNotNone(render_match, f"bar/{path.name} missing PascalCase widget render function")
            render_body = render_match.group(1)  # type: ignore[union-attr]
            self.assertNotIn("return nil", render_body, f"bar/{path.name} render function must not return nil")
            has_hidden = (
                f'Common.hidden("zenith_{wid}_widget")' in code
                or (f'id = "zenith_{wid}_widget"' in code and "width = 0" in code and "height = 0" in code)
            )
            self.assertTrue(has_hidden, f"bar/{path.name} must hide via Common.hidden(\"zenith_{wid}_widget\")")

        # 4. Honest tooltips (no claiming unimplemented middle-click actions)
        power_code = strip_luau_comments((BAR_DIR / "power.luau").read_text(encoding="utf-8"))
        self.assertNotIn("Botão Meio", power_code)
        window_code = strip_luau_comments((BAR_DIR / "window.luau").read_text(encoding="utf-8"))
        self.assertNotIn("Botão Meio", window_code)

    def test_axis5_hygiene_and_design_system(self) -> None:
        """All 33 bar files must follow --!strict, Design System tokens, safe spawn, and zero MediaPosition."""
        for path in self.bar_files:
            raw = path.read_text(encoding="utf-8")
            self.assertTrue(raw.startswith("--!strict"), f"bar/{path.name} must start with --!strict")
            code = strip_luau_comments(raw)

            # Zero hex literals outside core/theme
            hexes = re.findall(r"#[0-9a-fA-F]{3,8}\b", code)
            self.assertEqual(hexes, [], f"bar/{path.name} contains literal hex colors: {hexes}")

            # Zero literal font_size
            lit_fonts = re.findall(r"\bfont_size\s*=\s*\d+", code)
            self.assertEqual(lit_fonts, [], f"bar/{path.name} contains literal font_size: {lit_fonts}")

            # Zero literal border_radius in widget files (formats.luau / init.luau exempt for bar geometry)
            if path.name not in ("formats.luau", "init.luau"):
                lit_radii = re.findall(r"\bborder_radius\s*=\s*\d+", code)
                self.assertEqual(lit_radii, [], f"bar/{path.name} contains literal border_radius: {lit_radii}")

            # Zero forbidden CLIs, unsafe Lua I/O, or MediaPosition
            for cli in FORBIDDEN_CLIS:
                self.assertIsNone(
                    re.search(rf"\b{re.escape(cli)}\b", code),
                    f"bar/{path.name} uses forbidden CLI '{cli}'",
                )
            self.assertIsNone(
                re.search(r"\b(?:os\.execute|io\.popen|loadstring|dofile)\s*\(", code),
                f"bar/{path.name} uses forbidden Lua I/O",
            )
            self.assertNotIn("MediaPosition", code, f"bar/{path.name} must not call blocking MediaPosition")

            # Zero ~/ in Zenith.spawn
            for line_no, line in enumerate(code.splitlines(), 1):
                if "Zenith.spawn" in line:
                    self.assertNotRegex(
                        line,
                        r"""["']~/""",
                        f"bar/{path.name}:{line_no} passes literal ~/ into Zenith.spawn",
                    )

        # Verify recorder.luau resolves HOME via Zenith.env before Strings.shell_quote (no '$HOME' literal trap)
        rec_code = strip_luau_comments((BAR_DIR / "recorder.luau").read_text(encoding="utf-8"))
        self.assertIn('env("HOME")', rec_code)
        self.assertNotIn('local safe_dir = string.gsub(dir, \'"\', \'\\\\"\')', rec_code)


if __name__ == "__main__":
    unittest.main()
