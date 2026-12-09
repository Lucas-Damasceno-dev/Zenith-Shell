#!/usr/bin/env python3
"""
Test suite for Settings Redesign:
- Tree navigation (tree ▸/▾) in sublist for Barra and Hypr.
- 7 domain rail promoting Dock, Launcher, and Widgets to top level.
- Clock and Telemetry moved into Registry.widgets().
- C.accordion, C.icon_button, and C.inline_row components.
- Compact Appearance and Dock pages.
"""

import os
import re
import unittest

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
ZENITH_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")
SETTINGS_DIR = os.path.join(ZENITH_DIR, "settings")


def read_file(path: str) -> str:
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


class TestSettingsTreeAccordion(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.components_src = read_file(os.path.join(SETTINGS_DIR, "components.luau"))
        cls.registry_src = read_file(os.path.join(SETTINGS_DIR, "registry.luau"))
        cls.init_src = read_file(os.path.join(SETTINGS_DIR, "init.luau"))
        cls.appearance_src = read_file(os.path.join(SETTINGS_DIR, "pages", "appearance.luau"))
        cls.dock_src = read_file(os.path.join(SETTINGS_DIR, "pages", "dock.luau"))

    def test_components_new_primitives(self):
        """C.accordion, C.icon_button and C.inline_row must be exported and strict."""
        self.assertTrue(self.components_src.startswith("--!strict"))
        self.assertIn("function C.accordion(", self.components_src)
        self.assertIn("function C.icon_button(", self.components_src)
        self.assertIn("function C.inline_row(", self.components_src)
        # Check accordion contract
        self.assertIn('"ephemeral:settings.acc."', self.components_src)
        self.assertIn("Theme.hairline", self.components_src)
        self.assertIn("▾", self.components_src)
        self.assertIn("▸", self.components_src)
        # No 'pílula' in comments
        self.assertNotIn("pílula", self.components_src)

    def test_registry_clock_and_telemetry_in_widgets(self):
        """clock and telemetry must be managed as widgets in Registry.widgets(), not Registry.general."""
        self.assertTrue(self.registry_src.startswith("--!strict"))
        # Verify not in Registry.general array
        general_match = re.search(r"Registry\.general\s*=\s*\{(.*?)\}\s*::\s*\{\s*Category\s*\}", self.registry_src, re.DOTALL)
        self.assertIsNotNone(general_match)
        general_body = general_match.group(1)
        self.assertNotIn('{ id = "clock"', general_body)
        self.assertNotIn('{ id = "telemetry"', general_body)

        # Verify dedicated widget config and presence in widgets()
        self.assertIn('clock = {', self.registry_src)
        self.assertIn('telemetry = {', self.registry_src)
        self.assertIn('"bar.clock"', self.registry_src)
        self.assertIn('"services.systemMonitor"', self.registry_src)
        self.assertIn("function Registry.widgets()", self.registry_src)

    def test_init_seven_domain_rail(self):
        """Rail must expose 7 domains at the same level: visual, barra, dock, launcher, widgets, hypr, system."""
        self.assertTrue(self.init_src.startswith("--!strict"))
        self.assertIn('id = "settings_domain_rail"', self.init_src)
        self.assertIn('"settings_domain_" .. d.id', self.init_src)
        for dom in ["visual", "barra", "dock", "launcher", "widgets", "hypr", "system"]:
            self.assertIn(f'id = "{dom}"', self.init_src)

        # Check rail button dimensions
        self.assertIn("width = 42", self.init_src)
        self.assertIn("height = 32", self.init_src)

    def test_init_tree_subtopics(self):
        """Tree navigation subtopics defined in Registry.subitems and consumed by init.luau."""
        self.assertIn('"nav_sub_" .. parent_id .. "_" .. sub.id', self.init_src)
        self.assertIn('"nav_item_" .. cat.id', self.init_src)
        self.assertIn("Registry.subitems", self.init_src)
        self.assertIn("subitems_map[cat.id]", self.init_src)

        m_sub = re.search(
            r"Registry\.subitems\s*=\s*\{([\s\S]+?)\n\}\s*::\s*\{\s*\[string\]:\s*\{\s*SubItem\s*\}\s*\}",
            self.registry_src,
        )
        self.assertIsNotNone(m_sub, "Registry.subitems table missing in registry.luau")
        sub_block = m_sub.group(1)

        expected = {
            "bar": ["formats", "geometry", "clusters", "behavior"],
            "hyprland": ["geral", "decoracao", "animacoes", "entrada", "regras", "overrides"],
            "dock": ["all", "general", "behavior", "pinned"],
        }
        for parent, tabs in expected.items():
            m_parent = re.search(rf"{parent}\s*=\s*\{{([\s\S]+?)\n    \}}", sub_block)
            self.assertIsNotNone(m_parent, f"Registry.subitems missing '{parent}'")
            p_body = m_parent.group(1)
            for tab in tabs:
                self.assertIn(f'id = "{tab}"', p_body)

        # Tree toggle ephemeral keys and arrow glyphs (dynamic per cat.id: bar, dock, hyprland)
        self.assertIn('"ephemeral:settings.tree." .. cat.id', self.init_src)
        self.assertIn("▾", self.init_src)
        self.assertIn("▸", self.init_src)

    def test_appearance_enxugamento_compact_layout(self):
        """Appearance page uses C.accordion, C.icon_button, C.inline_row and circular swatches."""
        self.assertTrue(self.appearance_src.startswith("--!strict"))
        self.assertIn("C.icon_button(", self.appearance_src)
        self.assertIn("C.inline_row(", self.appearance_src)
        self.assertIn("C.accordion(", self.appearance_src)

        # Top action buttons must be icon_button
        self.assertIn('"btn_appearance_toggle_dark"', self.appearance_src)
        self.assertIn('"btn_appearance_reset_scale"', self.appearance_src)

        # Swatches must be 26x26 circles without adjacent text label in the accent chip
        self.assertIn("width = 26", self.appearance_src)
        self.assertIn("height = 26", self.appearance_src)
        self.assertIn('"chip_accent_"', self.appearance_src)

        # Accordion for palette source and inline active swatches strip
        self.assertIn('"appearance_palette_source"', self.appearance_src)
        self.assertIn('"appearance_swatches"', self.appearance_src)

    def test_dock_compact_layout(self):
        """Dock page uses compact 2-column layout for position and autohide mode without oversized buttons."""
        self.assertTrue(self.dock_src.startswith("--!strict"))
        self.assertIn('"chip_dock_position_"', self.dock_src)
        self.assertIn('"chip_dock_autohide_mode_"', self.dock_src)
        self.assertIn('"Inteligente"', self.dock_src)
        self.assertIn('"Sempre"', self.dock_src)
        self.assertIn('"toggle_dock_enabled"', self.dock_src)
        self.assertIn('"toggle_dock_autohide"', self.dock_src)


if __name__ == "__main__":
    unittest.main()
