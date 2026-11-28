#!/usr/bin/env python3
"""Automated Parity Verification Test Suite: Quickshell → Zenith (AREA=expose).

Verifies strict functional and visual parity between Quickshell reference implementations:
- modules/launcher/Overview.qml + OverviewUtils.js (2.0k lines)
- overlays/ExposePopup.qml + ExposeUtils.js (1.0k lines)
- overlays/WorkspaceSwitcherPopup.qml + WorkspaceSwitcherUtils.js (694 lines)
- modules/bar/components/BarOverviewButton.qml (105 lines)
and the native Zenith Luau implementations:
- config/zenith/overlays/Expose.luau
- config/zenith/overlays/WorkspaceSwitcher.luau

Strict focus areas:
1. Grade de workspaces com janelas proporcionais à geometria real (Clients / Workspaces).
2. Ícones de aplicações por classe e títulos informativos.
3. Busca integrada e modos de filtro (Todas, Workspace Atual, Scratchpads).
4. Navegação por teclado bidirecional (Setas, Tab/Backtab, 1-9, Enter, Esc).
5. Mover janela para workspace via drag & drop e atalhos (dispatch:movetoworkspace:<ws>,address:<a>).
6. Fechar e focar janelas (dispatch:closewindow, focus:<a>).
7. Zero hardcoded hex colors e zero literal font sizes (Theme.* tokens).
"""

import os
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
OVERLAYS_DIR = ZENITH_DIR / "overlays"
EXPOSE_PATH = OVERLAYS_DIR / "Expose.luau"
SWITCHER_PATH = OVERLAYS_DIR / "WorkspaceSwitcher.luau"


