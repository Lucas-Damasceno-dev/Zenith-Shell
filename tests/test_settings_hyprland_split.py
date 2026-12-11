#!/usr/bin/env python3
"""Anti-regression tests for the modular split of config/zenith/settings/pages/hyprland.luau."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PAGES_DIR = ROOT / "config" / "zenith" / "settings" / "pages"
HYPR_ORCH = PAGES_DIR / "hyprland.luau"
HYPR_DIR = PAGES_DIR / "hyprland"

EXPECTED_TABS = ("geral", "decoracao", "animacoes", "entrada", "regras", "overrides")
EXPECTED_SUBMODULES = ("shared", *EXPECTED_TABS)

EXPECTED_CONTROL_IDS = (
    "settings_page_hyprland",
    "hypr_nixos_persistence_banner",
    "btn_copy_dofile_snippet",
    "hypr_compositor_readonly_banner",
    # geral
    "stepper_hypr_gaps_in",
    "stepper_hypr_gaps_out",
    "stepper_hypr_border_size",
    "toggle_hypr_resize_on_border",
    "hypr_acc_geral_advanced",
    "toggle_hypr_allow_tearing",
    "chip_hypr_layout_",
    "toggle_hypr_dwindle_pseudotile",
    "toggle_hypr_dwindle_preserve_split",
    "chip_hypr_master_orient_",
    "stepper_hypr_master_mfact",
    # decoracao
    "stepper_hypr_rounding",
    "stepper_hypr_active_opacity",
    "stepper_hypr_inactive_opacity",
    "stepper_hypr_dim_strength",
    "toggle_hypr_dim_inactive",
    "toggle_hypr_blur_enabled",
    "stepper_hypr_blur_size",
    "stepper_hypr_blur_passes",
    "stepper_hypr_blur_vibrancy",
    "hypr_acc_blur_advanced",
    "toggle_hypr_blur_xray",
    "toggle_hypr_blur_new_opt",
    "toggle_hypr_shadow_enabled",
    "stepper_hypr_shadow_range",
    "stepper_hypr_shadow_power",
    # animacoes
    "hypr_preset_",
    "toggle_hypr_animations_enabled",
    "toggle_hypr_misc_vfr",
    "stepper_hypr_anim_speed",
    "chip_hypr_bezier_",
    "chip_hypr_vrr_",
    "hypr_acc_misc_dpms",
    "toggle_hypr_disable_logo",
    "toggle_hypr_disable_splash",
    "toggle_hypr_mouse_dpms",
    "toggle_hypr_key_dpms",
    "toggle_hypr_focus_activate",
    # entrada
    "field_hypr_kb_layout",
    "field_hypr_kb_variant",
    "stepper_hypr_repeat_rate",
    "stepper_hypr_repeat_delay",
    "toggle_hypr_numlock_default",
    "chip_hypr_follow_mouse_",
    "stepper_hypr_sensitivity",
    "chip_hypr_accel_profile_",
    "toggle_hypr_natural_scroll",
    "toggle_hypr_tap_to_click",
    "toggle_hypr_disable_typing",
    "stepper_hypr_scroll_factor",
    "toggle_hypr_workspace_swipe",
    "stepper_hypr_swipe_fingers",
    "stepper_hypr_swipe_distance",
    "stepper_hypr_cursor_inactive",
    "toggle_hypr_no_hardware_cursors",
    # regras
    "hypr_acc_xwayland_debug",
    "toggle_hypr_xwayland_zero_scaling",
    "toggle_hypr_debug_disable_logs",
    "btn_open_cheatsheet",
    "hypr_client_row_",
    # overrides
    "toggle_hypr_auto_save",
    "btn_hypr_save_now",
    "btn_hypr_apply_all",
    "btn_hypr_sync_from",
    "btn_hypr_reload_comp",
    "btn_hypr_reset_defaults",
    "hypr_pending_",
    "btn_reset_key_",
    "hypr_monitor_",
)


class TestSettingsHyprlandSplit(unittest.TestCase):
    def test_orchestrator_is_lean_and_strict(self) -> None:
        self.assertTrue(HYPR_ORCH.is_file(), "Missing settings/pages/hyprland.luau")
        src = HYPR_ORCH.read_text(encoding="utf-8")
        lines = src.splitlines()
        self.assertTrue(src.startswith("--!strict"), "hyprland.luau must start with --!strict")
        self.assertLess(len(lines), 220, f"hyprland.luau must have < 220 lines, got {len(lines)}")
        self.assertLess(len(lines), 180, f"hyprland.luau should stay < 180 lines, got {len(lines)}")
        self.assertIn('C.page(\n        "settings_page_hyprland"', src)

    def test_submodules_exist_with_strict_and_all_tabs_wired(self) -> None:
        self.assertTrue(HYPR_DIR.is_dir(), "Missing settings/pages/hyprland/ directory")
        orch_src = HYPR_ORCH.read_text(encoding="utf-8")

        self.assertIn('Zenith.import("settings/pages/hyprland/shared")', orch_src)
        for mod in EXPECTED_SUBMODULES:
            path = HYPR_DIR / f"{mod}.luau"
            self.assertTrue(path.is_file(), f"Missing submodule {path}")
            src = path.read_text(encoding="utf-8")
            self.assertTrue(src.startswith("--!strict"), f"{path.name} must start with --!strict")
            self.assertNotIn('Zenith.import("settings/init")', src)
            self.assertNotIn("Zenith.TextInput(", src)

        for tab in EXPECTED_TABS:
            self.assertIn(f"{tab} =", orch_src, f"Missing tab builder '{tab}' in orchestrator TAB_BUILDERS")
            self.assertIn(
                f'Zenith.import("settings/pages/hyprland/{tab}")',
                orch_src,
                f"Orchestrator must import settings/pages/hyprland/{tab}",
            )

    def test_pages_dir_top_level_count_unchanged(self) -> None:
        top_pages = sorted(p.stem for p in PAGES_DIR.glob("*.luau"))
        self.assertEqual(len(top_pages), 45, f"Expected 45 top-level pages (39 base + home + 5 split overlay pages), got {len(top_pages)}: {top_pages}")

    def test_all_controls_and_keys_preserved_without_cross_file_duplication(self) -> None:
        sources = [HYPR_ORCH.read_text(encoding="utf-8")]
        for mod in EXPECTED_SUBMODULES:
            sources.append((HYPR_DIR / f"{mod}.luau").read_text(encoding="utf-8"))
        combined = "\n".join(sources)

        for cid in EXPECTED_CONTROL_IDS:
            self.assertIn(f'"{cid}"', combined, f"Control ID '{cid}' lost during modularization")

        # Duplicate inline tab bar removed (navigation uses Registry.subitems.hyprland in sidebar tree)
        self.assertNotIn('"hyprland_tab_bar"', HYPR_ORCH.read_text(encoding="utf-8"))

        # Edge check: stepper_hypr_anim_speed contract preserved in animacoes.luau
        anim_src = (HYPR_DIR / "animacoes.luau").read_text(encoding="utf-8")
        self.assertRegex(
            anim_src,
            r'hypr_stepper\(\s*"stepper_hypr_anim_speed"\s*,\s*"hyprland\.animations\.speed"\s*,'
            r'\s*"[^"]+"\s*,\s*"[^"]+"\s*,\s*1\.0\s*,\s*0\.2\s*,\s*3\.0\s*,\s*0\.1\s*,\s*\{([^}]+)\}',
        )

        # Static control IDs across all tab modules must have zero duplicates
        static_ids: list[str] = []
        id_pat = re.compile(
            r'(?:hypr_stepper|hypr_toggle|C\.text_field|C\.button|C\.confirm_button|C\.accordion)\(\s*"([^"]+)"'
        )
        for tab in EXPECTED_TABS:
            src = (HYPR_DIR / f"{tab}.luau").read_text(encoding="utf-8")
            static_ids.extend(id_pat.findall(src))
        self.assertEqual(len(static_ids), len(set(static_ids)), f"Duplicate static IDs found: {static_ids}")


if __name__ == "__main__":
    unittest.main()
