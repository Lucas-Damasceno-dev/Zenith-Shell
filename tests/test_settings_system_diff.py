#!/usr/bin/env python3
"""Deterministic anti-regression tests for default→current diff, domain filter, and system subtabs.

Validates:
1. Rust StorageEngine::get_default(&self, key: &str) + Zenith.Storage.get_default + unit test in storage.rs.
2. Luau type declaration in zenith.d.luau and safe Store.default_of(key) wrapper in core/store.luau.
3. Domain filter chips (ephemeral:settings.system_diff_domain) and prefix classification in system.luau.
4. Compact mono diff (<default> → <current>) via Store.default_of(k) with truncation and nil fallback.
5. Subtab filtering via ephemeral:settings.system_tab (all, session, profiles, overrides, services).
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
STORAGE_RS = ROOT / "crates" / "zenith-runtime" / "src" / "storage.rs"
ZENITH_D_LUAU = ROOT / "config" / "zenith" / "zenith.d.luau"
STORE_LUAU = ROOT / "config" / "zenith" / "core" / "store.luau"
SYSTEM_PAGE = ROOT / "config" / "zenith" / "settings" / "pages" / "system.luau"


class TestSettingsSystemDiff(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.storage_src = STORAGE_RS.read_text(encoding="utf-8")
        cls.defs_src = ZENITH_D_LUAU.read_text(encoding="utf-8")
        cls.store_src = STORE_LUAU.read_text(encoding="utf-8")
        cls.system_src = SYSTEM_PAGE.read_text(encoding="utf-8")

    def test_rust_storage_get_default_and_binding(self) -> None:
        self.assertIn("pub fn get_default(&self, key: &str) -> Option<JsonValue>", self.storage_src)
        m_fn = re.search(
            r"pub fn get_default\(&self, key: &str\) -> Option<JsonValue>\s*\{(.*?)\n    \}",
            self.storage_src,
            re.DOTALL,
        )
        self.assertIsNotNone(m_fn, "get_default implementation not found in storage.rs")
        fn_body = m_fn.group(1)
        self.assertIn("self.config_root", fn_body)
        self.assertIn("split_path", fn_body)
        self.assertIn("tree_get", fn_body)
        self.assertIn("Self::canonical_key", fn_body)

        self.assertIn('storage_table.set("get_default"', self.storage_src)
        self.assertIn("eng_def.get_default(&key)", self.storage_src)
        self.assertIn("Ok(LuaValue::Nil)", self.storage_src)

        m_test = re.search(
            r"#\[test\]\s*fn test_get_default_[^\n]+\n([\s\S]+?)\n    \}",
            self.storage_src,
        )
        self.assertIsNotNone(m_test, "Unit test for get_default missing in storage.rs")
        test_body = m_test.group(1)
        self.assertIn(".set(", test_body)
        self.assertIn(".get_default(", test_body)
        self.assertIn("S.get_default(", test_body)

    def test_zenith_d_luau_and_store_default_of(self) -> None:
        m_storage_decl = re.search(r"Storage:\s*\{([\s\S]+?)\n    \},", self.defs_src)
        self.assertIsNotNone(m_storage_decl, "Storage block not found in zenith.d.luau")
        self.assertIn("get_default: (key: string) -> any,", m_storage_decl.group(1))

        m_default_of = re.search(
            r"function Store\.default_of\(key: string\): any([\s\S]+?)\nend",
            self.store_src,
        )
        self.assertIsNotNone(m_default_of, "Store.default_of missing in core/store.luau")
        body = m_default_of.group(1)
        self.assertIn("s.get_default", body)
        self.assertIn("pcall(", body)
        self.assertIn("return nil", body)

    def test_domain_filter_chips_and_classification(self) -> None:
        self.assertIn('"ephemeral:settings.system_diff_domain"', self.system_src)
        self.assertIn('C.chips("chip_system_diff_domain_", "ephemeral:settings.system_diff_domain", "all"', self.system_src)

        expected_domains = [
            ("all", "Todos"),
            ("visual", "Visual"),
            ("barra", "Barra"),
            ("widgets", "Widgets"),
            ("hypr", "Hypr"),
            ("system", "Sistema"),
        ]
        for val, label in expected_domains:
            self.assertRegex(
                self.system_src,
                rf'value\s*=\s*"{val}"[^}}]*label\s*=\s*"{label}"',
                f"Missing domain chip ({val} -> {label})",
            )

        for root in ("appearance", "wallpaper", "overlays", "notifications"):
            self.assertIn(f'"{root}"', self.system_src)
        for pfx in (
            "bar.format_preset",
            "bar.geometry",
            "bar.position",
            "bar.layer",
            "bar.autoHide",
            "bar.autohide",
            "bar.opacity",
            "bar.styling_scope",
            "bar.exclusive_zone",
            "bar.monitor_mode",
            "bar.cluster_",
            "bar.border_",
            "bar.icon_tint",
            "bar.tooltips",
            "bar.trigger_height",
        ):
            self.assertIn(f'"{pfx}"', self.system_src, f"Missing barra classification prefix {pfx}")

        # Verify exact domain routing logic
        visual_roots = ("appearance", "wallpaper", "overlays", "notifications")
        bar_global_exact = (
            "bar.format_preset",
            "bar.geometry",
            "bar.position",
            "bar.layer",
            "bar.opacity",
            "bar.styling_scope",
            "bar.exclusive_zone",
            "bar.monitor_mode",
            "bar.icon_tint",
            "bar.tooltips",
            "bar.trigger_height",
        )
        bar_global_globs = ("bar.autoHide", "bar.autohide", "bar.cluster_", "bar.border_")

        def matches_prefix(k: str, p: str) -> bool:
            return k == p or k.startswith(p + ".")

        def classify(k: str) -> str:
            if any(matches_prefix(k, r) for r in visual_roots):
                return "visual"
            if any(matches_prefix(k, p) for p in bar_global_exact):
                return "barra"
            if any(k.startswith(p) for p in bar_global_globs):
                return "barra"
            if matches_prefix(k, "bar"):
                return "widgets"
            if matches_prefix(k, "hyprland"):
                return "hypr"
            return "system"

        cases = {
            "appearance.darkMode": "visual",
            "wallpaper.scheme_type": "visual",
            "overlays.osd.timeout_ms": "visual",
            "notifications.toasts": "visual",
            "bar.format_preset": "barra",
            "bar.geometry.height": "barra",
            "bar.position": "barra",
            "bar.layer": "barra",
            "bar.autoHide": "barra",
            "bar.autoHideDelayMs": "barra",
            "bar.autohide_mode": "barra",
            "bar.opacity": "barra",
            "bar.styling_scope.compact_mode": "barra",
            "bar.exclusive_zone": "barra",
            "bar.monitor_mode": "barra",
            "bar.cluster_left_visible": "barra",
            "bar.border_color_custom": "barra",
            "bar.icon_tint": "barra",
            "bar.tooltips": "barra",
            "bar.trigger_height": "barra",
            "bar.clock.show_seconds": "widgets",
            "bar.notifications.enabled": "widgets",
            "bar.custom_1.command": "widgets",
            "hyprland.general.gaps_in": "hypr",
            "dock.enabled": "system",
            "launcher.height": "system",
            "services.weatherCity": "system",
            "system.degraded": "system",
        }
        for k, expected in cases.items():
            self.assertEqual(classify(k), expected, f"Misclassified {k}")

        self.assertIn('"system_no_overrides_filtered"', self.system_src)

    def test_inline_diff_default_to_current(self) -> None:
        self.assertIn('Zenith.import("core/strings")', self.system_src)
        self.assertIn("Strings.truncate(", self.system_src)
        self.assertIn("local def_val = Store.default_of(k)", self.system_src)
        self.assertIn('" → "', self.system_src)
        self.assertIn("font_family = Theme.mono", self.system_src)
        self.assertTrue(
            '"—"' in self.system_src or '"(padrão)"' in self.system_src,
            "Must handle nil default value with '—' or '(padrão)'",
        )
        self.assertIn('"system_override_diff_" .. tostring(idx)', self.system_src)
        self.assertIn('"btn_system_reset_key_" .. tostring(idx)', self.system_src)

    def test_subtabs_support_ephemeral_system_tab(self) -> None:
        self.assertIn('Store.get("ephemeral:settings.system_tab", "all")', self.system_src)
        for tab_id in ("all", "session", "profiles", "overrides", "services"):
            self.assertIn(f'"{tab_id}"', self.system_src)
        # Duplicate inline tab bar removed (navigation uses Registry.subitems.system in sidebar tree)
        self.assertNotIn('"tab_btn_system_"', self.system_src)

        self.assertIn('show_session = tab == "all" or tab == "session"', self.system_src)
        self.assertIn('show_profiles = tab == "all" or tab == "profiles"', self.system_src)
        self.assertIn('show_overrides = tab == "all" or tab == "overrides"', self.system_src)
        self.assertIn('show_services = tab == "all" or tab == "services"', self.system_src)

        self.assertIn("if show_session then", self.system_src)
        self.assertIn("if show_profiles then", self.system_src)
        self.assertIn("if show_overrides then", self.system_src)
        self.assertIn("if show_services then", self.system_src)
        self.assertIn("if distro.is_nixos then", self.system_src)

    def test_system_page_strict_and_tokens(self) -> None:
        self.assertTrue(self.system_src.startswith("--!strict"))
        self.assertEqual(re.findall(r'["\']#[0-9a-fA-F]{3,8}["\']', self.system_src), [])
        self.assertEqual(re.findall(r"\bfont_size\s*=\s*\d+", self.system_src), [])
        self.assertEqual(re.findall(r"\bborder_radius\s*=\s*\d+", self.system_src), [])


if __name__ == "__main__":
    unittest.main()
