#!/usr/bin/env python3
"""
Testes de validação anti-regressão para contenção e prevenção de transbordo horizontal
na página Papel de Parede (settings/pages/wallpaper.luau) e componentes de Settings:

1. wallpaper.luau inicia com --!strict e não tem width >= 300 literal.
2. C.overlay_preview possui overflow = "hidden", max_width = content_width(), padding responsivo
   e envolve o nó da prévia em um Box com width = "100%", max_height = 340, overflow = "hidden".
3. Overlay.window (quando preview_depth > 0) aplica overflow = "hidden" e max_width = "100%".
4. C.chips quebra em múltiplas linhas (C.grid) quando há muitas opções (per_row = 2 para com hint > 3;
   per_row = 3 para sem hint > 4) e aplica truncate = true nos textos dentro de caixa width = "100%" / min_width = 0.
5. C.button usa truncate = true, min_width = 0 e overflow = "hidden".
6. Os botões de abertura em wallpaper.luau utilizam C.grid(..., 2) ou container com
   flex_grow = 1, flex_basis = 0, min_width = 0.
7. Preservação estrita de todos os IDs de controles existentes e nova seção de ações rápidas de wallpaper.
8. Conformidade do design system: ausência de cores hex fixas literais e números literais de font_size/border_radius.
"""

import os
import re
import unittest
from pathlib import Path

WORKSPACE_ROOT = Path(__file__).resolve().parent.parent
CONFIG_DIR = WORKSPACE_ROOT / "config" / "zenith"
WALLPAPER_PAGE_PATH = CONFIG_DIR / "settings" / "pages" / "wallpaper.luau"
COMPONENTS_PATH = CONFIG_DIR / "settings" / "components.luau"
OVERLAY_PATH = CONFIG_DIR / "core" / "overlay.luau"


