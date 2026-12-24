#!/usr/bin/env python3
"""
Testes automatizados para a página de Atalhos das Configurações.
1. settings/registry: entrada shortcuts existe, antes de system, com metadados corretos.
2. settings/pages/shortcuts: página existe, usa --!strict, C.page, e estrutura de dados estática.
3. Atalhos reais: menciona Ctrl+Z, Ctrl+F, Alt+1 e pelo menos um atalho de cada overlay listado.
4. Higiene visual: sem Store.set, sem hex fixo, sem font_size ou border_radius literais.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def read(rel: str) -> str:
    with open(os.path.join(CONFIG_DIR, rel), "r", encoding="utf-8") as f:
        return f.read()


class TestShortcutsPage(unittest.TestCase):
    def test_registry_entry(self):
        reg = read("settings/registry.luau")
        self.assertTrue(reg.startswith("--!strict"), "registry.luau deve usar --!strict")

        # Verifica presença e campos do shortcuts
        self.assertIn('id = "shortcuts"', reg, "Registry.general deve conter id = 'shortcuts'")
        self.assertIn('module = "settings/pages/shortcuts"', reg, "shortcuts deve apontar para settings/pages/shortcuts")
        self.assertIn('breadcrumb = "Atalhos de Teclado"', reg, "breadcrumb incorreto")
        self.assertIn('label = "Atalhos"', reg, "label incorreto")
        self.assertIn('icon = "keyboard"', reg, "ícone de teclado ausente")

        # shortcuts deve vir antes de system no Registry.general
        pos_shortcuts = reg.find('id = "shortcuts"')
        pos_system = reg.find('id = "system"')
        self.assertNotEqual(pos_shortcuts, -1)
        self.assertNotEqual(pos_system, -1)
        self.assertLess(pos_shortcuts, pos_system, "shortcuts deve ser posicionado antes de system")

    def test_shortcuts_page_structure(self):
        page_path = os.path.join(CONFIG_DIR, "settings", "pages", "shortcuts.luau")
        self.assertTrue(os.path.isfile(page_path), "Arquivo shortcuts.luau não encontrado")

        src = read("settings/pages/shortcuts.luau")
        self.assertTrue(src.startswith("--!strict"), "shortcuts.luau deve ter --!strict no topo")
        self.assertIn("C.page(", src, "shortcuts.luau deve usar C.page")
        self.assertIn('"settings_page_shortcuts"', src, "ID raiz da página deve ser settings_page_shortcuts")
        self.assertIn("C.section(", src, "shortcuts.luau deve usar C.section para cada grupo")

        # Verificação de tokens do Design System
        self.assertIn("Theme.surface_container_high", src, "Chip deve usar Theme.surface_container_high")
        self.assertIn("Theme.radius.sm", src, "Chip deve usar Theme.radius.sm")
        self.assertIn("Theme.font.caption", src, "Chip deve usar Theme.font.caption")
        self.assertIn("Theme.font.body", src, "Descrição deve usar Theme.font.body")
        self.assertIn("Theme.text", src, "Descrição deve usar Theme.text")

    def test_required_shortcuts_and_overlays(self):
        src = read("settings/pages/shortcuts.luau")

        # Atalhos obrigatórios especificados no brief
        self.assertIn("Ctrl+Z", src, "Ctrl+Z deve estar documentado")
        self.assertIn("Ctrl+F", src, "Ctrl+F deve estar documentado")
        self.assertIn("Alt+1", src, "Alt+1 deve estar documentado")

        # Grupos obrigatórios
        expected_groups = [
            "Geral dos overlays",
            "Configurações",
            "Launcher",
            "Áudio",
            "Calendário",
            "Mídia",
            "Clipboard",
            "Rede",
            "Bluetooth",
            "Energia",
            "Notificações",
        ]
        for group in expected_groups:
            self.assertIn(f'title = "{group}"', src, f"Grupo '{group}' ausente na página de atalhos")

        # Pelo menos um atalho de cada overlay listado
        overlay_shortcuts = {
            "Configurações": ["Ctrl+F", "Ctrl+Z"],
            "Launcher": ["Alt+1", "Escape", "Esc", "Tab"],
            "Áudio": ["m", "+ / =", "-"],
            "Calendário": ["PageUp", "PageDown", "Left", "Right", "t"],
            "Mídia": ["Espaço", "p", "Left", "Right"],
            "Clipboard": ["Ctrl+F", "Esc", "Enter"],
            "Rede": ["r", "Esc"],
            "Bluetooth": ["r", "Esc"],
            "Energia": ["Esc"],
            "Notificações": ["Esc"],
        }
        for overlay, shortcuts in overlay_shortcuts.items():
            found = any(s in src for s in shortcuts)
            self.assertTrue(found, f"Nenhum atalho encontrado para o overlay {overlay}")

    def test_hygiene_and_anti_regression(self):
        src = read("settings/pages/shortcuts.luau")

        # Sem controles interativos (sem Store.set)
        self.assertNotIn("Store.set(", src, "Página somente leitura não deve chamar Store.set")
        self.assertNotIn("Zenith.TextInput(", src, "Página não deve ter campos de input")

        # Sem hex fixo (#...)
        hex_colors = re.findall(r'#[0-9a-fA-F]{3,8}', src)
        self.assertEqual(hex_colors, [], f"Hex fixo encontrado: {hex_colors}")

        # Sem font_size literal (deve usar Theme.font.*)
        font_matches = re.findall(r'font_size\s*=\s*\d', src)
        self.assertEqual(font_matches, [], f"font_size literal encontrado: {font_matches}")

        # Sem border_radius literal (deve usar Theme.radius.*)
        radius_matches = re.findall(r'border_radius\s*=\s*\d', src)
        self.assertEqual(radius_matches, [], f"border_radius literal encontrado: {radius_matches}")


if __name__ == "__main__":
    unittest.main()
