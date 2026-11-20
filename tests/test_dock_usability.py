#!/usr/bin/env python3
"""
Testes de usabilidade e integridade do Dock e DockMenu:
1. DockMenu deriva anchor e margins dinamicamente de dock.position (bottom/top/left/right).
2. SIGKILL em DockMenu possui guarda em 2 cliques via chave ephemeral:dock.kill_confirm.
3. DockMenu possui lista de ações/janelas com altura máxima e rolagem (scroll_id, overflow = 'scroll').
4. DockMenu usa ação nativa dock:toggle_autohide quando disponível.
5. Dock resolve ícone/nome/exec de apps abertos não fixados via DockPins.resolve_desktop_app.
6. Contornos do Dock e de settings/pages/dock usam Theme.hairline (sem border_color = Theme.border).
7. settings/pages/dock não possui nenhum C.toggle com ícone vazio ("").
8. settings/pages/dock utiliza C.button para reordenação de fixados.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DOCK_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Dock.luau")
DOCK_MENU_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "DockMenu.luau")
DOCK_PAGE_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "settings", "pages", "dock.luau")


class TestDockUsability(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with open(DOCK_PATH, "r", encoding="utf-8") as f:
            cls.dock_src = f.read()
        with open(DOCK_MENU_PATH, "r", encoding="utf-8") as f:
            cls.menu_src = f.read()
        with open(DOCK_PAGE_PATH, "r", encoding="utf-8") as f:
            cls.page_src = f.read()

    def test_strict_mode(self):
        """Todos os arquivos Luau alterados devem iniciar com --!strict."""
        self.assertTrue(self.dock_src.startswith("--!strict"), "Dock.luau deve começar com --!strict")
        self.assertTrue(self.menu_src.startswith("--!strict"), "DockMenu.luau deve começar com --!strict")
        self.assertTrue(self.page_src.startswith("--!strict"), "dock.luau deve começar com --!strict")

    def test_dock_menu_reads_dock_position(self):
        """DockMenu deve ler dock.position e derivar anchor/margins dinamicamente."""
        self.assertIn('Store.get("dock.position"', self.menu_src)
        self.assertTrue(
            "win_anchor" in self.menu_src or "anchor" in self.menu_src,
            "DockMenu deve calcular a âncora a partir da posição do dock"
        )
        # Deve suportar posições laterais e superior além de bottom
        self.assertIn('"top"', self.menu_src)
        self.assertIn('"left"', self.menu_src)
        self.assertIn('"right"', self.menu_src)
        self.assertIn('"bottom"', self.menu_src)

    def test_dock_menu_sigkill_ephemeral_guard(self):
        """SIGKILL deve exigir 2 cliques com chave ephemeral e rótulo de confirmação."""
        self.assertIn('"ephemeral:dock.kill_confirm"', self.menu_src)
        self.assertIn('"Confirmar?"', self.menu_src)
        self.assertIn('"Forçar encerramento (SIGKILL)"', self.menu_src)
        self.assertIn('Zenith.spawn("killall"', self.menu_src)
        # Desarmamento no Escape
        self.assertTrue(
            'Store.set("ephemeral:dock.kill_confirm", false)' in self.menu_src
            or 'Store.set("ephemeral:dock.kill_confirm", nil)' in self.menu_src,
            "DockMenu deve desarmar confirmação de kill ao fechar/no Escape"
        )

    def test_dock_menu_scroll_id_and_max_height(self):
        """DockMenu deve possuir container rolável com scroll_id e contenção de altura."""
        self.assertIn("scroll_id", self.menu_src)
        self.assertIn('overflow = "scroll"', self.menu_src)
        self.assertIn("min_height = 0", self.menu_src)
        self.assertIn("flex_grow = 1", self.menu_src)
        self.assertTrue(
            "MAX_MENU_H" in self.menu_src or "math.min" in self.menu_src,
            "DockMenu deve conter a altura máxima para evitar transbordamento"
        )

    def test_dock_menu_native_autohide_action(self):
        """DockMenu deve chamar ação nativa dock:toggle_autohide da engine."""
        self.assertIn('"dock:toggle_autohide"', self.menu_src)

    def test_dock_resolves_desktop_app_for_running(self):
        """Dock.luau deve tentar resolver .desktop para apps abertos não fixados."""
        self.assertIn("DockPins.resolve_desktop_app", self.dock_src)
        # Deve passar class e title/class
        self.assertIn("run.class", self.dock_src)

    def test_dock_capsule_contours_use_hairline(self):
        """Contornos de molduras/cápsula em Dock.luau não devem usar Theme.border."""
        self.assertNotIn("border_color = Theme.border", self.dock_src,
                         "Dock.luau não deve usar Theme.border em contornos (deve usar Theme.hairline)")
        self.assertIn("border_color = Theme.hairline", self.dock_src,
                      "Dock.luau deve usar Theme.hairline nos contornos da cápsula")

    def test_pages_dock_no_empty_icon_toggle(self):
        """settings/pages/dock.luau não deve ter C.toggle com ícone vazio."""
        empty_icon_toggles = re.findall(r'C\.toggle\([^,]+,[^,]+,[^,]+,\s*""\s*,', self.page_src)
        self.assertEqual(empty_icon_toggles, [], "Nenhum C.toggle deve ter ícone vazio string \"\"")
        self.assertIn('"toggle_dock_context_menu"', self.page_src)

    def test_pages_dock_pin_buttons_use_components(self):
        """Reordenação de fixados deve usar C.button e contornos Theme.hairline."""
        self.assertIn("C.button", self.page_src)
        self.assertNotIn("border_color = Theme.border", self.page_src,
                         "settings/pages/dock.luau não deve ter border_color = Theme.border")


if __name__ == "__main__":
    unittest.main()
