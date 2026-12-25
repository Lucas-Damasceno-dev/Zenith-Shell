#!/usr/bin/env python3
"""Anti-regression tests for v0.6.0 P2 UI Wave A.

Covers:
1. overlays/Notifications.luau: per-app group dismiss button (notif_group_clear_<idx>).
2. overlays/OSD.luau: active output sink subtitle via AudioSinks + Strings.truncate.
3. bar/workspaces.luau + config.json + settings/pages/workspaces.luau: optional app mini-icons.
4. overlays/DesktopCanvas.luau + config.json + settings/pages/desktop.luau: GPU ring gauge + "corners" layout.
5. Hygiene: --!strict, zero hardcoded hex colors, zero literal font_size = <digits>.
"""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH = ROOT / "config" / "zenith"
HEX_RE = re.compile(r"#[0-9a-fA-F]{3,8}\b")
FONT_LIT_RE = re.compile(r"\bfont_size\s*=\s*\d+")
RADIUS_LIT_RE = re.compile(r"\bborder_radius\s*=\s*\d+")


def read(rel: str) -> str:
    return (ZENITH / rel).read_text(encoding="utf-8")


def assert_config_sorted(node: object, path: str = "") -> None:
    if isinstance(node, dict):
        keys = list(node.keys())
        assert keys == sorted(keys), f"config.json unsorted at '{path}': {keys}"
        for k, v in node.items():
            assert_config_sorted(v, f"{path}.{k}" if path else k)
    elif isinstance(node, list):
        for idx, item in enumerate(node):
            assert_config_sorted(item, f"{path}[{idx}]")


