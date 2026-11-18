#!/usr/bin/env python3
"""
Testes automatizados anti-regressão para altura justa de overlays (UX-2).

Verifica:
1. Constantes nomeadas de layout no topo derivadas de core/overlay.luau (PAD_Y = 28, GAP = 10, etc.).
2. Calendar: cálculo dinâmico da altura a partir do número de semanas (rows) e constantes,
   sem literais mágicos (354 else 330).
3. Bluetooth: cálculo derivado de constantes nomeadas (PAD_Y, TITLE_H, BTN_H, LIST_GAP),
   eliminando a fórmula antiga com literais soltos e '+ 6'.
4. OSD: cartão compacto com fórmula 'PAD_Y + #rows * ROW_H + (#rows - 1) * GAP'.
5. Todos os overlays do escopo (Calendar, Bluetooth, OSD, Audio, Clipboard, Network,
   Notifications, Power, Battery, Media, Toast) utilizam constantes de layout derivadas de core/overlay.luau.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OVERLAYS_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays")

OVERLAYS = [
    "Calendar", "Bluetooth", "OSD", "Audio", "Clipboard", "Network",
    "Notifications", "Power", "Battery", "Media", "Toast",
]


def read_overlay(name: str) -> str:
    path = os.path.join(OVERLAYS_DIR, f"{name}.luau")
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestOverlayHeights(unittest.TestCase):
    def test_calendar_named_constants_and_formula(self):
        """Calendar deve usar constantes nomeadas e calcular height pelo número real de semanas."""
        src = read_overlay("Calendar")

        # Constantes nomeadas presentes
        self.assertIn("local PAD_Y", src)
        self.assertIn("local GAP", src)
        self.assertIn("local NAV_H", src)
        self.assertIn("local HEADER_H", src)
        self.assertIn("local DAY_H", src)
        self.assertIn("local ROW_GAP", src)
        self.assertIn("local TODAY_BTN_H", src)

        # Sem o literal mágico anterior de 354/330 fixo
        self.assertNotIn("354 else 330", src)

        # Fórmula de altura proporcional ao grid de semanas
        self.assertIn("num_weeks", src)
        self.assertIn("grid_h", src)
        self.assertIn("win_height", src)
        self.assertTrue(
            re.search(r"win_height\s*=\s*PAD_Y\s*\+\s*TABS_H\s*\+\s*GAP\s*\+\s*NAV_H\s*\+\s*grid_h", src),
            "Calendar deve somar PAD_Y + TABS_H + GAP + NAV_H + grid_h (a barra de abas conta)",
        )

    def test_bluetooth_named_constants_and_formula(self):
        """Bluetooth deve usar constantes nomeadas em vez da fórmula antiga com '+ 6' e literais soltos."""
        src = read_overlay("Bluetooth")

        # Constantes nomeadas presentes
        self.assertIn("local PAD_Y", src)
        self.assertIn("local GAP", src)
        self.assertIn("local LIST_GAP", src)
        self.assertIn("local TITLE_H", src)
        self.assertIn("local BTN_H", src)
        self.assertIn("local LABEL_H", src)
        self.assertIn("local EMPTY_H", src)

        # A expressão antiga com número mágico '+ 6' deve ter sido removida
        self.assertNotIn("+ 6\n", src)
        self.assertNotIn("28 + 30 + 10 + 34 + 10 + scan_btn_h", src)

        # Fórmula de altura calculada via constantes nomeadas
        self.assertIn("win_height", src)
        self.assertTrue(
            "base_h + list_items_h + list_gaps" in src or "win_height = base_h" in src,
            "Bluetooth deve calcular altura somando base e gaps de lista a partir de constantes",
        )

    def test_osd_compact_card_formula(self):
        """OSD deve ser compacto com fórmula 'PAD_Y + #rows * ROW_H + (#rows - 1) * GAP'."""
        src = read_overlay("OSD")

        # Constantes nomeadas presentes
        self.assertIn("local PAD_Y", src)
        self.assertIn("local GAP", src)
        self.assertIn("local ROW_H", src)

        # Sem a fórmula mágica antiga 34 + #rows * 30
        self.assertNotIn("34 + #rows * 30", src)

        # Fórmula compacta exata exigida pelo brief
        self.assertTrue(
            re.search(r"win_height\s*=\s*PAD_Y\s*\+\s*#rows\s*\*\s*ROW_H\s*\+\s*\(#rows\s*-\s*1\)\s*\*\s*GAP", src),
            "OSD deve calcular win_height usando PAD_Y + #rows * ROW_H + (#rows - 1) * GAP",
        )

        # Linha individual deve ter altura vinculada a ROW_H
        self.assertIn("height = ROW_H", src)

    def test_all_overlays_define_named_layout_constants(self):
        """Todos os 11 overlays devem definir PAD_Y espelhando o padding de core/overlay.luau."""
        for name in OVERLAYS:
            src = read_overlay(name)
            self.assertIn(
                "local PAD_Y",
                src,
                f"Overlay {name} deve definir constante 'local PAD_Y' derivada de core/overlay.luau",
            )
            # Verifica que usa Overlay.window com altura calculada
            self.assertIn("Overlay.window(", src, f"Overlay {name} deve chamar Overlay.window")


if __name__ == "__main__":
    unittest.main()
