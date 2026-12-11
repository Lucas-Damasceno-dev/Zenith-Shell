#!/usr/bin/env python3
"""Anti-regression & contract tests for Settings core, navigation, geometry & shortcuts."""

from __future__ import annotations

import math
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
THEME_PATH = ZENITH_DIR / "core" / "theme.luau"
GEOMETRY_PATH = ZENITH_DIR / "settings" / "geometry.luau"
REGISTRY_PATH = ZENITH_DIR / "settings" / "registry.luau"
INIT_PATH = ZENITH_DIR / "settings" / "init.luau"


def strip_comments(src: str) -> str:
    return "\n".join(
        line for line in src.splitlines() if not line.lstrip().startswith("--")
    )


def calc_geometry(outputs: list[dict] | None, scale: float = 1.0) -> dict:
    s = scale if scale and scale > 0 else 1.0
    mon = None
    if outputs:
        for o in outputs:
            if o.get("focused"):
                mon = o
                break
        if mon is None:
            mon = outputs[0]

    w, h = 1040, 660
    if mon and "width" in mon and "height" in mon:
        w = max(720, min(1040, math.floor((mon["width"] / s) * 0.92)))
        h = max(480, min(660, math.floor((mon["height"] / s) * 0.88)))

    is_compact = w < 900
    sb = 206 if is_compact else 246
    padding = 28 if is_compact else 36
    content_width = w - sb - 28 - 12 if is_compact else w - sb - 48
    return {
        "width": w,
        "height": h,
        "sidebar_width": sb,
        "content_width": content_width,
        "padding": padding,
        "is_compact": is_compact,
    }


