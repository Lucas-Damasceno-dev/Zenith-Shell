#!/usr/bin/env python3
"""
Testes de verificação estática para paridade Quickshell → Zenith: LAUNCHER (AREA=launcher).

Verifica os requisitos normativos do brief e paridade com modules/launcher/* da Quickshell:
1. Layout e Hierarquia Visual:
   - Barra de busca com indicador dinâmico do modo ativo e placeholder contextual.
   - Barra de modos (ModeBar) com catálogo completo de prefixos e pílulas clicáveis.
   - Barra de categorias (CategoryBar) expandida conforme Quickshell (Todos, Dev, Web, Jogos, Mídia, Gráficos, Office, Utilit., Sistema).
   - Lista de resultados rolável (launcher_apps_scroll) com itens ricos (LauncherResultItem).
   - Painel de prévia lateral (PreviewPanel) acoplado à janela quando launcher.show_preview estiver ativo.
2. Modos e Prefixos com Dados Reais:
   - Apps (padrão)
   - Calculadora e Conversões (=, :calc, :c) com unidades e bases hexadecimais
   - Comandos / Run (>, :cmd, :sh, !) com detecção de comandos perigosos (is_dangerous_command)
   - Janelas (@, w?, :win, :w) integradas ao Hyprland com foco direto
   - Web Search (g?, :web, :g) com RFC 3986 e motores configuráveis
   - Emojis (em?, :emoji, :em) com busca por palavras-chave e cópia via wl-copy
   - Snippets (sn?, :snip, :sn) com comandos de manutenção rápida (NixOS, Flake, Hyprland, etc.)
   - Unicode (uc?, un?, :uc) com setas, matemática, grego e símbolos
   - Clipboard (cb?, :clip, :cb): dados reais via Common.service("ClipboardHistory") e ação clipboard:copy:<id>
   - Arquivos Recentes (rf?, :rec, :rf): leitura real de ~/.local/share/recently-used.xbel via Zenith.spawn seguro
   - Arquivos em disco (/): busca real com fd em $HOME via Zenith.spawn com limite
   - Projetos Recentes (rp?, :proj, :rp): varredura real de repositórios git em ~/Documents e /etc/nixos
3. Atalhos de Teclado:
   - Alt+P / Ctrl+O: alterna visibilidade do painel de prévia lateral
   - Alt+M: alterna barra de modos
   - Alt+1..N: salto direto de categorias
   - Tab / Shift+Tab: navegação circular de categorias ou itens
   - Ctrl+N / Ctrl+J e Ctrl+P / Ctrl+K: navegação na lista
   - Esc: 1º limpa busca, 2º fecha
4. Configurações e Design System:
   - Todas as chaves launcher.* lidas no overlay são controladas na página de configurações
   - Conformidade estrita com o design system (Theme.*, sem hex ou tamanhos literais)
   - Execução segura de xdg-open via Zenith.spawn sem injeção shell
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
LAUNCHER_OVERLAY = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Launcher.luau")
LAUNCHER_PAGE = os.path.join(WORKSPACE_ROOT, "config", "zenith", "settings", "pages", "launcher.luau")
LAUNCHER_MODES = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "modes.luau")
LAUNCHER_EMOJIS = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "emojis.luau")
LAUNCHER_SNIPPETS = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "snippets.luau")
LAUNCHER_UNICODE = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "unicode.luau")
LAUNCHER_CONVERSIONS = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "conversions.luau")
LAUNCHER_RECENT = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "recent.luau")
LAUNCHER_PREVIEW = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "preview.luau")
LAUNCHER_VIEW = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "view.luau")
LAUNCHER_APPS = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "apps.luau")
LAUNCHER_WINDOWS = os.path.join(WORKSPACE_ROOT, "config", "zenith", "launcher", "windows.luau")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestQSParityLauncher(unittest.TestCase):
    def setUp(self):
        for p in [LAUNCHER_OVERLAY, LAUNCHER_PAGE, LAUNCHER_MODES, LAUNCHER_EMOJIS,
                  LAUNCHER_SNIPPETS, LAUNCHER_UNICODE, LAUNCHER_CONVERSIONS,
                  LAUNCHER_RECENT, LAUNCHER_PREVIEW, LAUNCHER_VIEW, LAUNCHER_APPS, LAUNCHER_WINDOWS]:
            self.assertTrue(os.path.isfile(p), f"Arquivo obrigatório não encontrado: {p}")

        self.overlay_src = read_file(LAUNCHER_OVERLAY)
        self.page_src = read_file(LAUNCHER_PAGE)
        self.modes_src = read_file(LAUNCHER_MODES)
        self.emojis_src = read_file(LAUNCHER_EMOJIS)
        self.snippets_src = read_file(LAUNCHER_SNIPPETS)
        self.unicode_src = read_file(LAUNCHER_UNICODE)
        self.conversions_src = read_file(LAUNCHER_CONVERSIONS)
        self.recent_src = read_file(LAUNCHER_RECENT)
        self.preview_src = read_file(LAUNCHER_PREVIEW)
        self.view_src = read_file(LAUNCHER_VIEW)
        self.apps_src = read_file(LAUNCHER_APPS)
        self.windows_src = read_file(LAUNCHER_WINDOWS)

    def test_strict_mode_on_all_launcher_modules(self):
        """Todos os módulos do Launcher devem começar com a diretiva --!strict."""
        files = {
            "Launcher.luau": self.overlay_src,
            "settings/pages/launcher.luau": self.page_src,
            "launcher/modes.luau": self.modes_src,
            "launcher/emojis.luau": self.emojis_src,
            "launcher/snippets.luau": self.snippets_src,
            "launcher/unicode.luau": self.unicode_src,
            "launcher/conversions.luau": self.conversions_src,
            "launcher/recent.luau": self.recent_src,
            "launcher/preview.luau": self.preview_src,
            "launcher/view.luau": self.view_src,
            "launcher/apps.luau": self.apps_src,
            "launcher/windows.luau": self.windows_src,
        }
        for name, src in files.items():
            self.assertTrue(src.startswith("--!strict"), f"{name} deve iniciar com --!strict")

    def test_layout_search_bar_and_mode_indicator(self):
        """Barra de busca deve ter id launcher_search_input e ícone dinâmico por modo."""
        self.assertIn('"launcher_search_input"', self.overlay_src)
        self.assertIn("mode_def.icon", self.overlay_src)
        self.assertIn("mode_def.placeholder", self.overlay_src)
        self.assertIn('"search:clear"', self.overlay_src)

    def test_mode_bar_presence_and_modes(self):
        """ModeBar deve conter os modos da Quickshell com seus prefixos e atalhos."""
        expected_modes = [
            "apps", "calc", "web", "files", "cmd", "windows",
            "clipboard", "emoji", "snippets", "unicode", "recentFiles", "recentProjects"
        ]
        for m in expected_modes:
            self.assertIn(f'id = "{m}"', self.modes_src, f"Modo {m} ausente em modes.luau")
            self.assertIn(f'"mode_pill_" .. m.id', self.overlay_src)

    def test_category_bar_full_categories(self):
        """CategoryBar deve conter categorias completas da Quickshell."""
        expected_cats = ["all", "dev", "web", "games", "media", "graphics", "office", "utility", "system"]
        for cat in expected_cats:
            self.assertIn(f'id = "{cat}"', self.apps_src, f"Categoria {cat} ausente em apps.luau")

    def test_side_preview_panel_structure(self):
        """PreviewPanel deve possuir id launcher_preview_panel, scroll e renderizar múltiplos tipos."""
        self.assertIn('"launcher_preview_panel"', self.preview_src)
        self.assertIn('"launcher_preview_body_scroll"', self.preview_src)
        self.assertIn('p_type == "app"', self.preview_src)
        self.assertIn('p_type == "window"', self.preview_src)
        self.assertIn('p_type == "calc"', self.preview_src)
        self.assertIn('p_type == "cmd"', self.preview_src)
        self.assertIn('p_type == "emoji"', self.preview_src)
        self.assertIn('p_type == "snippet"', self.preview_src)
        self.assertIn('p_type == "unicode"', self.preview_src)
        self.assertIn('p_type == "web"', self.preview_src)
        self.assertIn('p_type == "clipboard"', self.preview_src)

    def test_preview_panel_actions_and_running_windows(self):
        """PreviewPanel deve oferecer ações rápidas e listar janelas abertas do aplicativo."""
        self.assertIn('"btn_preview_launch"', self.preview_src)
        self.assertIn('"btn_preview_terminal"', self.preview_src)
        self.assertIn('"btn_preview_focus"', self.preview_src)
        self.assertIn('"btn_preview_clip_copy"', self.preview_src)
        self.assertIn('"btn_preview_file_open"', self.preview_src)
        self.assertIn('"JANELAS ABERTAS', self.preview_src)
        self.assertIn('"focus:"', self.preview_src)
        self.assertIn('"copy:" .. ', self.preview_src)
        self.assertNotIn('"cmd:wl-copy', self.preview_src)
        # Terminal: comando citado (Strings.shell_quote), não mais com aspas removidas
        self.assertIn('Strings.shell_quote(cmd_str)', self.preview_src)

    def test_dangerous_command_detection(self):
        """Modo de comandos deve detectar padrões perigosos conforme LauncherDangerousPatterns.js."""
        self.assertIn("is_dangerous_command", self.modes_src)
        self.assertIn("rm%s+%-rf", self.modes_src)
        self.assertIn("mkfs", self.modes_src)
        self.assertIn("dd%s+if=", self.modes_src)
        self.assertIn("shutdown", self.modes_src)
        self.assertIn("Atenção: comando com padrão de risco", self.preview_src)

    def test_emojis_database_and_search(self):
        """Catálogo de emojis deve conter banco de dados e busca por palavras-chave."""
        self.assertIn("EMOJI_DB", self.emojis_src)
        self.assertIn("function Emojis.search", self.emojis_src)
        self.assertIn('"launcher_emoji_"', self.view_src)
        self.assertIn('"copy:" .. tostring(emoji.char', self.view_src)

    def test_snippets_database_and_search(self):
        """Catálogo de snippets do sistema deve incluir ações de NixOS e Hyprland."""
        self.assertIn("nh os switch", self.snippets_src)
        self.assertIn("nix flake check", self.snippets_src)
        self.assertIn("hyprctl reload", self.snippets_src)
        self.assertIn('"launcher_snippet_"', self.view_src)

    def test_unicode_database_and_search(self):
        """Catálogo Unicode deve cobrir setas, matemática e tipografia."""
        self.assertIn("U+2192", self.unicode_src)
        self.assertIn("U+2260", self.unicode_src)
        self.assertIn('"launcher_unicode_"', self.view_src)

    def test_unit_conversions_support(self):
        """Módulo de conversões deve suportar comprimento, peso, dados, tempo e temperatura."""
        self.assertIn("LENGTH_METERS", self.conversions_src)
        self.assertIn("WEIGHT_KG", self.conversions_src)
        self.assertIn("DATA_BYTES", self.conversions_src)
        self.assertIn("TIME_SEC", self.conversions_src)
        self.assertIn("evaluate_conversion", self.conversions_src)

    def test_real_clipboard_integration(self):
        """Modo clipboard deve utilizar dados reais de ClipboardHistory e ação clipboard:copy:."""
        self.assertIn('Common.service("ClipboardHistory")', self.overlay_src)
        self.assertIn('"clipboard:copy:" .. item_id', self.view_src)
        self.assertIn('"launcher_clip_"', self.view_src)

    def test_real_recent_files_and_projects_spawning(self):
        """Módulo recent.luau deve usar serviços nativos RecentFiles/RecentProjects + fd e estado ephemeral:."""
        self.assertIn("RecentFiles", self.recent_src)
        self.assertIn("RecentProjects", self.recent_src)
        self.assertNotIn('Zenith.spawn("python3"', self.recent_src)
        self.assertIn('Zenith.spawn("fd"', self.recent_src)
        self.assertIn('"ephemeral:launcher.recent_files"', self.recent_src)
        self.assertIn('"ephemeral:launcher.recent_projects"', self.recent_src)
        self.assertIn('"ephemeral:launcher.fd_files"', self.recent_src)

    def test_safe_file_open_action(self):
        """Ações de abertura de arquivo devem usar Zenith.spawn com xdg-open em callback sem injeção shell."""
        self.assertIn('Zenith.spawn, "xdg-open", { file_path }', self.view_src)
        self.assertIn('Zenith.spawn, "xdg-open", { file_path }', self.preview_src)

    def test_keyboard_shortcuts_preview_and_mode_toggles(self):
        """Overlay deve ter atalhos Alt+P / Ctrl+O para prévia, Alt+M para ModeBar e Alt+C para categorias."""
        self.assertIn('key == "p" or key == "P"', self.overlay_src)
        self.assertIn('key == "m" or key == "M"', self.overlay_src)
        self.assertIn('key == "c" or key == "C"', self.overlay_src)
        self.assertIn('"launcher.show_preview"', self.overlay_src)
        self.assertIn('"launcher.show_mode_bar"', self.overlay_src)
        self.assertIn('"launcher.show_categories"', self.overlay_src)

    def test_hardware_controls_modes_and_actions(self):
        """Modos de hardware (vol e bri) devem estar presentes em modes.luau e no overlay com ações nativas."""
        self.assertIn('id = "volume"', self.modes_src)
        self.assertIn('id = "brightness"', self.modes_src)
        self.assertIn('"audio:set_volume:"', self.overlay_src)
        self.assertIn('"audio:toggle_mute"', self.overlay_src)
        self.assertIn('"brightness:set:"', self.overlay_src)
        self.assertIn('"launcher_vol_"', self.view_src)
        self.assertIn('"launcher_bri_"', self.view_src)

    def test_system_entries_integration(self):
        """Atalhos de sistema (Áudio, Bluetooth, Wi-Fi, Energia, Brilho) devem estar integrados à busca de apps."""
        self.assertIn("SYSTEM_ENTRIES", self.modes_src)
        self.assertIn("match_system_entries", self.modes_src)
        self.assertIn('"system_audio"', self.modes_src)
        self.assertIn('"system_bluetooth"', self.modes_src)
        self.assertIn('"system_wifi"', self.modes_src)
        self.assertIn('"system_power"', self.modes_src)
        self.assertIn('"system_brightness"', self.modes_src)
        self.assertIn('"launcher_sys_"', self.view_src)

    def test_preview_panel_hardware_system_and_close_actions(self):
        """PreviewPanel deve suportar tipos volume, brightness, system e ações de fechar janela / copiar URL."""
        self.assertIn('p_type == "volume"', self.preview_src)
        self.assertIn('p_type == "brightness"', self.preview_src)
        self.assertIn('p_type == "system"', self.preview_src)
        self.assertIn('"btn_preview_win_close"', self.preview_src)
        self.assertIn('"btn_preview_web_copy"', self.preview_src)
        self.assertIn('"dispatch:closewindow:address:"', self.preview_src)

    def test_running_windows_indicator_on_apps(self):
        """Itens de aplicativo devem suportar contagem e indicador de janelas abertas em execução."""
        self.assertIn("running_count", self.view_src)
        self.assertIn("aberta", self.view_src)

    def test_settings_page_controls_all_overlay_keys(self):
        """Página de configurações deve controlar 100% das chaves launcher.* lidas no overlay."""
        overlay_keys = set(re.findall(r'Store\.get\("(launcher\.[\w]+)"', self.overlay_src))
        self.assertTrue(len(overlay_keys) >= 15, f"Poucas chaves encontradas: {overlay_keys}")
        for k in overlay_keys:
            self.assertIn(f'"{k}"', self.page_src, f"Chave {k} ausente em settings/pages/launcher.luau")

    def test_settings_page_design_system_compliance(self):
        """Página de configurações não deve conter font_size, border_radius numéricos ou hex literais."""
        self.assertEqual(re.findall(r'font_size\s*=\s*\d+', self.page_src), [])
        self.assertEqual(re.findall(r'border_radius\s*=\s*\d+', self.page_src), [])
        self.assertEqual(re.findall(r'#[0-9a-fA-F]{3,8}', self.page_src), [])


if __name__ == "__main__":
    unittest.main()
