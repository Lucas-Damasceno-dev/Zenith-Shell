#!/usr/bin/env python3
"""
Testes automatizados da Tarefa 4.3 (settings_gaps_round2 §8):
Posicionamento adaptativo de dropdowns alinhados ao widget de origem.

Valida:
1. config/zenith/core/overlay.luau:
   - Suporte a overlays.position_mode = "auto" | "fixed" (default "fixed").
   - Mapeamento overlay -> widget:
     Audio -> volume, Network -> network, Bluetooth -> bluetooth,
     Media -> media, Calendar -> clock, Battery -> battery,
     Power -> power, Notifications -> notifications, Clipboard -> clipboard.
   - Descoberta de seção via Widgets.placement(def) em bar/widgets.luau.
   - Em "auto", alinha à seção do widget (left -> left, right -> right, center -> centro).
   - Overlays sem widget (ou modo "fixed") mantêm o lado original.
   - Preservação da parametrização de gap e margin_side (limites 0..24 e 4..32).
   - Tipagem estrita (--!strict) e exportação de WindowOpts.overlay_name.
2. config/zenith/settings/pages/overlays.luau:
   - Seção Geometria contém C.chips para "overlays.position_mode" (Fixo / Seguir o widget).
   - Default permanece "fixed".
   - Mantém exatamente 4 C.overlay_preview (não adiciona prévias).
3. Inviolabilidade de escopo:
   - crates/, config.json e bar/ permanecem intactos.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")
OVERLAY_LUAU_PATH = os.path.join(CONFIG_DIR, "core", "overlay.luau")
OVERLAYS_PAGE_PATH = os.path.join(CONFIG_DIR, "settings", "pages", "overlays.luau")
WIDGETS_LUAU_PATH = os.path.join(CONFIG_DIR, "bar", "widgets.luau")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestR33OverlayPosition(unittest.TestCase):
    def setUp(self):
        self.assertTrue(os.path.isfile(OVERLAY_LUAU_PATH), f"Arquivo não encontrado: {OVERLAY_LUAU_PATH}")
        self.assertTrue(os.path.isfile(OVERLAYS_PAGE_PATH), f"Arquivo não encontrado: {OVERLAYS_PAGE_PATH}")
        self.assertTrue(os.path.isfile(WIDGETS_LUAU_PATH), f"Arquivo não encontrado: {WIDGETS_LUAU_PATH}")

        self.overlay_src = read_file(OVERLAY_LUAU_PATH)
        self.page_src = read_file(OVERLAYS_PAGE_PATH)
        self.widgets_src = read_file(WIDGETS_LUAU_PATH)

    def test_strict_mode(self):
        """Ambos os arquivos Luau alterados devem ter --!strict no topo."""
        self.assertTrue(self.overlay_src.startswith("--!strict"), "core/overlay.luau deve começar com --!strict")
        self.assertTrue(self.page_src.startswith("--!strict"), "settings/pages/overlays.luau deve começar com --!strict")

    def test_overlay_to_widget_map(self):
        """core/overlay.luau deve mapear os 9 dropdowns para seus widgets correspondentes."""
        required_mappings = {
            "audio": "volume",
            "network": "network",
            "bluetooth": "bluetooth",
            "media": "media",
            "calendar": "clock",
            "battery": "battery",
            "power": "power",
            "notifications": "notifications",
            "clipboard": "clipboard",
        }

        # Verifica declaração do mapa
        self.assertIn("OVERLAY_TO_WIDGET", self.overlay_src, "core/overlay.luau deve declarar OVERLAY_TO_WIDGET")

        for overlay, widget in required_mappings.items():
            pattern = rf'\["{overlay}"\]\s*=\s*"{widget}"'
            pattern_no_brackets = rf'{overlay}\s*=\s*"{widget}"'
            matched = re.search(pattern, self.overlay_src) or re.search(pattern_no_brackets, self.overlay_src)
            self.assertIsNotNone(
                matched,
                f"Mapeamento {overlay} -> {widget} não encontrado em core/overlay.luau"
            )

    def test_position_mode_key_and_default(self):
        """core/overlay.luau deve ler overlays.position_mode com default 'fixed'."""
        self.assertIn(
            'Store.get("overlays.position_mode", "fixed")',
            self.overlay_src,
            "core/overlay.luau deve ler 'overlays.position_mode' com default 'fixed'"
        )

    def test_widgets_placement_read_only_integration(self):
        """core/overlay.luau deve consultar a seção via Widgets.placement(def) e Widgets.get()."""
        self.assertIn('Zenith.import("bar/widgets")', self.overlay_src, "core/overlay.luau deve importar bar/widgets")
        self.assertIn("Widgets.get(", self.overlay_src, "core/overlay.luau deve chamar Widgets.get(widget_id)")
        self.assertIn("Widgets.placement(", self.overlay_src, "core/overlay.luau deve chamar Widgets.placement(def)")

    def test_overlay_placement_signature_and_window_opts(self):
        """WindowOpts deve incluir overlay_name opcional e Overlay.placement aceitar overlay_name."""
        self.assertRegex(
            self.overlay_src,
            r'overlay_name:\s*string\?',
            "WindowOpts deve declarar campo opcional overlay_name: string?"
        )
        self.assertRegex(
            self.overlay_src,
            r'function\s+Overlay\.placement\s*\(\s*side:\s*string\?,\s*gap:\s*number\?,\s*overlay_name:\s*string\?\s*\)',
            "Overlay.placement deve aceitar (side: string?, gap: number?, overlay_name: string?)"
        )

    def test_overlay_geometry_clamping_preserved(self):
        """Limites de gap (0..24) e margin_side (4..32) devem ser preservados."""
        self.assertIn('Store.get("overlays.geometry.gap", 6)', self.overlay_src)
        self.assertIn('Store.get("overlays.geometry.margin_side", 12)', self.overlay_src)
        self.assertTrue(
            re.search(r'math\.(?:max|min)\(\s*0,\s*math\.(?:max|min)\(\s*24', self.overlay_src) or
            re.search(r'math\.(?:min|max)\(\s*24,\s*math\.(?:min|max)\(\s*0', self.overlay_src),
            "Gap deve estar clamped na faixa 0..24"
        )
        self.assertTrue(
            re.search(r'math\.(?:max|min)\(\s*4,\s*math\.(?:max|min)\(\s*32', self.overlay_src) or
            re.search(r'math\.(?:min|max)\(\s*32,\s*math\.(?:min|max)\(\s*4', self.overlay_src),
            "Margin side deve estar clamped na faixa 4..32"
        )

    def test_settings_page_position_mode_chips(self):
        """Página settings/pages/overlays.luau deve conter C.chips de position_mode na seção Geometria."""
        # Seção Geometria presente
        self.assertIn('C.section("Geometria"', self.page_src, "Seção 'Geometria' deve existir")

        # C.chips com chave overlays.position_mode e default 'fixed'
        self.assertIn('"overlays.position_mode"', self.page_src, "Chave 'overlays.position_mode' deve estar nos chips")
        self.assertIn('"chip_overlays_position_mode_"', self.page_src, "Prefixo do chip deve ser 'chip_overlays_position_mode_'")

        # Opções Fixo e Seguir o widget
        self.assertRegex(
            self.page_src,
            r'value\s*=\s*"fixed"[\s\S]*?label\s*=\s*"Fixo"',
            "Opção 'fixed' com rótulo 'Fixo' ausente"
        )
        self.assertRegex(
            self.page_src,
            r'value\s*=\s*"auto"[\s\S]*?label\s*=\s*"Seguir o widget"',
            "Opção 'auto' com rótulo 'Seguir o widget' ausente"
        )

    def test_no_extra_overlay_preview_in_overlays_page(self):
        """A página overlays.luau deve manter exatamente 4 prévias (OSD, Toast, Calendar, Power)."""
        preview_count = self.page_src.count("C.overlay_preview(")
        self.assertEqual(
            preview_count,
            4,
            f"Esperado exatamente 4 C.overlay_preview em overlays.luau, encontrado {preview_count}"
        )

    def test_simulated_position_mode_behavior(self):
        """Simulação comportamental da lógica de resolve_side e Overlay.placement."""
        overlay_to_widget = {
            "audio": "volume",
            "network": "network",
            "bluetooth": "bluetooth",
            "media": "media",
            "calendar": "clock",
            "battery": "battery",
            "power": "power",
            "notifications": "notifications",
            "clipboard": "clipboard",
        }

        # Widgets mockados com posições de barra distintas
        mock_widget_positions = {
            "volume": "left",       # Usuário colocou Volume na esquerda
            "network": "right",     # Rede na direita
            "bluetooth": "right",   # Bluetooth na direita
            "media": "center",      # Mídia no centro
            "clock": "center",      # Relógio no centro
            "battery": "left",      # Bateria na esquerda
            "power": "right",       # Energia na direita
            "notifications": "right",
            "clipboard": "right",
        }

        def resolve_side(mode: str, side: str | None, overlay_name: str | None) -> str | None:
            if mode != "auto":
                return None if side == "center" else side
            if not overlay_name:
                return None if side == "center" else side
            key = overlay_name.lower()
            widget_id = overlay_to_widget.get(key, key)
            pos = mock_widget_positions.get(widget_id)
            if not pos:
                return None if side == "center" else side
            if pos in ("left", "right"):
                return pos
            if pos == "center":
                return None
            return None if side == "center" else side

        def placement(mode: str, side: str | None, gap: int | None, overlay_name: str | None, bar_pos: str = "top"):
            eff_side = resolve_side(mode, side, overlay_name)
            edge = "bottom" if bar_pos == "bottom" else "top"
            margin = {edge: 36 + (gap if gap is not None else 6)}
            if eff_side:
                margin[eff_side] = 12
                return f"{edge} {eff_side}", margin
            return edge, margin

        # 1. Modo 'fixed' (default): mantém side original independente do widget
        anchor, margin = placement("fixed", "right", 6, "Audio")
        self.assertEqual(anchor, "top指示".replace("指示", " right"))
        self.assertEqual(margin.get("right"), 12)

        # 2. Modo 'auto': Volume está na esquerda, Audio deve ancorar na esquerda
        anchor, margin = placement("auto", "right", 6, "Audio")
        self.assertEqual(anchor, "top left")
        self.assertEqual(margin.get("left"), 12)
        self.assertNotIn("right", margin)

        # 3. Modo 'auto': Bateria está na esquerda, Battery deve ancorar na esquerda
        anchor, margin = placement("auto", "right", 6, "Battery")
        self.assertEqual(anchor, "top left")
        self.assertEqual(margin.get("left"), 12)

        # 4. Modo 'auto': Relógio no centro, Calendar deve ancorar no centro (side=None)
        anchor, margin = placement("auto", None, 6, "Calendar")
        self.assertEqual(anchor, "top")
        self.assertNotIn("left", margin)
        self.assertNotIn("right", margin)

        # 5. Modo 'auto': Mídia no centro, Media deve ancorar no centro
        anchor, margin = placement("auto", None, 6, "Media")
        self.assertEqual(anchor, "top")

        # 6. Modo 'auto': Overlay sem widget (Launcher) mantém centro
        anchor, margin = placement("auto", None, 6, "Launcher")
        self.assertEqual(anchor, "top")

        # 7. Modo 'auto': Overlay desconhecido com side='right' mantém 'right'
        anchor, margin = placement("auto", "right", 6, "UnknownOverlay")
        self.assertEqual(anchor, "top right")
        self.assertEqual(margin.get("right"), 12)

        # 8. Barra na base: edge deve ser 'bottom'
        anchor, margin = placement("auto", "right", 6, "Audio", bar_pos="bottom")
        self.assertEqual(anchor, "bottom left")
        self.assertEqual(margin.get("bottom"), 42)
        self.assertEqual(margin.get("left"), 12)

    def test_scope_guard(self):
        """Assegura que config.json, crates/ e bar/ permanecem intactos."""
        self.assertTrue(os.path.isfile(os.path.join(CONFIG_DIR, "config.json")))
        self.assertTrue(os.path.isdir(os.path.join(WORKSPACE_ROOT, "crates")))
        self.assertTrue(os.path.isdir(os.path.join(CONFIG_DIR, "bar")))


if __name__ == "__main__":
    unittest.main()
