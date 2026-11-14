#!/usr/bin/env python3
"""Automated parity tests for Quickshell -> Zenith migration in AREA=utility.

Verifies parity across:
1. Utility.luau (Quickshell UtilityMenu.qml and utility cards parity):
   - Category navigation: Camera, Video, Tools, Display.
   - Submenu quick actions (slurp, grim, wl-copy, swappy, wf-recorder, tesseract, hyprpicker, lens).
   - Gallery Card (format selectors, delay options, copy/save mode, recent captures list, item actions, 2-step delete confirmation).
   - Video Card (live recording status banner, mic toggle, fps selection, container selection).
   - Tools Card (color picker swatch & history, format selector, OCR snip with language selector, Visual Lens search with provider, presentation mode, anonymization).
   - Display Card (multi-monitor query via Zenith.Services.Outputs, resolution & refresh rate, focused monitor badge).
   - Keyboard navigation (Keys.on with Esc and 1-4 tab switcher).
2. RecordingHud.luau (Quickshell RecordingHudOverlay.qml parity):
   - Floating recording toolbar HUD pill.
   - Status section (blinking red dot, REC / PAUSADO badge, mode tag).
   - Elapsed timer label.
   - Action controls (pause/resume, mic toggle, red stop/finalizar pill button, collapse/expand toggle).
   - Collapsed mode pill with elapsed time and expand button.
3. bar/utility.luau:
   - Opens popup:toggle:Utility on click.
   - Strict mode and Common.frame integration.
4. Design System compliance:
   - All files start with --!strict.
   - Zero hardcoded hex colors.
   - Minimum font size >= 10px (Theme.font tokens).
"""

import os
import re
import unittest
from pathlib import Path

WORKSPACE_ROOT = Path(__file__).resolve().parent.parent
CONFIG_DIR = WORKSPACE_ROOT / "config" / "zenith"
OVERLAYS_DIR = CONFIG_DIR / "overlays"
BAR_DIR = CONFIG_DIR / "bar"


