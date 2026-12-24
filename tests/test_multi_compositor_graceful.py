#!/usr/bin/env python3
"""Static contract checks for multi-compositor window actions and graceful settings degradation."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
COMPOSITOR_RS = ROOT / "crates" / "zenith-services" / "src" / "compositor.rs"
REGISTRY_LUAU = ROOT / "config" / "zenith" / "settings" / "registry.luau"
HYPRLAND_PAGE = ROOT / "config" / "zenith" / "settings" / "pages" / "hyprland.luau"


class TestMultiCompositorGraceful(unittest.TestCase):
    def setUp(self) -> None:
        self.compositor_src = COMPOSITOR_RS.read_text(encoding="utf-8")
        self.registry_src = REGISTRY_LUAU.read_text(encoding="utf-8")
        self.hyprland_src = HYPRLAND_PAGE.read_text(encoding="utf-8")

    def test_compositor_window_action_api_and_builders(self) -> None:
        required_tokens = (
            "pub enum WindowAction",
            "CloseActive",
            "ToggleFloating",
            "ToggleFullscreen",
            "MoveToWorkspace(i32)",
            "pub fn dispatch_window_action(",
            "pub fn build_sway_window_action_cmd(",
            "pub fn build_niri_window_action_req(",
            "pub fn build_hypr_window_action_dispatch(",
            "nenhum compositor Wayland suportado detectado",
        )
        for token in required_tokens:
            self.assertIn(token, self.compositor_src, f"Ausente em compositor.rs: {token}")

    def test_registry_hyprland_badge_degrades_gracefully(self) -> None:
        self.assertIn('id = "hyprland"', self.registry_src)
        self.assertIn("services.Compositor", self.registry_src)
        self.assertIn("services.compositor", self.registry_src)
        self.assertIn("supports_hypr_config == false", self.registry_src)
        self.assertIn('return "Somente Hyprland", false', self.registry_src)

    def test_hyprland_page_readonly_banner_contract(self) -> None:
        self.assertTrue(self.hyprland_src.startswith("--!strict"))
        self.assertIn("hypr_compositor_readonly_banner", self.hyprland_src)
        self.assertIn("supports_hypr_config", self.hyprland_src)
        self.assertIn("comp.name", self.hyprland_src)
        self.assertIn("comp_name", self.hyprland_src)
        self.assertIn("IPC multi-compositor", self.hyprland_src)
        self.assertIn("Workspaces, Janelas e Monitores", self.hyprland_src)
        self.assertIn("somente leitura", self.hyprland_src)
        self.assertEqual(re.findall(r"#[0-9a-fA-F]{6}", self.hyprland_src), [])
        self.assertEqual(
            re.findall(r"\b(?:bash|sh\s+-c|hyprctl|Zenith\.spawn)\b", self.hyprland_src),
            [],
        )


if __name__ == "__main__":
    unittest.main()
