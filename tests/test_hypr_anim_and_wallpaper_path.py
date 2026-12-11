#!/usr/bin/env python3
"""Regressão determinística para:
1. Suporte nativo a hyprland.animations.speed (hypr_lua.rs + hypr_apply.luau + pages/hyprland.luau).
2. Autodetecção visível de wallpaper.script_path em pages/wallpaper.luau.
3. Integridade e sincronia de documentação em README.md e AGENTS.md.
"""

from __future__ import annotations

import json
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
HYPR_LUA_RS = ROOT / "crates" / "zenith-services" / "src" / "hypr_lua.rs"
HYPR_APPLY_LUAU = ROOT / "config" / "zenith" / "core" / "hypr_apply.luau"
HYPR_PAGE_LUAU = ROOT / "config" / "zenith" / "settings" / "pages" / "hyprland.luau"
WALLPAPER_PAGE_LUAU = ROOT / "config" / "zenith" / "settings" / "pages" / "wallpaper.luau"
PAGES_DIR = ROOT / "config" / "zenith" / "settings" / "pages"
REGISTRY_LUAU = ROOT / "config" / "zenith" / "settings" / "registry.luau"
CONFIG_JSON = ROOT / "config" / "zenith" / "config.json"
README_MD = ROOT / "README.md"
AGENTS_MD = ROOT / "AGENTS.md"


