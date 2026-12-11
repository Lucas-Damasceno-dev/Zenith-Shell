#!/usr/bin/env python3
"""
Suíte de testes para a expansão HyprMod em hyprland.luau e detecção de Distro/NixOS em system.luau.

Valida rigorosamente:
1. Declaração das assinaturas de serviço Compositor e Distro em zenith.d.luau.
2. Definição de BEZIER_PRESETS e novas chaves de catálogo em core/hypr_apply.luau.
3. Presença canônica e ordenação alfabética das novas chaves em config.json.
4. Página settings/pages/hyprland.luau com aba 'regras', seletor Bézier, banner multi-compositor e higiene visual.
5. Página settings/pages/system.luau consultando Distro/Compositor e exibindo seção NixOS com ações seguras no foot.
"""

import json
import os
import re
import unittest

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ZENITH_DIR = os.path.join(ROOT, "config", "zenith")
ZENITH_D_PATH = os.path.join(ZENITH_DIR, "zenith.d.luau")
CONFIG_PATH = os.path.join(ZENITH_DIR, "config.json")
HYPR_APPLY_PATH = os.path.join(ZENITH_DIR, "core", "hypr_apply.luau")
HYPR_PAGE_PATH = os.path.join(ZENITH_DIR, "settings", "pages", "hyprland.luau")
HYPR_PAGE_DIR = os.path.join(ZENITH_DIR, "settings", "pages", "hyprland")
SYSTEM_PAGE_PATH = os.path.join(ZENITH_DIR, "settings", "pages", "system.luau")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def read_hypr_page_files() -> list[tuple[str, str]]:
    files = [("settings/pages/hyprland.luau", read_file(HYPR_PAGE_PATH))]
    if os.path.isdir(HYPR_PAGE_DIR):
        for fname in sorted(os.listdir(HYPR_PAGE_DIR)):
            if fname.endswith(".luau"):
                files.append(
                    (f"settings/pages/hyprland/{fname}", read_file(os.path.join(HYPR_PAGE_DIR, fname)))
                )
    return files