class TestV06P2WaveA(unittest.TestCase):
    def test_hygiene_across_modified_luau_files(self) -> None:
        targets = [
            "overlays/Notifications.luau",
            "overlays/OSD.luau",
            "bar/workspaces.luau",
            "overlays/DesktopCanvas.luau",
            "settings/pages/workspaces.luau",
            "settings/pages/desktop.luau",
        ]
        for rel in targets:
            src = read(rel)
            self.assertTrue(src.startswith("--!strict"), f"{rel} must start with --!strict")
            self.assertEqual(HEX_RE.findall(src), [], f"{rel} has hardcoded hex colors")
            self.assertEqual(FONT_LIT_RE.findall(src), [], f"{rel} has literal font_size")

        ws_src = read("bar/workspaces.luau")
        self.assertEqual(RADIUS_LIT_RE.findall(ws_src), [], "bar/workspaces.luau has literal border_radius")

    def test_notifications_group_clear_button(self) -> None:
        src = read("overlays/Notifications.luau")
        self.assertIn('id = "notif_group_clear_" .. tostring(group_idx)', src)
        self.assertIn('Icons.node("close", Theme.font.caption, Theme.text_muted)', src)
        self.assertIn('text = "Dispensar"', src)
        self.assertIn("hover_background = Theme.alpha(Theme.error, 0.14)", src)
        self.assertIn("border_radius = Theme.radius.xs", src)
        self.assertIn('cursor = "pointer"', src)
        self.assertIn("if is_preview then nil else function()", src)
        self.assertIn("for _, it in ipairs(app_items) do", src)
        self.assertIn("tonumber(it.id)", src)
        self.assertIn('Zenith.action("notification:forget:" .. tostring(it_id))', src)
        # Preserve contracts
        self.assertIn("line_height = 1.35", src)
        self.assertIn("wrap = true", src)
        self.assertIn('Icons.node("warning"', src)
        self.assertIn("local EMPTY_H = 92", src)

    def test_osd_active_sink_subtitle(self) -> None:
        src = read("overlays/OSD.luau")
        self.assertIn('Zenith.import("core/strings")', src)
        self.assertIn('Common.service("AudioSinks")', src)
        self.assertIn("sink.is_default == true", src)
        self.assertIn("Strings.truncate(sink.name, 18)", src)
        self.assertIn('"Volume · "', src)
        self.assertIn('return "Volume"', src)
        self.assertIn("truncate = true", src)
        # Preserve height & visual contracts
        self.assertIn("local ROW_H = 34", src)
        self.assertIn("height = ROW_H", src)
        self.assertRegex(src, r"win_height\s*=\s*PAD_Y\s*\+\s*#rows\s*\*\s*ROW_H\s*\+\s*\(#rows\s*-\s*1\)\s*\*\s*GAP")
        self.assertIn("Theme.radius.full", src)
        self.assertIn("Theme.radius.xl", src)
        self.assertIn("Theme.specular", src)
        self.assertIn("letter_spacing = -0.02", src)

    def test_workspaces_optional_app_icons(self) -> None:
        raw_cfg = read("config.json")
        cfg = json.loads(raw_cfg)
        assert_config_sorted(cfg)
        self.assertEqual(raw_cfg, json.dumps(cfg, indent=2, ensure_ascii=False) + "\n")
        self.assertIs(cfg["bar"]["workspaces"]["show_app_icons"], False)
        self.assertIn("format_preset", cfg["bar"])

        page_src = read("settings/pages/workspaces.luau")
        self.assertIn('"toggle_workspaces_app_icons"', page_src)
        self.assertIn('"bar.workspaces.show_app_icons"', page_src)
        self.assertIn('"Ícones dos apps"', page_src)

        ws_src = read("bar/workspaces.luau")
        self.assertIn('Zenith.import("core/icons")', ws_src)
        self.assertIn('Store.get("bar.workspaces.show_app_icons", false)', ws_src)
        self.assertIn('"Clients"', ws_src)
        self.assertIn("if show_app_icons", ws_src)
        self.assertIn("#list < 2", ws_src)
        for mapping in ('"terminal"', '"globe"', '"code"', '"folder"', '"music"', '"message"', '"window"'):
            self.assertIn(mapping, ws_src)
        self.assertIn("Icons.node(icon_name, Common.px(11),", ws_src)
        # Ensure "zen" browser match does not accidentally match "zenith"
        self.assertNotIn('string.find(cls, "zen", 1, true)', ws_src)
        self.assertIn('cls == "zen"', ws_src)

    def test_desktop_canvas_gpu_ring_and_corners_layout(self) -> None:
        cfg = json.loads(read("config.json"))
        self.assertEqual(cfg["overlays"]["desktop_canvas"]["layout"], "compact")

        page_src = read("settings/pages/desktop.luau")
        self.assertIn('"chip_desktop_canvas_layout_"', page_src)
        self.assertIn('"overlays.desktop_canvas.layout"', page_src)
        self.assertIn('"compact"', page_src)
        self.assertIn('"corners"', page_src)
        self.assertIn('"Compacto"', page_src)
        self.assertIn('"3 Cantos"', page_src)

        dc_src = read("overlays/DesktopCanvas.luau")
        self.assertIn('Common.service("Gpu")', dc_src)
        self.assertIn("gpu.available == true", dc_src)
        self.assertIn('"desktop_canvas_ring_gpu"', dc_src)
        self.assertIn('"GPU"', dc_src)
        self.assertIn('"gpu"', dc_src)
        # Fallback TEMP preserved
        self.assertIn('"desktop_canvas_ring_temp"', dc_src)
        self.assertIn('"TEMP"', dc_src)

        self.assertIn('Store.get("overlays.desktop_canvas.layout", "compact")', dc_src)
        self.assertIn('if layout_mode == "corners" and not is_preview then', dc_src)
        self.assertIn("Zenith.Window({", dc_src)
        self.assertIn('anchor = "all"', dc_src)
        self.assertIn('layer = if is_persistent then "bottom" else "top"', dc_src)
        self.assertIn('keyboard = "none"', dc_src)
        self.assertIn("padding = 24", dc_src)
        self.assertIn('justify_content = "space_between"', dc_src)
        self.assertIn("width = 280", dc_src)
        self.assertIn("metrics_card", dc_src)
        self.assertIn("spectrum_widget", dc_src)
        self.assertIn("notes_card", dc_src)
        # Compact path & IDs preserved
        for token in (
            "desktop_canvas_greeting",
            "desktop_canvas_clock_time",
            "desktop_canvas_clock_date",
            "desktop_canvas_metrics",
            "desktop_canvas_spectrum",
            "desktop_canvas_notes",
            "desktop_canvas_note_content",
            "SPECTRUM_H",
            "Notas Rápidas",
            "ui.desktop_canvas.notes",
            "Overlay.window({",
        ):
            self.assertIn(token, dc_src)


if __name__ == "__main__":
    unittest.main()
