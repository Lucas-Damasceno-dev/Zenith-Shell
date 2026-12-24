#!/usr/bin/env python3
"""
Automated Anti-Regression & Parity Verification Test Suite: Quickshell → Zenith (AREA=window)

Validates strict parity between Zenith's WindowLayout overlay and the Quickshell equivalent suite:
  - overlays/WindowLayoutMenu.qml (Floating Titlebar Layout Dropdown Menu)
  - overlays/WindowSnapOverlay.qml (Interactive Visual FancyZones Overlay)
  - overlays/WindowSnapUtils.js (Pixel-exact Geometry Calculation Engine)
  - services/WindowSnapService.qml (Hyprland Geometry Dispatcher Service)

Verifications:
1. Strict typing (--!strict), zero hardcoded hex colors, and zero hardcoded numeric font sizes.
2. Complete 16-zone catalog parity with WindowSnapUtils.js (ids, categories, shortcuts, and Nerd Font icons).
3. Window action controls (maximize, fullscreen, togglefloating, pin, move_monitor) with shortcuts.
4. Exact geometry calculation formula matching WindowSnapUtils.js (halves, thirds, corners, PIP 62%/72%, maximize).
5. Exact Hyprland dispatch commands generation (setfloating, resizewindowpixel exact, movewindowpixel exact).
6. Dual-mode UI parity: Quick Snap view ("Arranjos Rápidos") and Full FancyZones grid ("Grade FancyZones").
7. Hyprland IPC integration: Zenith.dispatch with safe fallback to Zenith.spawn("hyprctl", {"dispatch", ...}).
8. Screen & Window telemetry integration (Common.service("ActiveWindow"), "Screen", "Outputs", "HyprlandGaps").
9. Keyboard navigation & mnemonic hotkeys (Keys.on("windowlayout", ...)) with Escape to close.
10. Strict preview isolation: SAMPLE_ACTIVE_WINDOW strictly guarded under Overlay.is_preview(), actions inert in preview.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
WINDOW_LAYOUT_PATH = os.path.join(WORKSPACE_ROOT, "config", "zenith", "overlays", "WindowLayout.luau")


class TestQSParityWindowLayout(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.assertTrue(cls, os.path.isfile(WINDOW_LAYOUT_PATH), f"Arquivo não encontrado: {WINDOW_LAYOUT_PATH}")
        with open(WINDOW_LAYOUT_PATH, "r", encoding="utf-8") as f:
            cls.src = f.read()

    def test_strict_mode_and_header(self):
        """WindowLayout.luau must start with --!strict and have complete module documentation."""
        self.assertTrue(self.src.startswith("--!strict"), "Deve iniciar com --!strict")
        self.assertIn("WindowLayoutMenu.qml", self.src)
        self.assertIn("WindowSnapOverlay.qml", self.src)
        self.assertIn("WindowSnapUtils.js", self.src)
        self.assertIn("WindowSnapService.qml", self.src)

    def test_no_hardcoded_hex_colors(self):
        """Zero hex color literals allowed outside core/theme."""
        hex_matches = re.findall(r"#[0-9a-fA-F]{3,8}\b", self.src)
        self.assertEqual(hex_matches, [], f"Cores hex fixas encontradas: {hex_matches}")

    def test_no_hardcoded_font_sizes(self):
        """Zero raw numeric font sizes allowed. Must use Theme.font.* tokens."""
        font_matches = re.findall(r"font_size\s*=\s*\d+", self.src)
        self.assertEqual(font_matches, [], f"Tamanhos de fonte hardcoded encontrados: {font_matches}")

    def test_layout_constants_defined(self):
        """Layout metrics must mirror core/overlay.luau (PAD_Y = 28, GAP = 10, etc)."""
        self.assertIn("PAD_Y", self.src)
        self.assertIn("GAP", self.src)
        self.assertIn("TITLE_H", self.src)
        self.assertIn("BTN_H", self.src)
        self.assertIn("WIDTH", self.src)

    def test_overlay_registration_and_export(self):
        """Overlay must be registered via Overlay.register and exported."""
        self.assertIn('Overlay.register("WindowLayout", WindowLayoutOverlay)', self.src)
        self.assertTrue(
            self.src.strip().endswith("return WindowLayoutOverlay()"),
            "Arquivo deve terminar exportando WindowLayoutOverlay()",
        )

    def test_all_16_zones_present(self):
        """All 16 zones from WindowSnapUtils.js must be declared with exact IDs and shortcuts."""
        expected_zones = [
            ("left-half", "1", "half"),
            ("right-half", "2", "half"),
            ("top-half", "3", "half"),
            ("bottom-half", "4", "half"),
            ("top-left", "Q", "corner"),
            ("top-right", "W", "corner"),
            ("bottom-left", "A", "corner"),
            ("bottom-right", "S", "corner"),
            ("left-third", "5", "third"),
            ("center-third", "6", "third"),
            ("right-third", "7", "third"),
            ("left-two-thirds", "8", "third"),
            ("right-two-thirds", "9", "third"),
            ("center-pip", "C", "pip"),
            ("corner-pip", "P", "pip"),
            ("maximize", "M", "maximize"),
        ]
        for zone_id, shortcut, cat in expected_zones:
            self.assertIn(f'id = "{zone_id}"', self.src, f"Zona {zone_id} deve estar declarada")
            self.assertIn(f'shortcut = "{shortcut}"', self.src, f"Atalho {shortcut} deve estar associado")
            self.assertIn(f'category = "{cat}"', self.src, f"Categoria {cat} deve estar associada")

    def test_window_actions_present(self):
        """Window control actions must be present: maximize, fullscreen, togglefloating, pin, move_monitor."""
        actions = ["maximize", "fullscreen", "togglefloating", "pin", "move_monitor"]
        for act in actions:
            self.assertIn(f'id = "{act}"', self.src, f"Ação {act} deve estar no catálogo")

    def test_geometry_calculations_parity(self):
        """calculate_zone_geometry must implement the exact pixel math from WindowSnapUtils.js."""
        self.assertIn("calculate_zone_geometry", self.src)
        self.assertIn("usable_w = math.max(200, sw - (2 * gap))", self.src)
        self.assertIn("usable_h = math.max(200, sh - bar_h - dock_h - (2 * gap))", self.src)
        self.assertIn("half_w = math.floor((usable_w - gap) / 2)", self.src)
        self.assertIn("half_h = math.floor((usable_h - gap) / 2)", self.src)
        self.assertIn("third_w = math.floor((usable_w - (2 * gap)) / 3)", self.src)
        self.assertIn("two_thirds_w = math.floor(usable_w - third_w - gap)", self.src)
        self.assertIn("math.round(usable_w * 0.62)", self.src, "Center PIP 62% width")
        self.assertIn("math.round(usable_h * 0.72)", self.src, "Center PIP 72% height")
        self.assertIn("math.round(usable_w * 0.32)", self.src, "Corner PIP 32% width")

    def test_hyprland_dispatch_commands_parity(self):
        """Dispatcher generation must match WindowSnapUtils.generateHyprlandDispatchCommands."""
        self.assertIn("generate_hyprland_dispatch_commands", self.src)
        self.assertIn('"setfloating"', self.src)
        self.assertIn('"resizewindowpixel"', self.src)
        self.assertIn('"movewindowpixel"', self.src)
        self.assertIn("exact", self.src)

    def test_hyprland_ipc_and_fallback(self):
        """Zenith.dispatch (traduzido para hl.dsp.* no Hyprland 0.57); sem `hyprctl dispatch` clássico."""
        self.assertIn("pcall(Zenith.dispatch, c.dispatcher, c.arg)", self.src)
        self.assertNotIn('Zenith.spawn("hyprctl", { "dispatch"', self.src)
        # Coordenadas globais: origem do monitor focado via Outputs/Monitors nativos (sem spawn hyprctl)
        self.assertNotIn('Zenith.spawn("hyprctl", { "monitors" }', self.src)
        self.assertIn('Common.service("Monitors")', self.src)
        self.assertIn("Zenith.close()", self.src)

    def test_services_telemetry_integration(self):
        """Active window, screen geometry and gaps must be queried via Common.service."""
        self.assertIn('Common.service("ActiveWindow")', self.src)
        self.assertIn('Common.service("Screen")', self.src)
        self.assertIn('Common.service("Outputs")', self.src)
        self.assertIn('Common.service("HyprlandGaps")', self.src)

    def test_keyboard_navigation_registered(self):
        """Keys.on('windowlayout', ...) must handle Escape, digits 1-9, letters Q, W, A, S, C, P, M, F, T, K, O, and Tab."""
        self.assertIn('Keys.on("windowlayout"', self.src)
        self.assertIn('"close"', self.src)
        keys_to_check = ["1", "2", "3", "4", "5", "6", "7", "8", "9", "Q", "W", "A", "S", "C", "P", "M", "F", "T", "K", "O", "Tab"]
        for k in keys_to_check:
            self.assertIn(f'"{k}"', self.src, f"Atalho de teclado {k} deve ser tratado")

    def test_preview_mode_isolation(self):
        """Sample data and actions must be strictly guarded under Overlay.is_preview()."""
        self.assertIn("SAMPLE_ACTIVE_WINDOW", self.src)
        self.assertIn("Overlay.is_preview()", self.src)
        # Ensure keyboard listener is inert in preview
        self.assertIn("if Overlay.is_preview() then\n        return nil\n    end", self.src)
        # Ensure snap_window and apply_window_action do not dispatch in preview
        self.assertIn("local function snap_window(zone_id: string, addr: string?)\n    if Overlay.is_preview() then\n        return\n    end", self.src)
        self.assertIn("local function apply_window_action(act: string, addr: string?)\n    if Overlay.is_preview() then\n        return\n    end", self.src)


if __name__ == "__main__":
    unittest.main()
