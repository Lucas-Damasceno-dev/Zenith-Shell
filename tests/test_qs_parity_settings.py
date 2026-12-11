#!/usr/bin/env python3
"""Automated parity tests for Quickshell -> Zenith migration in AREA=settings.

Verifies parity across:
1. New dedicated widget settings pages in config/zenith/settings/pages/:
   - utility.luau (Hub de Utilidades / Utility Hub / AGY Hub)
   - pomodoro.luau (Timer Pomodoro / Foco & Produtividade)
   - kdeconnect.luau (Smartphone & KDE Connect / Mobile Integration)
   - privacy.luau (Indicador de Privacidade / Mic & Cam & Recording)
   - degraded.luau (Estado do Sistema & Alertas / Diagnóstico)
   - taskbar.luau (Barra de Tarefas Integrada / Open Windows)
   - overview.luau (Visão Geral / Overview & Exposé Button)
2. Strict Luau & Code Conventions:
   - All files start with --!strict.
   - None of the pages import settings/init (avoids circular dependency).
   - All pages use C.text_field / C.action_field instead of raw Zenith.TextInput.
   - Zero hardcoded hex color literals (uses Theme.* design system tokens).
   - Return callable factory function producing C.page root.
3. Expanded Overlay Controls in settings/pages/overlays.luau:
   - AiChat (overlays.aichat.model, overlays.aichat.width, overlays.aichat.height, popup:toggle:AiChat)
   - Translator (overlays.translator.target_lang, popup:toggle:Translator)
   - Utility Hub (overlays.utility.screenshots_dir, overlays.utility.format, popup:toggle:Utility)
   - Window Layout (popup:toggle:WindowLayout)
   - Phone / KDE Connect (popup:toggle:Phone)
   - Error Log (popup:toggle:ErrorLog)
   - Display Identifier (popup:toggle:DisplayIdentifier)
   - CheatSheet (popup:toggle:CheatSheet)
   - Workspace Switcher (popup:toggle:WorkspaceSwitcher)
4. Integration in weather.luau, window.luau, shortcuts.luau, and registry.luau:
   - weather.luau exposes bar.weather.click_action and popup:toggle:Weather
   - window.luau exposes C.overlay_preview("preview_window_layout", "WindowLayout")
   - shortcuts.luau exposes popup:toggle:CheatSheet
   - registry.luau registers EXTRA_PREFIXES and EXTRA_KEYWORDS for newly mapped widgets.
"""

import os
import re
import unittest
from pathlib import Path

WORKSPACE_ROOT = Path(__file__).resolve().parent.parent
CONFIG_DIR = WORKSPACE_ROOT / "config" / "zenith"
PAGES_DIR = CONFIG_DIR / "settings" / "pages"
REGISTRY_FILE = CONFIG_DIR / "settings" / "registry.luau"

NEW_PAGES = [
    "utility.luau",
    "pomodoro.luau",
    "kdeconnect.luau",
    "privacy.luau",
    "degraded.luau",
    "taskbar.luau",
    "overview.luau",
]


