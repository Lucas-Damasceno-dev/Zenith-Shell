#!/usr/bin/env python3
"""Paridade Quickshell -> Zenith: CheatSheet (atalhos do Hyprland) e WorkspaceSwitcher."""
import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
OVL = os.path.join(ROOT, "config", "zenith", "overlays")


def read(name):
    with open(os.path.join(OVL, name), encoding="utf-8") as f:
        return f.read()


def test_cheatsheet():
    src = read("CheatSheet.luau")
    assert src.startswith("--!strict")
    assert "Overlay.window(" in src and "Overlay.register(" in src
    # Fonte real: hyprctl -j binds por argv
    assert re.search(r'Zenith\.spawn\("hyprctl",\s*\{\s*"-j",\s*"binds"\s*\}', src), "atalhos de hyprctl -j binds"
    assert "parse_hyprctl_binds" in src
    # Amostra só na prévia: fora dela, sem binds -> lista vazia (estado de carregamento)
    block = src[src.index('if active_cat == "hyprland" then'):]
    block = block[: block.index("STATIC_SHEETS[active_cat]")]
    assert "if is_preview then" in block and "raw_entries = {}" in block, "sem fallback de amostra fora da prévia"
    assert "KeycapBadge" in src, "keycaps no estilo da Quickshell"


def test_workspace_switcher():
    src = read("WorkspaceSwitcher.luau")
    assert src.startswith("--!strict")
    assert 'Overlay.register("WorkspaceSwitcher"' in src
    assert 'Common.service("Workspaces")' in src and 'Common.service("Clients")' in src
    assert 'Zenith.dispatch("workspace"' in src, "clique foca o workspace"
    assert "(if is_preview then SAMPLE_WORKSPACES else {})" in src, "amostras só na prévia"
    assert "(if is_preview then SAMPLE_CLIENTS else {})" in src
    keys = src[src.index('Keys.on("workspaceswitcher"'):]
    keys = keys[: keys.index("local count")]
    assert "SAMPLE_WORKSPACES" not in keys, "teclado não navega por workspaces de amostra"


if __name__ == "__main__":
    test_cheatsheet()
    test_workspace_switcher()
    print("ALL QUICKSHELL CHEATSHEET PARITY TESTS PASSED (Exit Code 0)")