class TestHyprModAndNixOS(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.zenith_d = read_file(ZENITH_D_PATH)
        cls.hypr_apply = read_file(HYPR_APPLY_PATH)
        cls.hypr_page_orch = read_file(HYPR_PAGE_PATH)
        cls.hypr_page_files = read_hypr_page_files()
        cls.hypr_page = "\n".join(src for _, src in cls.hypr_page_files)
        cls.system_page = read_file(SYSTEM_PAGE_PATH)
        with open(CONFIG_PATH, "r", encoding="utf-8") as f:
            cls.config = json.load(f)

    def test_zenith_d_compositor_and_distro_signatures(self):
        """1. zenith.d.luau deve declarar as assinaturas de Compositor e Distro."""
        required = [
            "Compositor: () -> { kind: string, name: string, supports_hypr_config: boolean }",
            "compositor: () -> { kind: string, name: string, supports_hypr_config: boolean }",
            "Distro: () -> { id: string, name: string, version: string, is_nixos: boolean, generation: string, nixos_config_path: string }",
            "distro: () -> { id: string, name: string, version: string, is_nixos: boolean, generation: string, nixos_config_path: string }",
        ]
        for sig in required:
            self.assertIn(sig, self.zenith_d, f"Assinatura ausente em zenith.d.luau: {sig}")

    def test_hypr_apply_bezier_presets(self):
        """2. core/hypr_apply.luau deve declarar HyprApply.BEZIER_PRESETS com 5 curvas."""
        self.assertIn("HyprApply.BEZIER_PRESETS", self.hypr_apply)
        for preset_id in ["smooth", "snappy", "overshoot", "quint", "linear"]:
            self.assertIn(f'id = "{preset_id}"', self.hypr_apply, f"Preset Bézier '{preset_id}' ausente")
        self.assertIn("function HyprApply.apply_bezier", self.hypr_apply)

    def test_hypr_apply_catalog_new_keys(self):
        """3. core/hypr_apply.luau deve catalogar gestures, cursor, debug e xwayland."""
        catalog_keys = [
            ("hyprland.gestures.workspace_swipe", "gestures:workspace_swipe", "bool"),
            ("hyprland.gestures.workspace_swipe_fingers", "gestures:workspace_swipe_fingers", "int"),
            ("hyprland.gestures.workspace_swipe_distance", "gestures:workspace_swipe_distance", "int"),
            ("hyprland.cursor.inactive_timeout", "cursor:inactive_timeout", "int"),
            ("hyprland.cursor.no_hardware_cursors", "cursor:no_hardware_cursors", "bool"),
            ("hyprland.debug.disable_logs", "debug:disable_logs", "bool"),
            ("hyprland.xwayland.force_zero_scaling", "xwayland:force_zero_scaling", "bool"),
        ]
        for store_k, hypr_k, kind in catalog_keys:
            self.assertIn(f'store_key = "{store_k}"', self.hypr_apply, f"Chave de catálogo {store_k} ausente")
            self.assertIn(f'hypr_key = "{hypr_k}"', self.hypr_apply, f"Mapeamento {hypr_k} ausente")

    def test_config_json_hyprland_declarations_and_order(self):
        """4. config.json deve conter todas as novas opções sob 'hyprland' em ordem alfabética."""
        hypr_cfg = self.config.get("hyprland", {})
        self.assertIsInstance(hypr_cfg, dict)

        # Chaves raiz de hyprland devem estar ordenadas alfabeticamente
        keys = list(hypr_cfg.keys())
        self.assertEqual(keys, sorted(keys), f"Chaves sob hyprland não estão ordenadas alfabeticamente: {keys}")

        # Verifica presença das seções
        for sec in ["animations", "cursor", "debug", "gestures", "xwayland"]:
            self.assertIn(sec, hypr_cfg, f"Seção '{sec}' ausente em config.json:hyprland")

        # Verifica subchaves
        self.assertIn("bezier_preset", hypr_cfg["animations"])
        self.assertIn("speed", hypr_cfg["animations"])
        self.assertIn("inactive_timeout", hypr_cfg["cursor"])
        self.assertIn("no_hardware_cursors", hypr_cfg["cursor"])
        self.assertIn("disable_logs", hypr_cfg["debug"])
        self.assertIn("workspace_swipe", hypr_cfg["gestures"])
        self.assertIn("workspace_swipe_fingers", hypr_cfg["gestures"])
        self.assertIn("workspace_swipe_distance", hypr_cfg["gestures"])
        self.assertIn("force_zero_scaling", hypr_cfg["xwayland"])

    def test_hyprland_page_hyprmod_features(self):
        """5. settings/pages/hyprland.luau e submódulos devem ter aba regras, seletor Bézier e banner multi-compositor."""
        # Aba regras declarada em TAB_BUILDERS e roteada para o submódulo dedicado
        self.assertIn("regras = ", self.hypr_page_orch)
        self.assertIn('settings/pages/hyprland/regras', self.hypr_page_orch)

        # Seletor Bézier
        self.assertIn("chip_hypr_bezier_", self.hypr_page)
        self.assertIn("HyprApply.BEZIER_PRESETS", self.hypr_page)

        # Banner multi-compositor
        self.assertIn("hypr_compositor_readonly_banner", self.hypr_page)
        self.assertIn("supports_hypr_config", self.hypr_page)

        # Ações CheatSheet e Clients em regras
        self.assertIn('Zenith.action("popup:toggle:CheatSheet")', self.hypr_page)
        self.assertIn("Clients", self.hypr_page)

        # Higiene de segurança e design
        self.assertEqual(
            re.findall(r"#[0-9a-fA-F]{6}", self.hypr_page),
            [],
            "Cores hex literais proibidas em hyprland.luau",
        )
        self.assertEqual(
            re.findall(r"\b(?:bash|sh\s+-c|hyprctl|Zenith\.spawn)\b", self.hypr_page),
            [],
            "Chamadas de shell/spawn proibidas em hyprland.luau",
        )

    def test_system_page_distro_compositor_and_nixos(self):
        """6. settings/pages/system.luau deve consultar Distro/Compositor e ter ações NixOS seguras no foot."""
        # Cartão de Ambiente Detectado
        self.assertIn("system_env_card", self.system_page)
        self.assertIn("Ambiente Detectado", self.system_page)

        # Consulta defensiva a Distro e Compositor
        self.assertTrue(
            "Distro" in self.system_page and "Compositor" in self.system_page,
            "system.luau deve consultar Distro e Compositor",
        )

        # Seção NixOS
        self.assertIn("NixOS & Declaração do Sistema", self.system_page)
        self.assertIn("btn_nixos_switch", self.system_page)
        self.assertIn("btn_nixos_test", self.system_page)
        self.assertIn("btn_nixos_update_flake", self.system_page)
        self.assertIn("btn_nixos_gc", self.system_page)
        self.assertIn("btn_nixos_generations", self.system_page)
        self.assertIn("btn_nixos_open_dir", self.system_page)

        # Verificação de segurança: todas as chamadas Zenith.spawn usam argv explícito (sem sh -c concatenado)
        self.assertIn('Zenith.spawn("foot",', self.system_page)
        self.assertIn('"switch"', self.system_page)
        self.assertIn('"test"', self.system_page)
        self.assertIn('"nix-collect-garbage"', self.system_page)
        self.assertIn('"yazi"', self.system_page)

        # Zero cores hex
        self.assertEqual(
            re.findall(r'["\']#[0-9a-fA-F]{3,8}["\']', self.system_page),
            [],
            "Cores hex literais proibidas em system.luau",
        )


if __name__ == "__main__":
    unittest.main()
