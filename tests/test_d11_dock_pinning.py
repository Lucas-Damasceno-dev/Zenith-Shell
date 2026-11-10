#!/usr/bin/env python3
"""
Testes de verificação automatizada para a Tarefa D11:
Dock: bugs de fixação e clique do meio seguro (audits/dock_launcher_gaps_2026-11.md §3.1.1, §3.1.2, §3.2.3):
(a) dock.pinned = {} salvo pelo usuário significa ZERO fixados (só nil/chave ausente usa DEFAULT_PINNED);
(b) ao fixar um app aberto, resolver executável real e ícone pelo índice Zenith.Services.Launcher
    (case-insensitive por StartupWMClass/classe, nome, ou exec basename); se não achar, cair no comportamento atual;
(c) dock.middle_click_action = "new_instance" (default; launch:<exec>) | "close_window" (antigo) | "none".
    Prévia (Overlay.is_preview()) continua inerte.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
DOCK_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "Dock.luau")
DOCK_PINS_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "core", "dock_pins.luau")


class TestD11DockPinning(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        with open(DOCK_PATH, "r", encoding="utf-8") as f:
            cls.dock_src = f.read()
        pins_src = ""
        if os.path.exists(DOCK_PINS_PATH):
            with open(DOCK_PINS_PATH, "r", encoding="utf-8") as f:
                pins_src = f.read()
        cls.pins_src = pins_src
        cls.src = cls.dock_src + "\n" + pins_src

    def test_strict_mode(self):
        """Dock.luau deve ser estritamente tipado (--!strict)."""
        self.assertTrue(self.dock_src.startswith("--!strict"), "Dock.luau deve começar com --!strict")
        if self.pins_src:
            self.assertTrue(self.pins_src.startswith("--!strict"), "dock_pins.luau deve começar com --!strict")

    def test_item_a_pinned_empty_table_not_reverted(self):
        """dock.pinned = {} salvo pelo usuário deve resultar em 0 fixados, não DEFAULT_PINNED (3.1.1)."""
        # Checa que stored == nil cai em DEFAULT_PINNED, mas type(stored) == "table" retorna out mesmo vazio
        self.assertRegex(
            self.src,
            r"if\s+stored\s*==\s*nil\s+then\s*return\s+DEFAULT_PINNED",
            "stored == nil deve retornar DEFAULT_PINNED explicitamente",
        )
        # Não deve haver verificação de #stored > 0 obrigatória antes de iterar ou retornar out
        self.assertNotRegex(
            self.src,
            r"if\s+type\(stored\)\s*==\s*\"table\"\s+and\s+#stored\s*>\s*0",
            "Não deve exigir #stored > 0 para retornar a lista de fixados salvos",
        )
        self.assertIn("return out", self.src, "Deve retornar out (tabela vazia quando stored = {})")

    def test_item_b_resolve_desktop_app_defined(self):
        """resolve_desktop_app deve consultar Zenith.Services.Launcher e indexar com segurança (3.1.2)."""
        self.assertIn("function resolve_desktop_app(", self.src, "Função resolve_desktop_app deve existir")
        self.assertIn("Zenith.Services.Launcher", self.src, "Deve consultar Zenith.Services.Launcher")
        self.assertIn("pcall", self.src, "Consulta a Launcher deve ser protegida por pcall")

    def test_item_b_case_insensitive_matching_criteria(self):
        """Deve suportar correspondência case-insensitive por StartupWMClass/classe, id, exec basename e nome."""
        # StartupWMClass / startup_wm_class / class
        self.assertTrue(
            "StartupWMClass" in self.src or "startup_wm_class" in self.src,
            "Deve checar StartupWMClass no app entry",
        )
        # Exec basename
        self.assertIn("get_exec_basename", self.src, "Deve existir função auxiliar para extrair exec basename")
        self.assertIn("clean_exec", self.src, "Deve existir função auxiliar para limpar field codes XDG (%U, etc.)")
        # string.lower para comparações case-insensitive
        self.assertIn("string.lower(", self.src, "Deve usar string.lower para comparações case-insensitive")

    def test_item_b_pinning_action_uses_resolved_app(self):
        """Ao fixar com botão direito em app aberto, deve resolver e salvar executável e ícone reais."""
        # No on_right_click, quando não fixado, deve chamar resolve_desktop_app ou toggle_pin
        right_click_block = re.search(r"on_right_click\s*=\s*if is_prev then nil else function\(\)(.*?)end,", self.dock_src, re.S)
        self.assertIsNotNone(right_click_block, "Bloco on_right_click deve existir")
        content = right_click_block.group(1)
        self.assertTrue(
            "resolve_desktop_app" in content or "DockPins.toggle_pin" in content,
            "on_right_click deve chamar resolve_desktop_app ou delegar para DockPins.toggle_pin",
        )
        target = self.pins_src if self.pins_src else content
        self.assertIn("resolve_desktop_app", target)
        self.assertIn("res_exec or exec", target, "Deve usar res_exec com fallback para exec")
        self.assertIn("res_icon or icon or class", target, "Deve usar res_icon com fallback para icon or class")

    def test_item_c_middle_click_action_config(self):
        """dock.middle_click_action deve suportar new_instance (default), close_window e none (3.2.3)."""
        self.assertIn('Store.get("dock.middle_click_action", "new_instance")', self.src, "Default de dock.middle_click_action deve ser new_instance")
        self.assertIn('"close_window"', self.src, "Deve suportar ação close_window")
        self.assertIn('"none"', self.src, "Deve suportar ação none")
        self.assertIn('"launch:" .. exec', self.src, "new_instance deve disparar launch:<exec>")
        self.assertIn('"dispatch:closewindow:address:"', self.src, "close_window deve disparar dispatch:closewindow:address:")

    def test_item_c_preview_remains_inert(self):
        """Prévia (is_prev) deve manter on_middle_click inerte (nil)."""
        self.assertRegex(
            self.src,
            r"on_middle_click\s*=\s*if is_prev then nil",
            "on_middle_click deve ser nil quando is_prev for verdadeiro",
        )

    def test_ids_and_structure_preserved(self):
        """IDs estruturais do Dock não devem ter sido alterados."""
        for expected_id in [
            "zenith_dock",
            "zenith_dock_capsule",
            "zenith_dock_preview",
            "zenith_dock_preview_capsule",
            'id_prefix .. "pinned_"',
            'id_prefix .. "running_"',
        ]:
            self.assertIn(expected_id, self.src, f"ID/prefixo esperado {expected_id} deve ser preservado")

    def test_clean_exec_algorithmic_equivalence(self):
        """Simulação algorítmica de clean_exec e get_exec_basename."""
        def clean_exec_py(raw: str) -> str:
            tokens = [part for part in raw.split() if not part.startswith("%")]
            return " ".join(tokens) if tokens else raw

        def get_exec_basename_py(raw: str) -> str:
            first = raw.split()[0] if raw.split() else raw
            return first.split("/")[-1]

        # Casos comuns do ecossistema Linux/XDG
        self.assertEqual(clean_exec_py("brave %U"), "brave")
        self.assertEqual(clean_exec_py("nautilus --new-window %U"), "nautilus --new-window")
        self.assertEqual(clean_exec_py("foot"), "foot")
        self.assertEqual(clean_exec_py("/usr/bin/code --unity-launch %F"), "/usr/bin/code --unity-launch")

        self.assertEqual(get_exec_basename_py("/usr/bin/foot"), "foot")
        self.assertEqual(get_exec_basename_py("brave-browser --flags"), "brave-browser")
        self.assertEqual(get_exec_basename_py("/nix/store/xyz-code/bin/code %F"), "code")


if __name__ == "__main__":
    unittest.main()
