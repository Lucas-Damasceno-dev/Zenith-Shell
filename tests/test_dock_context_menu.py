#!/usr/bin/env python3
"""
Testes de verificação automatizada para o Menu de Contexto do Dock:
1. dock.enable_context_menu (default true). Desligado = comportamento antigo preservado.
2. Toggle toggle_dock_context_menu na seção 'Comportamento' de settings/pages/dock.luau.
3. Clique direito no ícone do dock grava em ephemeral:dock.menu e abre popup:toggle:DockMenu.
4. Clique direito no fundo do dock com menu ativo limpa ephemeral:dock.menu e abre DockMenu; desligado abre Settings.
5. Overlay DockMenu:
   - Ancorado na base, centrado, margins.bottom derivado de dock.height + 8, largura 280, keyboard = on_demand.
   - Lista janelas do app via Zenith.Services.Clients() com pcall, cada item com focus:<address>.
   - Botão 'Nova janela' com launch:<exec> (oculto sem exec).
   - Botão 'Fixar no dock' / 'Desafixar do dock' reutilizando lógica compartilhada do Dock.
   - Botão 'Fechar todas as janelas' com closewindow / dispatch:closewindow:address: e estilo danger.
   - Sem app em ephemeral:dock.menu exibe Overlay.empty e botão para Configurações do dock.
   - Overlay.register("DockMenu", ...) com prévia inerte (2 janelas de amostra).
6. Conformidade estrita: --!strict, design tokens (sem hex fixo fora de core/theme).
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DOCK_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Dock.luau")
DOCK_MENU_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "DockMenu.luau")
DOCK_PAGE_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "settings", "pages", "dock.luau")
DOCK_PINS_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "core", "dock_pins.luau")


class TestDockContextMenu(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with open(DOCK_PATH, "r", encoding="utf-8") as f:
            cls.dock_src = f.read()
        with open(DOCK_MENU_PATH, "r", encoding="utf-8") as f:
            cls.menu_src = f.read()
        with open(DOCK_PAGE_PATH, "r", encoding="utf-8") as f:
            cls.page_src = f.read()
        with open(DOCK_PINS_PATH, "r", encoding="utf-8") as f:
            cls.pins_src = f.read()

    def test_strict_mode(self):
        """Todos os arquivos Luau alterados/criados devem começar com --!strict."""
        self.assertTrue(self.dock_src.startswith("--!strict"), "Dock.luau deve começar com --!strict")
        self.assertTrue(self.menu_src.startswith("--!strict"), "DockMenu.luau deve começar com --!strict")
        self.assertTrue(self.page_src.startswith("--!strict"), "dock.luau deve começar com --!strict")
        self.assertTrue(self.pins_src.startswith("--!strict"), "dock_pins.luau deve começar com --!strict")

    def test_no_hardcoded_hex(self):
        """Não deve haver cores hexadecimais fixas fora de core/theme."""
        hex_matches = re.findall(r'#[0-9a-fA-F]{3,8}\b', self.menu_src)
        self.assertEqual(hex_matches, [], f"Cores hex fixas encontradas em DockMenu.luau: {hex_matches}")
        pins_hex = re.findall(r'#[0-9a-fA-F]{3,8}\b', self.pins_src)
        self.assertEqual(pins_hex, [], f"Cores hex fixas encontradas em dock_pins.luau: {pins_hex}")

    def test_settings_toggle_context_menu(self):
        """Página do dock deve conter toggle_dock_context_menu com chave dock.enable_context_menu."""
        self.assertIn('"toggle_dock_context_menu"', self.page_src)
        self.assertIn('"dock.enable_context_menu"', self.page_src)
        self.assertIn('"Menu de contexto"', self.page_src)
        self.assertIn('"Clique direito abre opções do app"', self.page_src)

    def test_dock_reads_enable_context_menu_default_true(self):
        """Dock.luau deve ler dock.enable_context_menu com default true."""
        self.assertIn('Store.get("dock.enable_context_menu", true)', self.dock_src)

    def test_dock_icon_right_click_writes_ephemeral_and_opens_menu(self):
        """Clique direito no ícone do dock deve gravar em ephemeral:dock.menu e abrir DockMenu."""
        self.assertIn('"ephemeral:dock.menu"', self.dock_src)
        self.assertIn('"popup:toggle:DockMenu"', self.dock_src)
        # Verifica se monta a tabela com os campos requisitados
        self.assertIn("class = class", self.dock_src)
        self.assertIn("name = name", self.dock_src)
        self.assertIn("exec = exec", self.dock_src)
        self.assertIn("icon = icon", self.dock_src)
        self.assertIn("is_pinned = is_pinned", self.dock_src)

    def test_dock_background_right_click_behavior(self):
        """Fundo do dock com menu ativo abre DockMenu sem app; com menu desligado abre Settings."""
        self.assertIn('Store.set("ephemeral:dock.menu", nil)', self.dock_src)
        self.assertIn('"popup:toggle:Settings"', self.dock_src)

    def test_dock_fallback_direct_pinning_preserved(self):
        """Comportamento antigo de fixar/desafixar direto deve estar preservado no fallback chamando DockPins."""
        right_click_block = re.search(r"on_right_click\s*=\s*if is_prev then nil else function\(\)(.*?)end,", self.dock_src, re.S)
        self.assertIsNotNone(right_click_block, "Bloco on_right_click deve existir")
        content = right_click_block.group(1)
        self.assertIn("DockPins.toggle_pin(class, name, exec, icon)", content)

    def test_dock_shared_pins_module(self):
        """Módulo core/dock_pins.luau deve centralizar lógica de pin sem pendurar métodos em nós UI."""
        self.assertIn('Zenith.import("core/dock_pins")', self.dock_src)
        self.assertIn('Zenith.import("core/dock_pins")', self.menu_src)
        # Funções esperadas no core/dock_pins
        self.assertIn("toggle_pin", self.pins_src)
        self.assertIn("is_pinned_class", self.pins_src)
        self.assertIn("pinned_list", self.pins_src)
        self.assertIn("resolve_desktop_app", self.pins_src)
        # Dock.luau deve terminar no padrão sem hacks
        self.assertNotIn("(Dock :: any)", self.dock_src)
        self.assertNotIn("(root :: any)", self.dock_src)
        self.assertIn('Overlay.register("Dock", Dock)', self.dock_src)
        self.assertIn("return Dock()", self.dock_src)

    def test_dock_menu_registered_and_window_declaration(self):
        """DockMenu deve registrar em Overlay.register('DockMenu') e declarar Zenith.Window."""
        self.assertIn('Overlay.register("DockMenu"', self.menu_src)
        self.assertIn("Zenith.Window({", self.menu_src)
        self.assertIn('anchor = "bottom"', self.menu_src)
        self.assertIn('width = WIDTH', self.menu_src)
        self.assertIn('keyboard = "on_demand"', self.menu_src)
        self.assertIn("margins = { bottom =", self.menu_src)

    def test_dock_menu_clients_pcall_and_focus(self):
        """DockMenu deve consultar Clients com pcall e focar janelas via focus:<address>."""
        self.assertIn("pcall", self.menu_src)
        self.assertIn("Zenith.Services.Clients", self.menu_src)
        self.assertIn('string.lower(c.class) == target_class', self.menu_src)
        self.assertIn('"focus:" .. win_addr', self.menu_src)

    def test_dock_menu_new_window_launch(self):
        """Botão 'Nova janela' deve usar launch:<exec> e ser condicional à presença de exec."""
        self.assertIn('"launch:" .. app.exec', self.menu_src)
        self.assertIn("app.exec and app.exec ~= \"\"", self.menu_src)
        self.assertIn('"Nova janela"', self.menu_src)

    def test_dock_menu_close_all_action(self):
        """Botão 'Fechar todas as janelas' deve usar closewindow / dispatch:closewindow:address: e estilo danger."""
        self.assertIn('"Fechar todas as janelas"', self.menu_src)
        self.assertTrue(
            'Zenith.dispatch("closewindow"' in self.menu_src or 'dispatch:closewindow:address:' in self.menu_src,
            "Deve usar ação closewindow / dispatch:closewindow:address:",
        )
        self.assertIn("danger = true", self.menu_src)

    def test_dock_menu_pin_toggle_labels(self):
        """DockMenu deve alternar rótulo entre 'Fixar no dock' e 'Desafixar do dock'."""
        self.assertIn('"Fixar no dock"', self.menu_src)
        self.assertIn('"Desafixar do dock"', self.menu_src)
        self.assertIn("DockPins.toggle_pin", self.menu_src)

    def test_dock_menu_empty_state_and_settings(self):
        """Sem app alvo em ephemeral:dock.menu deve exibir Overlay.empty e botão para Configurações do dock."""
        self.assertIn("Overlay.empty(", self.menu_src)
        self.assertIn('"dock_menu_settings"', self.menu_src)
        self.assertIn('"Configurações do dock"', self.menu_src)
        self.assertIn('Store.set("ui.settings.category", "dock")', self.menu_src)
        self.assertIn('"popup:toggle:Settings"', self.menu_src)

    def test_dock_menu_preview_inert(self):
        """Em prévia (Overlay.is_preview()), deve renderizar 2 janelas de amostra e manter ações inertes."""
        self.assertIn("Overlay.is_preview()", self.menu_src)
        self.assertIn("SAMPLE_APP", self.menu_src)
        self.assertIn("SAMPLE_CLIENTS", self.menu_src)
        self.assertIn("if is_prev then nil", self.menu_src)


if __name__ == "__main__":
    unittest.main()
