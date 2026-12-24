#!/usr/bin/env python3
"""Anti-regressão: elimina subprocessos residuais (python3/gio/hyprctl/udisksctl/wl-copy) nos overlays.

Garante:
1. Nenhum `.luau` em `config/zenith/` chama `Zenith.spawn("python3"` ou `Zenith.exec("python3"`.
2. Nenhum `.luau` em `config/zenith/overlays/` chama `Zenith.spawn/exec` com `hyprctl`, `gio` ou `udisksctl`.
3. `Media.luau`, `CheatSheet.luau` e `Wallpaper.luau` não chamam `Zenith.spawn("wl-copy"` (usam `Zenith.action("copy:...")`).
4. `Media.luau` mantém o parser de letras sincronizadas `[mm:ss]` e não contém `EXTRACT_ALBUM_COLOR_PY` nem `FETCH_LYRICS_PY`.
5. `Dock.luau`, `Wallpaper.luau`, `Media.luau`, `CheatSheet.luau`, `WindowLayout.luau`, `USB.luau`, `DockMenu.luau` e `Calendar.luau` preservam os serviços nativos.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH = ROOT / "config" / "zenith"
OVERLAYS = ZENITH / "overlays"

PYTHON_SPAWN_RE = re.compile(r'Zenith\.(?:spawn|exec)\s*(?:\(|,)\s*["\']python3["\']')
OVERLAY_FORBIDDEN_RE = re.compile(r'Zenith\.(?:spawn|exec)\s*(?:\(|,)\s*["\'](hyprctl|gio|udisksctl)["\']')
BASH_SPAWN_RE = re.compile(r'Zenith\.(?:spawn|exec)\s*(?:\(|,)\s*["\']bash["\']')
WL_COPY_SPAWN_RE = re.compile(r'Zenith\.(?:spawn|exec)\s*(?:\(|,)\s*["\']wl-copy["\']')


class TestZeroSubprocessOverlays(unittest.TestCase):
    def test_no_python3_spawn_in_zenith_config(self):
        hits = []
        for f in sorted(ZENITH.rglob("*.luau")):
            for n, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
                if PYTHON_SPAWN_RE.search(line):
                    hits.append(f"{f.relative_to(ROOT)}:{n}: {line.strip()}")
        self.assertEqual(hits, [], "Zenith.spawn/exec('python3') encontrado:\n" + "\n".join(hits))

    def test_no_hyprctl_gio_or_udisksctl_spawn_in_overlays(self):
        hits = []
        for f in sorted(OVERLAYS.glob("*.luau")):
            for n, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
                if OVERLAY_FORBIDDEN_RE.search(line):
                    hits.append(f"{f.relative_to(ROOT)}:{n}: {line.strip()}")
        self.assertEqual(hits, [], "Zenith.spawn/exec('hyprctl'|'gio'|'udisksctl') em overlays:\n" + "\n".join(hits))

    def test_no_wl_copy_spawn_in_migrated_overlays(self):
        hits = []
        for name in ("Media.luau", "CheatSheet.luau", "Wallpaper.luau"):
            path = OVERLAYS / name
            text = path.read_text(encoding="utf-8")
            for n, line in enumerate(text.splitlines(), 1):
                if WL_COPY_SPAWN_RE.search(line):
                    hits.append(f"{path.relative_to(ROOT)}:{n}: {line.strip()}")
            self.assertIn('Zenith.action("copy:" ..', text, f"{name} deve usar Zenith.action('copy:' .. ...)")
        self.assertEqual(hits, [], "Zenith.spawn('wl-copy') residual:\n" + "\n".join(hits))

    def test_media_lyrics_parser_and_removed_python_scripts(self):
        media = (OVERLAYS / "Media.luau").read_text(encoding="utf-8")
        self.assertNotIn("EXTRACT_ALBUM_COLOR_PY", media)
        self.assertNotIn("FETCH_LYRICS_PY", media)
        self.assertIn("DominantColor", media)
        self.assertIn("https://lrclib.net/api/get", media)
        self.assertIn("syncedLyrics", media)
        self.assertIn("plainLyrics", media)
        self.assertIn("parse_lrclib_lyrics", media)
        self.assertIn(r"^%[(%d+):(%d+%.?%d*)%](.*)$", media)
        self.assertIn("OK_SYNCED", media)
        self.assertIn("OK_PLAIN", media)
        self.assertIn("ephemeral:media.lyrics_status", media)

    def test_native_services_preserved_in_migrated_overlays(self):
        dock = (OVERLAYS / "Dock.luau").read_text(encoding="utf-8")
        self.assertIn("TrashCount", dock)
        self.assertIn("RecentFiles", dock)

        wallpaper = (OVERLAYS / "Wallpaper.luau").read_text(encoding="utf-8")
        self.assertNotIn("PYTHON_CATALOG_FETCHER", wallpaper)
        self.assertIn("ScanWallpapers", wallpaper)

        cheatsheet = (OVERLAYS / "CheatSheet.luau").read_text(encoding="utf-8")
        self.assertIn("HyprKeybinds", cheatsheet)
        self.assertIn("Zenith.Services.HyprKeybinds", cheatsheet.splitlines()[3])

        winlayout = (OVERLAYS / "WindowLayout.luau").read_text(encoding="utf-8")
        self.assertIn('Common.service("Outputs")', winlayout)
        self.assertIn('Common.service("Monitors")', winlayout)

        usb = (OVERLAYS / "USB.luau").read_text(encoding="utf-8")
        self.assertNotIn("udisksctl", usb)
        self.assertIn("UsbMount", usb)
        self.assertIn("UsbUnmount", usb)
        self.assertIn("UsbPowerOff", usb)

        dock_menu = (OVERLAYS / "DockMenu.luau").read_text(encoding="utf-8")
        self.assertIsNone(re.search(r"\bgio\b", dock_menu))
        self.assertIn("EmptyTrash", dock_menu)

        calendar = (OVERLAYS / "Calendar.luau").read_text(encoding="utf-8")
        self.assertIsNone(BASH_SPAWN_RE.search(calendar))
        self.assertIn("CalendarEvents", calendar)


if __name__ == "__main__":
    unittest.main()