class TestQSParitySettings(unittest.TestCase):
    def test_new_settings_pages_exist(self):
        """All 7 new dedicated widget settings pages must exist."""
        for filename in NEW_PAGES:
            path = PAGES_DIR / filename
            self.assertTrue(path.exists(), f"Settings page {filename} must exist in {PAGES_DIR}")

    def test_strict_mode_and_conventions(self):
        """All pages must start with --!strict and follow modular settings conventions."""
        hex_pattern = re.compile(r'#[0-9a-fA-F]{6}')
        for filename in os.listdir(PAGES_DIR):
            if filename.endswith(".luau"):
                path = PAGES_DIR / filename
                content = path.read_text(encoding="utf-8")
                self.assertTrue(
                    content.startswith("--!strict"),
                    f"{filename} must start with --!strict",
                )
                self.assertNotIn(
                    'Zenith.import("settings/init")',
                    content,
                    f"{filename} must not import settings/init",
                )
                self.assertNotIn(
                    "Zenith.TextInput(",
                    content,
                    f"{filename} must use C.text_field or C.action_field, not raw Zenith.TextInput",
                )
                self.assertFalse(
                    hex_pattern.search(content),
                    f"Hardcoded hex color found in {filename}",
                )

    def test_utility_page_contents(self):
        """Utility settings page must cover screenshots, recording, tools, OCR and Lens."""
        content = (PAGES_DIR / "utility.luau").read_text(encoding="utf-8")
        self.assertIn('C.preview("utility_showcase_banner", "utility")', content)
        self.assertIn('C.enable_card("utility"', content)
        self.assertIn('"overlays.utility.screenshots_dir"', content)
        self.assertIn('"overlays.utility.format"', content)
        self.assertIn('"overlays.utility.delay_s"', content)
        self.assertIn('"overlays.utility.copy_only"', content)
        self.assertIn('"overlays.utility.records_dir"', content)
        self.assertIn('"overlays.utility.video_container"', content)
        self.assertIn('"bar.recorder.fps"', content)
        self.assertIn('"overlays.utility.color_format"', content)
        self.assertIn('"overlays.utility.ocr_lang"', content)
        self.assertIn('"overlays.utility.lens_provider"', content)
        self.assertIn('C.overlay_preview("preview_utility", "Utility")', content)
        self.assertIn('"popup:toggle:RecordingHud"', content)

    def test_pomodoro_page_contents(self):
        """Pomodoro settings page must cover idle behavior, focus/break durations and controls."""
        content = (PAGES_DIR / "pomodoro.luau").read_text(encoding="utf-8")
        self.assertIn('C.preview("pomodoro_showcase_banner", "pomodoro")', content)
        self.assertIn('C.enable_card("pomodoro"', content)
        self.assertIn('"bar.pomodoro.hide_when_idle"', content)
        self.assertIn('"services.pomodoro.work_duration_min"', content)
        self.assertIn('"services.pomodoro.break_duration_min"', content)
        self.assertIn('"services.pomodoro.running"', content)
        self.assertIn('"services.pomodoro.remaining"', content)
        self.assertIn('C.overlay_preview("preview_calendar_pomodoro", "Calendar")', content)

    def test_kdeconnect_page_contents(self):
        """KDE Connect settings page must cover disconnect hiding and remote actions."""
        content = (PAGES_DIR / "kdeconnect.luau").read_text(encoding="utf-8")
        self.assertIn('C.preview("kdeconnect_showcase_banner", "kdeconnect")', content)
        self.assertIn('C.enable_card("kdeconnect"', content)
        self.assertIn('"bar.kdeconnect.hide_when_disconnected"', content)
        self.assertIn('C.overlay_preview("preview_phone", "Phone")', content)
        self.assertIn('"--ring"', content)
        self.assertIn('"--ping"', content)
        self.assertIn('"--refresh"', content)

    def test_privacy_page_contents(self):
        """Privacy settings page must cover always_show and audio mixer shortcut."""
        content = (PAGES_DIR / "privacy.luau").read_text(encoding="utf-8")
        self.assertIn('C.preview("privacy_showcase_banner", "privacy")', content)
        self.assertIn('C.enable_card("privacy"', content)
        self.assertIn('"bar.privacy.always_show"', content)
        self.assertIn('C.overlay_preview("preview_audio_privacy", "Audio")', content)

    def test_degraded_page_contents(self):
        """Degraded settings page must cover always_show, force simulation, and errorlog shortcut."""
        content = (PAGES_DIR / "degraded.luau").read_text(encoding="utf-8")
        self.assertIn('C.preview("degraded_showcase_banner", "degraded")', content)
        self.assertIn('C.enable_card("degraded"', content)
        self.assertIn('"bar.degraded.always_show"', content)
        self.assertIn('"system.degraded"', content)
        self.assertIn('C.overlay_preview("preview_errorlog", "ErrorLog")', content)
        self.assertIn('"popup:toggle:SystemMonitor"', content)

    def test_taskbar_page_contents(self):
        """Taskbar settings page must cover max_items and expose shortcut."""
        content = (PAGES_DIR / "taskbar.luau").read_text(encoding="utf-8")
        self.assertIn('C.preview("taskbar_showcase_banner", "taskbar")', content)
        self.assertIn('C.enable_card("taskbar"', content)
        self.assertIn('"bar.taskbar.max_items"', content)
        self.assertIn('C.overlay_preview("preview_expose_taskbar", "Expose")', content)

    def test_overview_page_contents(self):
        """Overview settings page must cover show_label and expose/launcher shortcuts."""
        content = (PAGES_DIR / "overview.luau").read_text(encoding="utf-8")
        self.assertIn('C.preview("overview_showcase_banner", "overview")', content)
        self.assertIn('C.enable_card("overview"', content)
        self.assertIn('"bar.overview.show_label"', content)
        self.assertIn('C.overlay_preview("preview_expose_overview", "Expose")', content)
        self.assertIn('"popup:toggle:Launcher"', content)

    def test_overlays_page_expanded_parity(self):
        """Split overlay pages (panels.luau / tools.luau) must expose controls for parity overlays."""
        panels_content = (PAGES_DIR / "panels.luau").read_text(encoding="utf-8")
        tools_content = (PAGES_DIR / "tools.luau").read_text(encoding="utf-8")
        content = panels_content + "\n" + tools_content
        self.assertIn('"overlays.aichat.model"', content)
        self.assertIn('"overlays.aichat.width"', content)
        self.assertIn('"overlays.aichat.height"', content)
        self.assertIn('"popup:toggle:AiChat"', content)
        self.assertIn('"overlays.translator.target_lang"', content)
        self.assertIn('"popup:toggle:Translator"', content)
        self.assertIn('"overlays.utility.screenshots_dir"', content)
        self.assertIn('"overlays.utility.format"', content)
        self.assertIn('"popup:toggle:Utility"', content)
        self.assertIn('"popup:toggle:WindowLayout"', content)
        self.assertIn('"popup:toggle:Phone"', content)
        self.assertIn('"popup:toggle:ErrorLog"', content)
        self.assertIn('"popup:toggle:DisplayIdentifier"', content)
        self.assertIn('"popup:toggle:CheatSheet"', content)
        self.assertIn('"popup:toggle:WorkspaceSwitcher"', content)

    def test_weather_and_window_parity(self):
        """weather.luau and window.luau must expose click action and layout shortcuts."""
        weather_content = (PAGES_DIR / "weather.luau").read_text(encoding="utf-8")
        self.assertIn('"bar.weather.click_action"', weather_content)
        self.assertIn('"popup:toggle:Weather"', weather_content)

        window_content = (PAGES_DIR / "window.luau").read_text(encoding="utf-8")
        self.assertIn('C.overlay_preview("preview_window_layout", "WindowLayout")', window_content)

        shortcuts_content = (PAGES_DIR / "shortcuts.luau").read_text(encoding="utf-8")
        self.assertIn('"popup:toggle:CheatSheet"', shortcuts_content)

    def test_registry_extra_prefixes_and_keywords(self):
        """registry.luau must define prefixes and keywords for the new widgets."""
        reg_content = REGISTRY_FILE.read_text(encoding="utf-8")
        for key in ["utility", "pomodoro", "kdeconnect", "degraded", "taskbar", "overview"]:
            self.assertIn(f"{key} =", reg_content, f"registry.luau must declare extra prefixes for {key}")

        for kw in ["pomodoro", "utilitarios", "privacidade", "celular", "degraded", "tarefas", "visao geral"]:
            self.assertIn(kw, reg_content, f"registry.luau must declare extra keyword '{kw}'")


if __name__ == "__main__":
    unittest.main()