class TestSettingsCoreNav(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.theme_src = THEME_PATH.read_text(encoding="utf-8")
        cls.geom_src = GEOMETRY_PATH.read_text(encoding="utf-8")
        cls.reg_src = REGISTRY_PATH.read_text(encoding="utf-8")
        cls.init_src = INIT_PATH.read_text(encoding="utf-8")

    def test_strict_mode_and_hygiene(self):
        for name, src in [
            ("core/theme.luau", self.theme_src),
            ("settings/geometry.luau", self.geom_src),
            ("settings/registry.luau", self.reg_src),
            ("settings/init.luau", self.init_src),
        ]:
            self.assertTrue(src.startswith("--!strict"), f"{name} must start with --!strict")

        init_code = strip_comments(self.init_src)
        self.assertNotRegex(init_code, r'"#[0-9a-fA-F]{6}"')
        self.assertNotRegex(init_code, r"border_color\s*=.*?\bTheme\.border\b")
        self.assertNotRegex(init_code, r"\bfont_size\s*=\s*\d+")

    def test_geometry_no_overflow_across_resolutions(self):
        self.assertIn("local sb = if is_compact then 206 else 246", self.geom_src)
        self.assertIn("w - sb - 28 - 12", self.geom_src)
        self.assertIn("w - sb - 48", self.geom_src)
        self.assertIn("width = geom.sidebar_width,", self.init_src)
        self.assertNotIn("geom.sidebar_width + 26", self.init_src)

        for mon_w in [720, 800, 899, 900, 1024, 1280, 1366, 1440, 1920, 2560]:
            for scale in [1.0, 1.25, 1.5, 2.0]:
                g = calc_geometry([{"width": mon_w, "height": 900, "focused": True}], scale)
                total = g["sidebar_width"] + g["content_width"] + g["padding"]
                self.assertGreater(g["content_width"], 0)
                self.assertLessEqual(
                    total,
                    g["width"],
                    f"Overflow at mon_w={mon_w}, scale={scale}: {total} > {g['width']}",
                )
                self.assertEqual(g["width"] - total, 12)

        fb = calc_geometry([])
        self.assertEqual((fb["width"], fb["height"], fb["sidebar_width"], fb["content_width"]), (1040, 660, 246, 746))

    def test_theme_display_font_token(self):
        self.assertIn('display_font = "Inter Display"', self.theme_src)
        m_refresh = re.search(r"function Theme\.refresh\(\)(.*?)\nend", self.theme_src, re.DOTALL)
        self.assertIsNotNone(m_refresh)
        refresh_body = m_refresh.group(1)
        self.assertIn('Store.get("appearance.fontUI", "Inter")', refresh_body)
        self.assertIn('Theme.display_font = if font_str == "Inter" then "Inter Display" else font_str', refresh_body)

        self.assertIn("Theme.display_font", self.init_src)
        self.assertNotIn('"Inter Display"', self.init_src)

    def test_custom_domain_and_centralized_registry_subitems(self):
        # PRIMARY_WIDGETS dead code removed
        self.assertNotIn("PRIMARY_WIDGETS", self.reg_src)

        # custom mapped to widgets and reachable in widgets domain
        m_dom = re.search(r"local CAT_DOMAIN:.*?=\s*\{(.*?)\}", self.init_src, re.DOTALL)
        self.assertIsNotNone(m_dom)
        self.assertRegex(m_dom.group(1), r'custom\s*=\s*"widgets"')
        self.assertIn('domain_of(cat) == "widgets"', self.init_src)

        # Hardcoded subitem tables removed from init.luau
        self.assertNotIn("local BAR_SUBITEMS", self.init_src)
        self.assertNotIn("local DOCK_SUBITEMS", self.init_src)
        self.assertNotIn("local HYPR_SUBITEMS", self.init_src)
        self.assertIn("Registry.subitems", self.init_src)

        # Registry.subitems contains appearance, bar, dock, hyprland (overlays split into dedicated pages)
        m_sub = re.search(
            r"Registry\.subitems\s*=\s*\{([\s\S]+?)\n\}\s*::\s*\{\s*\[string\]:\s*\{\s*SubItem\s*\}\s*\}",
            self.reg_src,
        )
        self.assertIsNotNone(m_sub, "Registry.subitems table missing")
        sub_block = m_sub.group(1)

        expected = {
            "appearance": (["all", "theme", "surfaces", "typography", "scale", "motion"], "ephemeral:settings.appearance_tab"),
            "bar": (["formats", "geometry", "clusters", "behavior"], "ui.settings.bar_tab"),
            "dock": (["all", "general", "behavior", "pinned"], "ui.settings.dock_tab"),
            "hyprland": (["geral", "decoracao", "animacoes", "entrada", "regras", "overrides"], "ui.settings.hyprland_tab"),
        }
        for parent, (tabs, store_key) in expected.items():
            m_parent = re.search(rf"{parent}\s*=\s*\{{([\s\S]+?)\n    \}}", sub_block)
            self.assertIsNotNone(m_parent, f"Registry.subitems missing '{parent}'")
            p_body = m_parent.group(1)
            for t in tabs:
                self.assertIn(f'id = "{t}"', p_body)
            self.assertIn(f'store_key = "{store_key}"', p_body)

    def test_registry_reset_uses_store_batch(self):
        m_reset = re.search(r"function Registry\.reset\([^)]*\)(.*?)\nend", self.reg_src, re.DOTALL)
        self.assertIsNotNone(m_reset)
        body = m_reset.group(1)
        self.assertIn('Store.batch("Restaurar " .. c.label, function()', body)
        self.assertIn("Store.reset(path)", body)
        self.assertIn("Store.reset(p)", body)

    def test_domain_rail_modified_indicator_and_widgets_filter(self):
        self.assertIn("domain_modified", self.init_src)
        self.assertIn('"settings_domain_modified_" .. d.id', self.init_src)
        self.assertIn('"ephemeral:settings.widgets_filter"', self.init_src)
        self.assertIn('"settings_widgets_filter_" .. opt_id', self.init_src)
        for lbl in ("Todos", "Ativos", "Ocultos"):
            self.assertIn(f'label = "{lbl}"', self.init_src)
        self.assertIn('"nav_status_" .. cat.id', self.init_src)
        self.assertIn("if w_enabled then Theme.success else Theme.border", self.init_src)

    def test_footer_undo_save_feedback_and_tooltips(self):
        self.assertIn('tooltip = "Fechar (Esc)"', self.init_src)
        self.assertIn('tooltip = "Limpar busca"', self.init_src)
        self.assertIn('tooltip = "Desfazer (Ctrl+Z)"', self.init_src)
        self.assertIn('tooltip = "Salvar como padrão (Ctrl+S)"', self.init_src)
        self.assertIn('color = if can_undo then Theme.text else Theme.border', self.init_src)
        self.assertIn('cursor = if can_undo then "pointer" else nil', self.init_src)
        self.assertIn('hover_background = if can_undo then Theme.surface else nil', self.init_src)

        self.assertIn('"ephemeral:settings.footer_save_msg"', self.init_src)
        self.assertIn('"Salvo ✓"', self.init_src)
        self.assertIn('"Erro ao salvar"', self.init_src)
        self.assertIn("delay_fn(3000)", self.init_src)
        self.assertIn("elseif total_modified > 0 then Theme.primary", self.init_src)
        self.assertIn("else Theme.surface_variant", self.init_src)

    def test_breadcrumb_includes_domain_and_subitem(self):
        self.assertIn("function build_breadcrumb(", self.init_src)
        self.assertIn("domain_def.label ~= cat.breadcrumb", self.init_src)
        self.assertIn('table.concat(parts, " › ")', self.init_src)
        self.assertIn("build_breadcrumb(active, active_domain_def)", self.init_src)

    def test_keyboard_shortcuts_ctrl_s_escape_alt_domains(self):
        m_keys = re.search(r'Keys\.on\("settings",\s*function\([^)]*\)(.*?)\nend\)', self.init_src, re.DOTALL)
        self.assertIsNotNone(m_keys)
        keys_body = m_keys.group(1)

        # Ctrl+S saves with feedback
        self.assertRegex(keys_body, r'mods\.ctrl\s+and\s+\(key\s*==\s*"s"')
        self.assertIn("save_with_feedback()", keys_body)
        # Escape clears search when non-empty
        self.assertIn('key == "Escape" or key == "Esc"', keys_body)
        self.assertIn("Store.set(SEARCH_KEY, \"\")", keys_body)
        # Alt+1..7 navigates domains
        self.assertIn("mods and mods.alt and not mods.ctrl", keys_body)
        self.assertIn("idx >= 1 and idx <= #DOMAINS", keys_body)
        self.assertIn('Store.set("ui.settings.category", d.default_cat)', keys_body)
        # Preserved shortcuts
        self.assertIn('"focus:settings_search_input"', keys_body)
        self.assertIn("Store.undo()", keys_body)
        self.assertIn("Store.redo()", keys_body)
        self.assertIn("step_category(-1)", keys_body)
        self.assertIn("step_category(1)", keys_body)


if __name__ == "__main__":
    unittest.main()
