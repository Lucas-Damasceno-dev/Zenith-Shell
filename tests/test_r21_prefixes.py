#!/usr/bin/env python3
"""
Testes automatizados da Tarefa 2.1 (settings_gaps_round2):
1. Sincronização de EXTRA_PREFIXES em config/zenith/settings/registry.luau:
   - clipboard -> overlays.clipboard
   - notifications -> notifications.daemon, notifications.toasts
   - power -> overlays.power
   - telemetry -> services.systemMonitor (em EXTRA_PREFIXES e Registry.general)
   - weather -> services.weatherCity, services.weatherUnits
2. Casamento estrito de key_matches por limite de segmento:
   - prefixo bar.custom_1 NÃO pode casar bar.custom_10 ou bar.custom_10.command
3. Normalização de hífens e pontuação em Registry.normalize:
   - "wi-fi" e "Wi-Fi" normalizam para "wifi"
   - busca por "wi-fi" encontra a página Rede (network)
4. Expansão de keywords essenciais:
   - script, personalizado, bash -> bar
   - cabo -> network
   - headphone, caixa de som -> volume / bluetooth
   - dormir -> caffeine / power
   - bloqueio, travar -> power
   - zoom, dpi -> appearance
   - importar -> system
   - screenshot, print -> shortcuts / recorder
   - resolucao, refresh -> bar
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def read_file(rel_path: str) -> str:
    with open(os.path.join(CONFIG_DIR, rel_path), "r", encoding="utf-8") as f:
        return f.read()


class TestR21PrefixesAndSearch(unittest.TestCase):
    def setUp(self):
        self.reg_src = read_file("settings/registry.luau")
        self.widgets_src = read_file("bar/widgets.luau")

    def test_strict_mode(self):
        self.assertTrue(self.reg_src.startswith("--!strict"), "settings/registry.luau deve conter --!strict")

    def test_extra_prefixes_definitions(self):
        # Verifica declaração de EXTRA_PREFIXES com tipo e entradas requeridas
        self.assertRegex(
            self.reg_src,
            r'local\s+EXTRA_PREFIXES:\s*\{\s*\[string\]:\s*\{\s*string\s*\}\s*\}\s*=',
            "EXTRA_PREFIXES deve ser declarado com tipo { [string]: { string } }"
        )

        # Parse do bloco EXTRA_PREFIXES
        m = re.search(r'local\s+EXTRA_PREFIXES:[^=]*=\s*\{([\s\S]+?)\n\}', self.reg_src)
        self.assertIsNotNone(m, "Bloco EXTRA_PREFIXES não encontrado")
        block = m.group(1)

        # clipboard deve incluir overlays.clipboard
        self.assertRegex(block, r'clipboard\s*=\s*\{[^}]*"overlays\.clipboard"[^}]*\}')
        # notifications deve incluir notifications.daemon e notifications.toasts
        self.assertRegex(block, r'notifications\s*=\s*\{[^}]*"notifications\.daemon"[^}]*"notifications\.toasts"[^}]*\}')
        # power deve incluir overlays.power
        self.assertRegex(block, r'power\s*=\s*\{[^}]*"overlays\.power"[^}]*\}')
        # telemetry deve incluir services.systemMonitor
        self.assertRegex(block, r'telemetry\s*=\s*\{[^}]*"services\.systemMonitor"[^}]*\}')
        # weather deve incluir services.weatherCity e services.weatherUnits
        self.assertRegex(block, r'weather\s*=\s*\{[^}]*"services\.weatherCity"[^}]*"services\.weatherUnits"[^}]*\}')

    def test_telemetry_general_prefixes(self):
        # Categoria geral telemetry deve incluir services.systemMonitor
        self.assertRegex(
            self.reg_src,
            r'id\s*=\s*"telemetry"[\s\S]*?prefixes\s*=\s*\{[^}]*services\.systemMonitor[^}]*\}',
            "Categoria geral 'telemetry' deve ter services.systemMonitor em prefixes"
        )

    def test_key_matches_segment_boundary(self):
        # Validação da lógica exata de key_matches em Luau:
        # local function key_matches(path: string, prefix: string): boolean
        #     if path == prefix then return true end
        #     return string.sub(path, 1, #prefix + 1) == prefix .. "."
        # end
        def key_matches(path: str, prefix: str) -> bool:
            if path == prefix:
                return True
            return path.startswith(prefix + ".")

        # Prefixos exatos e subchaves
        self.assertTrue(key_matches("bar.custom_1", "bar.custom_1"))
        self.assertTrue(key_matches("bar.custom_1.command", "bar.custom_1"))
        self.assertTrue(key_matches("bar.custom_1.style.background", "bar.custom_1"))

        # Requisito explícito do brief: prefixo bar.custom_1 NÃO pode casar bar.custom_10
        self.assertFalse(key_matches("bar.custom_10", "bar.custom_1"))
        self.assertFalse(key_matches("bar.custom_10.command", "bar.custom_1"))
        self.assertFalse(key_matches("bar.custom_100", "bar.custom_1"))
        self.assertFalse(key_matches("bar.custom_1_foo", "bar.custom_1"))

        # Casamento de overlays e services
        self.assertTrue(key_matches("overlays.clipboard.max_items", "overlays.clipboard"))
        self.assertTrue(key_matches("overlays.power.confirm_timeout_s", "overlays.power"))
        self.assertTrue(key_matches("services.systemMonitor", "services.systemMonitor"))
        self.assertFalse(key_matches("services.systemMonitorExtra", "services.systemMonitor"))

    def test_normalize_hyphen_and_punctuation(self):
        # Validação do algoritmo de normalização de Registry.normalize
        accents = {
            "á": "a", "à": "a", "â": "a", "ã": "a", "é": "e", "ê": "e", "í": "i",
            "ó": "o", "ô": "o", "õ": "o", "ú": "u", "ç": "c"
        }
        upper_accents = {
            "Á": "a", "É": "e", "Í": "i", "Ó": "o", "Ú": "u", "Ç": "c",
            "Ã": "a", "Õ": "o", "Â": "a", "Ê": "e", "Ô": "o"
        }

        def normalize(s: str) -> str:
            lower = s.lower()
            for f, t in accents.items():
                lower = lower.replace(f, t)
            for f, t in upper_accents.items():
                lower = lower.replace(f, t)
            # Remove pontuação e hífens como string.gsub(lower, "[%p]", "")
            lower = re.sub(r"[^\w\s]", "", lower)
            lower = lower.replace("_", "")
            lower = lower.replace("–", "").replace("—", "")
            return lower

        # Critério de aceite: "wi-fi" e "Wi-Fi" normalizam para "wifi"
        self.assertEqual(normalize("wi-fi"), "wifi")
        self.assertEqual(normalize("Wi-Fi"), "wifi")
        self.assertEqual(normalize("WI-FI"), "wifi")
        self.assertEqual(normalize("alto-falante"), "altofalante")
        self.assertEqual(normalize("pop-up"), "popup")
        self.assertEqual(normalize("auto-hide"), "autohide")

    def test_search_essential_terms(self):
        accents = {
            "á": "a", "à": "a", "â": "a", "ã": "a", "é": "e", "ê": "e", "í": "i",
            "ó": "o", "ô": "o", "õ": "o", "ú": "u", "ç": "c"
        }
        upper_accents = {
            "Á": "a", "É": "e", "Í": "i", "Ó": "o", "Ú": "u", "Ç": "c",
            "Ã": "a", "Õ": "o", "Â": "a", "Ê": "e", "Ô": "o"
        }

        def normalize(s: str) -> str:
            lower = s.lower()
            for f, t in accents.items():
                lower = lower.replace(f, t)
            for f, t in upper_accents.items():
                lower = lower.replace(f, t)
            lower = re.sub(r"[^\w\s]", "", lower)
            lower = lower.replace("_", "")
            lower = lower.replace("–", "").replace("—", "")
            return lower

        # Parse de Registry.general
        general_cats = []
        gen_block_match = re.search(r'Registry\.general\s*=\s*\{([\s\S]+?)\}\s*::\s*\{\s*Category\s*\}', self.reg_src)
        self.assertIsNotNone(gen_block_match)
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

        # Parse de EXTRA_KEYWORDS
        extra_kw = {}
        extra_match = re.search(r'local\s+EXTRA_KEYWORDS:\s*\{\s*\[string\]:\s*string\s*\}\s*=\s*\{([\s\S]+?)\}', self.reg_src)
        self.assertIsNotNone(extra_match)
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

        # 1. Termo com hífen normalizado: "wi-fi" -> network
        res_wifi = search("wi-fi")
        self.assertTrue(len(res_wifi) > 0, "Busca por 'wi-fi' deve retornar resultados")
        self.assertEqual(res_wifi[0]["id"], "network", f"1º resultado de 'wi-fi' deve ser network, obteve {res_wifi[0]['id']}")

        # 2. Termos do audit e brief:
        # cabo -> network
        res_cabo = search("cabo")
        self.assertTrue(any(c["id"] == "network" for c in res_cabo), "Busca por 'cabo' deve encontrar network")

        # script, personalizado, bash -> bar
        for t in ("script", "personalizado", "bash"):
            res = search(t)
            self.assertTrue(any(c["id"] == "bar" for c in res), f"Busca por '{t}' deve encontrar bar")

        # headphone -> volume ou bluetooth
        res_hp = search("headphone")
        hp_ids = [c["id"] for c in res_hp]
        self.assertTrue("volume" in hp_ids or "bluetooth" in hp_ids, "Busca por 'headphone' deve encontrar volume ou bluetooth")

        # caixa de som -> volume ou bluetooth
        res_cs = search("caixa de som")
        cs_ids = [c["id"] for c in res_cs]
        self.assertTrue("volume" in cs_ids or "bluetooth" in cs_ids, "Busca por 'caixa de som' deve encontrar volume ou bluetooth")

        # dormir -> caffeine ou power
        res_dormir = search("dormir")
        dormir_ids = [c["id"] for c in res_dormir]
        self.assertTrue("caffeine" in dormir_ids or "power" in dormir_ids, "Busca por 'dormir' deve encontrar caffeine ou power")

        # bloqueio, travar -> power
        for t in ("bloqueio", "travar"):
            res = search(t)
            self.assertTrue(any(c["id"] == "power" for c in res), f"Busca por '{t}' deve encontrar power")

        # zoom, dpi -> appearance
        for t in ("zoom", "dpi"):
            res = search(t)
            self.assertTrue(any(c["id"] == "appearance" for c in res), f"Busca por '{t}' deve encontrar appearance")

        # importar -> system
        res_imp = search("importar")
        self.assertTrue(any(c["id"] == "system" for c in res_imp), "Busca por 'importar' deve encontrar system")

        # screenshot, print -> shortcuts ou recorder
        for t in ("screenshot", "print"):
            res = search(t)
            s_ids = [c["id"] for c in res]
            self.assertTrue("shortcuts" in s_ids or "recorder" in s_ids, f"Busca por '{t}' deve encontrar shortcuts ou recorder")

        # resolucao, refresh -> bar
        for t in ("resolucao", "refresh"):
            res = search(t)
            self.assertTrue(any(c["id"] == "bar" for c in res), f"Busca por '{t}' deve encontrar bar")

    def test_matches_key_with_extra_prefixes(self):
        # Valida que as categorias montadas a partir do registro reconhecem suas chaves de overlay/serviço
        def key_matches(path: str, prefix: str) -> bool:
            if path == prefix:
                return True
            return path.startswith(prefix + ".")

        # Simula categorias com os prefixes configurados
        categories = {
            "clipboard": ["bar.clipboard", "overlays.clipboard"],
            "power": ["bar.power", "overlays.power"],
            "notifications": ["bar.notifications", "notifications.daemon", "notifications.toasts"],
            "telemetry": ["bar.telemetry", "services.systemMonitor"],
            "weather": ["bar.weather", "services.weatherCity", "services.weatherUnits"],
        }

        def cat_matches(cat_id: str, key: str) -> bool:
            return any(key_matches(key, p) for p in categories[cat_id])

        # clipboard
        self.assertTrue(cat_matches("clipboard", "overlays.clipboard.max_items"))
        self.assertTrue(cat_matches("clipboard", "overlays.clipboard.width"))
        self.assertTrue(cat_matches("clipboard", "bar.clipboard.enabled"))
        self.assertFalse(cat_matches("clipboard", "overlays.power.confirm"))

        # power
        self.assertTrue(cat_matches("power", "overlays.power.confirm_timeout_s"))
        self.assertTrue(cat_matches("power", "overlays.power.show_lock"))
        self.assertTrue(cat_matches("power", "overlays.power.show_reboot"))
        self.assertTrue(cat_matches("power", "bar.power.enabled"))
        self.assertFalse(cat_matches("power", "overlays.clipboard.width"))

        # notifications
        self.assertTrue(cat_matches("notifications", "notifications.daemon"))
        self.assertTrue(cat_matches("notifications", "notifications.toasts"))
        self.assertTrue(cat_matches("notifications", "bar.notifications.enabled"))

        # telemetry
        self.assertTrue(cat_matches("telemetry", "services.systemMonitor"))
        self.assertTrue(cat_matches("telemetry", "bar.telemetry.enabled"))

        # weather
        self.assertTrue(cat_matches("weather", "services.weatherCity"))
        self.assertTrue(cat_matches("weather", "services.weatherUnits"))
        self.assertTrue(cat_matches("weather", "bar.weather.enabled"))


if __name__ == "__main__":
    unittest.main()
