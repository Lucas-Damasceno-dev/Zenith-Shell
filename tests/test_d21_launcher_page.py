#!/usr/bin/env python3
"""
Test suite for Task D21: Launcher Page - New Modes & History Reset.
Verifies compliance with item 2.2 from docs/audits/dock_launcher_gaps_2026-11.md:
1. config/zenith/settings/pages/launcher.luau starts with --!strict and exports LauncherPage.
2. Adherence to design system: no literal font_size or border_radius, no hardcoded hex colors.
3. Preserves all existing controls, keys, and IDs without regressions.
4. Calculator mode: C.toggle for launcher.enable_calc_mode with default true.
5. Web search fallback: C.toggle for launcher.web_search_fallback with default true.
6. Web search engine: C.chips for launcher.web_search_engine with default "https://duckduckgo.com/?q="
   and options DuckDuckGo, Google, Brave, Kagi, plus C.text_field for custom URL.
7. Tab key behavior: C.chips for launcher.tab_behavior with default "categories" and options "categories" | "items".
8. Usage history: Section "Histórico de uso" with C.confirm_button "Zerar contadores de abertura"
   that clears ui.launcher.counts and presents feedback in ephemeral:.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
LAUNCHER_PAGE_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "settings", "pages", "launcher.luau")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestD21LauncherPage(unittest.TestCase):
    def setUp(self):
        self.assertTrue(os.path.isfile(LAUNCHER_PAGE_PATH), f"Arquivo inexistente: {LAUNCHER_PAGE_PATH}")
        self.content = read_file(LAUNCHER_PAGE_PATH)

    def test_strict_mode_and_export(self):
        """launcher.luau deve ser --!strict e exportar a função LauncherPage."""
        self.assertTrue(self.content.startswith("--!strict"), "launcher.luau deve iniciar com --!strict")
        self.assertIn("return LauncherPage", self.content, "launcher.luau deve retornar LauncherPage")

    def test_no_literal_font_size_or_border_radius(self):
        """Não permite font_size ou border_radius numéricos fixos fora do Theme."""
        literal_fonts = re.findall(r"font_size\s*=\s*\d+", self.content)
        literal_radius = re.findall(r"border_radius\s*=\s*\d+", self.content)
        self.assertEqual(literal_fonts, [], f"font_size literal em launcher.luau: {literal_fonts}")
        self.assertEqual(literal_radius, [], f"border_radius literal em launcher.luau: {literal_radius}")

    def test_no_hardcoded_hex_colors(self):
        """Não permite cores hexadecimais literais fora de core/theme."""
        hex_matches = re.findall(r'"#[0-9a-fA-F]{3,8}"', self.content)
        self.assertEqual(hex_matches, [], f"Cores hex literais em launcher.luau: {hex_matches}")

    def test_preserves_existing_controls(self):
        """Preserva todos os controles, chaves e IDs pré-existentes da página."""
        expected_ids = [
            "settings_page_launcher",
            "preview_launcher",
            "stepper_launcher_width",
            "stepper_launcher_height",
            "stepper_launcher_max_results",
            "stepper_launcher_item_height",
            "chip_launcher_view_",
            "chip_launcher_sort_",
            "toggle_launcher_show_categories",
            "toggle_launcher_cmd_mode",
            "toggle_launcher_clear_close",
        ]
        for cid in expected_ids:
            self.assertIn(f'"{cid}"', self.content, f"Controle existente '{cid}' ausente em launcher.luau")

        expected_keys = [
            "launcher.width",
            "launcher.height",
            "launcher.max_results",
            "launcher.item_height",
            "launcher.view_mode",
            "launcher.sort_mode",
            "launcher.show_categories",
            "launcher.enable_cmd_mode",
            "launcher.clear_on_close",
        ]
        for key in expected_keys:
            self.assertIn(f'"{key}"', self.content, f"Chave existente '{key}' ausente em launcher.luau")

    def test_calculator_mode_toggle(self):
        """C.toggle para launcher.enable_calc_mode com default true e id estável."""
        self.assertIn('"launcher.enable_calc_mode"', self.content, "Chave launcher.enable_calc_mode ausente")
        self.assertIn('"toggle_launcher_calc_mode"', self.content, "ID toggle_launcher_calc_mode ausente")
        pattern = r'C\.toggle\(\s*"toggle_launcher_calc_mode"\s*,\s*"launcher\.enable_calc_mode"\s*,\s*true'
        self.assertRegex(self.content, pattern, "C.toggle para calc_mode com parâmetros divergentes")

    def test_web_search_fallback_toggle(self):
        """C.toggle para launcher.web_search_fallback com default true e id estável."""
        self.assertIn('"launcher.web_search_fallback"', self.content, "Chave launcher.web_search_fallback ausente")
        self.assertIn('"toggle_launcher_web_fallback"', self.content, "ID toggle_launcher_web_fallback ausente")
        pattern = r'C\.toggle\(\s*"toggle_launcher_web_fallback"\s*,\s*"launcher\.web_search_fallback"\s*,\s*true'
        self.assertRegex(self.content, pattern, "C.toggle para web_search_fallback com parâmetros divergentes")

    def test_web_search_engine_chips_and_text_field(self):
        """launcher.web_search_engine com C.chips (DDG, Google, Brave, Kagi) e C.text_field para URL própria."""
        self.assertIn('"launcher.web_search_engine"', self.content, "Chave launcher.web_search_engine ausente")
        self.assertIn('"chip_launcher_engine_"', self.content, "Prefixo chip_launcher_engine_ ausente")

        expected_engines = [
            ("DuckDuckGo", "https://duckduckgo.com/?q="),
            ("Google", "https://www.google.com/search?q="),
            ("Brave", "https://search.brave.com/search?q="),
            ("Kagi", "https://kagi.com/search?q="),
        ]
        for label, url in expected_engines:
            self.assertIn(f'value = "{url}"', self.content, f"URL do buscador '{url}' ausente nas opções")
            self.assertIn(f'label = "{label}"', self.content, f"Rótulo do buscador '{label}' ausente nas opções")

        # C.text_field para URL própria
        self.assertIn('"input_launcher_web_engine"', self.content, "ID input_launcher_web_engine ausente")
        pattern = r'C\.text_field\(\s*"input_launcher_web_engine"\s*,\s*"launcher\.web_search_engine"\s*,\s*"https://duckduckgo\.com/\?q="'
        self.assertRegex(self.content, pattern, "C.text_field para web_search_engine com parâmetros divergentes")

    def test_tab_behavior_chips(self):
        """C.chips para launcher.tab_behavior com default 'categories' e opções 'categories' | 'items'."""
        self.assertIn('"launcher.tab_behavior"', self.content, "Chave launcher.tab_behavior ausente")
        self.assertIn('"chip_launcher_tab_"', self.content, "Prefixo chip_launcher_tab_ ausente")
        self.assertIn('value = "categories"', self.content, "Opção 'categories' ausente em tab_behavior")
        self.assertIn('value = "items"', self.content, "Opção 'items' ausente em tab_behavior")

        pattern = r'C\.chips\(\s*"chip_launcher_tab_"\s*,\s*"launcher\.tab_behavior"\s*,\s*"categories"'
        self.assertRegex(self.content, pattern, "C.chips para tab_behavior com parâmetros divergentes")

    def test_usage_history_section_and_clear_button(self):
        """Seção 'Histórico de uso' com C.confirm_button 'Zerar contadores de abertura' limpando ui.launcher.counts."""
        self.assertIn('C.section("Histórico de uso"', self.content, "Seção 'Histórico de uso' ausente")
        self.assertIn('"Zerar contadores de abertura"', self.content, "Rótulo 'Zerar contadores de abertura' ausente")
        self.assertIn('"btn_launcher_clear_counts"', self.content, "ID btn_launcher_clear_counts ausente")

        # Garante que a limpeza apaga ui.launcher.counts
        self.assertIn('"ui.launcher.counts"', self.content, "ui.launcher.counts ausente na limpeza de histórico")

        # Garante registro de feedback em chave ephemeral:
        self.assertIn('"ephemeral:launcher.history_feedback"', self.content, "Feedback ephemeral:launcher.history_feedback ausente")
        self.assertIn('"launcher_history_feedback"', self.content, "Componente de texto do feedback ausente")


if __name__ == "__main__":
    unittest.main()
