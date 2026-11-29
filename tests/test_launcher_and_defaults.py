#!/usr/bin/env python3
"""
Test suite for Launcher search states, icon fallback, and canonical defaults in config.json.

Verifies:
- Item 2: Launcher communicates "nenhum resultado" with line "Nenhum aplicativo para “<busca>”"
  above web search card when no apps are found (#filtered_apps == 0).
- Item 4: launcher/windows.luau uses Overlay.chip("WS " .. n) and Theme.hairline instead of Theme.border.
- Item 6: settings/components.luau C.chips wraps with flex_wrap = "wrap" when options count > 4.
- Item 7: config.json declares canonical defaults matching Store.get defaults:
  * bar.brightness.min_brightness = 5
  * bar.network.show_signal = false
  * bar.media.scroll_action = "track"
  * bar.media.right_click_action = "popup"
  * bar.weather.click_action = "popup:toggle:Weather"
"""

import json
import os
import re
import unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ZENITH_DIR = os.path.join(ROOT, "config", "zenith")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestLauncherAndDefaults(unittest.TestCase):
    def test_item2_launcher_empty_apps_message(self):
        """Launcher.luau must display 'Nenhum aplicativo para “<busca>”' above web search card when #filtered_apps == 0."""
        launcher_src = read_file(os.path.join(ZENITH_DIR, "overlays", "Launcher.luau"))
        self.assertIn(
            'Nenhum aplicativo para “" .. query .. "”',
            launcher_src,
            "Launcher.luau deve exibir 'Nenhum aplicativo para “<busca>”' quando nenhum app for encontrado",
        )
        self.assertIn(
            "#filtered_apps == 0",
            launcher_src,
            "Launcher.luau deve verificar '#filtered_apps == 0' antes de inserir o aviso",
        )
        # Verifica que o aviso é inserido antes do card de web search
        pos_msg = launcher_src.find('Nenhum aplicativo para “" .. query .. "”')
        pos_web_card = launcher_src.find("View.build_web_search_card")
        self.assertGreater(pos_msg, 0, "Aviso de nenhum app deve estar presente")
        self.assertGreater(pos_web_card, 0, "Card de web search deve estar presente")
        self.assertLess(
            pos_msg,
            pos_web_card,
            "Aviso de nenhum app deve ser inserido antes do card de busca na web",
        )

    def test_item3_view_icon_fallback(self):
        """launcher/view.luau must fall back to generic/category Nerd Font glyph instead of empty square (󰀻 -> 󰖲)."""
        view_src = read_file(os.path.join(ZENITH_DIR, "launcher", "view.luau"))
        self.assertIn(
            'if cat_icon == "󰀻" then',
            view_src,
            "launcher/view.luau deve interceptar glifo vazio '󰀻'",
        )
        self.assertIn(
            'cat_icon = "󰖲"',
            view_src,
            "launcher/view.luau deve usar glifo genérico '󰖲' no fallback",
        )

    def test_item4_windows_workspace_chip_and_hairline(self):
        """launcher/windows.luau must use Overlay.chip('WS ' .. ws_num) and Theme.hairline."""
        win_src = read_file(os.path.join(ZENITH_DIR, "launcher", "windows.luau"))

        # Overlay.chip para badge de workspace
        self.assertTrue(
            'Overlay.chip("WS " .. n)' in win_src or 'Overlay.chip("WS " .. ws_num)' in win_src,
            "launcher/windows.luau deve utilizar Overlay.chip('WS ' .. n) para o selo de workspace",
        )

        # Theme.hairline em vez de Theme.border
        self.assertIn(
            "border_color = Theme.hairline",
            win_src,
            "launcher/windows.luau deve usar Theme.hairline para contornos",
        )
        self.assertNotIn(
            "border_color = Theme.border",
            win_src,
            "launcher/windows.luau não deve conter referências residuais a Theme.border",
        )

    def test_item6_components_chips_flex_wrap(self):
        """C.chips in settings/components.luau must use flex_wrap = 'wrap' when #options > 4."""
        comp_src = read_file(os.path.join(ZENITH_DIR, "settings", "components.luau"))
        chips_match = re.search(
            r"function C\.chips\(id_prefix: string, key: string, default_val: any, options: \{ any \}\)(.*?)\bend\n\n",
            comp_src,
            re.DOTALL,
        )
        self.assertIsNotNone(chips_match, "Função C.chips não encontrada em components.luau")
        chips_body = chips_match.group(1)

        self.assertIn(
            "#options > 4",
            chips_body,
            "C.chips deve verificar se #options > 4",
        )
        self.assertIn(
            'flex_wrap = "wrap"',
            chips_body,
            "C.chips deve definir flex_wrap = 'wrap' quando #options > 4",
        )

    def test_item7_config_json_defaults_match_store_get(self):
        """config.json must declare canonical defaults that match Store.get in bar widgets."""
        config_path = os.path.join(ZENITH_DIR, "config.json")
        with open(config_path, "r", encoding="utf-8") as f:
            cfg = json.load(f)

        bar_cfg = cfg.get("bar", {})

        # 1. bar.brightness.min_brightness = 5
        self.assertEqual(
            bar_cfg.get("brightness", {}).get("min_brightness"),
            5,
            "bar.brightness.min_brightness deve ser 5 em config.json",
        )
        brightness_src = read_file(os.path.join(ZENITH_DIR, "bar", "brightness.luau"))
        self.assertIn('Store.get("bar.brightness.min_brightness", 5)', brightness_src)

        # 2. bar.network.show_signal = false
        self.assertIs(
            bar_cfg.get("network", {}).get("show_signal"),
            False,
            "bar.network.show_signal deve ser false em config.json",
        )
        network_src = read_file(os.path.join(ZENITH_DIR, "bar", "network.luau"))
        self.assertIn('Store.get("bar.network.show_signal", false)', network_src)

        # 3. bar.media.scroll_action = "track" and right_click_action = "popup"
        self.assertEqual(
            bar_cfg.get("media", {}).get("scroll_action"),
            "track",
            "bar.media.scroll_action deve ser 'track' em config.json",
        )
        self.assertEqual(
            bar_cfg.get("media", {}).get("right_click_action"),
            "popup",
            "bar.media.right_click_action deve ser 'popup' em config.json",
        )
        media_src = read_file(os.path.join(ZENITH_DIR, "bar", "media.luau"))
        self.assertIn('Store.get("bar.media.scroll_action", "track")', media_src)
        self.assertIn('Store.get("bar.media.right_click_action", "popup")', media_src)

        # 4. bar.weather.click_action = "popup:toggle:Weather"
        self.assertEqual(
            bar_cfg.get("weather", {}).get("click_action"),
            "popup:toggle:Weather",
            "bar.weather.click_action deve ser 'popup:toggle:Weather' em config.json",
        )
        weather_src = read_file(os.path.join(ZENITH_DIR, "bar", "weather.luau"))
        self.assertIn('Store.get("bar.weather.click_action", "popup:toggle:Weather")', weather_src)

    def test_item7_config_json_strict_formatting(self):
        """config.json must remain strictly alphabetical at all levels and 2-space indented."""
        config_path = os.path.join(ZENITH_DIR, "config.json")
        raw_json = read_file(config_path)
        cfg = json.loads(raw_json)

        def check_sorted(node, path=""):
            if isinstance(node, dict):
                keys = list(node.keys())
                self.assertEqual(keys, sorted(keys), f"Keys at '{path}' not sorted in config.json: {keys}")
                for k, v in node.items():
                    check_sorted(v, f"{path}.{k}" if path else k)
            elif isinstance(node, list):
                for idx, item in enumerate(node):
                    check_sorted(item, f"{path}[{idx}]")

        check_sorted(cfg)
        expected_json = json.dumps(cfg, indent=2, ensure_ascii=False) + "\n"
        self.assertEqual(raw_json, expected_json, "config.json deviates from canonical 2-space JSON formatting")

    def test_launcher_config_snapshot_caching(self):
        """Launcher.luau must snapshot Store configuration using Store.version() to avoid repeated FFI reads."""
        launcher_src = read_file(os.path.join(ZENITH_DIR, "overlays", "Launcher.luau"))
        self.assertIn("config_cache_version", launcher_src, "Launcher.luau deve manter versão de cache da configuração")
        self.assertIn("Store.version()", launcher_src, "Launcher.luau deve consultar Store.version()")
        self.assertIn("get_launcher_config", launcher_src, "Launcher.luau deve centralizar leitura de config em helper memoizado")
        self.assertIn("config_cache_version == store_ver", launcher_src, "Snapshot deve validar Store.version()")

    def test_launcher_apps_memoization_and_whole_index_cache(self):
        """Launcher.luau must memoize filtered_apps and cache whole_index without 2000-table allocations on keystrokes."""
        launcher_src = read_file(os.path.join(ZENITH_DIR, "overlays", "Launcher.luau"))
        self.assertIn("app_cache_store_ver", launcher_src, "Cache de apps deve validar versão do Store")
        self.assertIn("app_cache_launcher_fn", launcher_src, "Cache de apps deve validar referência da função Launcher")
        self.assertIn("app_cache_search_term", launcher_src, "Cache de apps deve validar termo de busca")
        self.assertIn("cached_filtered_apps", launcher_src, "Cache de apps filtrados deve existir")
        self.assertIn("whole_index_cache", launcher_src, "Índice completo de 2000 apps deve ser cacheado")
        self.assertIn("whole_index_store_ver", launcher_src, "Índice completo deve validar store_ver")
        self.assertIn("whole_index_launcher_fn", launcher_src, "Índice completo deve validar launcher_fn")

    def test_launcher_clients_selective_query_and_precomputation(self):
        """Launcher.luau must only query Services.Clients when needed, and precompute client fields before app loop."""
        launcher_src = read_file(os.path.join(ZENITH_DIR, "overlays", "Launcher.luau"))
        self.assertIn("needs_clients", launcher_src, "Launcher.luau deve ter guarda de modo para consulta de clients")
        self.assertIn("prepared_clients", launcher_src, "Launcher.luau deve pré-computar class_lower e title_lower dos clients")
        self.assertIn("class_lower = string.lower", launcher_src, "Deve pré-computar class_lower antes do loop de apps")
        self.assertIn("title_lower = string.lower", launcher_src, "Deve pré-computar title_lower antes do loop de apps")

    def test_apps_matches_category_plain_and_precompiled(self):
        """launcher/apps.luau must precompile category tokens and use plain text string.find."""
        apps_src = read_file(os.path.join(ZENITH_DIR, "launcher", "apps.luau"))
        self.assertIn("CATEGORY_TOKENS", apps_src, "apps.luau deve pré-compilar tokens de categoria")
        self.assertIn("string.find(haystack, token, 1, true)", apps_src, "apps.luau deve usar busca literal plain=true")

    def test_apps_count_key_cached(self):
        """launcher/apps.luau must cache exec -> count_key with maximum cap."""
        apps_src = read_file(os.path.join(ZENITH_DIR, "launcher", "apps.luau"))
        self.assertIn("count_key_cache", apps_src, "apps.luau deve manter cache para count_key")
        self.assertIn("COUNT_KEY_CACHE_MAX", apps_src, "apps.luau deve ter teto máximo de entradas no cache de count_key")

    def test_apps_filter_and_sort_lower_name_precomputed(self):
        """launcher/apps.luau must precompute lowercase app names outside table.sort."""
        apps_src = read_file(os.path.join(ZENITH_DIR, "launcher", "apps.luau"))
        self.assertIn("local lower_name", apps_src, "apps.luau deve pré-computar lower_name fora de table.sort")
        self.assertIn("lower_name[app] = string.lower(app.name or \"\")", apps_src, "lower_name deve mapear app para string.lower")


if __name__ == "__main__":
    unittest.main()