class TestHyprAnimAndWallpaperPath(unittest.TestCase):
    def test_hypr_lua_supports_animations_speed(self) -> None:
        src = HYPR_LUA_RS.read_text(encoding="utf-8")
        self.assertIn("fn animation_speed_to_lua", src)
        self.assertIn('"animations"', src)
        self.assertIn('"speed"', src)
        self.assertIn("!speed_mult.is_finite() || speed_mult <= 0.0", src)
        self.assertIn('hl.animation({{ leaf = \\"global\\", enabled = true, speed = {}, bezier = \\"default\\" }})', src)
        self.assertIn("fn test_keyword_animations_speed()", src)
        for sample in ('"1.0"', '"0.5"', '"2.0"', '"0"', '"-1.0"', '"nan"', '"inf"'):
            self.assertIn(f'legacy_keyword_to_lua("animations:speed", {sample})', src)

    def test_hypr_apply_catalog_has_animations_speed(self) -> None:
        src = HYPR_APPLY_LUAU.read_text(encoding="utf-8")
        self.assertRegex(
            src,
            r'\{\s*store_key\s*=\s*"hyprland\.animations\.speed"\s*,\s*hypr_key\s*=\s*"animations:speed"\s*,'
            r'\s*label\s*=\s*"[^"]+"\s*,\s*kind\s*=\s*"float"\s*,\s*default\s*=\s*1\.0\s*\}',
        )

    def test_hyprland_page_restores_stepper_hypr_anim_speed(self) -> None:
        anim_page = PAGES_DIR / "hyprland" / "animacoes.luau"
        self.assertTrue(anim_page.is_file(), "Submódulo pages/hyprland/animacoes.luau não encontrado")
        body = anim_page.read_text(encoding="utf-8")

        m = re.search(
            r'hypr_stepper\(\s*"stepper_hypr_anim_speed"\s*,\s*"hyprland\.animations\.speed"\s*,'
            r'\s*"[^"]+"\s*,\s*"[^"]+"\s*,\s*1\.0\s*,\s*0\.2\s*,\s*3\.0\s*,\s*0\.1\s*,\s*\{([^}]+)\}',
            body,
        )
        self.assertIsNotNone(m, "stepper_hypr_anim_speed ausente ou com bounds fora do contrato na aba animacoes")
        quick_vals = [float(x.strip()) for x in m.group(1).split(",") if x.strip()]
        self.assertEqual(quick_vals, [0.5, 1.0, 1.5, 2.0])
        for q in quick_vals:
            steps = (q - 0.2) / 0.1
            self.assertAlmostEqual(steps, round(steps), places=6)

        cfg = json.loads(CONFIG_JSON.read_text(encoding="utf-8"))
        self.assertEqual(cfg["hyprland"]["animations"]["speed"], 1.0)

    def test_wallpaper_script_path_autodetection_placeholder(self) -> None:
        src = WALLPAPER_PAGE_LUAU.read_text(encoding="utf-8")
        cfg = json.loads(CONFIG_JSON.read_text(encoding="utf-8"))
        self.assertEqual(cfg["wallpaper"]["script_path"], "")

        self.assertIn("local detected_script = resolve_script_path()", src)
        self.assertIn('local script_placeholder = "Auto: " .. detected_script', src)
        self.assertIn('"Auto: …/"', src)
        self.assertRegex(
            src,
            r'C\.text_field\(\s*"input_wallpaper_script"\s*,\s*"wallpaper\.script_path"\s*,\s*""\s*,'
            r'\s*"[^"]+"\s*,\s*"[^"]+"\s*,\s*script_placeholder\s*\)',
        )

    def test_docs_links_and_counts_in_sync(self) -> None:
        readme = README_MD.read_text(encoding="utf-8")
        agents = AGENTS_MD.read_text(encoding="utf-8")

        pages = sorted(p.stem for p in PAGES_DIR.glob("*.luau"))
        self.assertEqual(len(pages), 45)

        hypr_apply_src = HYPR_APPLY_LUAU.read_text(encoding="utf-8")
        catalog_block = re.search(r"HyprApply\.CATALOG\s*=\s*\{([\s\S]+?)\n\}\s*::\s*\{\s*CatalogEntry\s*\}", hypr_apply_src)
        self.assertIsNotNone(catalog_block, "HyprApply.CATALOG não encontrado")
        catalog_entries = re.findall(r"store_key\s*=", catalog_block.group(1))
        self.assertEqual(len(catalog_entries), 52)

        reg_src = REGISTRY_LUAU.read_text(encoding="utf-8")
        self.assertIn('id = "custom"', reg_src)

        # AGENTS.md sincronizado com opções HyprApply, custom, design-showcase e test_settings_controls_exhaustive
        for page in pages:
            self.assertIn(page, agents, f"Página '{page}' ausente da lista em AGENTS.md")
        self.assertIn("53 opções", agents)
        self.assertIn("`custom` em `Registry.general`", agents)
        self.assertIn("docs/design-showcase/", agents)
        self.assertIn("tests/test_settings_controls_exhaustive.py", agents)

        # README.md sincronizado com docs atuais e sem referências a docs removidos
        self.assertIn("docs/CONCAVE_BEZEL_SPEC.md", readme)
        self.assertIn("docs/design-showcase/", readme)
        self.assertIn("45 páginas", readme)
        self.assertIn("test_settings_controls_exhaustive.py", readme)
        for removed in (
            "ROADMAP.md",
            "QUICKSHELL_PARITY_MATRIX.md",
            "QUICKSHELL_MIGRATION_PLAYBOOK.md",
            "ARCHITECTURE_KNOWLEDGE_BASE.md",
            "CORE_ARCHITECTURE_EVOLUTION.md",
            "EMPIRICAL_TESTING_CHECKLIST.md",
            "IDEAS_AND_CONCEPTS.md",
            "DAILY_DRIVER_G1_G5.md",
            "docs/audits",
            "docs/settings-prototypes",
        ):
            self.assertNotIn(removed, readme, f"Referência removida '{removed}' ainda presente em README.md")
            self.assertNotIn(removed, agents, f"Referência removida '{removed}' ainda presente em AGENTS.md")

        # Zero links markdown locais quebrados e zero caminhos docs/... inexistentes em README.md e AGENTS.md
        for doc_name, text in (("README.md", readme), ("AGENTS.md", agents)):
            for m in re.finditer(r"\[[^\]]+\]\(([^)]+)\)", text):
                target = m.group(1).strip()
                if target.startswith(("http://", "https://", "#", "file://")):
                    continue
                target_path = target.split("#", 1)[0]
                self.assertTrue(
                    (ROOT / target_path).exists(),
                    f"Link markdown quebrado em {doc_name}: {target}",
                )
            for m in re.finditer(r"\bdocs/[A-Za-z0-9_./-]+", text):
                rel = m.group(0).rstrip("/")
                self.assertTrue(
                    (ROOT / rel).exists(),
                    f"Caminho docs/ inexistente em {doc_name}: {m.group(0)}",
                )


if __name__ == "__main__":
    unittest.main()
