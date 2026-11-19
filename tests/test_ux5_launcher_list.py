#!/usr/bin/env python3
"""
Testes de verificação estática para UX5:
Lista do Launcher contida em área rolável acima do rodapé, sem vazamento visual,
com respiro simétrico e rodapé que reflete launcher.tab_behavior.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
LAUNCHER_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Launcher.luau")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestUX5LauncherList(unittest.TestCase):
    def setUp(self):
        self.assertTrue(os.path.isfile(LAUNCHER_PATH), f"Arquivo não encontrado: {LAUNCHER_PATH}")
        self.src = read_file(LAUNCHER_PATH)

    def test_strict_mode(self):
        """Garante que Launcher.luau mantém a diretiva --!strict no topo."""
        self.assertTrue(self.src.startswith("--!strict"), "Launcher.luau deve ser --!strict")

    def test_scroll_container_properties(self):
        """Verifica se o container da lista de apps tem scroll_id, min_height = 0 e flex_grow = 1."""
        # Extrai o bloco do container launcher_apps_scroll
        match = re.search(r'id\s*=\s*"launcher_apps_scroll",[\s\S]*?children\s*=', self.src)
        self.assertIsNotNone(match, "Container launcher_apps_scroll não encontrado")
        block = match.group(0)

        self.assertIn('scroll_id = "launcher_apps_scroll"', block, "scroll_id ausente no container da lista")
        self.assertRegex(block, r'min_height\s*=\s*0', "min_height = 0 ausente no container da lista")
        self.assertRegex(block, r'flex_grow\s*=\s*1', "flex_grow = 1 ausente no container da lista")
        self.assertRegex(block, r'overflow\s*=\s*"scroll"', 'overflow = "scroll" ausente no container da lista')

    def test_footer_reads_tab_behavior(self):
        """Garante que o rodapé e a lógica do overlay lêem a chave launcher.tab_behavior."""
        pattern = r'Store\.get\(\s*"launcher\.tab_behavior",\s*"categories"\s*\)'
        matches = re.findall(pattern, self.src)
        self.assertGreaterEqual(
            len(matches),
            2,
            "launcher.tab_behavior deve ser lido tanto no Keys.on quanto na renderização do rodapé",
        )

    def test_footer_tab_hint_and_shortcuts(self):
        """Garante que o rodapé reflete launcher.tab_behavior ('tab categoria' e 'tab itens') e atalho ctrl+n/p."""
        # Deve conter ambas as strings para refletir o comportamento selecionado
        self.assertIn('"tab categoria"', self.src, "Hint 'tab categoria' ausente")
        self.assertIn('"tab itens"', self.src, "Hint 'tab itens' ausente")
        self.assertIn('"ctrl+n/p"', self.src, "Hint 'ctrl+n/p' ausente")
        self.assertIn('"↑↓ navegar"', self.src, "Hint '↑↓ navegar' ausente")
        self.assertIn('"↵ abrir"', self.src, "Hint '↵ abrir' ausente")
        self.assertIn('"esc fechar"', self.src, "Hint 'esc fechar' ausente")

    def test_footer_background_and_breathing_room(self):
        """Garante divisória hairline, fundo transparente sobre moldura glass e padding simétrico."""
        match = re.search(r'id\s*=\s*"launcher_footer",[\s\S]*?children\s*=', self.src)
        self.assertIsNotNone(match, "Container launcher_footer não encontrado")
        footer_block = match.group(0)

        self.assertIn('background = "transparent"', footer_block, "Rodapé deve ser transparente sobre a moldura glass")
        self.assertIn("background = Theme.hairline", self.src, "Divisória hairline acima do rodapé ausente")
        self.assertRegex(footer_block, r'margin\s*=\s*\{\s*top\s*=\s*\d+\s*\}', "Rodapé deve declarar margem superior explícita")

        # Verifica padding simétrico da janela
        window_match = re.search(r'"zenith_launcher_window"[\s\S]*?children\s*=', self.src)
        self.assertIsNotNone(window_match, "Janela zenith_launcher_window não encontrada")
        window_block = window_match.group(0)
        self.assertIn("bottom = 16", window_block, "Janela deve ter padding inferior simétrico (16px)")


if __name__ == "__main__":
    unittest.main()
