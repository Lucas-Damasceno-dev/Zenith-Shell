#!/usr/bin/env python3
"""
Testes de verificação automatizada para a Tarefa D22:
Dock: indicador de várias janelas e ciclo de foco (audits/dock_launcher_gaps_2026-11.md §3.2.1, §3.2.2):
1. dock.multi_window_indicator = "dots" (default; até 3 pontos de 4 px, gap 2, cor do papel atual do indicador) | "bar" (comportamento atual).
2. Clique em app com count > 1: cicla o foco entre as janelas daquele app.
3. Guarda o índice de ciclo em ephemeral:dock.cycle.<classe>.
4. Usa a ação de foco por endereço do engine (dispatch:focuswindow:address: / Zenith.dispatch("focuswindow", ...)).
5. Com 1 janela mantém window:toggle_minimize.
6. Os endereços de todas as janelas vêm de Zenith.Services.Clients() / Common.service("Clients") agrupados por classe.
7. Prévia inerte (Overlay.is_preview()).
8. Preserva IDs existentes, conformidade com design tokens e recursos anteriores (D11/D12).
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DOCK_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Dock.luau")
DOCK_PINS_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "core", "dock_pins.luau")


class TestD22DockMultiwindow(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with open(DOCK_PATH, "r", encoding="utf-8") as f:
            cls.src = f.read()
        if os.path.exists(DOCK_PINS_PATH):
            with open(DOCK_PINS_PATH, "r", encoding="utf-8") as f:
                cls.src += "\n" + f.read()

    def test_strict_mode(self):
        """Dock.luau deve ser estritamente tipado (--!strict)."""
        self.assertTrue(self.src.startswith("--!strict"), "Dock.luau deve começar com --!strict")

    def test_no_hardcoded_hex(self):
        """Não deve haver cores hexadecimais fixas fora de core/theme."""
        hex_matches = re.findall(r'#[0-9a-fA-F]{3,8}\b', self.src)
        self.assertEqual(hex_matches, [], f"Cores hex fixas encontradas: {hex_matches}")

    def test_no_literal_font_size(self):
        """Não deve haver font_size literal."""
        font_matches = re.findall(r'font_size\s*=\s*\d+', self.src)
        self.assertEqual(font_matches, [], f"font_size literais encontrados: {font_matches}")

    def test_multi_window_indicator_config(self):
        """dock.multi_window_indicator deve ler 'dots' como padrão (3.2.1)."""
        self.assertIn(
            'Store.get("dock.multi_window_indicator", "dots")',
            self.src,
            "Deve ler dock.multi_window_indicator com default 'dots'",
        )

    def test_multi_window_indicator_dots_rendering(self):
        """Quando multi_window_indicator for 'dots' e count > 1, renderizar até 3 pontos de 4px com gap 2."""
        # Deve checar count > 1 e multi_window_indicator == "dots"
        self.assertIn('run.count > 1', self.src, "Deve checar se o app possui mais de 1 janela")
        self.assertIn('multi_window_indicator == "dots"', self.src, "Deve checar modo dots")
        # Até 3 pontos
        self.assertRegex(
            self.src,
            r'math\.min\(\s*3\s*,\s*run\.count\s*\)',
            "Deve limitar a quantidade de pontos a no máximo 3",
        )
        # Dimensão de 4px e raio 2 nos pontos
        self.assertIn("width = 4", self.src, "Pontos devem ter width = 4")
        self.assertIn("height = 4", self.src, "Pontos devem ter height = 4")
        self.assertIn("border_radius = 2", self.src, "Pontos devem ter border_radius = 2")
        # Gap 2 entre os pontos
        self.assertIn("gap = 2", self.src, "Container de pontos deve ter gap = 2")
        # Cor do papel atual do indicador (Theme.primary / Theme.text_muted / transparent)
        self.assertIn("Theme.primary", self.src, "Indicador focado deve usar Theme.primary")
        self.assertIn("Theme.text_muted", self.src, "Indicador aberto deve usar Theme.text_muted")

    def test_multi_window_indicator_bar_fallback(self):
        """Modo 'bar' ou count == 1 deve manter o comportamento de barra/pílula anterior."""
        self.assertRegex(
            self.src,
            r'dot_w\s*=\s*if\s+focused\s+then\s+14\s+elseif\s+run\s+then\s+5\s+else\s+0',
            "Deve manter dot_w com 14px focado e 5px aberto para modo bar / 1 janela",
        )

    def test_running_apps_collects_addresses(self):
        """running_apps deve coletar os endereços de todas as janelas do app agrupadas por classe (3.2.2)."""
        self.assertIn("addresses = {}", self.src, "entry deve inicializar addresses como tabela")
        self.assertIn("table.insert(entry.addresses", self.src, "Deve inserir endereços em entry.addresses")
        self.assertIn("Common.service(\"Clients\")", self.src, "Deve consultar serviço Clients")

    def test_focus_cycling_ephemeral_key(self):
        """Ciclo de foco deve ler e armazenar o índice em ephemeral:dock.cycle.<classe>."""
        self.assertIn('"ephemeral:dock.cycle."', self.src, "Deve usar prefixo ephemeral:dock.cycle.")
        self.assertRegex(
            self.src,
            r'ephemeral:dock\.cycle\.\"\s*\.\.\s*string\.lower\(class\)',
            "Chave de ciclo deve usar string.lower(class)",
        )
        # 1-based modular cycling
        self.assertRegex(
            self.src,
            r'\(cur_idx\s*%\s*#addrs\)\s*\+\s*1',
            "Deve calcular o próximo índice ciclando sobre o total de janelas",
        )

    def test_focus_cycling_action(self):
        """Ciclo de foco deve disparar ação de foco por endereço do engine (dispatch:focuswindow:address:)."""
        self.assertIn(
            '"dispatch:focuswindow:address:"',
            self.src,
            "Deve referenciar o formato dispatch:focuswindow:address: aceito pelo engine",
        )
        self.assertTrue(
            'Zenith.dispatch("focuswindow"' in self.src or 'Zenith.dispatch' in self.src,
            "Deve despachar comando focuswindow via Zenith.dispatch",
        )

    def test_single_window_keeps_toggle_minimize(self):
        """Com 1 janela aberta, mantém window:toggle_minimize:<address>."""
        self.assertIn('"window:toggle_minimize:" .. run.address', self.src, "1 janela deve manter window:toggle_minimize")

    def test_preview_inert(self):
        """Prévia (is_prev) deve manter on_click nulo/inerte."""
        self.assertIn("if is_prev then nil", self.src, "on_click deve ser nil em preview")

    def test_preserved_existing_ids_and_structure(self):
        """IDs estruturais do Dock devem ser preservados."""
        for expected_id in [
            "zenith_dock",
            "zenith_dock_capsule",
            "zenith_dock_preview",
            "zenith_dock_preview_capsule",
            'id_prefix .. "pinned_"',
            'id_prefix .. "running_"',
        ]:
            self.assertIn(expected_id, self.src, f"ID/estrutura esperada ausente: {expected_id}")

    def test_preserved_d11_features(self):
        """Recursos de D11 (fixação e middle_click seguro) devem continuar presentes."""
        self.assertIn("resolve_desktop_app", self.src, "resolve_desktop_app deve continuar presente")
        self.assertIn('Store.get("dock.middle_click_action", "new_instance")', self.src)
        self.assertIn("DEFAULT_PINNED", self.src)


if __name__ == "__main__":
    unittest.main()
