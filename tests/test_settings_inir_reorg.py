#!/usr/bin/env python3
"""Deterministic anti-regression tests for iNiR-inspired Settings reorganization (Phase 1 + Luau Phase 2)."""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
SETTINGS_DIR = ZENITH_DIR / "settings"
PAGES_DIR = SETTINGS_DIR / "pages"
CORE_DIR = ZENITH_DIR / "core"
OVERLAYS_DIR = ZENITH_DIR / "overlays"


def read_rel(path: Path) -> str:
    return path.read_text(encoding="utf-8")


class TestSettingsInirReorg(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.cfg = json.loads(read_rel(ZENITH_DIR / "config.json"))
        cls.init_src = read_rel(SETTINGS_DIR / "init.luau")
        cls.reg_src = read_rel(SETTINGS_DIR / "registry.luau")
        cls.comp_src = read_rel(SETTINGS_DIR / "components.luau")
        cls.theme_src = read_rel(CORE_DIR / "theme.luau")
        cls.overlay_src = read_rel(CORE_DIR / "overlay.luau")
        cls.store_src = read_rel(CORE_DIR / "store.luau")
        cls.hypr_apply_src = read_rel(CORE_DIR / "hypr_apply.luau")

    def test_six_balanced_domains_and_shortcuts(self) -> None:
        m_domains = re.search(r"local DOMAINS:\s*\{\s*DomainDef\s*\}\s*=\s*\{([\s\S]+?)\n\}", self.init_src)
        self.assertIsNotNone(m_domains, "DOMAINS table missing in settings/init.luau")
        domain_entries = re.findall(
            r'id\s*=\s*"([^"]+)"[^}]*default_cat\s*=\s*"([^"]+)"',
            m_domains.group(1),
        )
        self.assertEqual(
            domain_entries,
            [
                ("visual", "home"),
                ("barra", "bar"),
                ("paineis", "desktop"),
                ("widgets", "clock"),
                ("hypr", "hyprland"),
                ("system", "system"),
            ],
        )

        # Every Registry.general category has a valid domain mapping in CAT_DOMAIN
        m_gen = re.search(r"Registry\.general\s*=\s*\{([\s\S]+?)\}\s*::\s*\{\s*Category\s*\}", self.reg_src)
        self.assertIsNotNone(m_gen)
        gen_ids = re.findall(r'\{\s*id\s*=\s*"([^"]+)"', m_gen.group(1))
        self.assertNotIn("overlays", gen_ids)
        m_cat_dom = re.search(r"local CAT_DOMAIN:.*?=\s*\{([\s\S]+?)\n\}", self.init_src)
        self.assertIsNotNone(m_cat_dom)
        mapped = dict(re.findall(r'(\w+)\s*=\s*"([^"]+)"', m_cat_dom.group(1)))
        for cid in gen_ids:
            self.assertIn(cid, mapped, f"Registry.general category '{cid}' missing in CAT_DOMAIN")

        # Alt+1..6 uses DOMAINS[idx] (bounded by #DOMAINS == 6)
        self.assertRegex(
            self.init_src,
            r'idx\s*>=\s*1\s+and\s+idx\s*<=\s*#DOMAINS[\s\S]*?Store\.set\("ui\.settings\.category",\s*d\.default_cat\)',
        )

        # Compatibility alias overlays -> bubbles and footer click jump to Sistema > Alterações
        self.assertIn('overlays = "bubbles"', self.init_src)
        footer_match = re.search(
            r'id\s*=\s*"settings_footer_status"[\s\S]*?on_click\s*=\s*function\(\)([\s\S]*?)end,',
            self.init_src,
        )
        self.assertIsNotNone(footer_match, "settings_footer_status handler missing")
        f_body = footer_match.group(1)
        self.assertIn('Store.set("ephemeral:settings.system_tab", "overrides")', f_body)
        self.assertIn('Store.set("ui.settings.category", "system")', f_body)

    def test_home_page_and_terminal_wiring(self) -> None:
        home_path = PAGES_DIR / "home.luau"
        self.assertTrue(home_path.is_file(), "settings/pages/home.luau missing")
        home_src = read_rel(home_path)
        self.assertTrue(home_src.startswith("--!strict"))
        self.assertEqual(re.findall(r'"#[0-9a-fA-F]{3,8}"', home_src), [])

        for token in (
            "home_env_card",
            "field_home_terminal",
            "services.terminal",
            "toggle_home_low_power",
            "appearance.low_power",
            "HyprApply.apply_low_power",
            "home_modified_summary",
            "btn_home_goto_overrides",
            "Store.list_profiles()",
            "btn_home_profile_apply_",
            "btn_home_goto_profiles",
        ):
            self.assertIn(token, home_src, f"home.luau missing '{token}'")

        self.assertIn("function Store.list_profiles()", self.store_src)

        # services.terminal wired across settings pages and overlays
        for p in (
            PAGES_DIR / "wallpaper.luau",
            PAGES_DIR / "system.luau",
            OVERLAYS_DIR / "Wallpaper.luau",
            OVERLAYS_DIR / "DockMenu.luau",
        ):
            self.assertIn('Store.get("services.terminal"', read_rel(p), f"{p.name} must read services.terminal")

    def test_split_overlay_pages_control_center_and_desktop_canvas(self) -> None:
        split_expected = {
            "dynamic_island": ["overlays.dynamic_island"],
            "desktop": ["overlays.desktop_canvas", "overlays.screen_frame"],
            "panels": [
                "overlays.position_mode",
                "overlays.geometry",
                "overlays.control_center",
                "overlays.translator",
                "overlays.system_monitor",
                "overlays.phone",
                "overlays.error_log",
            ],
            "bubbles": ["overlays.osd", "notifications.toasts", "overlays.recording_hud", "overlays.lock_screen"],
            "tools": [
                "overlays.expose",
                "overlays.scratchpad",
                "overlays.window_layout",
                "overlays.workspace_switcher",
                "overlays.utility",
                "overlays.screen_draw",
                "overlays.cheatsheet",
            ],
        }
        for page_id, prefixes in split_expected.items():
            page_path = PAGES_DIR / f"{page_id}.luau"
            self.assertTrue(page_path.is_file(), f"Split overlay page {page_id}.luau missing")
            src = read_rel(page_path)
            self.assertTrue(src.startswith("--!strict"), f"{page_id}.luau must be --!strict")
            self.assertEqual(re.findall(r'"#[0-9a-fA-F]{3,8}"', src), [])
            m_entry = re.search(rf'\{{[^}}]*\bid\s*=\s*"{page_id}"[^}}]*\}}', self.reg_src)
            self.assertIsNotNone(m_entry, f"Registry.general missing '{page_id}'")
            for pref in prefixes:
                self.assertIn(f'"{pref}"', m_entry.group(0), f"Registry entry '{page_id}' missing prefix '{pref}'")

        # Fallback overlays.luau redirects cleanly to bubbles
        fallback_src = read_rel(PAGES_DIR / "overlays.luau")
        self.assertTrue(fallback_src.startswith("--!strict"))
        self.assertIn('Zenith.import("settings/pages/bubbles")', fallback_src)

        # ControlCenter gates night light and game mode buttons
        panels_src = read_rel(PAGES_DIR / "panels.luau")
        self.assertIn('"overlays.control_center.show_night_light"', panels_src)
        self.assertIn('"overlays.control_center.show_game_mode"', panels_src)
        cc_src = read_rel(OVERLAYS_DIR / "ControlCenter.luau")
        self.assertIn('Store.get("overlays.control_center.show_night_light", true)', cc_src)
        self.assertIn('Store.get("overlays.control_center.show_game_mode", true)', cc_src)

        # DesktopCanvas persistent -> bottom layer and keyboard none
        desktop_src = read_rel(PAGES_DIR / "desktop.luau")
        self.assertIn('"overlays.desktop_canvas.persistent"', desktop_src)
        dc_src = read_rel(OVERLAYS_DIR / "DesktopCanvas.luau")
        self.assertIn('Store.get("overlays.desktop_canvas.persistent", true)', dc_src)
        self.assertIn('layer = if is_persistent then "bottom" else "overlay"', dc_src)
        self.assertIn('keyboard = if is_persistent then "none" else "on_demand"', dc_src)

    def test_surfaces_glass_and_motion_settings(self) -> None:
        app_cfg = self.cfg["appearance"]
        self.assertEqual(app_cfg["glass_opacity"], 0.78)
        self.assertEqual(app_cfg["border_opacity"], 0.35)
        self.assertFalse(app_cfg["reduced_motion"])
        self.assertFalse(app_cfg["low_power"])
        self.assertEqual(self.cfg["services"]["terminal"], "foot")
        self.assertTrue(self.cfg["overlays"]["desktop_canvas"]["persistent"])
        self.assertTrue(self.cfg["overlays"]["control_center"]["show_night_light"])
        self.assertTrue(self.cfg["overlays"]["control_center"]["show_game_mode"])
        self.assertEqual(self.cfg["hyprland"]["monitors"], {})
        self.assertEqual(self.cfg["hyprland"]["window_rules"], [])

        # theme.luau & overlay.luau & components.luau
        for key in ("glass_opacity", "border_opacity", "reduced_motion", "low_power"):
            self.assertIn(key, self.theme_src)
        self.assertIn('Store.get("appearance.glass_opacity", 0.78)', self.overlay_src)
        self.assertIn('Store.get("appearance.border_opacity", 0.35)', self.overlay_src)
        self.assertIn('Store.get("appearance.low_power", false)', self.overlay_src)
        self.assertIn("if Theme.reduced_motion then", self.comp_src)

        # appearance.luau controls + Registry.subitems.appearance
        app_src = read_rel(PAGES_DIR / "appearance.luau")
        for cid in (
            "slider_appearance_glass_opacity",
            "slider_appearance_border_opacity",
            "toggle_appearance_reduced_motion",
            "toggle_appearance_low_power",
        ):
            self.assertIn(cid, app_src)

    def test_hyprland_monitors_window_rules_and_renamed_subitems(self) -> None:
        # Renamed subitem labels in Registry.subitems.hyprland
        for expected_pair in (
            'id = "geral", label = "Disposição & Gaps"',
            'id = "decoracao", label = "Vidro & Efeitos"',
            'id = "regras", label = "Janelas & Regras"',
            'id = "overrides", label = "Monitores & Overrides"',
        ):
            self.assertIn(expected_pair, self.reg_src)

        # HyprApply monitor & window rule APIs
        for fn in (
            "function HyprApply.apply_low_power(",
            "function HyprApply.format_window_rule(",
            "function HyprApply.get_monitors(",
            "function HyprApply.apply_monitor(",
            "function HyprApply.reset_monitor(",
            "function HyprApply.get_window_rules(",
            "function HyprApply.add_window_rule(",
            "function HyprApply.remove_window_rule(",
        ):
            self.assertIn(fn, self.hypr_apply_src)

        # Interactive monitors UI in overrides.luau & window rules editor in regras.luau
        ov_src = read_rel(PAGES_DIR / "hyprland" / "overrides.luau")
        for token in ("btn_mon_apply_", "btn_mon_reset_", "HyprApply.apply_monitor", "HyprApply.reset_monitor"):
            self.assertIn(token, ov_src)

        regras_src = read_rel(PAGES_DIR / "hyprland" / "regras.luau")
        for token in (
            "field_hypr_rule_class",
            "chip_hypr_rule_action_",
            "field_hypr_rule_custom",
            "btn_hypr_add_rule",
            "btn_hypr_del_rule_",
            "HyprApply.add_window_rule",
            "HyprApply.remove_window_rule",
        ):
            self.assertIn(token, regras_src)

    def test_no_duplicate_tab_bars_and_complete_section_names(self) -> None:
        # All 6 categories with Registry.subitems have no inline tab_btn / tab_bar controls
        for fname in ("appearance.luau", "bar.luau", "dock.luau", "wallpaper.luau", "hyprland.luau", "system.luau"):
            src = read_rel(PAGES_DIR / fname)
            self.assertNotIn("make_tab_button", src, f"{fname} still defines make_tab_button")
            self.assertNotRegex(src, r'"tab_btn_\w+"', f"{fname} still renders duplicate inline tab buttons")

        # SECTION_NAMES in system.luau covers all domain/split sections
        sys_src = read_rel(PAGES_DIR / "system.luau")
        m_sec = re.search(r"local SECTION_NAMES:.*?=\s*\{([\s\S]+?)\n\}", sys_src)
        self.assertIsNotNone(m_sec, "SECTION_NAMES missing in system.luau")
        sec_keys = set(re.findall(r"(\w+)\s*=", m_sec.group(1)))
        for expected_key in (
            "appearance",
            "bar",
            "bubbles",
            "desktop",
            "dock",
            "dynamic_island",
            "home",
            "hyprland",
            "launcher",
            "panels",
            "system",
            "tools",
            "wallpaper",
        ):
            self.assertIn(expected_key, sec_keys, f"SECTION_NAMES missing '{expected_key}'")


if __name__ == "__main__":
    unittest.main()
