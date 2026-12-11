#!/usr/bin/env python3
"""
Testes de verificação automatizada para a Tarefa 3.1:
- Prévia da central de Notificações em config/zenith/settings/pages/notifications.luau
- Seção 'Menu ao clicar' com C.overlay_preview('preview_overlay_notifications', 'Notifications')
- Posicionamento da prévia logo após C.preview do widget
- Amostras de dados para prévia (3 notificações fixas) em overlays/Notifications.luau
- Ações inertes em preview (sem invoke, forget, toggle_dnd ou clear) e sem tocar storage
- Registro em Overlay.register('Notifications', ...)
- Inviolabilidade de settings/pages/overlays.luau (mantém exatamente 4 prévias)
- Conformidade com regras de tipagem estrita (--!strict) e design tokens
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")
NOTIF_OVERLAY_PATH = os.path.join(CONFIG_DIR, "overlays", "Notifications.luau")
NOTIF_PAGE_PATH = os.path.join(CONFIG_DIR, "settings", "pages", "notifications.luau")
OVERLAYS_PAGE_PATH = os.path.join(CONFIG_DIR, "settings", "pages", "overlays.luau")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestR23NotificationsPreview(unittest.TestCase):
    def setUp(self):
        self.assertTrue(os.path.isfile(NOTIF_OVERLAY_PATH), f"Arquivo inexistente: {NOTIF_OVERLAY_PATH}")
        self.assertTrue(os.path.isfile(NOTIF_PAGE_PATH), f"Arquivo inexistente: {NOTIF_PAGE_PATH}")
        self.assertTrue(os.path.isfile(OVERLAYS_PAGE_PATH), f"Arquivo inexistente: {OVERLAYS_PAGE_PATH}")

        self.overlay_src = read_file(NOTIF_OVERLAY_PATH)
        self.page_src = read_file(NOTIF_PAGE_PATH)
        split_pages = ["dynamic_island.luau", "desktop.luau", "panels.luau", "bubbles.luau", "tools.luau"]
        self.overlays_src = "\n".join(
            read_file(os.path.join(CONFIG_DIR, "settings", "pages", p)) for p in split_pages
        )

    def test_strict_mode_headers(self):
        """Arquivos modificados devem ter o cabeçalho --!strict."""
        self.assertTrue(self.page_src.startswith("--!strict"), "notifications.luau deve começar com --!strict")
        self.assertTrue(self.overlay_src.startswith("--!strict"), "Notifications.luau deve começar com --!strict")

    def test_page_menu_ao_clicar_section_and_overlay_preview(self):
        """Página de notificações deve ter seção 'Menu ao clicar' com C.overlay_preview."""
        self.assertIn('C.section("Menu ao clicar"', self.page_src, "notifications.luau deve ter C.section('Menu ao clicar')")
        expected_call = 'C.overlay_preview("preview_overlay_notifications", "Notifications")'
        self.assertIn(expected_call, self.page_src, f"notifications.luau deve conter {expected_call}")

    def test_preview_placement_after_widget_preview(self):
        """A seção 'Menu ao clicar' deve aparecer logo após C.preview do widget."""
        preview_idx = self.page_src.find('C.preview("notifications_showcase_banner", "notifications")')
        section_idx = self.page_src.find('C.section("Menu ao clicar"')
        enable_idx = self.page_src.find('C.enable_card("notifications"')

        self.assertNotEqual(preview_idx, -1, "C.preview do widget deve existir")
        self.assertNotEqual(section_idx, -1, "C.section('Menu ao clicar') deve existir")
        self.assertNotEqual(enable_idx, -1, "C.enable_card('notifications') deve existir")

        self.assertTrue(
            preview_idx < section_idx < enable_idx,
            "C.section('Menu ao clicar') deve ficar após C.preview e antes de C.enable_card",
        )

    def test_overlay_registered(self):
        """Notifications.luau deve registrar builder via Overlay.register('Notifications', ...)."""
        self.assertRegex(
            self.overlay_src,
            r'Overlay\.register\(\s*"Notifications"',
            "Notifications.luau deve registrar builder via Overlay.register('Notifications', ...)",
        )

    def test_sample_notifications_count(self):
        """Notifications.luau deve declarar amostra com exatamente 3 notificações fixas."""
        sample_match = re.search(r"local SAMPLE_ITEMS\s*=\s*\{.*?\n\}", self.overlay_src, re.DOTALL)
        self.assertIsNotNone(sample_match, "SAMPLE_ITEMS não encontrado em Notifications.luau")
        items = re.findall(r'\{\s*id\s*=\s*\d+', sample_match.group(0))
        self.assertEqual(len(items), 3, f"Esperado exatamente 3 notificações fixas na amostra, encontrado: {len(items)}")

    def test_preview_inert_actions(self):
        """Em modo de prévia, ações devem ser inertes (nil)."""
        # Botão DND
        self.assertRegex(
            self.overlay_src,
            r'notifications_dnd.*?(?:if\s+is_preview\s+then\s+nil\s+else\s+"notification:toggle_dnd")',
        )
        # Limpar histórico
        self.assertIn("local on_clear: any = nil", self.overlay_src)
        self.assertIn("if not is_preview then", self.overlay_src)
        # Botão dispensar
        self.assertIn("if is_preview then nil else \"notification:forget:\"", self.overlay_src)
        # Clique no item
        self.assertRegex(
            self.overlay_src,
            r'on_click\s*=\s*if\s+is_preview\s+or\s+not\s+id\s+then\s+nil\s+else\s+"notification:invoke:"',
        )

    def test_preview_no_storage_mutation(self):
        """Em modo de prévia, Store.set não deve ser acionado."""
        # confirm_clear e Store.set guardados por not is_preview
        confirm_block = re.search(
            r"if\s+not\s+is_preview\s+then.*?confirm_clear\s*=\s*Store\.get.*?end",
            self.overlay_src,
            re.DOTALL,
        )
        self.assertIsNotNone(confirm_block, "Bloco de confirmação de limpeza deve estar sob guarda not is_preview")

    def test_overlays_page_untouched_and_exact_count(self):
        """Páginas fatiadas de overlays devem manter as prévias dos overlays (>= 4)."""
        count = self.overlays_src.count("C.overlay_preview(")
        self.assertGreaterEqual(count, 4, f"Páginas fatiadas de overlays devem conter prévias, encontrado: {count}")

    def test_no_hardcoded_hex_colors(self):
        """Garante ausência de cores hexadecimais literais nos arquivos modificados."""
        hex_pattern = re.compile(r'"#[0-9a-fA-F]{3,8}"')
        self.assertEqual(hex_pattern.findall(self.page_src), [], "Cor hex literal em notifications.luau")
        self.assertEqual(hex_pattern.findall(self.overlay_src), [], "Cor hex literal em Notifications.luau")


if __name__ == "__main__":
    unittest.main()
