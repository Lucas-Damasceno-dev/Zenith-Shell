#!/usr/bin/env python3
"""Paridade Quickshell -> Zenith: seletor de wallpaper (WallpaperPopup.qml)."""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CFG = os.path.join(ROOT, "config", "zenith")


def read(rel):
    with open(os.path.join(CFG, rel), encoding="utf-8") as f:
        return f.read()


def main():
    src = read("overlays/Wallpaper.luau")
    page = read("settings/pages/wallpaper.luau")
    reg = read("settings/registry.luau")

    assert src.startswith("--!strict"), "Wallpaper.luau deve ser --!strict"
    assert "Overlay.window(" in src and "Overlay.register(" in src, "overlay via core/overlay com prévia registrada"
    # Mesmo script da Quickshell (random-wallpaper.sh), sempre por argv, nunca sh -c
    assert "random-wallpaper.sh" in page or "random-wallpaper.sh" in src
    for flag in ("--file", "--next", "--prev", "--restore", "--toggle-fav", "--gen-thumbs"):
        assert f'"{flag}"' in src, f"ação {flag} do script"
    assert not re.search(r'"-c",\s*[^"]*\.\.', src), "sem concatenação em bash -c"
    # Amostras só na prévia
    assert "if is_preview then SAMPLE_WALLPAPERS" in src, "SAMPLE_WALLPAPERS só em Overlay.is_preview()"
    assert "Zenith.Image(" in src, "grade de miniaturas"
    # Página registrada na navegação
    assert 'id = "wallpaper"' in reg and 'module = "settings/pages/wallpaper"' in reg
    print("ALL QUICKSHELL WALLPAPER PARITY TESTS PASSED (Exit Code 0)")


if __name__ == "__main__":
    main()
