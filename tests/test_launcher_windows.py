#!/usr/bin/env python3
"""
Testes de verificação estática e funcional para o alternador de janelas abertas no Launcher:
1. Chave launcher.enable_windows_search com default true e toggle correspondente em settings/pages/launcher.luau.
2. Modo prefixo "@" para listar apenas janelas abertas.
3. Uso seguro de Zenith.Services.Clients() com pcall.
4. Ação focus:<address> em itens de janela com IDs launcher_window_<n>.
5. Seção "JANELAS" e selo "WS <n>" na busca normal (máximo 3 janelas).
6. Isolamento do modo "@" (calculadora e busca web desligadas, sem chamada a Services.Launcher).
7. Estado vazio "Nenhuma janela aberta corresponde" no modo "@".
8. Regras de casamento (substring case-insensitive em title/class, filtro de class 'zenith' e address).
9. Ordenação correta: janela focada por último; demais por workspace e título.
10. Dados de amostra e ações inertes em modo preview (Overlay.is_preview()).
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
LAUNCHER_OVERLAY_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Launcher.luau")
LAUNCHER_WINDOWS_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "windows.luau")
LAUNCHER_PAGE_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "settings", "pages", "launcher.luau")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestLauncherWindows(unittest.TestCase):
    def setUp(self):
        self.assertTrue(os.path.isfile(LAUNCHER_OVERLAY_PATH), f"Arquivo ausente: {LAUNCHER_OVERLAY_PATH}")
        self.assertTrue(os.path.isfile(LAUNCHER_WINDOWS_PATH), f"Arquivo ausente: {LAUNCHER_WINDOWS_PATH}")
        self.assertTrue(os.path.isfile(LAUNCHER_PAGE_PATH), f"Arquivo ausente: {LAUNCHER_PAGE_PATH}")
        self.launcher_src = read_file(LAUNCHER_OVERLAY_PATH)
        self.windows_src = read_file(LAUNCHER_WINDOWS_PATH)
        self.page_src = read_file(LAUNCHER_PAGE_PATH)

    def test_strict_mode(self):
        """Garante que ambos os arquivos mantêm diretiva --!strict no topo."""
        self.assertTrue(self.launcher_src.startswith("--!strict"), "Launcher.luau deve iniciar com --!strict")
        self.assertTrue(self.page_src.startswith("--!strict"), "launcher.luau (página) deve iniciar com --!strict")

    def test_windows_search_key_and_default(self):
        """Verifica a leitura da chave launcher.enable_windows_search com default true."""
        pattern = r'Store\.get\(\s*"launcher\.enable_windows_search",\s*true\s*\)'
        self.assertRegex(
            self.launcher_src,
            pattern,
            "Launcher.luau deve ler 'launcher.enable_windows_search' com default true",
        )

    def test_settings_toggle_definition(self):
        """Verifica o toggle toggle_launcher_windows_search na página de configurações do Launcher."""
        self.assertIn('"toggle_launcher_windows_search"', self.page_src)
        self.assertIn('"launcher.enable_windows_search"', self.page_src)
        self.assertIn("Janelas abertas", self.page_src)
        self.assertIn(r'\"@\" busca e foca janelas', self.page_src)

        toggle_pattern = (
            r'C\.toggle\(\s*"toggle_launcher_windows_search"\s*,\s*'
            r'"launcher\.enable_windows_search"\s*,\s*true\s*,\s*'
            r'"🪟"\s*,\s*"Janelas abertas"\s*,\s*'
            r'"\\"@\\" busca e foca janelas"'
        )
        self.assertRegex(
            self.page_src,
            toggle_pattern,
            "Toggle toggle_launcher_windows_search deve ter parâmetros idênticos à especificação",
        )

    def test_at_prefix_mode_detection(self):
        """Verifica se o modo '@' é detectado pelo prefixo da query e respeita launcher.enable_windows_search."""
        self.assertIn("is_at_mode", self.launcher_src, "Variável is_at_mode ausente em Launcher.luau")
        # Detecta prefixo @
        at_pattern = r'string\.sub\(\s*query,\s*1,\s*1\s*\)\s*==\s*"@"'
        self.assertRegex(
            self.launcher_src,
            at_pattern,
            "Detecção do modo @ via string.sub(query, 1, 1) == '@' ausente",
        )
        # Respeita enable_windows_search
        self.assertIn("enable_windows_search", self.launcher_src)

    def test_services_clients_usage_with_pcall(self):
        """Verifica se Zenith.Services.Clients é consultado de forma protegida com pcall."""
        self.assertIn("Services.Clients", self.launcher_src, "Chamada a Services.Clients ausente em Launcher.luau")
        pcall_clients_pattern = r'pcall\(\s*function\(\)[\s\S]*?Services\.Clients[\s\S]*?end\s*\)'
        self.assertRegex(
            self.launcher_src,
            pcall_clients_pattern,
            "Services.Clients deve estar encapsulado em pcall para resiliência a falhas",
        )

    def test_focus_action_on_click(self):
        """Verifica se a ação gerada ao clicar em uma janela usa o prefixo focus:<address>."""
        focus_pattern = r'on_click\s*=\s*if\s+is_prev\s+then\s+nil\s+else\s*"focus:"\s*\.\.\s*\(?win\.address'
        self.assertRegex(
            self.windows_src,
            focus_pattern,
            "on_click do item de janela deve usar focus:<address> (e nil em preview)",
        )

    def test_window_item_ids(self):
        """Verifica se os itens de janela utilizam IDs no formato launcher_window_<n>."""
        self.assertIn('"launcher_window_"', self.windows_src, "Prefixo de id 'launcher_window_' ausente")
        id_pattern = r'id\s*=\s*"launcher_window_"\s*\.\.\s*tostring\('
        self.assertRegex(
            self.windows_src,
            id_pattern,
            "Itens de janela devem ter ID launcher_window_<n>",
        )

    def test_normal_search_section_and_ws_badge(self):
        """Verifica o rótulo de seção JANELAS e o selo WS <n> nos resultados de janelas."""
        self.assertIn('"JANELAS"', self.launcher_src, "Rótulo de seção 'JANELAS' ausente")
        self.assertIn('"launcher_section_windows"', self.launcher_src, "ID launcher_section_windows ausente")
        ws_badge_pattern = r'string\.format\(\s*"WS %d"'
        self.assertRegex(
            self.windows_src,
            ws_badge_pattern,
            "Selo com formato 'WS %d' ausente nos itens de janela",
        )

    def test_normal_search_window_limit(self):
        """Verifica que na busca normal o limite máximo de janelas exibidas é 3."""
        limit_pattern = r'math\.min\(\s*#matching_windows,\s*3\s*\)'
        self.assertRegex(
            self.launcher_src,
            limit_pattern,
            "Busca normal deve limitar janelas exibidas em no máximo 3",
        )

    def test_at_mode_empty_state_text(self):
        """Verifica mensagem do estado vazio específico do modo @."""
        self.assertIn(
            "Nenhuma janela aberta corresponde",
            self.launcher_src,
            "Mensagem 'Nenhuma janela aberta corresponde' ausente no Overlay.empty",
        )

    def test_at_mode_disables_calc_web_and_app_service(self):
        """Verifica que modo @ desliga calculadora, busca web e chamada ao Services.Launcher."""
        # Calculadora desligada em is_at_mode
        self.assertRegex(
            self.launcher_src,
            r'not\s+is_at_mode[\s\S]*?evaluate_calc',
            "Calculadora deve estar desligada no modo @",
        )
        # Busca web desligada em is_at_mode
        self.assertRegex(
            self.launcher_src,
            r'not\s+is_at_mode[\s\S]*?enable_web_search',
            "Busca na web deve estar desligada no modo @",
        )
        # Services.Launcher não chamado em is_at_mode
        self.assertRegex(
            self.launcher_src,
            r'not\s+is_at_mode[\s\S]*?Services\.Launcher',
            "Services.Launcher não deve ser chamado no modo @",
        )

    def test_window_filter_zenith_and_empty_address(self):
        """Verifica filtro que descarta janelas do próprio zenith e entradas sem address."""
        # Ignora class contendo 'zenith'
        self.assertIn('"zenith"', self.windows_src, "Checagem de class contendo 'zenith' ausente")
        # Checa address válido
        self.assertIn("#addr > 0", self.windows_src, "Checagem de address não-vazio ausente")

    def test_window_sorting_logic(self):
        """Verifica ordenação: janela focada por último; demais por workspace e título."""
        self.assertIn("a_focused ~= b_focused", self.windows_src, "Comparador de janela focada ausente")
        self.assertIn("return not a_focused", self.windows_src, "Janela focada deve ir por último")
        self.assertIn("ws_a ~= ws_b", self.windows_src, "Comparador de workspace ausente")
        self.assertIn("return ws_a < ws_b", self.windows_src, "Workspace deve ordenar crescente")

    def test_preview_sample_windows(self):
        """Verifica 2 janelas de amostra para modo preview (Overlay.is_preview())."""
        self.assertIn("SAMPLE_WINDOWS", self.windows_src, "SAMPLE_WINDOWS ausente em Launcher.luau")
        sample_windows_match = re.search(r"local SAMPLE_WINDOWS\s*=\s*\{.*?\n\}", self.windows_src, re.DOTALL)
        self.assertIsNotNone(sample_windows_match, "Bloco SAMPLE_WINDOWS não encontrado")
        addresses = re.findall(r'address\s*=\s*"([^"]+)"', sample_windows_match.group(0))
        self.assertEqual(len(addresses), 2, f"Esperado exatamente 2 janelas de amostra, encontrados: {addresses}")

    def test_design_system_and_truncation(self):
        """Garante truncamento de texto longo e ausência de cores hex fixas nos componentes de janela."""
        build_fn_match = re.search(
            r"local function build_window_item[\s\S]*?^end",
            self.windows_src,
            re.MULTILINE,
        )
        self.assertIsNotNone(build_fn_match, "Função build_window_item não encontrada")
        fn_body = build_fn_match.group(0)

        # Sem cores hex fixas
        hex_colors = re.findall(r'"#[0-9a-fA-F]{3,8}"', fn_body)
        self.assertEqual(hex_colors, [], f"Cores hex literais em build_window_item: {hex_colors}")

        # truncate = true em textos de título e classe
        truncate_count = len(re.findall(r"truncate\s*=\s*true", fn_body))
        self.assertGreaterEqual(truncate_count, 2, "build_window_item deve ter truncate = true em título e classe")


if __name__ == "__main__":
    unittest.main()
