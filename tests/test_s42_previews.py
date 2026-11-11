#!/usr/bin/env python3
"""
Testes de verificação automatizada para a Tarefa 4.2:
- Registro de preview do Dock em overlays/Dock.luau via Overlay.register("Dock", ...)
- Registro de preview do Launcher em overlays/Launcher.luau via Overlay.register("Launcher", ...)
- Dados de amostra para Dock (4 apps fixos + 1 aberto) e Launcher (busca vazia + 5 apps)
- Ações inertes em preview (sem spawn, sem tocar storage persistente nem ui.*)
- Inclusão de C.overlay_preview no topo das páginas settings/pages/dock.luau e settings/pages/launcher.luau
- Conformidade com regras de tipagem estrita (--!strict) e design tokens
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")
DOCK_OVERLAY_PATH = os.path.join(CONFIG_DIR, "overlays", "Dock.luau")
LAUNCHER_OVERLAY_PATH = os.path.join(CONFIG_DIR, "overlays", "Launcher.luau")
LAUNCHER_VIEW_PATH = os.path.join(CONFIG_DIR, "launcher", "view.luau")
DOCK_PAGE_PATH = os.path.join(CONFIG_DIR, "settings", "pages", "dock.luau")
LAUNCHER_PAGE_PATH = os.path.join(CONFIG_DIR, "settings", "pages", "launcher.luau")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestS42Previews(unittest.TestCase):
    def setUp(self):
        self.assertTrue(os.path.isfile(DOCK_OVERLAY_PATH), f"Arquivo inexistente: {DOCK_OVERLAY_PATH}")
        self.assertTrue(os.path.isfile(LAUNCHER_OVERLAY_PATH), f"Arquivo inexistente: {LAUNCHER_OVERLAY_PATH}")
        self.assertTrue(os.path.isfile(LAUNCHER_VIEW_PATH), f"Arquivo inexistente: {LAUNCHER_VIEW_PATH}")
        self.assertTrue(os.path.isfile(DOCK_PAGE_PATH), f"Arquivo inexistente: {DOCK_PAGE_PATH}")
        self.assertTrue(os.path.isfile(LAUNCHER_PAGE_PATH), f"Arquivo inexistente: {LAUNCHER_PAGE_PATH}")

        self.dock_overlay_src = read_file(DOCK_OVERLAY_PATH)
        self.launcher_overlay_src = read_file(LAUNCHER_OVERLAY_PATH)
        self.launcher_view_src = read_file(LAUNCHER_VIEW_PATH)
        self.dock_page_src = read_file(DOCK_PAGE_PATH)
        self.launcher_page_src = read_file(LAUNCHER_PAGE_PATH)

    def test_strict_mode_headers(self):
        """Todos os arquivos tocados devem ter cabeçalho --!strict."""
        self.assertTrue(self.dock_overlay_src.startswith("--!strict"), "Dock.luau deve ser --!strict")
        self.assertTrue(self.launcher_overlay_src.startswith("--!strict"), "Launcher.luau deve ser --!strict")
        self.assertTrue(self.dock_page_src.startswith("--!strict"), "dock.luau deve ser --!strict")
        self.assertTrue(self.launcher_page_src.startswith("--!strict"), "launcher.luau deve ser --!strict")

    def test_dock_overlay_registration_and_preview_guard(self):
        """Dock.luau deve registrar builder via Overlay.register('Dock', ...) e checar Overlay.is_preview()."""
        self.assertIn('Overlay.register("Dock"', self.dock_overlay_src, "Overlay.register('Dock', ...) ausente")
        self.assertIn("Overlay.is_preview()", self.dock_overlay_src, "Overlay.is_preview() ausente em Dock.luau")

    def test_dock_sample_data_specification(self):
        """Dock em preview deve ter 4 apps fixos e 1 app aberto de amostra."""
        self.assertIn("SAMPLE_PINNED", self.dock_overlay_src, "SAMPLE_PINNED ausente no Dock")
        # 4 apps fixos na amostra
        sample_pinned_matches = re.findall(
            r'\{\s*name\s*=\s*"[^"]+",\s*exec\s*=\s*"[^"]+",\s*class\s*=\s*"[^"]+"',
            self.dock_overlay_src
        )
        # Deve haver pelo menos 4 no bloco de amostra
        self.assertTrue(len(sample_pinned_matches) >= 4, f"Esperado pelo menos 4 apps fixos, encontrados: {len(sample_pinned_matches)}")

        # 1 app aberto na amostra (ex: spotify)
        self.assertIn("SAMPLE_RUNNING_MAP", self.dock_overlay_src, "SAMPLE_RUNNING_MAP ausente no Dock")
        self.assertIn("SAMPLE_RUNNING_ORDER", self.dock_overlay_src, "SAMPLE_RUNNING_ORDER ausente no Dock")

    def test_dock_preview_inert_actions(self):
        """Dock em preview não deve disparar cliques, spawn nem mutação de storage."""
        # on_click inerte em preview
        self.assertIn("if is_prev then nil", self.dock_overlay_src, "on_click deve ser nulo/inerte em preview")
        # on_middle_click e on_right_click inertes em preview
        self.assertRegex(self.dock_overlay_src, r"on_middle_click\s*=\s*if is_prev then nil")
        self.assertRegex(self.dock_overlay_src, r"on_right_click\s*=\s*if is_prev then nil")

    def test_dock_preview_reduced_card_decision(self):
        """Dock renderiza faixa centralizada (zenith_dock_preview) com altura dock_h em preview."""
        self.assertIn('"zenith_dock_preview"', self.dock_overlay_src, "zenith_dock_preview ausente")
        self.assertIn('"zenith_dock_preview_capsule"', self.dock_overlay_src, "zenith_dock_preview_capsule ausente")

    def test_launcher_overlay_registration_and_preview_guard(self):
        """Launcher.luau deve registrar builder via Overlay.register('Launcher', ...) e checar Overlay.is_preview()."""
        self.assertIn('Overlay.register("Launcher"', self.launcher_overlay_src, "Overlay.register('Launcher', ...) ausente")
        self.assertIn("Overlay.is_preview()", self.launcher_overlay_src, "Overlay.is_preview() ausente em Launcher.luau")

    def test_launcher_sample_data_specification(self):
        """Launcher em preview deve ter busca vazia e 5 apps de amostra."""
        self.assertIn("SAMPLE_APPS", self.launcher_overlay_src, "SAMPLE_APPS ausente em Launcher.luau")
        # Deve ter busca vazia em preview
        self.assertRegex(self.launcher_overlay_src, r'local query = if is_prev\s+then ""')

        # 5 apps na amostra
        sample_apps_block = re.search(r"local SAMPLE_APPS\s*=\s*\{.*?\n\}", self.launcher_overlay_src, re.DOTALL)
        self.assertIsNotNone(sample_apps_block, "Bloco SAMPLE_APPS não encontrado")
        apps_found = re.findall(r'name\s*=\s*"([^"]+)"', sample_apps_block.group(0))
        self.assertEqual(len(apps_found), 5, f"Esperado exatamente 5 apps de amostra no Launcher, encontrados: {apps_found}")

    def test_launcher_preview_inert_actions_and_no_storage_mutation(self):
        """Launcher em preview deve ter ações inertes, input inativo e não mutar storage."""
        # App item on_click inerte
        self.assertRegex(self.launcher_view_src, r'on_click\s*=\s*if is_prev then nil else "launch:"')
        # Category pills on_click inerte
        self.assertRegex(self.launcher_overlay_src, r'on_click\s*=\s*if is_prev then nil else function\(\)')
        # TextInput active = not is_prev e on_change inerte
        self.assertIn("active = not is_prev", self.launcher_overlay_src, "TextInput active deve ser false em preview")
        self.assertIn("on_change = if is_prev then nil else", self.launcher_overlay_src, "TextInput on_change deve ser nil em preview")

    def test_launcher_preview_does_not_create_real_window(self):
        """LauncherOverlay não deve criar Zenith.Window quando Overlay.is_preview() for true."""
        self.assertIn("local function LauncherOverlay()", self.launcher_overlay_src)
        self.assertRegex(self.launcher_overlay_src, r"if Overlay\.is_preview\(\) then\s+return card\s+end")

    def test_dock_page_has_preview_at_top(self):
        """settings/pages/dock.luau deve conter C.overlay_preview('preview_dock', 'Dock') no topo."""
        self.assertIn('C.overlay_preview("preview_dock", "Dock")', self.dock_page_src, "C.overlay_preview para Dock ausente na página dock")
        # Garante que está dentro da primeira seção C.section("Dock", ...)
        section_idx = self.dock_page_src.find('C.section("Dock"')
        preview_idx = self.dock_page_src.find('C.overlay_preview("preview_dock", "Dock")')
        toggle_idx = self.dock_page_src.find('C.toggle("toggle_dock_enabled"')
        self.assertTrue(section_idx < preview_idx < toggle_idx, "preview_dock deve estar no topo da primeira seção antes dos toggles")

    def test_launcher_page_has_preview_at_top(self):
        """settings/pages/launcher.luau deve conter C.overlay_preview('preview_launcher', 'Launcher') no topo."""
        self.assertIn('C.overlay_preview("preview_launcher", "Launcher")', self.launcher_page_src, "C.overlay_preview para Launcher ausente na página launcher")
        # Garante que está no topo da primeira seção C.section("Janela", ...)
        section_idx = self.launcher_page_src.find('C.section("Janela"')
        preview_idx = self.launcher_page_src.find('C.overlay_preview("preview_launcher", "Launcher")')
        grid_idx = self.launcher_page_src.find('C.grid({')
        self.assertTrue(section_idx < preview_idx < grid_idx, "preview_launcher deve estar no topo da primeira seção antes do grid")

    def test_no_hardcoded_hex_colors(self):
        """Garante ausência de cores hexadecimais literais nos arquivos modificados."""
        hex_pattern = re.compile(r'"#[0-9a-fA-F]{3,8}"')
        self.assertEqual(hex_pattern.findall(self.dock_page_src), [], "Cor hex literal em dock.luau")
        self.assertEqual(hex_pattern.findall(self.launcher_page_src), [], "Cor hex literal em launcher.luau")
        # Nos overlays, verificar que não foram inseridos hex adicionais
        self.assertEqual(hex_pattern.findall(self.dock_overlay_src), [], "Cor hex literal em Dock.luau")


if __name__ == "__main__":
    unittest.main()
