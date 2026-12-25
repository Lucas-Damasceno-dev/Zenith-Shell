#!/usr/bin/env python3
"""
Testes anti-regressão da Onda 3 (r5-w3-launcher-dock-cs):
1. Zero `font_size = <n>` literal em todos os 5 arquivos (especialmente `launcher/preview.luau` e `launcher/view.luau`).
2. `overlays/Launcher.luau`: zero glifos PUA em `Zenith.Text` (nem `󰅖`, `󰹑`, `󰅙`), `Icons.node("close")` e `Icons.node("eye")`,
   `Charts.keycap`, `Theme.surface_style == "matte_velvet"`, `Theme.specular`, e preservação de `text = "ESC"`.
3. `launcher/preview.luau` e `launcher/view.luau`: zero `Zenith.Text` com glifos PUA, uso de `Icons.node`/`Icons.resolve`,
   escala derivada de `Theme.font.*` no preview, preservação de `object_fit = "cover"` e fallback de categoria em `view.luau`.
4. `overlays/CheatSheet.luau`: `"↵ Enter"` e `"␣ Space"` em Unicode limpo (zero `󰌑`/`󱁐`) e reuso de `Charts.keycap`.
5. `overlays/Dock.luau`: barra de progresso `2px` no `mpris_accessory` consumindo `media_data.position`/`media_data.length`
   com guarda de borda (`length_s > 0 and pos_s ~= nil and pos_s >= 0`) e clamp `[0, 1]`.
6. Higiene nos 5 arquivos: `--!strict` e zero hex hardcoded.
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH = ROOT / "config" / "zenith"

TARGETS = [
    "overlays/Launcher.luau",
    "launcher/preview.luau",
    "launcher/view.luau",
    "overlays/CheatSheet.luau",
    "overlays/Dock.luau",
]

PUA_RE = re.compile(r"[\uE000-\uF8FF\U000F0000-\U0010FFFF]")
HEX_RE = re.compile(r"#[0-9a-fA-F]{3,8}\b")
FONT_RE = re.compile(r"\bfont_size\s*=\s*\d+")
TEXT_NODE_RE = re.compile(r"Zenith\.Text\(\{[^}]*\}\)")


def read_rel(rel: str) -> str:
    return (ZENITH / rel).read_text(encoding="utf-8")


class TestR5Wave3PuaKeycaps(unittest.TestCase):
    def test_strict_no_hex_no_literal_font_size(self) -> None:
        for rel in TARGETS:
            src = read_rel(rel)
            self.assertTrue(src.startswith("--!strict"), f"{rel} deve iniciar com --!strict")
            self.assertEqual(HEX_RE.findall(src), [], f"{rel} contém hex hardcoded")
            self.assertEqual(FONT_RE.findall(src), [], f"{rel} contém font_size numérico literal")

    def test_launcher_pua_migrated_and_keycap(self) -> None:
        src = read_rel("overlays/Launcher.luau")
        self.assertEqual(PUA_RE.findall(src), [], "Launcher.luau não deve conter glifos PUA")
        self.assertNotIn("\U000f0156", src)  # 󰅖
        self.assertNotIn("\U000f0e51", src)  # 󰹑
        self.assertIn('Icons.node("close"', src)
        self.assertIn('"eye"', src)
        self.assertIn('Overlay.empty("close"', src)
        self.assertIn('local Charts = Zenith.import("core/charts")', src)
        self.assertIn('Charts.keycap("Alt+P")', src)
        self.assertIn('Theme.surface_style == "matte_velvet"', src)
        self.assertIn("Theme.specular", src)
        self.assertIn('text = "ESC"', src)

    def test_preview_and_view_no_pua_text_and_theme_fonts(self) -> None:
        for rel in ("launcher/preview.luau", "launcher/view.luau"):
            src = read_rel(rel)
            self.assertIn('local Icons = Zenith.import("core/icons")', src)
            self.assertIn("Icons.node(", src)
            self.assertIn("Icons.resolve(", src)
            self.assertIn('object_fit = "cover"', src)
            pua_texts = [m.group(0) for m in TEXT_NODE_RE.finditer(src) if PUA_RE.search(m.group(0))]
            self.assertEqual(pua_texts, [], f"{rel} ainda possui Zenith.Text com PUA: {pua_texts}")

        preview = read_rel("launcher/preview.luau")
        self.assertIn("Theme.font.display + 4", preview)
        self.assertIn("Theme.font.headline + 2", preview)
        self.assertIn("Theme.font.display * 2 + 8", preview)
        self.assertIn("Theme.font.display + Theme.font.headline", preview)

        view = read_rel("launcher/view.luau")
        # Lookup legado preservado para tests/test_launcher_and_defaults.py
        self.assertIn('if cat_icon == "\U000f003b" then', view)
        self.assertIn('cat_icon = "\U000f05b2"', view)
        # Ícone de calculadora migrado (U+F00EC não estava no GLYPH_BRIDGE)
        self.assertNotIn("\U000f00ec", view)

    def test_cheatsheet_unicode_labels_and_charts_keycap(self) -> None:
        src = read_rel("overlays/CheatSheet.luau")
        self.assertIn('return "↵ Enter"', src)
        self.assertIn('return "␣ Space"', src)
        self.assertIn('return "⇥ Tab"', src)
        self.assertNotIn("\U000f0311", src)  # 󰌑
        self.assertNotIn("\U000f1050", src)  # 󱁐
        self.assertEqual(PUA_RE.findall(src), [], "CheatSheet.luau não deve conter glifos PUA")
        self.assertIn('local Charts = Zenith.import("core/charts")', src)
        self.assertIn("Charts.keycap(tok.text, { accent = is_super })", src)

    def test_dock_mpris_progress_bar(self) -> None:
        src = read_rel("overlays/Dock.luau")
        start = src.index("local function mpris_accessory")
        block = src[start : src.index("local items: { any } = {}", start)]
        self.assertIn("tonumber(media_data.length)", block)
        self.assertIn("tonumber(media_data.position)", block)
        self.assertIn("is_playing and length_s > 0 and pos_s ~= nil and pos_s >= 0", block)
        self.assertIn("math.max(0, math.min(1,", block)
        self.assertIn("height = 2", block)
        self.assertIn("Theme.alpha(Theme.outline, 0.25)", block)
        self.assertIn("background = Theme.primary", block)
        self.assertIn("border_radius = Theme.radius.full", block)
        self.assertIn('"accessory_mpris_progress"', block)
        self.assertIn('"accessory_mpris_progress_fill"', block)


if __name__ == "__main__":
    unittest.main()
