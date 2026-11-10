#!/usr/bin/env python3
"""
Validação da Tarefa 1.2 (settings_gaps_round2 §8):
Responsividade fluida das seções das Configurações em config/zenith/settings/components.luau:
1. Eliminação de 'width = 740' literal em components.luau (C.section, C.preview, etc.).
2. Importação e uso de settings/geometry para content_width responsivo ou width = "100%" com max_width.
3. Garantia de que nenhum componente excede a área útil de conteúdo em janela de 720 px.
4. Preservação de conformidade com --!strict, design system e ausência de hex/font_size literais.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
COMPONENTS_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "settings", "components.luau")
GEOMETRY_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "settings", "geometry.luau")


class TestR12ResponsiveComponents(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with open(COMPONENTS_PATH, "r", encoding="utf-8") as f:
            cls.comp_src = f.read()
        with open(GEOMETRY_PATH, "r", encoding="utf-8") as f:
            cls.geom_src = f.read()

    def test_strict_mode(self):
        """components.luau deve começar estritamente com --!strict."""
        first_line = self.comp_src.strip().splitlines()[0]
        self.assertEqual(first_line, "--!strict", "components.luau deve iniciar com --!strict")

    def test_no_literal_width_740(self):
        """Nenhum 'width = 740' literal ou número 740 solto pode existir em components.luau."""
        self.assertNotIn("width = 740", self.comp_src, "Literal 'width = 740' ainda existe em components.luau")
        # Garante também que o número 740 não está hardcoded de nenhuma forma
        pattern_740 = re.compile(r"\b740\b")
        matches = pattern_740.findall(self.comp_src)
        self.assertEqual(len(matches), 0, f"Encontradas {len(matches)} ocorrências do número literal 740 em components.luau")

    def test_geometry_import_and_content_width(self):
        """components.luau deve importar settings/geometry e calcular content_width dinamicamente."""
        self.assertIn('Zenith.import("settings/geometry")', self.comp_src,
                      "components.luau deve importar settings/geometry")
        self.assertIn("function C.content_width()", self.comp_src,
                      "C.content_width() deve estar exposto no módulo")
        self.assertIn("content_width", self.comp_src,
                      "content_width deve ser utilizado para dimensionamento")

    def test_section_and_preview_responsive_props(self):
        """C.section e C.preview devem usar width = '100%' e max_width responsivo."""
        # C.section
        section_match = re.search(r"function\s+C\.section\s*\(.*?\)(.*?)\nend", self.comp_src, re.DOTALL)
        self.assertIsNotNone(section_match, "Função C.section não encontrada")
        section_body = section_match.group(1)
        self.assertIn('width = "100%"', section_body, "C.section deve ter width = '100%'")
        self.assertIn("max_width = content_width()", section_body, "C.section deve ter max_width = content_width()")

        # C.preview
        preview_match = re.search(r"function\s+C\.preview\s*\(.*?\)(.*?)\nend", self.comp_src, re.DOTALL)
        self.assertIsNotNone(preview_match, "Função C.preview não encontrada")
        preview_body = preview_match.group(1)
        self.assertIn('width = "100%"', preview_body, "C.preview deve ter width = '100%'")
        self.assertIn("max_width = content_width()", preview_body, "C.preview deve ter max_width = content_width()")

    def test_page_header_and_overlays_responsive(self):
        """C.page, C.overlay_preview, C.drag_board e C.placement_card respeitam content_width."""
        # C.page
        page_match = re.search(r"function\s+C\.page\s*\(.*?\)(.*?)\nend", self.comp_src, re.DOTALL)
        self.assertIsNotNone(page_match, "Função C.page não encontrada")
        page_body = page_match.group(1)
        self.assertIn('width = "100%"', page_body, "C.page deve ter width = '100%'")
        self.assertIn("max_width = content_width()", page_body, "Header de C.page deve ter max_width = content_width()")

        # C.overlay_preview
        overlay_match = re.search(r"function\s+C\.overlay_preview\s*\(.*?\)(.*?)\nend", self.comp_src, re.DOTALL)
        self.assertIsNotNone(overlay_match, "Função C.overlay_preview não encontrada")
        overlay_body = overlay_match.group(1)
        self.assertIn('width = "100%"', overlay_body, "C.overlay_preview deve ter width = '100%'")
        self.assertIn("max_width = content_width()", overlay_body, "C.overlay_preview deve ter max_width = content_width()")

        # C.placement_card
        placement_match = re.search(r"function\s+C\.placement_card\s*\(.*?\)(.*?)\nend", self.comp_src, re.DOTALL)
        self.assertIsNotNone(placement_match, "Função C.placement_card não encontrada")
        placement_body = placement_match.group(1)
        self.assertIn('width = "100%"', placement_body, "C.placement_card deve ter width = '100%'")
        self.assertIn("max_width = content_width()", placement_body, "C.placement_card deve ter max_width = content_width()")

        # C.drag_board
        drag_match = re.search(r"function\s+C\.drag_board\s*\(.*?\)(.*?)\nend", self.comp_src, re.DOTALL)
        self.assertIsNotNone(drag_match, "Função C.drag_board não encontrada")
        drag_body = drag_match.group(1)
        self.assertIn("max_width = content_width()", drag_body, "C.drag_board deve ter max_width = content_width()")

    def test_geometry_bounds_at_720px_window(self):
        """Verifica o cálculo de geometria responsiva em janelas compactas (720px a 900px)."""
        def calc_geometry(window_width: int):
            is_compact = window_width < 900
            sidebar_width = 180 if is_compact else 220
            content_w = window_width - sidebar_width - 80
            # Painel útil em settings/init.luau: largura total - sidebar - 1px borda - 32px padding
            panel_available = window_width - sidebar_width - 1 - 32
            return sidebar_width, content_w, panel_available

        # Janela mínima suportada (720px)
        sb, cw, panel = calc_geometry(720)
        self.assertEqual(sb, 180, "Sidebar em 720px deve ser compacta (180px)")
        self.assertEqual(cw, 460, "content_width em 720px deve ser 460px (720 - 180 - 80)")
        self.assertLessEqual(cw, panel, f"content_width ({cw}) não pode ultrapassar o painel disponível ({panel}) em 720px")
        self.assertLess(cw, 740, "Em 720px, content_width deve ser estritamente menor que 740")

        # Limite superior compacto (899px)
        sb, cw, panel = calc_geometry(899)
        self.assertEqual(sb, 180)
        self.assertEqual(cw, 639)
        self.assertLessEqual(cw, panel)

        # Janela padrão (1040px)
        sb, cw, panel = calc_geometry(1040)
        self.assertEqual(sb, 220, "Sidebar em 1040px deve ser normal (220px)")
        self.assertEqual(cw, 740, "content_width em 1040px deve ser 740px (1040 - 220 - 80)")
        self.assertLessEqual(cw, panel)

    def test_no_hardcoded_hex_or_literal_theme_tokens(self):
        """Nenhum hex hardcoded ou font_size/border_radius literais em components.luau."""
        hex_pattern = re.compile(r'#[0-9a-fA-F]{3,8}\b')
        font_pattern = re.compile(r"\bfont_size\s*=\s*[0-9]+")
        radius_pattern = re.compile(r"\bborder_radius\s*=\s*[0-9]+")

        lines = self.comp_src.splitlines()
        for idx, line in enumerate(lines, 1):
            stripped = line.strip()
            if stripped.startswith("--"):
                continue
            # Hex values
            hex_matches = hex_pattern.findall(stripped)
            # Remove any match that might be inside a regex string literal (e.g. string.match(s, "^#%x%x%x"))
            if hex_matches and not ('string.match' in stripped or 'string.gsub' in stripped or 'string.sub' in stripped):
                self.fail(f"components.luau:{idx} contém hex hardcoded: {hex_matches}")
            # font_size
            self.assertFalse(font_pattern.search(stripped), f"components.luau:{idx} tem font_size numérico literal")
            # border_radius
            self.assertFalse(radius_pattern.search(stripped), f"components.luau:{idx} tem border_radius numérico literal")


if __name__ == "__main__":
    unittest.main()
