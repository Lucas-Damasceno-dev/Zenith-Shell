#!/usr/bin/env python3
"""
Testes de verificação estática para frecência e envelhecimento do Launcher:
- Chave e default do toggle na página de configurações (launcher.score_frequency_boost).
- Limpeza de ui.launcher.counts e ui.launcher.last no botão de histórico.
- Uso de ui.launcher.last e score_frequency_boost no overlay Launcher.luau.
- Ordenação com busca não depende exclusivamente de #search_term == 0.
- Aplicação dos pesos de frecência (rank_pos - 3 * log(1+uses) * recência).
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
LAUNCHER_PAGE_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "settings", "pages", "launcher.luau")
LAUNCHER_OVERLAY_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Launcher.luau")
LAUNCHER_APPS_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "apps.luau")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestLauncherFrecency(unittest.TestCase):
    def setUp(self):
        self.assertTrue(os.path.isfile(LAUNCHER_PAGE_PATH), f"Arquivo não encontrado: {LAUNCHER_PAGE_PATH}")
        self.assertTrue(os.path.isfile(LAUNCHER_OVERLAY_PATH), f"Arquivo não encontrado: {LAUNCHER_OVERLAY_PATH}")
        self.assertTrue(os.path.isfile(LAUNCHER_APPS_PATH), f"Arquivo não encontrado: {LAUNCHER_APPS_PATH}")
        self.page_src = read_file(LAUNCHER_PAGE_PATH)
        self.overlay_src = read_file(LAUNCHER_OVERLAY_PATH)
        self.apps_src = read_file(LAUNCHER_APPS_PATH)

    def test_settings_page_toggle(self):
        """Toggle toggle_launcher_frequency_boost presente na página com chave launcher.score_frequency_boost e default true."""
        self.assertIn('"toggle_launcher_frequency_boost"', self.page_src)
        self.assertIn('"launcher.score_frequency_boost"', self.page_src)
        self.assertIn("Priorizar mais usados na busca", self.page_src)

        # Valida chamada C.toggle com id, chave e default true
        pattern = r'C\.toggle\(\s*"toggle_launcher_frequency_boost"\s*,\s*"launcher\.score_frequency_boost"\s*,\s*true'
        self.assertRegex(self.page_src, pattern, "C.toggle com parâmetros incorretos para frequency_boost")

    def test_settings_page_clear_history_clears_last(self):
        """Botão de zerar histórico limpa ui.launcher.counts e ui.launcher.last."""
        self.assertIn('"ui.launcher.counts"', self.page_src)
        self.assertIn('"ui.launcher.last"', self.page_src)
        self.assertIn('Store.reset("ui.launcher.last")', self.page_src)

    def test_overlay_reads_configuration_and_last_timestamps(self):
        """Launcher.luau lê a chave launcher.score_frequency_boost (default true) e ui.launcher.last."""
        self.assertIn('"launcher.score_frequency_boost"', self.overlay_src)
        self.assertIn('"ui.launcher.last"', self.overlay_src)

        # Leitura com default true
        pattern = r'Store\.get\(\s*"launcher\.score_frequency_boost"\s*,\s*true\)'
        self.assertRegex(self.overlay_src, pattern, "launcher.score_frequency_boost deve ser lido com default true")

    def test_overlay_ordering_with_search_not_only_empty_query(self):
        """Ordenação não é restrita exclusivamente a #search_term == 0."""
        # Deve haver lógica para busca ativa com score_frequency_boost
        self.assertIn("score_frequency_boost", self.overlay_src)
        self.assertIn("elseif score_frequency_boost", self.apps_src)

    def test_overlay_frecency_ranking_formula_and_recency(self):
        """Overlay aplica peso de uso logarítmico (peso=3) e cálculo de recência."""
        # math.log(1 + uses)
        self.assertRegex(self.apps_src, r"math\.log\(\s*1\s*\+\s*uses\s*\)")
        # Intervalos de recência: 7 dias (7 * 86400) e 30 dias (30 * 86400)
        self.assertIn("7 * 86400", self.apps_src)
        self.assertIn("30 * 86400", self.apps_src)
        # Fatores de decaimento: 0.6, 0.3 e 0.5 (sem last)
        self.assertIn("0.6", self.apps_src)
        self.assertIn("0.3", self.apps_src)
        self.assertIn("0.5", self.apps_src)

    def test_overlay_empty_search_uses_recency(self):
        """Com busca vazia e sort_mode == 'frequent', ordenação usa uses * recência."""
        pattern = r"uses\s*\*\s*rec"
        self.assertRegex(self.apps_src, pattern, "Busca vazia deve ponderar uses pela recência")


if __name__ == "__main__":
    unittest.main()
