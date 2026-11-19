#!/usr/bin/env python3
"""Abrir um overlay com campo focado não reavalia o Luau (Launcher/Configurações).

O foco declarado (`Zenith.Window{ focus }`) era descoberto na 1ª avaliação e exigia uma 2ª
(~20 ms no Launcher). O engine lembra o foco por overlay e o aplica antes da avaliação.
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class TestPopupOpenSingleEval(unittest.TestCase):
    def test_focus_cache_skips_reeval(self):
        popup = (ROOT / "crates/zenith-wayland/src/popup.rs").read_text(encoding="utf-8")
        body = popup[popup.index("pub fn open_popup"):popup.index("pub(crate) fn actionable_indices")]
        self.assertIn("self.overlay_focus_cache.get(id)", body)
        self.assertIn("focus_known", body)
        self.assertIn("if is_fullscreen || (focus_input.is_some() && !focus_known)", body)
        # foco lembrado aplicado ANTES da 1ª avaliação
        self.assertLess(body.index("cached_focus"), body.index("eval_ui_for_tree"))


if __name__ == "__main__":
    unittest.main()
