#!/usr/bin/env python3
"""Deterministic anti-regression tests for general settings pages improvements:
  - settings/pages/bar.luau: omits Experimentais section when #experimental == 0
  - settings/pages/system.luau: Registry.modified_count + Store.batch + C.confirm_button
  - settings/pages/overlays.luau: LockScreen, Scratchpad max_items stepper, ScreenFrame
  - settings/pages/hyprland.luau: secondary subsections wrapped in C.accordion(..., false, ...)
  - settings/pages/app_launcher.luau: dedicated page for app_launcher with bar.app_launcher.icon
  - settings/pages/workspaces.luau: bar.workspaces.icons presets and reset
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PAGES_DIR = ROOT / "config" / "zenith" / "settings" / "pages"

TARGET_PAGES = [
    "bar.luau",
    "system.luau",
    "overlays.luau",
    "hyprland.luau",
    "app_launcher.luau",
    "workspaces.luau",
]


class TestSettingsPagesGeneral(unittest.TestCase):
    def _read(self, name: str) -> str:
        path = PAGES_DIR / name
        self.assertTrue(path.is_file(), f"Missing page: {path}")
        return path.read_text(encoding="utf-8")

    def _read_page_files(self, name: str) -> list[tuple[str, str]]:
        files = [(name, self._read(name))]
        if name == "hyprland.luau":
            subdir = PAGES_DIR / "hyprland"
            if subdir.is_dir():
                for sub in sorted(subdir.glob("*.luau")):
                    files.append((f"hyprland/{sub.name}", sub.read_text(encoding="utf-8")))
        return files

    def test_all_target_pages_strict_and_clean(self):
        hex_pat = re.compile(r'["\']#[0-9a-fA-F]{3,8}["\']')
        border_pat = re.compile(r"border_color\s*=.*?\bTheme\.border\b")
        for name in TARGET_PAGES:
            for rel, src in self._read_page_files(name):
                self.assertTrue(src.startswith("--!strict"), f"{rel} must start with --!strict")
                self.assertNotIn('Zenith.import("settings/init")', src, f"{rel} must not import settings/init")
                self.assertNotIn("Zenith.TextInput(", src, f"{rel} must use C.text_field instead of raw TextInput")
                self.assertEqual(hex_pat.findall(src), [], f"{rel} contains hardcoded hex colors")
                if name != "system.luau":
                    self.assertEqual(border_pat.findall(src), [], f"{rel} uses forbidden Theme.border in border_color")

    def test_bar_omits_experimental_section_when_empty(self):
        src = self._read("bar.luau")
        m = re.search(r"local function render_tab_formats\(\)(.*?)\n    end\n", src, re.DOTALL)
        self.assertIsNotNone(m, "render_tab_formats() not found in bar.luau")
        body = m.group(1)

        self.assertIn("if #experimental > 0 then", body, "Experimental section must be guarded by #experimental > 0")
        guard_pos = body.find("if #experimental > 0 then")
        sec_pos = body.find('C.section("Experimentais"')
        btn_pos = body.find("btn_toggle_experimental")
        self.assertGreater(sec_pos, guard_pos, "Experimentais section must sit inside if #experimental > 0")
        self.assertGreater(btn_pos, guard_pos, "btn_toggle_experimental must sit inside if #experimental > 0")
        self.assertIn('C.section("Catálogo de Formatos"', body)

    def test_system_uses_registry_modified_count_and_batched_confirm_resets(self):
        src = self._read("system.luau")
        self.assertIn("Registry.modified_count(cat, flat)", src)
        self.assertNotIn("Store.modified_count(", src)
        self.assertIn('C.confirm_button("btn_system_discard_all"', src)
        self.assertIn('Store.batch("Descartar alterações"', src)
        self.assertIn('C.confirm_button("btn_system_reset_section_" .. sec', src)
        self.assertIn('Store.batch("Restaurar " .. section', src)

    def test_overlays_covers_lockscreen_scratchpad_and_screenframe(self):
        bubbles_src = self._read("bubbles.luau")
        tools_src = self._read("tools.luau")
        desktop_src = self._read("desktop.luau")

        # LockScreen (in bubbles.luau)
        self.assertIn('C.overlay_preview("preview_lockscreen", "LockScreen")', bubbles_src)
        self.assertIn('C.text_field("input_lock_user_label", "overlays.lock.user_label", "Sessão bloqueada", ""', bubbles_src)
        self.assertIn('"overlays.lock.show_date"', bubbles_src)
        self.assertIn('"overlays.lock.show_hint"', bubbles_src)
        self.assertEqual(bubbles_src.count('"toggle_lock_show_date"'), 1)
        self.assertEqual(bubbles_src.count('"toggle_lock_show_hint"'), 1)

        # Scratchpad max_items stepper (3..15, step 1, quick {5, 8, 12}, default 8) (in tools.luau)
        self.assertRegex(
            tools_src,
            r'C\.stepper\(\s*"stepper_scratchpad_max_items"[\s\S]*?tonumber\(\s*Store\.get\(\s*"overlays\.scratchpad\.max_items"\s*,\s*8\s*\)\s*\)\s*or\s*8\s*,\s*3\s*,\s*15\s*,\s*1\s*,\s*\{\s*5\s*,\s*8\s*,\s*12\s*\}',
        )
        self.assertIn('Store.set("overlays.scratchpad.max_items", v)', tools_src)

        # ScreenFrame info card + overlay preview (in desktop.luau)
        self.assertIn('C.overlay_preview("preview_screenframe", "ScreenFrame")', desktop_src)
        self.assertIn('"card_screenframe_info"', desktop_src)

    def test_hyprland_uses_accordions_for_secondary_sections(self):
        src = "\n".join(text for _, text in self._read_page_files("hyprland.luau"))
        acc_matches = re.findall(r'C\.accordion\(\s*"([^"]+)"\s*,\s*"[^"]+"\s*,\s*"[^"]*"\s*,\s*false\s*,', src)
        self.assertGreaterEqual(
            len(acc_matches),
            2,
            f"Expected at least 2 closed C.accordion subsections in hyprland.luau, got {acc_matches}",
        )

    def test_app_launcher_page_exists_and_exposes_icon(self):
        src = self._read("app_launcher.luau")
        self.assertIn('C.preview("app_launcher_showcase_banner", "app_launcher")', src)
        self.assertIn('C.overlay_preview("preview_app_launcher", "Launcher")', src)
        self.assertIn('C.enable_card("app_launcher", "")', src)
        self.assertIn('C.text_field("input_app_launcher_icon", "bar.app_launcher.icon", "", ""', src)
        self.assertIn('C.chips("chip_app_launcher_icon_", "bar.app_launcher.icon", ""', src)

    def test_workspaces_exposes_custom_icons_presets_and_reset(self):
        src = self._read("workspaces.luau")
        self.assertIn('"bar.workspaces.icons"', src)
        self.assertIn('Store.set("bar.workspaces.icons"', src)
        self.assertIn('Store.reset("bar.workspaces.icons")', src)
        self.assertIn('"ws_acc_custom_icons"', src)


if __name__ == "__main__":
    unittest.main()
