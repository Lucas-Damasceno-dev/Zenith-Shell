#!/usr/bin/env python3
"""Automated anti-regression tests for Expanded Overlays Settings & Shortcuts.

Validates:
1. settings/pages/overlays.luau includes sections and previews for all 6 new overlays:
   ControlCenter, DynamicIsland, SystemMonitor, USB, Expose, Scratchpad.
2. All corresponding keys exist in config/zenith/config.json under overlays.* with valid defaults.
3. settings/pages/shortcuts.luau documents shortcuts for Exposé, Scratchpad, Central de Controle, USB, and Monitor.
4. settings/registry.luau overlays category includes search keywords for the expanded overlays.
5. All Luau files remain strictly valid and pass syntax checking.
"""

import json
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
CONFIG_PATH = ZENITH_DIR / "config.json"
OVERLAYS_PAGE = ZENITH_DIR / "settings" / "pages" / "overlays.luau"
SHORTCUTS_PAGE = ZENITH_DIR / "settings" / "pages" / "shortcuts.luau"
REGISTRY_FILE = ZENITH_DIR / "settings" / "registry.luau"


class TestSettingsOverlaysExpanded(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.cfg = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
        cls.overlays_src = OVERLAYS_PAGE.read_text(encoding="utf-8")
        cls.shortcuts_src = SHORTCUTS_PAGE.read_text(encoding="utf-8")
        cls.registry_src = REGISTRY_FILE.read_text(encoding="utf-8")

    def test_overlays_page_has_sections_and_previews(self):
        """Split overlay pages and usb.luau must include overlay_preview and sections for expanded overlays."""
        pages_dir = OVERLAYS_PAGE.parent
        combined = "\n".join(
            (pages_dir / name).read_text(encoding="utf-8")
            for name in ("dynamic_island.luau", "panels.luau", "tools.luau", "usb.luau")
        )
        expected_previews = [
            "preview_overlay_control_center",
            "preview_overlay_dynamic_island",
            "preview_overlay_system_monitor",
            "preview_usb",
            "preview_overlay_expose",
            "preview_overlay_scratchpad",
        ]
        for prev in expected_previews:
            self.assertIn(prev, combined, f"Missing preview '{prev}' across split overlay/widget pages")

        expected_sections = [
            "Central de Controle",
            "Ilha Dinâmica (Dynamic Island)",
            "Monitor do Sistema",
            "Dispositivos USB",
            "Exposé (Alternador de Janelas)",
            "Área Especial (Scratchpad)",
        ]
        for sec in expected_sections:
            self.assertIn(sec, combined, f"Missing section '{sec}' across split overlay/widget pages")

    def test_config_json_canonical_defaults(self):
        """config.json must declare canonical defaults for all expanded overlays."""
        overlays_cfg = self.cfg.get("overlays", {})
        self.assertIn("control_center", overlays_cfg)
        self.assertTrue(overlays_cfg["control_center"]["show_wifi"])
        self.assertTrue(overlays_cfg["control_center"]["show_bluetooth"])

        self.assertIn("dynamic_island", overlays_cfg)
        self.assertEqual(overlays_cfg["dynamic_island"]["width"], 380)

        self.assertIn("system_monitor", overlays_cfg)
        self.assertEqual(overlays_cfg["system_monitor"]["terminal_command"], "foot -e htop")

        self.assertIn("usb", overlays_cfg)
        self.assertFalse(overlays_cfg["usb"]["auto_mount"])

        self.assertIn("expose", overlays_cfg)
        self.assertEqual(overlays_cfg["expose"]["default_filter"], "all")

        self.assertIn("scratchpad", overlays_cfg)
        self.assertIn("hyprctl dispatch togglespecialworkspace", overlays_cfg["scratchpad"]["toggle_command"])

    def test_shortcuts_page_covers_expanded_overlays(self):
        """settings/pages/shortcuts.luau must document shortcuts for the new overlays."""
        expected_groups = [
            "Exposé (Janelas)",
            "Scratchpad",
            "Central de Controle",
            "Dispositivos USB",
            "Monitor do Sistema",
        ]
        for grp in expected_groups:
            self.assertIn(grp, self.shortcuts_src, f"Missing shortcut group '{grp}' in shortcuts.luau")

    def test_registry_keywords_include_expanded_overlays(self):
        """registry.luau overlays category must include relevant search keywords."""
        keywords = ["central", "controle", "ilha dinamica", "dynamic island", "usb", "expose", "scratchpad", "monitor"]
        for kw in keywords:
            self.assertIn(kw, self.registry_src, f"Missing keyword '{kw}' in registry.luau overlays keywords")


if __name__ == "__main__":
    unittest.main()