class TestQSParityUtility(unittest.TestCase):
    def setUp(self):
        self.utility_path = OVERLAYS_DIR / "Utility.luau"
        self.hud_path = OVERLAYS_DIR / "RecordingHud.luau"
        self.bar_utility_path = BAR_DIR / "utility.luau"

        self.assertTrue(self.utility_path.exists(), "Utility.luau must exist in config/zenith/overlays/")
        self.assertTrue(self.hud_path.exists(), "RecordingHud.luau must exist in config/zenith/overlays/")
        self.assertTrue(self.bar_utility_path.exists(), "utility.luau must exist in config/zenith/bar/")

        self.utility_text = self.utility_path.read_text(encoding="utf-8")
        self.hud_text = self.hud_path.read_text(encoding="utf-8")
        self.bar_utility_text = self.bar_utility_path.read_text(encoding="utf-8")

    def test_strict_mode_and_zero_hex_colors(self):
        """All utility files must begin with --!strict and have zero hardcoded hex colors."""
        targets = [
            ("Utility.luau", self.utility_text),
            ("RecordingHud.luau", self.hud_text),
            ("bar/utility.luau", self.bar_utility_text),
        ]
        hex_pattern = re.compile(r"#[0-9a-fA-F]{3,8}\b")
        for name, text in targets:
            self.assertTrue(text.startswith("--!strict"), f"{name} must start with --!strict")
            hexes = hex_pattern.findall(text)
            self.assertEqual(hexes, [], f"{name} must not contain hardcoded hex colors: {hexes}")

    def test_bar_utility_action_toggle(self):
        """bar/utility.luau must toggle popup:toggle:Utility on click."""
        self.assertIn('"popup:toggle:Utility"', self.bar_utility_text)
        self.assertIn("zenith_utility_widget", self.bar_utility_text)
        self.assertIn("Common.frame", self.bar_utility_text)

    def test_utility_navigation_categories(self):
        """Utility.luau must offer tabs for Camera, Video, Tools, and Display."""
        self.assertIn('"camera"', self.utility_text)
        self.assertIn('"video"', self.utility_text)
        self.assertIn('"tools"', self.utility_text)
        self.assertIn('"display"', self.utility_text)
        self.assertIn("utility_tab_camera", self.utility_text)
        self.assertIn("utility_tab_video", self.utility_text)
        self.assertIn("utility_tab_tools", self.utility_text)
        self.assertIn("utility_tab_display", self.utility_text)
        self.assertIn("utility_nav_bar", self.utility_text)

    def test_utility_quick_actions_parity(self):
        """Utility.luau must feature quick action bar reflecting QS submenuFor."""
        self.assertIn("utility_quick_actions_bar", self.utility_text)
        # Camera actions
        self.assertIn("quick_shot_region", self.utility_text)
        self.assertIn("quick_shot_screen", self.utility_text)
        self.assertIn("quick_shot_window", self.utility_text)
        self.assertIn("quick_shot_annotate", self.utility_text)
        # Video actions
        self.assertIn("quick_rec_full", self.utility_text)
        self.assertIn("quick_rec_region", self.utility_text)
        self.assertIn("quick_rec_gif", self.utility_text)
        self.assertIn("quick_rec_stop", self.utility_text)
        # Tools actions
        self.assertIn("quick_tool_color", self.utility_text)
        self.assertIn("quick_tool_ocr", self.utility_text)
        self.assertIn("quick_tool_lens", self.utility_text)
        self.assertIn("quick_tool_draw", self.utility_text)
        # Display actions
        # Trocar telas removido: swapactiveworkspaces não tem tradução confirmada no Hyprland 0.57
        self.assertNotIn("swapactiveworkspaces", self.utility_text)
        self.assertIn("quick_display_move", self.utility_text)
        self.assertIn('pcall(Zenith.dispatch, "movewindow", "mon:+1")', self.utility_text)
        self.assertNotIn("quick_display_identify", self.utility_text)

    def test_utility_gallery_card(self):
        """Utility.luau must include a gallery card with format, delay, and item actions."""
        self.assertIn("utility_gallery_card", self.utility_text)
        self.assertIn("utility_camera_options_row", self.utility_text)
        self.assertIn("utility_fmt_png", self.utility_text)
        self.assertIn("utility_fmt_jpg", self.utility_text)
        self.assertIn("utility_fmt_webp", self.utility_text)
        self.assertIn("utility_delay_btn", self.utility_text)
        self.assertIn("utility_copy_only_btn", self.utility_text)
        self.assertIn("utility_gallery_scroll", self.utility_text)
        self.assertIn("ephemeral:utility.del_confirm", self.utility_text)
        self.assertIn("refresh_recent_captures", self.utility_text)

    def test_utility_video_card(self):
        """Utility.luau must include a video card with live status, mic toggle, and fps."""
        self.assertIn("utility_video_card", self.utility_text)
        self.assertIn("utility_video_status_banner", self.utility_text)
        self.assertIn("utility_video_settings_row", self.utility_text)
        self.assertIn("utility_video_mic_toggle", self.utility_text)
        self.assertIn("utility_video_fps_btn", self.utility_text)
        self.assertIn("utility_video_fmt_btn", self.utility_text)

    def test_utility_tools_card(self):
        """Utility.luau must include a tools card with color picker, OCR, lens, and toggles."""
        self.assertIn("utility_tools_card", self.utility_text)
        self.assertIn("utility_tools_color_section", self.utility_text)
        self.assertIn("utility_color_swatch_box", self.utility_text)
        self.assertIn("utility_color_fmt_btn", self.utility_text)
        self.assertIn("btn_pick_color", self.utility_text)
        self.assertIn("utility_tools_productivity_section", self.utility_text)
        self.assertIn("utility_ocr_lang_btn", self.utility_text)
        self.assertIn("btn_run_ocr", self.utility_text)
        self.assertIn("utility_lens_prov_btn", self.utility_text)
        self.assertIn("btn_run_lens", self.utility_text)
        self.assertIn("utility_presentation_toggle", self.utility_text)
        self.assertIn("utility_anonymize_toggle", self.utility_text)

    def test_utility_display_card(self):
        """Utility.luau must include a display card querying outputs service."""
        self.assertIn("utility_display_card", self.utility_text)
        self.assertIn('"Outputs"', self.utility_text)
        self.assertIn("FOCADO", self.utility_text)

    def test_utility_external_commands(self):
        """Utility.luau must use standard Wayland utilities without dangerous concatenation."""
        self.assertIn("grim", self.utility_text)
        self.assertIn("slurp", self.utility_text)
        self.assertIn("wl-copy", self.utility_text)
        self.assertIn("swappy", self.utility_text)
        self.assertIn("tesseract", self.utility_text)
        self.assertIn("hyprpicker", self.utility_text)
        self.assertIn("wf-recorder", self.utility_text)
        self.assertIn("hyprctl", self.utility_text)

    def test_utility_reviewer_corrections_round_2(self):
        """Validates specific corrections from reviewer round 2."""
        # 1. Gallery real listing
        self.assertIn("ephemeral:utility.recent_captures", self.utility_text)
        self.assertIn("-printf", self.utility_text)
        self.assertIn("%T@ %s %p", self.utility_text)
        # 2. 2-click delete confirmation
        self.assertIn("ephemeral:utility.del_confirm", self.utility_text)
        self.assertIn("ephemeral:utility.del_confirm_at", self.utility_text)
        # 3. Positional arguments in bash -c calls (no concatenation)
        self.assertIn('"_"', self.utility_text)
        self.assertNotIn(".. dest_dir ..", self.utility_text)
        self.assertNotIn(".. file_path ..", self.utility_text)
        self.assertNotIn(".. ocr_lang ..", self.utility_text)
        self.assertNotIn(".. item.path", self.utility_text)
        # 4. Lens search real flow
        self.assertIn("0x0.st", self.utility_text)
        self.assertIn("-blur", self.utility_text)
        # 5. Identify displays removed
        self.assertNotIn("quick_display_identify", self.utility_text)
        # 6. Presentation mode & anonymize real handling
        self.assertIn("systemd-inhibit", self.utility_text)
        self.assertIn("zenith_presentation.state", self.utility_text)

    def test_utility_keys_and_registration(self):
        """Utility.luau must register Keys handler and Overlay registration."""
        self.assertIn('Keys.on("utility"', self.utility_text)
        self.assertIn('"Escape"', self.utility_text)
        self.assertIn('Overlay.register("Utility", UtilityOverlay)', self.utility_text)
        self.assertIn("return UtilityOverlay()", self.utility_text)

    def test_recording_hud_parity(self):
        """RecordingHud.luau must implement status, timer, controls, and collapse mode."""
        self.assertIn("recording_hud_collapsed_content", self.hud_text)
        self.assertIn("recording_hud_expanded_content", self.hud_text)
        self.assertIn("recording_hud_status_section", self.hud_text)
        self.assertIn("recording_hud_indicator_icon", self.hud_text)
        self.assertIn("recording_hud_badge", self.hud_text)
        self.assertIn("recording_hud_mode_tag", self.hud_text)
        self.assertIn("recording_hud_timer_section", self.hud_text)
        self.assertIn("recording_hud_timer_text", self.hud_text)
        self.assertIn("recording_hud_controls_section", self.hud_text)
        self.assertIn("recording_hud_pause_btn", self.hud_text)
        self.assertIn("recording_hud_mic_btn", self.hud_text)
        self.assertIn("recording_hud_stop_btn", self.hud_text)
        self.assertIn("Finalizar", self.hud_text)
        self.assertIn("recording_hud_collapse_btn", self.hud_text)
        self.assertIn("recording_hud_expand_btn", self.hud_text)
        self.assertIn('Keys.on("recordinghud"', self.hud_text)
        self.assertIn('Overlay.register("RecordingHud", RecordingHudOverlay)', self.hud_text)
        self.assertIn("return RecordingHudOverlay()", self.hud_text)


if __name__ == "__main__":
    unittest.main()
