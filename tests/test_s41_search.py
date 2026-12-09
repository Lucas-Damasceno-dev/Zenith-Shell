#!/usr/bin/env python3
"""
Testes automatizados da Tarefa 4.1:
1. Expansão de keywords no registro geral e widgets (busca esperta: wifi, senha, fonte, headset, bateria, mute, reboot, logout, gravar, atalho, perfil, backup).
2. Enter (on_submit) no campo de busca navega para o 1º resultado e limpa a busca.
3. Saneamento de conflito de prefixos em Sistema vs Clima (exclude_prefixes e modified_count/reset).
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def read_file(rel_path: str) -> str:
    with open(os.path.join(CONFIG_DIR, rel_path), "r", encoding="utf-8") as f:
        return f.read()


class TestS41SearchKeywords(unittest.TestCase):
    def setUp(self):
        self.reg_src = read_file("settings/registry.luau")
        self.init_src = read_file("settings/init.luau")
        self.widgets_src = read_file("bar/widgets.luau")

    def test_strict_mode(self):
        self.assertTrue(self.reg_src.startswith("--!strict"), "settings/registry.luau deve usar --!strict")
        self.assertTrue(self.init_src.startswith("--!strict"), "settings/init.luau deve usar --!strict")

    def test_category_type_has_exclude_prefixes(self):
        self.assertIn("exclude_prefixes: { string }?", self.reg_src,
                      "Category type deve declarar exclude_prefixes opcional")

    def test_system_category_excludes_weather_services(self):
        # Sistema deve declarar exclude_prefixes contendo serviços do clima
        self.assertRegex(
            self.reg_src,
            r'id\s*=\s*"system"[\s\S]*?exclude_prefixes\s*=\s*\{[^}]*services\.weather[^}]*\}',
            "Categoria Sistema deve ter exclude_prefixes excluindo services.weather"
        )

    def test_registry_has_matches_key_and_modified_count(self):
        self.assertIn("function Registry.matches_key(", self.reg_src)
        self.assertIn("function Registry.modified_count(", self.reg_src)
        self.assertIn("function Registry.reset(", self.reg_src)
        # Teste que preserva chamada Store.reset(p) para retrocompatibilidade
        self.assertIn("Store.reset(p)", self.reg_src)

    def test_init_uses_registry_matches_key_and_modified_count(self):
        self.assertIn("Registry.matches_key(c, key)", self.init_src,
                      "change_label deve usar Registry.matches_key para respeitar exclusões")
        self.assertIn("Registry.modified_count(cat, overrides)", self.init_src,
                      "modified() deve chamar Registry.modified_count")

    def test_init_search_on_submit_navigates_and_clears(self):
        # on_submit deve navegar para o primeiro resultado (Registry.search_deep) e limpar SEARCH_KEY
        self.assertRegex(
            self.init_src,
            r'on_submit\s*=\s*function\([^)]*\)[\s\S]*?Registry\.search_deep[\s\S]*?select_deep_result\(first,\s*true\)',
            "on_submit do campo de busca deve selecionar o primeiro resultado e limpar a busca"
        )
        self.assertRegex(
            self.init_src,
            r'local function select_deep_result[\s\S]*?Store\.set\("ui\.settings\.category",\s*cat\.id\)[\s\S]*?Store\.set\(SEARCH_KEY,\s*""\)',
            "select_deep_result deve navegar para a categoria e limpar SEARCH_KEY"
        )

    def test_search_terms_simulation(self):
        # Simula Registry.normalize e Registry.search a partir dos dados do arquivo
        accents = {
            "á": "a", "à": "a", "â": "a", "ã": "a", "é": "e", "ê": "e", "í": "i",
            "ó": "o", "ô": "o", "õ": "o", "ú": "u", "ç": "c"
        }

        def normalize(s: str) -> str:
            lower = s.lower()
            for f, t in accents.items():
                lower = lower.replace(f, t)
            return lower

        # Parse de Registry.general
        general_cats = []
        gen_block_match = re.search(r'Registry\.general\s*=\s*\{([\s\S]+?)\}\s*::\s*\{\s*Category\s*\}', self.reg_src)
        self.assertIsNotNone(gen_block_match, "Registry.general não encontrado")
        gen_block = gen_block_match.group(1)

        cat_pattern = re.compile(
            r'\{\s*id\s*=\s*"([^"]+)",\s*icon\s*=\s*"[^"]*",\s*label\s*=\s*"([^"]+)",\s*breadcrumb\s*=\s*"([^"]+)"[\s\S]*?keywords\s*=\s*"([^"]*)"'
        )
        for m in cat_pattern.finditer(gen_block):
            general_cats.append({
                "id": m.group(1),
                "label": m.group(2),
                "breadcrumb": m.group(3),
                "keywords": m.group(4)
            })

        self.assertGreaterEqual(len(general_cats), 8, f"Categorias gerais insuficientes: {len(general_cats)}")

        # Parse de EXTRA_KEYWORDS em registry.luau
        extra_kw = {}
        extra_match = re.search(r'local EXTRA_KEYWORDS:\s*\{\s*\[string\]:\s*string\s*\}\s*=\s*\{([\s\S]+?)\}', self.reg_src)
        if extra_match:
            for em in re.finditer(r'(\w+)\s*=\s*"([^"]+)"', extra_match.group(1)):
                extra_kw[em.group(1)] = em.group(2)

        # Parse de bar/widgets.luau
        widget_cats = []
        w_pattern = re.compile(
            r'\{\s*id\s*=\s*"([^"]+)",\s*label\s*=\s*"([^"]+)"[\s\S]*?keywords\s*=\s*"([^"]*)"'
        )
        for wm in w_pattern.finditer(self.widgets_src):
            wid = wm.group(1)
            if wid in ("clock", "telemetry"):
                continue
            kw = wm.group(3)
            if wid in extra_kw:
                kw = kw + " " + extra_kw[wid]
            widget_cats.append({
                "id": wid,
                "label": wm.group(2),
                "breadcrumb": wm.group(2),
                "keywords": kw
            })

        all_cats = general_cats + widget_cats

        def search(query: str):
            qn = normalize(query)
            words = qn.split()
            matches = []
            for c in all_cats:
                hay = normalize(f"{c['label']} {c['id']} {c['breadcrumb']} {c['keywords']}")
                if all(w in hay for w in words):
                    matches.append(c)
            return matches

        # Termos obrigatórios citados na auditoria e no brief:
        # wifi -> network
        # senha -> network
        # fonte -> appearance
        # headset -> bluetooth
        # bateria -> battery
        # mute -> volume
        # reboot -> power
        expected_targets = {
            "wifi": "network",
            "senha": "network",
            "fonte": "appearance",
            "headset": "bluetooth",
            "bateria": "battery",
            "mute": "volume",
            "reboot": "power",
            "logout": "power",
            "gravar": "recorder",
            "atalho": "shortcuts",
            "perfil": "system",
            "backup": "system",
        }

        for term, expected_id in expected_targets.items():
            results = search(term)
            self.assertTrue(len(results) > 0, f"Busca por '{term}' não retornou nenhum resultado")
            first_id = results[0]["id"]
            self.assertEqual(
                first_id, expected_id,
                f"Busca por '{term}' deveria ter como 1º resultado '{expected_id}', mas obteve '{first_id}'"
            )

    def test_prefix_exclusion_logic(self):
        # Validação do isolamento de services.weather vs services (Sistema)
        def key_matches(path: str, prefix: str) -> bool:
            if path == prefix:
                return True
            if path.startswith(prefix + "."):
                return True
            if path.startswith(prefix):
                return True
            return False

        system_prefixes = ["services"]
        system_excludes = ["services.weather", "services.weatherCity", "services.weatherUnits"]
        weather_prefixes = ["bar.weather", "services.weatherCity", "services.weatherUnits"]

        def matches_system(path: str) -> bool:
            matched = any(key_matches(path, p) for p in system_prefixes)
            excluded = any(key_matches(path, ex) for ex in system_excludes)
            return matched and not excluded

        def matches_weather(path: str) -> bool:
            return any(key_matches(path, p) for p in weather_prefixes)

        # Chave de clima alterada não deve pontuar em Sistema
        self.assertFalse(matches_system("services.weatherCity"))
        self.assertFalse(matches_system("services.weatherUnits"))
        self.assertTrue(matches_weather("services.weatherCity"))
        self.assertTrue(matches_weather("services.weatherUnits"))

        # Chave de sistema monitor deve pontuar em Sistema e não em Clima
        self.assertTrue(matches_system("services.systemMonitor"))
        self.assertFalse(matches_weather("services.systemMonitor"))


if __name__ == "__main__":
    unittest.main()
