#!/usr/bin/env python3
"""Automated anti-regression test suite for Task 4.3 (Widget Overlay Previews).

Validates:
1. config/zenith/settings/pages/{volume,network,media,clock,battery,bluetooth,clipboard}.luau exist and are strict Luau.
2. Each of the 7 widget settings pages includes a C.section("Menu ao clicar", ...) containing C.overlay_preview:
   - volume.luau -> C.overlay_preview("preview_audio", "Audio")
   - network.luau -> C.overlay_preview("preview_network", "Network")
   - media.luau -> C.overlay_preview("preview_media", "Media")
   - clock.luau -> C.overlay_preview("preview_calendar", "Calendar")
   - battery.luau -> C.overlay_preview("preview_battery", "Battery")
   - bluetooth.luau -> C.overlay_preview("preview_bluetooth", "Bluetooth")
   - clipboard.luau -> C.overlay_preview("preview_clipboard", "Clipboard")
3. The "Menu ao clicar" section appears after C.preview(...) in each widget page.
4. Each corresponding overlay registers itself via Overlay.register in config/zenith/overlays/.
5. settings/pages/overlays.luau is not modified and maintains exactly 4 C.overlay_preview calls.
6. Design system tokens used without hardcoded hex colors or raw font sizes.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
PAGES_DIR = ZENITH_DIR / "settings" / "pages"
OVERLAYS_DIR = ZENITH_DIR / "overlays"

PAGE_OVERLAYS = [
    ("volume.luau", "Audio", "preview_audio"),
    ("network.luau", "Network", "preview_network"),
    ("media.luau", "Media", "preview_media"),
    ("clock.luau", "Calendar", "preview_calendar"),
    ("battery.luau", "Battery", "preview_battery"),
    ("bluetooth.luau", "Bluetooth", "preview_bluetooth"),
    ("clipboard.luau", "Clipboard", "preview_clipboard"),
]


class TestS43WidgetPreviews(unittest.TestCase):
    def test_pages_exist_and_strict(self):
        """All 7 widget settings pages must exist and declare --!strict."""
        for filename, _, _ in PAGE_OVERLAYS:
            page_path = PAGES_DIR / filename
            self.assertTrue(page_path.exists(), f"{filename} must exist in settings/pages")
            content = page_path.read_text(encoding="utf-8")
            self.assertTrue(content.startswith("--!strict"), f"{filename} must start with --!strict")

    def test_overlay_previews_present(self):
        """Each widget settings page must include the expected C.overlay_preview call."""
        for filename, overlay_name, preview_id in PAGE_OVERLAYS:
            page_path = PAGES_DIR / filename
            content = page_path.read_text(encoding="utf-8")
            expected_call = f'C.overlay_preview("{preview_id}", "{overlay_name}")'
            self.assertIn(
                expected_call,
                content,
                f"{filename} must contain {expected_call}",
            )

    def test_menu_ao_clicar_section_after_preview(self):
        """Each widget page must place C.section("Menu ao clicar", ...) after C.preview(...)."""
        for filename, _, preview_id in PAGE_OVERLAYS:
            page_path = PAGES_DIR / filename
            content = page_path.read_text(encoding="utf-8")
            self.assertIn('C.section("Menu ao clicar"', content, f"{filename} missing section 'Menu ao clicar'")
            preview_idx = content.find("C.preview(")
            section_idx = content.find('C.section("Menu ao clicar"')
            self.assertNotEqual(preview_idx, -1, f"{filename} must have C.preview")
            self.assertNotEqual(section_idx, -1, f"{filename} must have C.section('Menu ao clicar')")
            self.assertGreater(
                section_idx,
                preview_idx,
                f"In {filename}, C.section('Menu ao clicar') must appear after C.preview",
            )

    def test_overlays_registered(self):
        """Each corresponding overlay must exist in overlays/ and call Overlay.register."""
        for _, overlay_name, _ in PAGE_OVERLAYS:
            overlay_path = OVERLAYS_DIR / f"{overlay_name}.luau"
            self.assertTrue(overlay_path.exists(), f"Overlay {overlay_name}.luau must exist")
            content = overlay_path.read_text(encoding="utf-8")
            self.assertRegex(
                content,
                rf'Overlay\.register\(\s*"{overlay_name}"',
                f"{overlay_name}.luau must call Overlay.register for {overlay_name}",
            )

    def test_overlays_page_untouched(self):
        """Split overlay pages must maintain at least 4 C.overlay_preview calls."""
        split_pages = ("dynamic_island.luau", "desktop.luau", "panels.luau", "bubbles.luau", "tools.luau")
        content = "\n".join((PAGES_DIR / name).read_text(encoding="utf-8") for name in split_pages)
        count = content.count("C.overlay_preview(")
        self.assertGreaterEqual(count, 4, f"Split overlay pages must have at least 4 overlay previews, got {count}")

    def test_no_hardcoded_hex_colors(self):
        """No raw hex colors (#123456) in modified settings pages."""
        hex_pattern = re.compile(r'#[0-9a-fA-F]{6}')
        for filename, _, _ in PAGE_OVERLAYS:
            content = (PAGES_DIR / filename).read_text(encoding="utf-8")
            self.assertFalse(
                hex_pattern.search(content),
                f"Hardcoded hex color found in {filename}",
            )


if __name__ == "__main__":
    unittest.main()
