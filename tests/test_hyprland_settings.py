#!/usr/bin/env python3
"""
Suíte de testes para a página nativa de configurações do Hyprland e módulo hypr_apply.
Valida rigorosamente:
1. --!strict no topo de core/hypr_apply.luau e settings/pages/hyprland.luau.
2. Zero cores hex fixas, zero Theme.border, zero chamadas a bash, sh -c, hyprctl ou Zenith.spawn.
3. Todas as chaves do catálogo existem e mapeiam para campos reais em config.json.
4. Registro de categoria em settings/registry.luau com id, module, prefixes e badge.
5. Declaração das assinaturas de serviço no zenith.d.luau.
6. Todos os toggles com ícones Nerd Font válidos e não-vazios.
"""

import json
import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ZENITH_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")
HYPR_APPLY_PATH = os.path.join(ZENITH_DIR, "core", "hypr_apply.luau")
HYPR_PAGE_PATH = os.path.join(ZENITH_DIR, "settings", "pages", "hyprland.luau")
HYPR_PAGE_DIR = os.path.join(ZENITH_DIR, "settings", "pages", "hyprland")
REGISTRY_PATH = os.path.join(ZENITH_DIR, "settings", "registry.luau")
ZENITH_D_PATH = os.path.join(ZENITH_DIR, "zenith.d.luau")
CONFIG_PATH = os.path.join(ZENITH_DIR, "config.json")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def read_hypr_page_files() -> list[tuple[str, str]]:
    files = [("settings/pages/hyprland.luau", read_file(HYPR_PAGE_PATH))]
    if os.path.isdir(HYPR_PAGE_DIR):
        for fname in sorted(os.listdir(HYPR_PAGE_DIR)):
            if fname.endswith(".luau"):
                files.append(
                    (f"settings/pages/hyprland/{fname}", read_file(os.path.join(HYPR_PAGE_DIR, fname)))
                )
    return files