class TestQSParityExposeAndWorkspaceSwitcher(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.assertTrue(cls, EXPOSE_PATH.is_file(), f"Arquivo não encontrado: {EXPOSE_PATH}")
        cls.assertTrue(cls, SWITCHER_PATH.is_file(), f"Arquivo não encontrado: {SWITCHER_PATH}")
        cls.expose_src = EXPOSE_PATH.read_text(encoding="utf-8")
        cls.switcher_src = SWITCHER_PATH.read_text(encoding="utf-8")

    def test_strict_mode_all_files(self):
        """Ambos os overlays devem declarar --!strict no cabeçalho."""
        self.assertTrue(self.expose_src.startswith("--!strict"), "Expose.luau deve começar com --!strict")
        self.assertTrue(self.switcher_src.startswith("--!strict"), "WorkspaceSwitcher.luau deve começar com --!strict")

    def test_no_hardcoded_hex_colors(self):
        """Nenhum arquivo Luau de expose deve conter cores hexadecimais literais fora de core/theme."""
        for name, src in [("Expose.luau", self.expose_src), ("WorkspaceSwitcher.luau", self.switcher_src)]:
            hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}\b", src)
            self.assertEqual(hex_matches, [], f"Cores hex fixas encontradas em {name}: {hex_matches}")

    def test_no_literal_font_sizes(self):
        """Nenhum arquivo Luau de expose deve conter font_size = <número> literal."""
        pattern = re.compile(r"font_size\s*=\s*\d+")
        for name, src in [("Expose.luau", self.expose_src), ("WorkspaceSwitcher.luau", self.switcher_src)]:
            matches = pattern.findall(src)
            self.assertEqual(matches, [], f"Tamanhos de fonte numéricos encontrados em {name}: {matches}")

    def test_overlay_registration_and_window_calls(self):
        """Ambos os overlays devem se registrar e invocar Overlay.window."""
        self.assertIn('Overlay.register("Expose",', self.expose_src)
        self.assertIn("return ExposeOverlay()", self.expose_src)
        self.assertIn('Overlay.register("WorkspaceSwitcher",', self.switcher_src)
        self.assertIn("return WorkspaceSwitcherOverlay()", self.switcher_src)
        self.assertIn("Overlay.window(", self.expose_src)
        self.assertIn("Overlay.window(", self.switcher_src)

    def test_workspace_switcher_proportional_geometry(self):
        """WorkspaceSwitcher.luau deve modelar geometria proporcional de janelas (ClientData com x, y, width, height)."""
        self.assertIn("width: number?", self.switcher_src)
        self.assertIn("height: number?", self.switcher_src)
        self.assertIn("floating: boolean?", self.switcher_src)
        self.assertIn("fullscreen: boolean?", self.switcher_src)
        self.assertIn('Common.service("Clients")', self.switcher_src)
        self.assertIn('Common.service("Workspaces")', self.switcher_src)
        self.assertIn("tonumber(c.width)", self.switcher_src)
        self.assertIn("tonumber(c.height)", self.switcher_src)

    def test_drag_and_drop_movetoworkspace_parity(self):
        """Ambos os overlays devem implementar arrastar e soltar (drag_id e on_drop) com dispatch movetoworkspace."""
        # WorkspaceSwitcher drag and drop
        self.assertIn('drag_id = "win:" ..', self.switcher_src)
        self.assertIn('drag_id = "ws:" ..', self.switcher_src)
        self.assertIn("on_drop = function(", self.switcher_src)
        self.assertIn('Zenith.dispatch("movetoworkspace",', self.switcher_src)

        # Expose drag and drop
        self.assertIn('drag_id = "win:" ..', self.expose_src)
        self.assertIn('drag_id = "ws_chip_" ..', self.expose_src)
        self.assertIn('drag_id = "mode_current"', self.expose_src)
        self.assertIn('drag_id = "mode_special"', self.expose_src)
        self.assertIn("on_drop = function(", self.expose_src)
        self.assertIn('Zenith.dispatch("movetoworkspace",', self.expose_src)

    def test_expose_filter_modes_and_search(self):
        """Expose.luau deve implementar os 3 modos de filtro do Quickshell e campo de busca."""
        self.assertIn('"ephemeral:expose.filter_mode"', self.expose_src)
        self.assertIn('"Todas as Janelas"', self.expose_src)
        self.assertIn('"Workspace Atual"', self.expose_src)
        self.assertIn('"Scratchpads"', self.expose_src)
        self.assertIn('Overlay.search("expose_search_input"', self.expose_src)
        self.assertIn('Overlay.empty("󰖲"', self.expose_src)
        self.assertIn('Overlay.empty("󰍉"', self.expose_src)

    def test_window_action_dispatches(self):
        """Ações de janela devem cobrir foco, fechamento, flutuação e scratchpad."""
        self.assertIn('"focus:"', self.expose_src)
        self.assertIn('"focus:"', self.switcher_src)
        self.assertIn('"dispatch:closewindow:address:"', self.expose_src)
        self.assertIn('"dispatch:closewindow:address:"', self.switcher_src)
        self.assertIn('"dispatch:togglefloating:address:"', self.expose_src)
        self.assertIn('"dispatch:movetoworkspace:special:magic,address:"', self.expose_src)
        self.assertIn('"dispatch:movetoworkspace:special:magic,address:"', self.switcher_src)
        self.assertIn('Zenith.dispatch("workspace"', self.switcher_src)
        self.assertIn("on_middle_click", self.expose_src)
        self.assertIn("on_middle_click", self.switcher_src)

    def test_keyboard_navigation_parity(self):
        """Navegação de teclado deve tratar setas, Tab, 1-9, Enter e Esc."""
        # WorkspaceSwitcher keys
        self.assertIn('Keys.on("workspaceswitcher"', self.switcher_src)
        self.assertIn('"Tab"', self.switcher_src)
        self.assertIn('"Backtab"', self.switcher_src)
        self.assertIn('"Right"', self.switcher_src)
        self.assertIn('"Left"', self.switcher_src)
        self.assertIn('"Return"', self.switcher_src)
        self.assertIn('"Escape"', self.switcher_src)
        self.assertIn('^[1-9]$', self.switcher_src)

        # Expose keys
        self.assertIn('Keys.on("expose"', self.expose_src)
        self.assertIn('"Escape"', self.expose_src)
        self.assertIn('"focus:expose_search_input"', self.expose_src)
        self.assertIn('"Tab"', self.expose_src)
        self.assertIn('"Backtab"', self.expose_src)
        self.assertIn('"Return"', self.expose_src)

    def test_hints_and_keycap_badges(self):
        """Ambos os overlays devem exibir barra de atalhos táteis com keycaps no rodapé."""
        self.assertIn("hint_badge(", self.switcher_src)
        self.assertIn("hint_badge(", self.expose_src)
        self.assertIn('"Navegar"', self.switcher_src)
        self.assertIn('"Navegar"', self.expose_src)
        self.assertIn('"Focar"', self.expose_src)
        self.assertIn('"Fechar"', self.expose_src)
        self.assertIn('"Confirmar"', self.switcher_src)

    def test_app_icons_comprehensive_mapping(self):
        """Ambos os overlays devem mapear classes de aplicativos comuns para ícones Nerd Font."""
        for app in ["firefox", "alacritty", "kitty", "code", "nvim", "discord", "spotify", "thunar", "telegram"]:
            self.assertIn(app, self.switcher_src)
            self.assertIn(app, self.expose_src)

    def test_preview_mode_and_samples(self):
        """Ambos os overlays devem suportar Overlay.is_preview() com dados determinísticos."""
        self.assertIn("Overlay.is_preview()", self.expose_src)
        self.assertIn("Overlay.is_preview()", self.switcher_src)
        self.assertIn("SAMPLE_WINDOWS", self.expose_src)
        self.assertIn("SAMPLE_WORKSPACES", self.switcher_src)
        self.assertIn("SAMPLE_CLIENTS", self.switcher_src)

    def test_workspace_switcher_responsive_wrap_and_positive_filter(self):
        """WorkspaceSwitcher.luau deve filtrar id > 0, ordenar e usar flex_wrap = 'wrap' para > 6 workspaces."""
        self.assertIn('flex_wrap = "wrap"', self.switcher_src)
        self.assertIn("MAX_PER_ROW = 6", self.switcher_src)
        self.assertRegex(self.switcher_src, r"\bwid\s+and\s+wid\s*>\s*0\b")
        self.assertIn("resolve_workspaces", self.switcher_src)


if __name__ == "__main__":
    unittest.main()
