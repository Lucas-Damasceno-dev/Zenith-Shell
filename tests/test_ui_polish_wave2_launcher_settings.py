#!/usr/bin/env python3
"""
Testes de validação para o polimento estético "Aurora & Hairline" (Wave 2):
1. Ausência de border_color = Theme.border (ou else Theme.border em border_color) nos 5 arquivos.
2. Ausência de font_size numérico cru em overlays/Launcher.luau e launcher/view.luau.
3. Gradiente "glass" e aro aurora no Launcher e Preview.
4. Assinatura visual aurora na marca, busca e navegação das Configurações (settings/init.luau).
5. Polimento e preservação de layout em settings/pages/bar.luau (hairline, aurora soft, mono, wireframe).
6. Divisória de 1px e tipografia mono no rodapé do Launcher.
7. Selos e botões com Theme.mono e gradiente aurora em view.luau e preview.luau.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ZENITH_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")

FILES_TO_CHECK = [
    os.path.join(ZENITH_DIR, "overlays", "Launcher.luau"),
    os.path.join(ZENITH_DIR, "launcher", "view.luau"),
    os.path.join(ZENITH_DIR, "launcher", "preview.luau"),
    os.path.join(ZENITH_DIR, "settings", "init.luau"),
    os.path.join(ZENITH_DIR, "settings", "pages", "bar.luau"),
]


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestWave2NoThemeBorderInBorderColor(unittest.TestCase):
    """Garante que nenhum dos 5 arquivos usa border_color = Theme.border ou fallback else Theme.border."""

    def test_no_theme_border_in_border_color(self):
        pattern = re.compile(r"border_color\s*=.*?\bTheme\.border\b")
        for fpath in FILES_TO_CHECK:
            fname = os.path.relpath(fpath, WORKSPACE_ROOT)
            self.assertTrue(os.path.isfile(fpath), f"Arquivo não encontrado: {fname}")
            content = read_file(fpath)
            matches = pattern.findall(content)
            self.assertEqual(
                matches,
                [],
                f"Encontrado border_color com Theme.border em {fname}: {matches}",
            )


class TestWave2NoNumericFontSize(unittest.TestCase):
    """Garante ausência de font_size = <número> cru em Launcher.luau e view.luau."""

    def test_no_raw_numeric_font_size(self):
        font_pattern = re.compile(r"\bfont_size\s*=\s*\d+")
        for fname in ["overlays/Launcher.luau", "launcher/view.luau"]:
            fpath = os.path.join(ZENITH_DIR, fname)
            content = read_file(fpath)
            matches = font_pattern.findall(content)
            self.assertEqual(
                matches,
                [],
                f"Encontrado font_size numérico literal em {fname}: {matches}",
            )


class TestWave2LauncherPolish(unittest.TestCase):
    """Valida requisitos visuais do Launcher.luau."""

    @classmethod
    def setUpClass(cls):
        cls.src = read_file(os.path.join(ZENITH_DIR, "overlays", "Launcher.luau"))

    def test_main_card_glass_and_aurora_border(self):
        self.assertIn('gradient = Theme.gradient("glass")', self.src)
        self.assertIn(
            "Theme.alpha(Theme.surface_container_high, if Theme.is_dark then 0.72 else 0.88)",
            self.src,
        )
        self.assertIn(
            "Theme.alpha(Theme.primary, if Theme.is_dark then 0.22 else 0.30)",
            self.src,
        )

    def test_search_input_container_and_aux_buttons(self):
        self.assertIn("Theme.surface_container_low", self.src)
        self.assertIn("Theme.alpha(Theme.primary, 0.55)", self.src)
        # ESC button has hairline and mono
        self.assertIn('text = "ESC"', self.src)
        self.assertIn("font_family = Theme.mono", self.src)

    def test_mode_and_category_pills(self):
        self.assertIn('gradient = if is_active then Theme.gradient("accent") else nil', self.src)
        self.assertIn("Theme.alpha(Theme.outline, 0.42)", self.src)

    def test_footer_divider_and_styling(self):
        # 1px hairline divider directly above launcher_footer
        self.assertRegex(
            self.src,
            r'Zenith\.Box\(\{\s*width\s*=\s*"100%",\s*height\s*=\s*1,\s*background\s*=\s*Theme\.hairline\s*\}\)',
        )
        # Footer background transparent and margin top 0
        footer_match = re.search(r'id\s*=\s*"launcher_footer",[\s\S]*?children\s*=', self.src)
        self.assertIsNotNone(footer_match)
        footer_block = footer_match.group(0)
        self.assertIn('background = "transparent"', footer_block)
        self.assertIn("margin = { top = 0 }", footer_block)


class TestWave2LauncherViewPolish(unittest.TestCase):
    """Valida requisitos visuais de launcher/view.luau."""

    @classmethod
    def setUpClass(cls):
        cls.src = read_file(os.path.join(ZENITH_DIR, "launcher", "view.luau"))

    def test_enter_execute_copy_badges_aurora_and_mono(self):
        self.assertIn('text = "↵ EXECUTAR"', self.src)
        self.assertIn('text = "↵ COPIAR"', self.src)
        self.assertIn('text = "↵ ENTER"', self.src)
        self.assertIn('text = "↵ PESQUISAR"', self.src)
        self.assertIn('text = "↵ ABRIR"', self.src)
        self.assertIn("font_family = Theme.mono", self.src)
        self.assertIn('gradient = Theme.gradient("accent")', self.src)

    def test_icon_frames_hairline_and_active_border(self):
        self.assertIn("Theme.alpha(Theme.primary, 0.45)", self.src)
        self.assertIn("Theme.hairline", self.src)

    def test_selected_row_border(self):
        self.assertIn("Theme.alpha(Theme.primary, 0.65)", self.src)


class TestWave2LauncherPreviewPolish(unittest.TestCase):
    """Valida requisitos visuais de launcher/preview.luau."""

    @classmethod
    def setUpClass(cls):
        cls.src = read_file(os.path.join(ZENITH_DIR, "launcher", "preview.luau"))

    def test_preview_panel_glass_and_aurora(self):
        panel_match = re.search(r'id\s*=\s*"launcher_preview_panel",[\s\S]*?children\s*=', self.src)
        self.assertIsNotNone(panel_match)
        panel_block = panel_match.group(0)
        self.assertIn('gradient = Theme.gradient("glass")', panel_block)
        self.assertIn(
            "Theme.alpha(Theme.surface_container_high, if Theme.is_dark then 0.72 else 0.88)",
            panel_block,
        )
        self.assertIn(
            "Theme.alpha(Theme.primary, if Theme.is_dark then 0.22 else 0.30)",
            panel_block,
        )

    def test_action_buttons_styling(self):
        self.assertIn('gradient = if is_primary then Theme.gradient("accent") else Theme.gradient("control")', self.src)
        self.assertIn("shadow = if is_primary then Theme.glow(nil, 0.28) else nil", self.src)
        self.assertIn("Theme.alpha(Theme.outline, 0.42)", self.src)

    def test_mono_in_technical_details(self):
        self.assertIn("font_family = Theme.mono", self.src)


class TestWave2SettingsInitPolish(unittest.TestCase):
    """Valida requisitos visuais de settings/init.luau."""

    @classmethod
    def setUpClass(cls):
        cls.src = read_file(os.path.join(ZENITH_DIR, "settings", "init.luau"))

    def test_brand_badge_aurora(self):
        # Brand box with gradient accent, glow, primary background and on_primary icon
        self.assertIn('gradient = Theme.gradient("accent")', self.src)
        self.assertIn("shadow = Theme.glow(nil, 0.30)", self.src)
        self.assertIn("color = Theme.on_primary", self.src)

    def test_nav_item_active_border(self):
        self.assertIn(
            'border_color = if is_active then Theme.alpha(Theme.primary, 0.45) else "transparent"',
            self.src,
        )

    def test_window_search_header_and_divider(self):
        # Window border
        self.assertIn(
            "border_color = Theme.alpha(Theme.primary, if Theme.is_dark then 0.22 else 0.30)",
            self.src,
        )
        # Search input wrapper
        self.assertIn(
            'border_color = if query ~= "" then Theme.alpha(Theme.primary, 0.7) else Theme.hairline',
            self.src,
        )
        self.assertIn("hover_border_color = Theme.alpha(Theme.outline, 0.45)", self.src)
        # Header action buttons
        self.assertIn("hover_border_color = Theme.alpha(Theme.outline, 0.42)", self.src)
        # Vertical divider
        self.assertIn('Zenith.Box({ width = 1, height = "100%", background = Theme.hairline })', self.src)
        # Footer status
        footer_match = re.search(r'id\s*=\s*"settings_footer_status",[\s\S]*?children\s*=', self.src)
        self.assertIsNotNone(footer_match)
        self.assertIn("border_color = Theme.hairline", footer_match.group(0))


class TestWave2SettingsBarPolish(unittest.TestCase):
    """Valida requisitos visuais de settings/pages/bar.luau."""

    @classmethod
    def setUpClass(cls):
        cls.src = read_file(os.path.join(ZENITH_DIR, "settings", "pages", "bar.luau"))

    def test_tab_button_aurora_soft(self):
        self.assertIn('gradient = if is_current then Theme.gradient("soft") else nil', self.src)
        self.assertIn(
            'border_color = if is_current then Theme.alpha(Theme.primary, 0.48) else "transparent"',
            self.src,
        )

    def test_live_preview_container_hairline_and_bounds(self):
        preview_match = re.search(r'id\s*=\s*"bar_live_preview_container",[\s\S]*?children\s*=', self.src)
        self.assertIsNotNone(preview_match)
        preview_block = preview_match.group(0)
        self.assertIn("border_color = Theme.hairline", preview_block)
        self.assertIn("background = Theme.surface_container_low", preview_block)
        self.assertIn('width = "100%"', preview_block)
        self.assertIn("max_width = C.content_width()", preview_block)

    def test_preset_card_polish_and_responsive_props(self):
        card_match = re.search(r'id\s*=\s*"preset_card_"\s*\.\.\s*p\.id[\s\S]*?children\s*=', self.src)
        self.assertIsNotNone(card_match)
        card_block = card_match.group(0)
        self.assertIn(
            "border_color = if is_active then Theme.alpha(Theme.primary, 0.7) else Theme.hairline",
            card_block,
        )
        self.assertIn(
            'gradient = if is_active then Theme.gradient("soft") else Theme.gradient("control")',
            card_block,
        )
        self.assertIn("hover_background = if is_active then nil else Theme.surface_variant", card_block)
        self.assertIn("hover_border_color = if is_active then nil else Theme.alpha(Theme.outline, 0.45)", card_block)
        # Layout preservation
        self.assertIn("flex_grow = 1", card_block)
        self.assertIn("flex_basis = 0", card_block)
        self.assertIn("min_width = 0", card_block)

    def test_preset_badge_and_metadata_font(self):
        self.assertIn('gradient = Theme.gradient("accent")', self.src)
        self.assertIn("font_family = Theme.mono", self.src)

    def test_wireframe_soft_styling(self):
        self.assertIn("Theme.alpha(Theme.outline, 0.45)", self.src)
        self.assertIn('gradient = if active then Theme.gradient("soft") else nil', self.src)


if __name__ == "__main__":
    unittest.main()
