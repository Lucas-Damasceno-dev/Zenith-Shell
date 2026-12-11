#!/usr/bin/env python3
"""Deterministic anti-regression tests for deep settings search & tree subnavigation
(Appearance, Wallpaper, System + Registry.subitems keywords + jump-to-subtab).
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
SETTINGS_DIR = ZENITH_DIR / "settings"
REGISTRY_PATH = SETTINGS_DIR / "registry.luau"
INIT_PATH = SETTINGS_DIR / "init.luau"
APPEARANCE_PATH = SETTINGS_DIR / "pages" / "appearance.luau"
WALLPAPER_PATH = SETTINGS_DIR / "pages" / "wallpaper.luau"


def parse_subitems(reg_src: str) -> dict[str, list[dict[str, str]]]:
    m_sub = re.search(
        r"Registry\.subitems\s*=\s*\{([\s\S]+?)\n\}\s*::\s*\{\s*\[string\]:\s*\{\s*SubItem\s*\}\s*\}",
        reg_src,
    )
    assert m_sub is not None, "Registry.subitems block not found"
    sub_block = m_sub.group(1)

    parsed: dict[str, list[dict[str, str]]] = {}
    for m_cat in re.finditer(r"^\s{4}([a-z_]+)\s*=\s*\{([\s\S]+?)\n\s{4}\}", sub_block, re.MULTILINE):
        cat_id = m_cat.group(1)
        body = m_cat.group(2)
        items: list[dict[str, str]] = []
        for line in body.splitlines():
            m_id = re.search(r'\bid\s*=\s*"([^"]+)"', line)
            m_lbl = re.search(r'\blabel\s*=\s*"([^"]+)"', line)
            m_key = re.search(r'\bstore_key\s*=\s*"([^"]+)"', line)
            m_kw = re.search(r'\bkeywords\s*=\s*"([^"]*)"', line)
            if m_id and m_lbl and m_key:
                items.append(
                    {
                        "id": m_id.group(1),
                        "label": m_lbl.group(1),
                        "store_key": m_key.group(1),
                        "keywords": m_kw.group(1) if m_kw else "",
                    }
                )
        parsed[cat_id] = items
    return parsed


def normalize(s: str) -> str:
    accents = {
        "á": "a", "à": "a", "â": "a", "ã": "a", "é": "e", "ê": "e", "í": "i",
        "ó": "o", "ô": "o", "õ": "o", "ú": "u", "ç": "c",
        "Á": "a", "É": "e", "Í": "i", "Ó": "o", "Ú": "u", "Ç": "c",
        "Ã": "a", "Õ": "o", "Â": "a", "Ê": "e", "Ô": "o",
    }
    out = s.lower()
    for src_c, dst_c in accents.items():
        out = out.replace(src_c.lower(), dst_c)
    out = re.sub(r"[^\w\s]", "", out)
    return out


class TestSettingsDeepSearchTree(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.reg_src = REGISTRY_PATH.read_text(encoding="utf-8")
        cls.init_src = INIT_PATH.read_text(encoding="utf-8")
        cls.app_src = APPEARANCE_PATH.read_text(encoding="utf-8")
        cls.wp_src = WALLPAPER_PATH.read_text(encoding="utf-8")
        cls.subitems = parse_subitems(cls.reg_src)

    def test_strict_mode_preserved(self) -> None:
        for path, src in [
            ("registry.luau", self.reg_src),
            ("init.luau", self.init_src),
            ("appearance.luau", self.app_src),
            ("wallpaper.luau", self.wp_src),
        ]:
            self.assertTrue(src.startswith("--!strict"), f"{path} must start with --!strict")

    def test_treesubitem_and_subitem_have_keywords_field(self) -> None:
        self.assertRegex(self.reg_src, r"export type SubItem\s*=\s*\{[^}]*keywords:\s*string\?")
        self.assertRegex(self.reg_src, r"export type TreeSubItem\s*=\s*SubItem")
        self.assertRegex(self.init_src, r"type TreeSubItem\s*=\s*\{[^}]*keywords:\s*string\?")

    def test_existing_and_new_subitem_trees_and_keywords(self) -> None:
        expected_trees = {
            "appearance": ("ephemeral:settings.appearance_tab", ["all", "theme", "surfaces", "typography", "scale", "motion"]),
            "wallpaper": ("ephemeral:settings.wallpaper_tab", ["all", "gallery", "matugen", "paths"]),
            "system": ("ephemeral:settings.system_tab", ["all", "session", "profiles", "overrides", "services"]),
            "bar": ("ui.settings.bar_tab", ["formats", "geometry", "clusters", "behavior"]),
            "dock": ("ui.settings.dock_tab", ["all", "general", "behavior", "pinned"]),
            "hyprland": ("ui.settings.hyprland_tab", ["geral", "decoracao", "animacoes", "entrada", "regras", "overrides"]),
        }
        for cat_id, (store_key, ids) in expected_trees.items():
            self.assertIn(cat_id, self.subitems, f"Missing Registry.subitems entry '{cat_id}'")
            items = self.subitems[cat_id]
            self.assertEqual([i["id"] for i in items], ids, f"Unexpected subitem order/ids for '{cat_id}'")
            for item in items:
                self.assertEqual(item["store_key"], store_key)
                if item["id"] != "all":
                    self.assertTrue(
                        len(item["keywords"].strip()) > 0,
                        f"Subitem '{cat_id}/{item['id']}' must define non-empty keywords",
                    )

        # Spot-check required semantic keywords
        by_id = {cat: {i["id"]: i for i in items} for cat, items in self.subitems.items()}
        for word in ("blur", "shadow", "rounding"):
            self.assertIn(word, by_id["hyprland"]["decoracao"]["keywords"])
        for word in ("bezier", "speed", "velocidade"):
            self.assertIn(word, by_id["hyprland"]["animacoes"]["keywords"])
        for word in ("altura", "margem", "opacidade", "raio"):
            self.assertIn(word, by_id["bar"]["geometry"]["keywords"])
        for word in ("matugen", "catppuccin", "accent"):
            self.assertIn(word, by_id["appearance"]["theme"]["keywords"])
        for word in ("fonte", "tipografia", "fontui"):
            self.assertIn(word, normalize(by_id["appearance"]["typography"]["keywords"]))
        for word in ("escala", "zoom", "tokens"):
            self.assertIn(word, by_id["appearance"]["scale"]["keywords"])
        for word in ("galeria", "miniaturas", "random"):
            self.assertIn(word, by_id["wallpaper"]["gallery"]["keywords"])
        for word in ("matugen", "esquema", "m3"):
            self.assertIn(word, by_id["wallpaper"]["matugen"]["keywords"])
        for word in ("pasta", "script", "cache"):
            self.assertIn(word, by_id["wallpaper"]["paths"]["keywords"])
        for word in ("backup", "restaurar", "sincronizar"):
            self.assertIn(word, by_id["system"]["session"]["keywords"])
        for word in ("perfil", "exportar", "importar"):
            self.assertIn(word, by_id["system"]["profiles"]["keywords"])

    def test_registry_search_preserved_and_search_deep_implemented(self) -> None:
        self.assertIn("function Registry.search(query: string): { Category }", self.reg_src)
        self.assertIn("function Registry.search_deep(query: string): { DeepSearchResult }", self.reg_src)

        m_deep = re.search(r"function Registry\.search_deep\([\s\S]+?\nend", self.reg_src)
        self.assertIsNotNone(m_deep, "Registry.search_deep body not found")
        body = m_deep.group(0)
        self.assertIn("Registry.all()", body)
        self.assertIn("Registry.subitems[cat.id]", body)
        self.assertIn('sub.id ~= "all"', body)
        self.assertIn("Registry.matches(cat, query)", body)
        self.assertIn("subitem = sub", body)
        self.assertIn("subitem = nil", body)

        # Simulate deep search across parsed general categories + subitems
        gen_block = re.search(r"Registry\.general\s*=\s*\{([\s\S]+?)\}\s*::\s*\{\s*Category\s*\}", self.reg_src)
        self.assertIsNotNone(gen_block)
        cats = [
            {"id": m.group(1), "label": m.group(2), "keywords": m.group(3)}
            for m in re.finditer(
                r'\{\s*id\s*=\s*"([^"]+)",\s*icon\s*=\s*"[^"]*",\s*label\s*=\s*"([^"]+)"[\s\S]*?keywords\s*=\s*"([^"]*)"',
                gen_block.group(1),
            )
        ]

        def sim_search_deep(query: str) -> list[tuple[str, str | None]]:
            q = normalize(query)
            words = q.split()
            out: list[tuple[str, str | None]] = []
            for cat in cats:
                matched_sub = False
                if words:
                    for sub in self.subitems.get(cat["id"], []):
                        if sub["id"] == "all":
                            continue
                        hay = normalize(f"{sub['label']} {sub['keywords']} {cat['label']} {cat['id']}")
                        if all(w in hay for w in words):
                            out.append((cat["id"], sub["id"]))
                            matched_sub = True
                if not matched_sub:
                    cat_hay = normalize(f"{cat['label']} {cat['id']} {cat['keywords']}")
                    if all(w in cat_hay for w in words):
                        out.append((cat["id"], None))
            return out

        self.assertIn(("hyprland", "decoracao"), sim_search_deep("blur"))
        self.assertIn(("hyprland", "animacoes"), sim_search_deep("bezier"))
        self.assertEqual(sim_search_deep("fontUI")[0], ("appearance", "typography"))
        self.assertEqual(sim_search_deep("zoom")[0], ("appearance", "scale"))
        matugen_hits = sim_search_deep("matugen")
        self.assertIn(("appearance", "theme"), matugen_hits)
        self.assertIn(("wallpaper", "matugen"), matugen_hits)
        self.assertIn(("system", "profiles"), sim_search_deep("exportar"))
        # "all" subitem must never be returned by search_deep
        for _, sub_id in sim_search_deep("Tudo"):
            self.assertNotEqual(sub_id, "all")

    def test_init_deep_search_jump_and_default_subtabs(self) -> None:
        self.assertIn("Registry.search_deep(query)", self.init_src)
        self.assertIn("Registry.search_deep(q)[1]", self.init_src)
        self.assertIn('"nav_search_" .. cat.id .. "_" .. sub.id', self.init_src)
        self.assertIn('cat.label .. " › " .. sub.label', self.init_src)
        self.assertIn('"ephemeral:settings.tree." .. cat.id', self.init_src)
        self.assertIn("Store.set(res.subitem.store_key, res.subitem.id)", self.init_src)
        self.assertIn('Store.set("ui.settings.category", cat.id)', self.init_src)

        # on_submit delegates to select_deep_result(..., true) which clears SEARCH_KEY
        m_submit = re.search(r"on_submit\s*=\s*function\([^)]*\)([\s\S]+?)end,", self.init_src)
        self.assertIsNotNone(m_submit)
        self.assertIn("Registry.search_deep(q)[1]", m_submit.group(1))
        self.assertIn("select_deep_result(first, true)", m_submit.group(1))

        # Default subtabs & def_open
        for key, expected in [
            ("bar", "formats"),
            ("hyprland", "geral"),
            ("dock", "all"),
            ("appearance", "all"),
            ("wallpaper", "all"),
            ("system", "all"),
        ]:
            self.assertRegex(self.init_src, rf'{key}\s*=\s*"{expected}"')
        self.assertIn('cat.id == "appearance" and active_domain == "visual"', self.init_src)
        self.assertIn('cat.id == "system" and active_domain == "system"', self.init_src)

        # Breadcrumb dynamically formats Registry.subitems labels for appearance, wallpaper, system
        m_bc = re.search(r"local function build_breadcrumb\(([\s\S]+?)\nend", self.init_src)
        self.assertIsNotNone(m_bc)
        self.assertIn("default_subtab_for(cat.id, sublist)", m_bc.group(1))
        self.assertIn("table.insert(parts, sub.label)", m_bc.group(1))

    def test_appearance_page_subtab_filtering_and_tokens(self) -> None:
        self.assertIn('Store.get("ephemeral:settings.appearance_tab", "all")', self.app_src)
        self.assertIn('tab == "all" or tab == "theme"', self.app_src)
        self.assertIn('tab == "all" or tab == "surfaces"', self.app_src)
        self.assertIn('tab == "all" or tab == "typography"', self.app_src)
        self.assertIn('tab == "all" or tab == "scale"', self.app_src)
        self.assertIn('tab == "all" or tab == "motion"', self.app_src)
        self.assertIn("if show_theme then", self.app_src)
        self.assertIn("if show_surfaces then", self.app_src)
        self.assertIn("if show_typography then", self.app_src)
        self.assertIn("if show_scale then", self.app_src)
        self.assertIn("if show_motion then", self.app_src)
        # Duplicate inline tab bar removed (navigation controlled via Registry.subitems.appearance)
        self.assertNotIn('"tab_btn_appearance_"', self.app_src)
        # Fallback if unknown tab value
        self.assertIn("if not show_theme and not show_surfaces and not show_typography and not show_scale and not show_motion then", self.app_src)
        # Preserves existing required controls
        for req in ("appearance_swatches", "appearance_palette_source", "appearance_palette_tokens", "slider_appearance_ui_scale", "slider_appearance_glass_opacity", "toggle_appearance_reduced_motion"):
            self.assertIn(req, self.app_src)

    def test_wallpaper_page_subtab_filtering_and_tokens(self) -> None:
        self.assertIn('Store.get("ephemeral:settings.wallpaper_tab", "all")', self.wp_src)
        self.assertIn('tab == "all" or tab == "gallery"', self.wp_src)
        self.assertIn('tab == "all" or tab == "matugen"', self.wp_src)
        self.assertIn('tab == "all" or tab == "paths"', self.wp_src)
        self.assertIn("if show_gallery then", self.wp_src)
        self.assertIn("if show_matugen then", self.wp_src)
        self.assertIn("if show_paths then", self.wp_src)
        # Duplicate inline tab bar removed (navigation controlled via Registry.subitems.wallpaper)
        self.assertNotIn('"tab_btn_wallpaper_"', self.wp_src)
        self.assertIn("if not show_gallery and not show_matugen and not show_paths then", self.wp_src)
        # Preserves existing required controls
        for req in ("wallpaper_library_status", "preview_wallpaper_overlay", "chip_wallpaper_scheme_", "input_wallpaper_dir", "btn_gen_thumbs_settings"):
            self.assertIn(req, self.wp_src)


if __name__ == "__main__":
    unittest.main()
