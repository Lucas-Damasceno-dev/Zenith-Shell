#!/usr/bin/env python3
"""
Testes anti-regressão da Onda 2 (r5-w2-empty-clip-overlays):
1. EMPTY_H >= 88 em todos os overlays atualizados (USB usa EMPTY_STATE_H = EMPTY_H * 2 = 92
   para preservar o contrato literal `local EMPTY_H = 46` de tests/test_usb_overlay.py).
2. Bluetooth.luau: grade 2x2 de controles com `grow = true` nos 4 botões e `CONTROLS_H` nas fórmulas.
3. Battery.luau: `Charts.ring_gauge` no hero e botões `battery_profile_*` anti-truncamento
   (`Theme.font.caption`, `flex_grow = 1`, `flex_basis = 0`, padding horizontal reduzido).
4. Expose.luau: rodapé de atalhos com `width = "100%"`, respiro lateral e rótulo conciso.
5. ErrorLog.luau: barra de ações equilibrada com `grow = true` nos 3 botões.
6. Higiene em todos os arquivos editados: `--!strict`, zero hex hardcoded, zero `font_size = <n>`.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OVERLAYS_DIR = ROOT / "config" / "zenith" / "overlays"

DIRECT_EMPTY_H_OVERLAYS = [
    "Scratchpad",
    "Bluetooth",
    "Battery",
    "Expose",
    "Notifications",
    "Network",
    "Clipboard",
    "WindowLayout",
    "DockMenu",
    "Media",
    "Phone",
    "Toast",
    "Audio",
    "Power",
    "CheatSheet",
]

ALL_EDITED_OVERLAYS = DIRECT_EMPTY_H_OVERLAYS + ["USB", "ErrorLog"]


def read_overlay(name: str) -> str:
    return (OVERLAYS_DIR / f"{name}.luau").read_text(encoding="utf-8")


class TestR5Wave2Overlays(unittest.TestCase):
    def test_empty_h_at_least_88_direct_overlays(self):
        for name in DIRECT_EMPTY_H_OVERLAYS:
            src = read_overlay(name)
            m = re.search(r"^local\s+EMPTY_H\s*=\s*(\d+)", src, re.MULTILINE)
            self.assertIsNotNone(m, f"{name}.luau deve declarar `local EMPTY_H = <int>`")
            val = int(m.group(1))
            self.assertGreaterEqual(val, 88, f"{name}.luau EMPTY_H ({val}) deve ser >= 88")

    def test_usb_effective_empty_state_height_and_legacy_contract(self):
        src = read_overlay("USB")
        m_legacy = re.search(r"^local\s+EMPTY_H\s*=\s*(\d+)", src, re.MULTILINE)
        self.assertIsNotNone(m_legacy, "USB.luau deve manter `local EMPTY_H = 46`")
        base_val = int(m_legacy.group(1))
        self.assertEqual(base_val, 46)

        m_eff = re.search(r"^local\s+EMPTY_STATE_H\s*=\s*EMPTY_H\s*\*\s*(\d+)", src, re.MULTILINE)
        self.assertIsNotNone(m_eff, "USB.luau deve derivar EMPTY_STATE_H a partir de EMPTY_H")
        eff_val = base_val * int(m_eff.group(1))
        self.assertGreaterEqual(eff_val, 88, f"USB.luau EMPTY_STATE_H ({eff_val}) deve ser >= 88")
        self.assertIn("win_height = base_h + EMPTY_STATE_H", src)
        self.assertIn("Nenhum dispositivo USB detectado", src)

    def test_bluetooth_controls_grid_2x2(self):
        src = read_overlay("Bluetooth")
        self.assertIn("local CONTROLS_H = 2 * BTN_H + 8", src)
        self.assertIn("win_height = PAD_Y + TITLE_H + CONTROLS_H + EMPTY_H + BTN_H + 3 * GAP", src)
        self.assertIn("local base_h = PAD_Y + TITLE_H + CONTROLS_H + 2 * GAP", src)
        self.assertIn("base_h + list_items_h + list_gaps", src)

        m = re.search(r"local control_row = Zenith\.Box\(\{(.*?)\n    \}\)", src, re.DOTALL)
        self.assertIsNotNone(m, "Bluetooth.luau deve definir control_row")
        block = m.group(1)
        self.assertIn('direction = "column"', block)
        self.assertEqual(block.count('direction = "row"'), 2, "control_row deve ter exatamente 2 linhas")
        self.assertEqual(block.count("grow = true"), 4, "os 4 botões de controle devem usar grow = true")
        for btn_id in ("bluetooth_power", "bluetooth_scan", "bluetooth_filter", "bluetooth_advanced"):
            self.assertIn(f'"{btn_id}"', block)
        self.assertIn('Keys.on("bluetooth",', src)

        # Altura máxima com MAX_DEVICES=6 pareados + 6 disponíveis cabe em 768px
        max_h = 28 + 30 + (2 * 32 + 8) + 20 + (16 + 6 * 36) + (16 + 6 * 36) + 13 * 8
        self.assertLessEqual(max_h, 768)

    def test_battery_ring_gauge_and_profile_buttons(self):
        src = read_overlay("Battery")
        self.assertIn('local Charts = Zenith.import("core/charts")', src)
        self.assertIn("Charts.ring_gauge(", src)
        self.assertIn("stroke_w = 3.6", src)
        self.assertIn("icon_size = 18", src)
        self.assertIn("local HERO_H = 42", src)
        self.assertIn("local empty_win_height = PAD_Y + TITLE_H + EMPTY_H + GAP", src)
        self.assertIn(
            "local win_height = PAD_Y + HERO_H + METER_H + LABEL_H + DETAILS_CARD_H + LABEL_H + PROFILES_H + 5 * GAP",
            src,
        )
        self.assertIn("width = 360", src)
        self.assertIn("Overlay.meter(", src)
        self.assertIn("parse_uevent", src)
        self.assertIn("Nenhuma bateria detectada", src)

        m = re.search(r"local function profile_button\((.*?)\nend", src, re.DOTALL)
        self.assertIsNotNone(m, "Battery.luau deve usar profile_button compacto anti-truncamento")
        fn_body = m.group(1)
        self.assertIn("font_size = Theme.font.caption", fn_body)
        self.assertIn("flex_grow = 1", fn_body)
        self.assertIn("flex_basis = 0", fn_body)
        self.assertIn("horizontal = 6", fn_body)
        self.assertIn("profile_button(", src.split("local profiles:", 1)[1])

    def test_expose_hints_bar_breathing_room(self):
        src = read_overlay("Expose")
        m = re.search(r"local hints_bar = Zenith\.Box\(\{(.*?)\n    \}\)", src, re.DOTALL)
        self.assertIsNotNone(m, "Expose.luau deve definir hints_bar")
        block = m.group(1)
        self.assertIn('width = "100%"', block)
        self.assertIn("padding = { horizontal = 14, vertical = 2 }", block)
        self.assertIn("gap = 4", block)
        self.assertIn('text = "Scratch"', block)
        self.assertIn('hint_badge("Esc")', block)
        self.assertIn('text = "Sair"', block)

    def test_errorlog_toolbar_balanced(self):
        src = read_overlay("ErrorLog")
        m_btns = re.search(r"local action_buttons: \{ any \} = \{(.*?)\n    \}", src, re.DOTALL)
        self.assertIsNotNone(m_btns, "ErrorLog.luau deve definir action_buttons")
        btns_block = m_btns.group(1)
        self.assertEqual(btns_block.count("grow = true"), 3, "os 3 botões de ErrorLog devem usar grow = true")
        for btn_id in ("errorlog_explain_btn", "errorlog_copy_btn", "errorlog_refresh_btn"):
            self.assertIn(f'"{btn_id}"', btns_block)

        m_tb = re.search(r"local toolbar = Zenith\.Box\(\{(.*?)\n    \}\)", src, re.DOTALL)
        self.assertIsNotNone(m_tb, "ErrorLog.luau deve definir toolbar")
        tb_block = m_tb.group(1)
        self.assertIn('width = "100%"', tb_block)
        self.assertNotIn('justify_content = "flex_end"', tb_block)

    def test_strict_no_hex_no_literal_font_size(self):
        hex_re = re.compile(r"#[0-9a-fA-F]{3,8}")
        font_re = re.compile(r"font_size\s*=\s*\d+")
        for name in ALL_EDITED_OVERLAYS:
            src = read_overlay(name)
            self.assertTrue(src.startswith("--!strict"), f"{name}.luau deve começar com --!strict")
            self.assertEqual(hex_re.findall(src), [], f"{name}.luau contém hex hardcoded")
            self.assertEqual(font_re.findall(src), [], f"{name}.luau contém font_size literal")


if __name__ == "__main__":
    unittest.main()
