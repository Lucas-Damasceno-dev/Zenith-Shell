#!/usr/bin/env python3
"""
Automated Parity Verification Test Suite: Quickshell → Zenith (AREA=dock)
Covers:
1. Dock.luau: Accessories (MPRIS pill, Trash, Recent files, Scratchpad, Utilities),
   separators, indicators (dots/bar), magnification, and autohide/position integration.
2. DockMenu.luau: Full context menu parity (window instances, new instance, pin/unpin,
   minimize/restore all, toggle floating, bring to workspace, move to empty workspace,
   dedicated GPU, copy class, close all, force kill, background menu).
3. Expose.luau: Filter modes (all, currentWs, special), workspace badges, window cards
   with bring/float/close actions, search, empty states, and keyboard navigation.
4. Scratchpad.luau: Drawer slide-in, search, category chips, restore all, item actions
   (restore, toggle visibility, close), empty state, and keyboard shortcuts.
5. settings/pages/dock.luau: Accessories and modules section (mpris, trash, recent,
   scratchpad, utilities) and multi-window indicator chips.
6. Design tokens compliance: strict typing (--!strict), zero hardcoded hex colors,
   and zero hardcoded font sizes outside Theme.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DOCK_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Dock.luau")
DOCK_MENU_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "DockMenu.luau")
EXPOSE_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Expose.luau")
SCRATCHPAD_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Scratchpad.luau")
DOCK_PAGE_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "settings", "pages", "dock.luau")


class TestQSParityDock(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        for path in [DOCK_PATH, DOCK_MENU_PATH, EXPOSE_PATH, SCRATCHPAD_PATH, DOCK_PAGE_PATH]:
            cls.assertTrue(cls, os.path.isfile(path), f"Arquivo não encontrado: {path}")

        with open(DOCK_PATH, "r", encoding="utf-8") as f:
            cls.dock_src = f.read()
        with open(DOCK_MENU_PATH, "r", encoding="utf-8") as f:
            cls.menu_src = f.read()
        with open(EXPOSE_PATH, "r", encoding="utf-8") as f:
            cls.expose_src = f.read()
        with open(SCRATCHPAD_PATH, "r", encoding="utf-8") as f:
            cls.scratchpad_src = f.read()
        with open(DOCK_PAGE_PATH, "r", encoding="utf-8") as f:
            cls.dock_page_src = f.read()

    def test_strict_mode_all_files(self):
        """Todos os arquivos Luau alterados devem começar com --!strict."""
        for name, src in [
            ("Dock.luau", self.dock_src),
            ("DockMenu.luau", self.menu_src),
            ("Expose.luau", self.expose_src),
            ("Scratchpad.luau", self.scratchpad_src),
            ("dock.luau", self.dock_page_src),
        ]:
            self.assertTrue(src.strip().startswith("--!strict"), f"{name} deve começar com --!strict")

    def test_no_hardcoded_hex_colors(self):
        """Nenhum arquivo Luau deve conter cores hexadecimais literais fora de core/theme."""
        for name, src in [
            ("Dock.luau", self.dock_src),
            ("DockMenu.luau", self.menu_src),
            ("Expose.luau", self.expose_src),
            ("Scratchpad.luau", self.scratchpad_src),
            ("dock.luau", self.dock_page_src),
        ]:
            hex_matches = re.findall(r'#[0-9a-fA-F]{3,8}\b', src)
            self.assertEqual(hex_matches, [], f"Cores hex fixas encontradas em {name}: {hex_matches}")

    def test_no_hardcoded_font_sizes(self):
        """Expose.luau, Scratchpad.luau e dock.luau não devem conter font_size = <número> literal."""
        for name, src in [
            ("Expose.luau", self.expose_src),
            ("Scratchpad.luau", self.scratchpad_src),
            ("dock.luau", self.dock_page_src),
        ]:
            literal_fonts = re.findall(r'font_size\s*=\s*\d+', src)
            self.assertEqual(literal_fonts, [], f"font_size numérico fixo encontrado em {name}: {literal_fonts}")

    # ── 1. DOCK.LUAU PARITY ────────────────────────────────────
    def test_dock_accessories_present(self):
        """Dock.luau deve suportar e renderizar acessórios QS: MPRIS pill, Lixeira, Recentes, Scratchpad e Utilitários."""
        self.assertIn('"dock.show_mpris"', self.dock_src)
        self.assertIn('"accessory_mpris"', self.dock_src)
        self.assertIn('"media:play_pause"', self.dock_src)

        self.assertIn('"dock.show_trash"', self.dock_src)
        self.assertIn('"accessory_trash"', self.dock_src)
        self.assertIn("trash:///", self.dock_src)
        self.assertIn('"ephemeral:dock.trash_count"', self.dock_src)
        # Removido comando perigoso rm -rf da lixeira
        self.assertNotIn("rm -rf", self.dock_src, "rm -rf não deve ser usado para esvaziar lixeira")
        # Sem encadeamento frágil 2>/dev/null ||
        self.assertNotIn("2>/dev/null ||", self.dock_src, "Comandos do dock devem ser diretos sem fallback frágil")

        self.assertIn('"dock.show_recent_files"', self.dock_src)
        self.assertIn('"accessory_recent_files"', self.dock_src)
        self.assertIn("recent:///", self.dock_src)

        self.assertIn('"dock.show_scratchpad"', self.dock_src)
        self.assertIn('"accessory_scratchpad"', self.dock_src)
        self.assertIn('"popup:toggle:Scratchpad"', self.dock_src)

        self.assertIn('"dock.show_utilities"', self.dock_src)
        self.assertIn('"util_colorpicker"', self.dock_src)
        self.assertIn("hyprpicker -a -f hex", self.dock_src)
        self.assertIn('"util_snip"', self.dock_src)
        self.assertIn("hyprshot -m region --clipboard-only", self.dock_src)
        self.assertIn('"util_kill"', self.dock_src)
        self.assertIn("\"dispatch:killactive\"", self.dock_src)
        self.assertIn('"util_term"', self.dock_src)
        self.assertIn("dispatch:togglespecialworkspace:quick-term", self.dock_src)

    def test_dock_separators_present(self):
        """Dock.luau deve renderizar separadores de seção (entre fixados/abertos e antes de acessórios)."""
        self.assertIn("sep = math.floor(icon_size * 0.7)", self.dock_src)
        self.assertIn("background = Theme.border", self.dock_src)
        self.assertIn("#accessories > 0", self.dock_src)

    def test_dock_multi_window_indicators(self):
        """Dock.luau deve renderizar indicadores de múltiplas janelas (dots e bar)."""
        self.assertIn('multi_window_indicator == "dots"', self.dock_src)
        self.assertIn("math.min(3, run.count)", self.dock_src)
        self.assertIn("width = 4", self.dock_src)
        self.assertIn("height = 4", self.dock_src)
        self.assertIn("dot_w = if focused then 14 elseif run then 5 else 0", self.dock_src)

    # ── 2. DOCKMENU.LUAU PARITY ────────────────────────────────
    def test_dock_menu_trash_and_recent_parity(self):
        """DockMenu.luau deve tratar Lixeira com confirmação em 2 cliques e lista de Arquivos Recentes."""
        # Lixeira: confirmação em 2 cliques
        self.assertIn('"dock_menu_open_trash"', self.menu_src)
        self.assertIn('"dock_menu_empty_trash"', self.menu_src)
        self.assertIn('"ephemeral:dock.trash_confirm"', self.menu_src)
        self.assertIn('"Confirmar esvaziamento"', self.menu_src)
        self.assertTrue(
            "gio trash --empty" in self.menu_src
            or ('"gio"' in self.menu_src and '"trash"' in self.menu_src and '"--empty"' in self.menu_src),
            "DockMenu deve esvaziar a lixeira via gio trash --empty (argv seguro)",
        )
        # Recentes: lista com itens e botão de abrir gerenciador
        self.assertIn('"dock_recent_file_"', self.menu_src)
        self.assertIn('"dock_menu_open_recent_mgr"', self.menu_src)

    # ── 2. DOCKMENU.LUAU PARITY ────────────────────────────────
    def test_dock_menu_full_actions(self):
        """DockMenu.luau deve conter catálogo completo de ações de aplicativo da Quickshell."""
        # Nova janela & Fixar/Desafixar
        self.assertIn('"dock_menu_new_window"', self.menu_src)
        self.assertIn('"Nova janela"', self.menu_src)
        self.assertIn('"dock_menu_toggle_pin"', self.menu_src)
        self.assertIn('"Fixar no dock"', self.menu_src)
        self.assertIn('"Desafixar do dock"', self.menu_src)

        # Gestão de janelas: Minimizar, Flutuar, Trazer, Mover
        self.assertIn('"dock_menu_toggle_minimize"', self.menu_src)
        self.assertIn('"Minimizar todas"', self.menu_src)
        self.assertIn('"dock_menu_toggle_floating"', self.menu_src)
        self.assertIn('"Tornar flutuante"', self.menu_src)
        self.assertIn('"dock_menu_bring_ws"', self.menu_src)
        self.assertIn('"Trazer para workspace atual"', self.menu_src)
        self.assertIn('"dock_menu_move_empty_ws"', self.menu_src)
        self.assertIn('"Mover para novo workspace"', self.menu_src)

        # Ferramentas avançadas: GPU dedicada, Copiar ID, Fechar todas, Kill
        self.assertIn('"dock_menu_gpu"', self.menu_src)
        self.assertIn('"Rodar com GPU dedicada"', self.menu_src)
        self.assertIn('"dock_menu_copy_class"', self.menu_src)
        self.assertIn('"Copiar ID da classe"', self.menu_src)
        self.assertIn('"dock_menu_close_all"', self.menu_src)
        self.assertIn('"Fechar todas as janelas"', self.menu_src)
        self.assertIn('"dock_menu_kill"', self.menu_src)
        self.assertIn('"Forçar encerramento (SIGKILL)"', self.menu_src)

    def test_dock_menu_background_actions(self):
        """DockMenu.luau sem aplicativo ativo deve conter atalhos para Configurações, Ocultação, Exposé e Scratchpad."""
        self.assertIn('"dock_menu_settings"', self.menu_src)
        self.assertIn('"Configurações do dock"', self.menu_src)
        self.assertIn('"dock_menu_autohide"', self.menu_src)
        self.assertIn('"Alternar ocultação"', self.menu_src)
        self.assertIn('"dock_menu_expose"', self.menu_src)
        self.assertIn('"Visão geral (Exposé)"', self.menu_src)
        self.assertIn('"dock_menu_scratchpad"', self.menu_src)
        self.assertIn('"Gaveta de Scratchpad"', self.menu_src)

    # ── 3. EXPOSE.LUAU PARITY ──────────────────────────────────
    def test_expose_filter_modes_and_chips(self):
        """Expose.luau deve suportar modos de filtro (todas, workspace atual, scratchpads)."""
        self.assertIn('"ephemeral:expose.filter_mode"', self.expose_src)
        self.assertIn('"expose_mode_all"', self.expose_src)
        self.assertIn('"Todas as Janelas"', self.expose_src)
        self.assertIn('"expose_mode_current"', self.expose_src)
        self.assertIn('"Workspace Atual"', self.expose_src)
        self.assertIn('"expose_mode_special"', self.expose_src)
        self.assertIn('"Scratchpads"', self.expose_src)

    def test_expose_card_actions(self):
        """Expose.luau deve fornecer botões de foco, trazer para workspace atual, alternar flutuante e fechar."""
        self.assertIn('"focus:"', self.expose_src)
        self.assertIn('"expose_bring_"', self.expose_src)
        self.assertIn('"Trazer para workspace atual"', self.expose_src)
        self.assertIn('"expose_float_"', self.expose_src)
        self.assertIn('"Alternar flutuante"', self.expose_src)
        self.assertIn('"expose_close_"', self.expose_src)
        self.assertIn('"Fechar janela"', self.expose_src)
        self.assertIn("on_middle_click", self.expose_src)

    # ── 4. SCRATCHPAD.LUAU PARITY ──────────────────────────────
    def test_scratchpad_drawer_parity(self):
        """Scratchpad.luau deve implementar gaveta lateral com busca, categorias e restauração total."""
        self.assertIn('"ephemeral:scratchpad.query"', self.scratchpad_src)
        self.assertIn('"scratchpad_search_input"', self.scratchpad_src)
        self.assertIn('"scratch_cat_all"', self.scratchpad_src)
        self.assertIn('"scratch_toggle"', self.scratchpad_src)
        self.assertIn('"Alternar Visibilidade"', self.scratchpad_src)
        self.assertIn('"scratch_restore_all"', self.scratchpad_src)
        self.assertIn('"Restaurar Todas"', self.scratchpad_src)

    def test_scratchpad_item_actions(self):
        """Scratchpad.luau deve conter botões de restaurar janela, alternar visibilidade e fechar janela."""
        self.assertIn('"scratch_restore_"', self.scratchpad_src)
        self.assertIn('"Mover para workspace ativo"', self.scratchpad_src)
        self.assertIn('"scratch_toggle_ws_"', self.scratchpad_src)
        self.assertIn('"Alternar visibilidade"', self.scratchpad_src)
        self.assertIn('"scratch_close_"', self.scratchpad_src)
        self.assertIn('"Fechar janela"', self.scratchpad_src)
        self.assertIn("on_middle_click", self.scratchpad_src)

    # ── 5. SETTINGS PAGE PARITY ────────────────────────────────
    def test_dock_settings_accessories_section(self):
        """settings/pages/dock.luau deve expor seção 'Acessórios e Módulos' com toggles para QS."""
        self.assertIn('"Acessórios e Módulos"', self.dock_page_src)
        self.assertIn('"toggle_dock_mpris"', self.dock_page_src)
        self.assertIn('"dock.show_mpris"', self.dock_page_src)
        self.assertIn('"toggle_dock_trash"', self.dock_page_src)
        self.assertIn('"dock.show_trash"', self.dock_page_src)
        self.assertIn('"toggle_dock_recent_files"', self.dock_page_src)
        self.assertIn('"dock.show_recent_files"', self.dock_page_src)
        self.assertIn('"toggle_dock_scratchpad"', self.dock_page_src)
        self.assertIn('"dock.show_scratchpad"', self.dock_page_src)
        self.assertIn('"toggle_dock_utilities"', self.dock_page_src)
        self.assertIn('"dock.show_utilities"', self.dock_page_src)
        self.assertIn('"chip_dock_multi_window_indicator_"', self.dock_page_src)

    def test_dock_settings_layout_buttons(self):
        """settings/pages/dock.luau deve conter botões de salvar layout e restaurar padrão."""
        self.assertIn('"btn_dock_save_layout"', self.dock_page_src)
        self.assertIn('"Salvar layout"', self.dock_page_src)
        self.assertIn('"btn_dock_reset_layout"', self.dock_page_src)
        self.assertIn('"Restaurar padrão"', self.dock_page_src)

    # ── 6. REFINED PARITY (DEEP DOCK / DOCKMENU) ───────────────
    def test_dock_menu_app_role_actions(self):
        """DockMenu.luau deve conter ações contextuais por papel de aplicativo da Quickshell."""
        # Navegador: janela privada
        self.assertIn('"dock_menu_private_window"', self.menu_src)
        self.assertIn('"Abrir janela privada"', self.menu_src)
        # Gerenciador de arquivos: pastas padrão
        self.assertIn('"dock_menu_folder_home"', self.menu_src)
        self.assertIn('"Pasta pessoal"', self.menu_src)
        self.assertIn('"dock_menu_folder_downloads"', self.menu_src)
        self.assertIn('"Downloads"', self.menu_src)
        self.assertIn('"dock_menu_folder_documents"', self.menu_src)
        self.assertIn('"Documentos"', self.menu_src)
        self.assertIn('"dock_menu_folder_desktop"', self.menu_src)
        self.assertIn('"Área de trabalho"', self.menu_src)
        # Reprodutores de mídia
        self.assertIn('"dock_menu_media_play"', self.menu_src)
        self.assertIn('"Reproduzir / Pausar"', self.menu_src)
        self.assertIn('"dock_menu_media_prev"', self.menu_src)
        self.assertIn('"Faixa anterior"', self.menu_src)
        self.assertIn('"dock_menu_media_next"', self.menu_src)
        self.assertIn('"Próxima faixa"', self.menu_src)
        # Editor de código
        self.assertIn('"dock_menu_open_home"', self.menu_src)
        self.assertIn('"Abrir pasta home"', self.menu_src)
        # Games / Steam
        self.assertIn('"dock_menu_steam_library"', self.menu_src)
        self.assertIn('"Biblioteca"', self.menu_src)
        # Mensageiro
        self.assertIn('"dock_menu_messenger_bg"', self.menu_src)
        self.assertIn('"Iniciar em segundo plano"', self.menu_src)
        # Gravador / OBS
        self.assertIn('"dock_menu_record_start"', self.menu_src)
        self.assertIn('"Iniciar gravação"', self.menu_src)
        self.assertIn('"dock_menu_record_stream"', self.menu_src)
        self.assertIn('"Iniciar stream"', self.menu_src)

    def test_dock_menu_tools_and_navigation(self):
        """DockMenu.luau deve suportar Root, Terminal, pasta do atalho, navegação de janelas e layout da dock."""
        # Sem "Rodar como Root" (pkexec): não existia na Quickshell e abre app gráfico como root
        self.assertNotIn("pkexec", self.menu_src)
        self.assertNotIn("launch:xdg-open", self.menu_src)
        self.assertIn('"dock_menu_terminal"', self.menu_src)
        self.assertIn('"Rodar no Terminal"', self.menu_src)
        self.assertIn('"dock_menu_shortcut_dir"', self.menu_src)
        self.assertIn('"Abrir pasta do atalho"', self.menu_src)
        self.assertIn('"dock_menu_next_win"', self.menu_src)
        self.assertIn('"Próxima janela"', self.menu_src)
        self.assertIn('"dock_menu_prev_win"', self.menu_src)
        self.assertIn('"Janela anterior"', self.menu_src)
        self.assertIn('"dock_menu_save_layout"', self.menu_src)
        self.assertIn('"Salvar layout da dock"', self.menu_src)
        self.assertIn('"dock_menu_restore_layout"', self.menu_src)
        self.assertIn('"Restaurar layout da dock"', self.menu_src)

    def test_dock_recent_files_xbel_and_audio_and_scroll(self):
        """Dock.luau deve integrar leitura de recently-used.xbel, scroll cycling de janelas e autohide/magnification."""
        self.assertIn("recently-used.xbel", self.dock_src)
        self.assertIn("poll_recent_files", self.dock_src)
        self.assertIn("on_scroll_up", self.dock_src)
        self.assertIn("on_scroll_down", self.dock_src)
        self.assertIn("Reproduzindo áudio", self.dock_src)
        self.assertIn("auto_hide =", self.dock_src)
        self.assertIn("magnification =", self.dock_src)


if __name__ == "__main__":
    unittest.main()