class TestHyprlandSettings(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.hypr_apply_src = read_file(HYPR_APPLY_PATH)
        cls.hypr_page_files = read_hypr_page_files()
        cls.hypr_page_src = "\n".join(src for _, src in cls.hypr_page_files)
        cls.registry_src = read_file(REGISTRY_PATH)
        cls.zenith_d_src = read_file(ZENITH_D_PATH)
        with open(CONFIG_PATH, "r", encoding="utf-8") as f:
            cls.config = json.load(f)

    def test_strict_mode(self):
        """1. Todos os arquivos Luau do módulo devem iniciar com diretiva --!strict."""
        self.assertTrue(
            self.hypr_apply_src.startswith("--!strict"),
            "core/hypr_apply.luau deve iniciar com --!strict",
        )
        for name, src in self.hypr_page_files:
            self.assertTrue(
                src.startswith("--!strict"),
                f"{name} deve iniciar com --!strict",
            )

    def test_design_system_and_security_hygiene(self):
        """2. Zero cores hex, zero Theme.border em controles/cartões, zero chamadas shell/spawn/hyprctl."""
        hex_pattern = re.compile(r"#[0-9a-fA-F]{6}")
        border_pattern = re.compile(r"border_color\s*=.*?\bTheme\.border\b")
        shell_patterns = [
            re.compile(r"\bhyprctl\b"),
            re.compile(r"\bbash\b"),
            re.compile(r"\bsh\s+-c\b"),
            re.compile(r"\bZenith\.spawn\b"),
        ]

        for name, src in [("core/hypr_apply.luau", self.hypr_apply_src), *self.hypr_page_files]:
            hex_matches = hex_pattern.findall(src)
            self.assertEqual(
                hex_matches,
                [],
                f"Cores hex literais encontradas em {name}: {hex_matches}",
            )

            border_matches = border_pattern.findall(src)
            self.assertEqual(
                border_matches,
                [],
                f"Uso proibido de Theme.border encontrado em {name}: {border_matches}",
            )

            for sp in shell_patterns:
                matches = sp.findall(src)
                self.assertEqual(
                    matches,
                    [],
                    f"Chamada de shell/spawn externa proibida ({sp.pattern}) em {name}: {matches}",
                )

        # Regras de arquitetura das páginas de settings
        for name, src in self.hypr_page_files:
            self.assertNotIn(
                'Zenith.import("settings/init")',
                src,
                f"{name}: página de configurações não pode importar settings/init (evita ciclo)",
            )
            self.assertNotIn(
                "Zenith.TextInput(",
                src,
                f"{name}: campos de texto devem utilizar C.text_field em vez de TextInput cru",
            )

    def test_catalog_keys_exist_in_config(self):
        """3. Todas as chaves hyprland.* em HyprApply.CATALOG devem existir em config.json."""
        store_keys = re.findall(r'store_key\s*=\s*"([^"]+)"', self.hypr_apply_src)
        self.assertGreaterEqual(
            len(store_keys),
            34,
            f"Catálogo deve conter pelo menos 34 opções, encontrou {len(store_keys)}",
        )

        def lookup_config(key_path: str):
            curr = self.config
            for part in key_path.split("."):
                if not isinstance(curr, dict) or part not in curr:
                    return None
                curr = curr[part]
            return curr

        for k in store_keys:
            val = lookup_config(k)
            self.assertIsNotNone(
                val,
                f"Chave '{k}' declarada no catálogo não foi encontrada em config.json",
            )

    def test_registry_category(self):
        """4. settings/registry.luau deve registrar a categoria hyprland apontando para a página."""
        self.assertIn(
            'id = "hyprland"',
            self.registry_src,
            "Categoria 'hyprland' ausente no registro",
        )
        self.assertIn(
            'module = "settings/pages/hyprland"',
            self.registry_src,
            "Categoria 'hyprland' deve apontar para settings/pages/hyprland",
        )
        self.assertIn(
            'prefixes = { "hyprland" }',
            self.registry_src,
            "Categoria 'hyprland' deve definir prefixes = { 'hyprland' }",
        )
        self.assertIn(
            "badge = function()",
            self.registry_src,
            "Categoria 'hyprland' deve definir função badge dinâmica",
        )

    def test_zenith_d_service_signatures(self):
        """5. zenith.d.luau deve declarar as 4 novas funções de serviços Hyprland."""
        required_signatures = [
            "HyprGetOption: (key: string) -> any?",
            "hypr_get_option: (key: string) -> any?",
            "HyprSaveOverrides: (entries: { [string]: string }) -> (boolean, string?)",
            "hypr_save_overrides: (entries: { [string]: string }) -> (boolean, string?)",
            "HyprOverridesWired: () -> boolean",
            "hypr_overrides_wired: () -> boolean",
            "HyprReload: () -> boolean",
            "hypr_reload: () -> boolean",
        ]
        for sig in required_signatures:
            self.assertIn(
                sig,
                self.zenith_d_src,
                f"Assinatura '{sig}' ausente em zenith.d.luau",
            )

    def test_toggles_have_non_empty_icons(self):
        """6. Todos os toggles em settings/pages/hyprland.luau devem ter ícones não-vazios."""
        # Procura chamadas a C.toggle e hypr_toggle
        # Ex: hypr_toggle("id", "key", def, "icon", "label", "hint")
        toggle_calls = re.findall(
            r'(?:C\.toggle|hypr_toggle)\s*\(\s*"[^"]+"\s*,\s*"[^"]+"\s*,\s*(?:true|false)\s*,\s*"([^"]*)"',
            self.hypr_page_src,
        )
        self.assertGreaterEqual(
            len(toggle_calls),
            10,
            f"Esperava pelo menos 10 toggles declarados, encontrou {len(toggle_calls)}",
        )
        for icon in toggle_calls:
            self.assertTrue(
                len(icon.strip()) > 0,
                "Encontrado C.toggle ou hypr_toggle com ícone vazio!",
            )

    def test_presets_declared(self):
        """Garante a declaração dos 4 perfis rápidos normativos."""
        for pid in ["equilibrado", "performance", "suave", "minimal"]:
            self.assertIn(
                f'id = "{pid}"',
                self.hypr_apply_src,
                f"Preset '{pid}' ausente em HyprApply.PRESETS",
            )

    def test_dofile_snippet(self):
        """Garante o formato do snippet de persistência em DOFILE_SNIPPET."""
        self.assertIn(
            'pcall(dofile, os.getenv("HOME") .. "/.config/hypr/zenith-overrides.lua")',
            self.hypr_apply_src,
        )


if __name__ == "__main__":
    unittest.main()
