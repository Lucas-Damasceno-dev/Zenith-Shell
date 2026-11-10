#!/usr/bin/env python3
"""
Testes de validação da tarefa UX1:
Prevenção de transbordo à direita na página Barra das Configurações:
1. Nenhuma largura literal width = <número >= 300> em bar.luau.
2. Textos de descrição de preset com wrap = true ou truncate = true.
3. Cartão do preset atual com título truncate = true e descrição wrap = true.
4. Grade do catálogo responsiva usando C.content_width() (2 colunas em >= 700 px, 1 abaixo).
5. Cards do catálogo com flex_basis = 0, flex_grow = 1, min_width = 0.
6. Prévia da barra no topo respeitando C.content_width() / "100%" sem ultrapassar.
7. Conformidade com --!strict, ausência de hex fixo e ausência de font_size literal.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
BAR_PAGE_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "settings", "pages", "bar.luau")


class TestUX1BarPageWidth(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with open(BAR_PAGE_PATH, "r", encoding="utf-8") as f:
            cls.src = f.read()

    def test_strict_mode(self):
        """bar.luau deve começar estritamente com --!strict."""
        first_line = self.src.strip().splitlines()[0]
        self.assertEqual(first_line, "--!strict", "bar.luau deve iniciar com --!strict")

    def test_no_literal_width_ge_300(self):
        """Nenhum width = <número >= 300> literal pode existir em bar.luau."""
        pattern = re.compile(r"\bwidth\s*=\s*(\d+)")
        matches = pattern.findall(self.src)
        for m in matches:
            val = int(m)
            self.assertLess(
                val,
                300,
                f"Encontrado width literal fixo excessivo ({val} >= 300) em bar.luau",
            )

    def test_preset_descriptions_wrap_or_truncate(self):
        """Textos de descrição de preset devem possuir wrap = true ou truncate = true."""
        # active_def.description
        active_desc = re.search(
            r"Zenith\.Text\(\s*\{[^}]*text\s*=\s*active_def\.description[^}]*\}\s*\)",
            self.src,
        )
        self.assertIsNotNone(active_desc, "Texto active_def.description não encontrado")
        self.assertTrue(
            "wrap = true" in active_desc.group(0) or "truncate = true" in active_desc.group(0),
            "active_def.description deve ter wrap = true ou truncate = true",
        )

        # p.description no preset_card
        p_desc = re.search(
            r"Zenith\.Text\(\s*\{[^}]*text\s*=\s*p\.description[^}]*\}\s*\)",
            self.src,
        )
        self.assertIsNotNone(p_desc, "Texto p.description não encontrado")
        self.assertTrue(
            "wrap = true" in p_desc.group(0) or "truncate = true" in p_desc.group(0),
            "p.description deve ter wrap = true ou truncate = true",
        )

    def test_active_preset_showcase_card(self):
        """Cartão do preset atual: descrição com wrap = true, título com truncate = true, max_width."""
        showcase_match = re.search(
            r'id\s*=\s*"bar_active_showcase".*?children\s*=\s*\{',
            self.src,
            re.DOTALL,
        )
        self.assertIsNotNone(showcase_match, "Container bar_active_showcase não encontrado")
        self.assertIn(
            "max_width = C.content_width()",
            showcase_match.group(0),
            "bar_active_showcase deve ter max_width = C.content_width()",
        )

        # Título com truncate = true
        title_match = re.search(
            r"Zenith\.Text\(\s*\{[^}]*text\s*=\s*active_def\.name[^}]*\}\s*\)",
            self.src,
        )
        self.assertIsNotNone(title_match, "Texto active_def.name não encontrado")
        self.assertIn(
            "truncate = true",
            title_match.group(0),
            "active_def.name deve ter truncate = true",
        )

        # Descrição com wrap = true
        desc_match = re.search(
            r"Zenith\.Text\(\s*\{[^}]*text\s*=\s*active_def\.description[^}]*\}\s*\)",
            self.src,
        )
        self.assertIsNotNone(desc_match, "Texto active_def.description não encontrado")
        self.assertIn(
            "wrap = true",
            desc_match.group(0),
            "active_def.description deve ter wrap = true",
        )

    def test_catalog_grid_responsive_and_flex_properties(self):
        """Grade do catálogo: 2 colunas em >= 700 px, 1 coluna abaixo; cards com flex_basis, flex_grow, min_width."""
        # Responsividade do grid via C.content_width()
        self.assertIn(
            "C.content_width() >= 700",
            self.src,
            "bar.luau deve calcular número de colunas baseado em C.content_width() >= 700",
        )

        # Uso de C.grid com número dinâmico de colunas
        cols_match = re.search(
            r"local\s+cols\s*=\s*if\s+C\.content_width\(\)\s*>=\s*700\s+then\s+2\s+else\s+1",
            self.src,
        )
        self.assertIsNotNone(
            cols_match,
            "bar.luau deve declarar cols = if C.content_width() >= 700 then 2 else 1",
        )
        self.assertIn(
            "C.grid(normative, cols)",
            self.src,
            "C.grid(normative, cols) deve ser utilizado",
        )
        self.assertIn(
            "C.grid(experimental, cols)",
            self.src,
            "C.grid(experimental, cols) deve ser utilizado",
        )

        # Preset cards com flex_grow = 1, flex_basis = 0, min_width = 0
        card_match = re.search(
            r'id\s*=\s*"preset_card_"\s*\.\.\s*p\.id.*?children\s*=\s*\{',
            self.src,
            re.DOTALL,
        )
        self.assertIsNotNone(card_match, "Card de preset não encontrado")
        card_header = card_match.group(0)
        self.assertIn("flex_grow = 1", card_header, "preset_card deve ter flex_grow = 1")
        self.assertIn("flex_basis = 0", card_header, "preset_card deve ter flex_basis = 0")
        self.assertIn("min_width = 0", card_header, "preset_card deve ter min_width = 0")

    def test_live_preview_width_bounded(self):
        """Prévia da barra no topo: largura respeitando C.content_width() sem ultrapassar."""
        preview_container = re.search(
            r'id\s*=\s*"bar_live_preview_container".*?children\s*=\s*\{',
            self.src,
            re.DOTALL,
        )
        self.assertIsNotNone(
            preview_container,
            "bar_live_preview_container não encontrado",
        )
        body = preview_container.group(0)
        self.assertIn(
            'width = "100%"',
            body,
            "bar_live_preview_container deve ter width = '100%'",
        )
        self.assertIn(
            "max_width = C.content_width()",
            body,
            "bar_live_preview_container deve ter max_width = C.content_width()",
        )

    def test_clean_design_system_tokens(self):
        """Sem cores hexadecimais fixas ou font_size literais em bar.luau."""
        hex_pattern = re.compile(r'["\']#[0-9a-fA-F]{3,8}["\']')
        self.assertEqual(
            hex_pattern.findall(self.src),
            [],
            "Nenhuma cor hex fixa permitida em bar.luau",
        )

        font_pattern = re.compile(r"\bfont_size\s*=\s*\d+")
        self.assertEqual(
            font_pattern.findall(self.src),
            [],
            "Nenhum font_size numérico literal permitido em bar.luau",
        )


if __name__ == "__main__":
    unittest.main()
