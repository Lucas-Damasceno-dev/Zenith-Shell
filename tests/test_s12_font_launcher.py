#!/usr/bin/env python3
"""
Testes de verificação estática para a Tarefa 1.2:
- Fonte da UI (appearance.fontUI) na página Aparência com text_field e chips de sugestão.
- Cobertura completa de controles para chaves launcher.* lidas por overlays/Launcher.luau.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")
APPEARANCE_PATH = os.path.join(CONFIG_DIR, "settings", "pages", "appearance.luau")
LAUNCHER_PAGE_PATH = os.path.join(CONFIG_DIR, "settings", "pages", "launcher.luau")
LAUNCHER_OVERLAY_PATH = os.path.join(CONFIG_DIR, "overlays", "Launcher.luau")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestS12FontLauncher(unittest.TestCase):
    def setUp(self):
        self.assertTrue(os.path.isfile(APPEARANCE_PATH), f"Arquivo inexistente: {APPEARANCE_PATH}")
        self.assertTrue(os.path.isfile(LAUNCHER_PAGE_PATH), f"Arquivo inexistente: {LAUNCHER_PAGE_PATH}")
        self.assertTrue(os.path.isfile(LAUNCHER_OVERLAY_PATH), f"Arquivo inexistente: {LAUNCHER_OVERLAY_PATH}")
        self.appearance_src = read_file(APPEARANCE_PATH)
        self.launcher_page_src = read_file(LAUNCHER_PAGE_PATH)
        self.launcher_overlay_src = read_file(LAUNCHER_OVERLAY_PATH)

    def test_appearance_strict_mode(self):
        """Verifica se appearance.luau declara --!strict no cabeçalho."""
        self.assertTrue(self.appearance_src.startswith("--!strict"), "appearance.luau deve ser --!strict")

    def test_appearance_font_ui_field(self):
        """Verifica a presença do campo text_field para appearance.fontUI."""
        self.assertIn('"input_appearance_font_ui"', self.appearance_src, "input_appearance_font_ui ausente")
        self.assertIn('"appearance.fontUI"', self.appearance_src, "appearance.fontUI ausente em appearance.luau")
        self.assertIn('"JetBrainsMono Nerd Font"', self.appearance_src, "Default canônico JetBrainsMono Nerd Font ausente")

        # Verifica chamada C.text_field com parâmetros corretos
        pattern = r'C\.text_field\(\s*"input_appearance_font_ui"\s*,\s*"appearance\.fontUI"\s*,\s*"JetBrainsMono Nerd Font"'
        self.assertRegex(self.appearance_src, pattern, "C.text_field para fontUI com parâmetros divergentes")

    def test_appearance_font_chips(self):
        """Verifica os chips de sugestão de fontes comuns (variantes Nerd Font instaladas)."""
        self.assertIn('"chip_appearance_font_"', self.appearance_src, "Prefixo de chips chip_appearance_font_ ausente")
        for font in ["JetBrainsMono Nerd Font", "JetBrainsMono Nerd Font Mono"]:
            self.assertIn(f'value = "{font}"', self.appearance_src, f"Chip de sugestão para fonte '{font}' ausente")
            self.assertIn(f'value = "{font}"', self.appearance_src, f"Rótulo do chip para fonte '{font}' ausente")

    def test_appearance_typography_section(self):
        """Verifica se existe a seção Tipografia em appearance.luau."""
        self.assertIn('C.section("Tipografia"', self.appearance_src, "Seção Tipografia ausente em appearance.luau")

    def test_launcher_page_strict_mode(self):
        """Verifica se launcher.luau declara --!strict."""
        self.assertTrue(self.launcher_page_src.startswith("--!strict"), "launcher.luau deve ser --!strict")

    def test_all_launcher_keys_from_overlay_are_controlled(self):
        """Verifica que TODAS as chaves launcher.* lidas pelo overlay possuem controle na página Launcher."""
        # Extrai todas as chaves launcher.* lidas no overlay via Store.get("launcher.<chave>", ...)
        overlay_keys = set(re.findall(r'Store\.get\("(launcher\.[\w]+)"', self.launcher_overlay_src))
        self.assertTrue(len(overlay_keys) >= 8, f"Poucas chaves encontradas no overlay: {overlay_keys}")

        expected_overlay_keys = {
            "launcher.width",
            "launcher.height",
            "launcher.max_results",
            "launcher.item_height",
            "launcher.view_mode",
            "launcher.sort_mode",
            "launcher.show_categories",
            "launcher.enable_cmd_mode",
        }
        self.assertTrue(expected_overlay_keys.issubset(overlay_keys), f"Overlay não lê todas as chaves esperadas: {overlay_keys}")

        for k in overlay_keys:
            self.assertIn(f'"{k}"', self.launcher_page_src, f"Chave {k} lida em overlays/Launcher.luau sem controle em settings/pages/launcher.luau")

    def test_launcher_clear_on_close_controlled(self):
        """Verifica que launcher.clear_on_close também é controlado na página."""
        self.assertIn('"launcher.clear_on_close"', self.launcher_page_src, "launcher.clear_on_close ausente em launcher.luau")
        self.assertIn('"toggle_launcher_clear_close"', self.launcher_page_src, "toggle_launcher_clear_close ausente em launcher.luau")

    def test_launcher_controls_stable_ids(self):
        """Verifica ids estáveis dos controles na página launcher.luau."""
        expected_ids = [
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
            self.assertIn(f'"{cid}"', self.launcher_page_src, f"ID de controle {cid} ausente em launcher.luau")

    def test_no_literal_font_size_or_border_radius(self):
        """Garante aderência aos design tokens (sem font_size ou border_radius numéricos fixos fora do Theme)."""
        font_pattern = re.compile(r"font_size\s*=\s*\d+")
        radius_pattern = re.compile(r"border_radius\s*=\s*\d+")

        self.assertEqual(font_pattern.findall(self.launcher_page_src), [], "font_size literal em launcher.luau")
        self.assertEqual(radius_pattern.findall(self.launcher_page_src), [], "border_radius literal em launcher.luau")

    def test_no_raw_hex_colors(self):
        """Garante que não foram introduzidas cores hex hardcoded."""
        hex_pattern = re.compile(r'"#[0-9a-fA-F]{3,8}"')
        self.assertEqual(hex_pattern.findall(self.launcher_page_src), [], "Cor hex literal em launcher.luau")


if __name__ == "__main__":
    unittest.main()