class TestWallpaperPageOverflow(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.wallpaper_src = WALLPAPER_PAGE_PATH.read_text(encoding="utf-8")
        cls.components_src = COMPONENTS_PATH.read_text(encoding="utf-8")
        cls.overlay_src = OVERLAY_PATH.read_text(encoding="utf-8")

    def test_strict_mode(self):
        """wallpaper.luau deve iniciar com --!strict."""
        first_line = self.wallpaper_src.strip().splitlines()[0]
        self.assertEqual(first_line, "--!strict", "wallpaper.luau deve iniciar com --!strict")

    def test_no_literal_width_ge_300(self):
        """wallpaper.luau não deve ter width = <número >= 300> literal."""
        pattern = re.compile(r"\bwidth\s*=\s*(\d+)")
        matches = pattern.findall(self.wallpaper_src)
        for m in matches:
            val = int(m)
            self.assertLess(
                val,
                300,
                f"Encontrado width literal fixo excessivo ({val} >= 300) em wallpaper.luau",
            )

    def test_overlay_preview_containment(self):
        """C.overlay_preview deve ter overflow = 'hidden', max_width = content_width() e inner box max_height = 340."""
        self.assertIn("function C.overlay_preview", self.components_src)
        op_match = re.search(
            r"function C\.overlay_preview\(id: string, name: string\)(.*?)\bend\n",
            self.components_src,
            re.DOTALL,
        )
        self.assertIsNotNone(op_match, "Função C.overlay_preview não encontrada")
        op_body = op_match.group(1)

        self.assertIn('overflow = "hidden"', op_body, "C.overlay_preview deve ter overflow = 'hidden'")
        self.assertIn("max_width = content_width()", op_body, "C.overlay_preview deve ter max_width = content_width()")
        self.assertIn("padding = { horizontal = 12, vertical = 10 }", op_body, "C.overlay_preview deve ter padding com horizontal = 12")
        self.assertIn("max_height = 340", op_body, "C.overlay_preview deve conter inner box com max_height = 340")
        self.assertIn('width = "100%"', op_body, "C.overlay_preview deve conter inner box com width = '100%'")

    def test_overlay_window_preview_containment(self):
        """Overlay.window deve aplicar overflow = 'hidden' e max_width = '100%' quando preview_depth > 0."""
        self.assertIn("function Overlay.window", self.overlay_src)
        ow_match = re.search(
            r"function Overlay\.window\(opts: WindowOpts, children: \{ any \}\)(.*?)\bend\n",
            self.overlay_src,
            re.DOTALL,
        )
        self.assertIsNotNone(ow_match, "Função Overlay.window não encontrada")
        ow_body = ow_match.group(1)

        self.assertIn("preview_depth > 0", ow_body)
        self.assertRegex(ow_body, r'max_width\s*=\s*if\s+(?:preview_depth\s*>\s*0|is_preview)\s+then\s+"100%"\s+else\s+nil')
        self.assertRegex(ow_body, r'overflow\s*=\s*if\s+(?:preview_depth\s*>\s*0|is_preview)\s+then\s+"hidden"\s+else\s+nil')

    def test_chips_wrapping_and_truncation(self):
        """C.chips deve quebrar em múltiplas linhas via C.grid e truncar rótulos."""
        chips_match = re.search(
            r"function C\.chips\(id_prefix: string, key: string, default_val: any, options: \{ any \}\)(.*?)\bend\n\n",
            self.components_src,
            re.DOTALL,
        )
        self.assertIsNotNone(chips_match, "Função C.chips não encontrada")
        chips_body = chips_match.group(1)

        self.assertIn("C.grid", chips_body, "C.chips deve usar C.grid para múltiplas opções")
        self.assertIn("has_hints", chips_body, "C.chips deve checar se há hints")
        self.assertIn("truncate = true", chips_body, "C.chips deve aplicar truncate = true nos textos")
        self.assertIn('overflow = "hidden"', chips_body, "C.chips deve aplicar overflow = 'hidden' no chip")
        self.assertIn('width = "100%"', chips_body, "C.chips deve envolver textos em caixa width = '100%'")
        self.assertIn("min_width = 0", chips_body, "C.chips deve ter min_width = 0")

    def test_button_truncation_and_min_width(self):
        """C.button deve usar truncate = true, min_width = 0 e overflow = 'hidden'."""
        btn_match = re.search(
            r"function C\.button\(id: string, icon: string, label: string, on_click: any, accent: boolean\?\)(.*?)\bend\n",
            self.components_src,
            re.DOTALL,
        )
        self.assertIsNotNone(btn_match, "Função C.button não encontrada")
        btn_body = btn_match.group(1)

        self.assertIn("min_width = 0", btn_body, "C.button deve ter min_width = 0")
        self.assertIn('overflow = "hidden"', btn_body, "C.button deve ter overflow = 'hidden'")
        self.assertIn("truncate = true", btn_body, "C.button deve aplicar truncate = true no label")

    def test_wallpaper_buttons_grid_containment(self):
        """Botões da galeria em wallpaper.luau devem usar C.grid com flex containers."""
        gallery_section = re.search(
            r'C\.section\(\s*"Galeria de Wallpapers".*?children\s*=\s*\{(.*?)\}\s*\),\s*C\.section',
            self.wallpaper_src,
            re.DOTALL,
        )
        if not gallery_section:
            gallery_section = re.search(
                r'C\.section\(\s*"Galeria de Wallpapers".*?preview_wallpaper_overlay.*?\),\s*2\),',
                self.wallpaper_src,
                re.DOTALL,
            )
        self.assertIsNotNone(gallery_section, "Seção Galeria de Wallpapers não encontrada")
        sec_text = gallery_section.group(0)

        self.assertIn("C.grid", sec_text, "Botões da galeria devem usar C.grid")
        self.assertIn("flex_grow = 1", sec_text, "Botões da galeria devem ter flex_grow = 1")
        self.assertIn("flex_basis = 0", sec_text, "Botões da galeria devem ter flex_basis = 0")
        self.assertIn("min_width = 0", sec_text, "Botões da galeria devem ter min_width = 0")
        self.assertIn("btn_open_wallpaper_gallery", sec_text)
        self.assertIn("btn_open_wallpaper_folder", sec_text)

    def test_wallpaper_preserved_existing_ids(self):
        """Todos os IDs existentes exigidos devem permanecer presentes em wallpaper.luau."""
        required_ids = [
            "settings_page_wallpaper",
            "preview_wallpaper_overlay",
            "btn_open_wallpaper_gallery",
            "btn_open_wallpaper_folder",
            "input_wallpaper_dir",
            "input_wallpaper_fav_dir",
            "input_wallpaper_script",
            "chip_wallpaper_backend_",
            "chip_wallpaper_transition_",
            "slider_wallpaper_trans_dur",
            "toggle_wallpaper_video",
            "chip_wallpaper_scheme_",
            "chip_wallpaper_mode_",
            "slider_wallpaper_contrast",
            "btn_reapply_matugen",
            "btn_gen_thumbs_settings",
            "btn_clean_cache_thumbs",
        ]
        for rid in required_ids:
            self.assertIn(
                f'"{rid}"',
                self.wallpaper_src,
                f"ID obrigatório '{rid}' ausente em wallpaper.luau",
            )

    def test_wallpaper_quick_actions_section(self):
        """wallpaper.luau deve conter seção de Ações Rápidas com troca aleatória e toggle auto matugen."""
        self.assertIn("Ações Rápidas", self.wallpaper_src)
        self.assertIn("btn_random_wallpaper", self.wallpaper_src)
        self.assertIn("toggle_wallpaper_auto_matugen", self.wallpaper_src)
        self.assertIn("wallpaper.auto_matugen", self.wallpaper_src)

    def test_clean_design_system_tokens(self):
        """wallpaper.luau não deve ter hex literais nem números de font_size/border_radius."""
        hex_pattern = re.compile(r'["\']#[0-9a-fA-F]{3,8}["\']')
        self.assertEqual(
            hex_pattern.findall(self.wallpaper_src),
            [],
            "Nenhuma cor hex fixa literal permitida em wallpaper.luau",
        )
        font_pattern = re.compile(r"font_size\s*=\s*\d+")
        self.assertEqual(
            font_pattern.findall(self.wallpaper_src),
            [],
            "Nenhum font_size numérico literal permitido em wallpaper.luau",
        )
        radius_pattern = re.compile(r"border_radius\s*=\s*\d+")
        self.assertEqual(
            radius_pattern.findall(self.wallpaper_src),
            [],
            "Nenhum border_radius numérico literal permitido em wallpaper.luau",
        )


if __name__ == "__main__":
    unittest.main()
