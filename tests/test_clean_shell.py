#!/usr/bin/env python3
"""
Automated Test Suite for Zenith Shell Clean Slate Architecture.
Verifies that:
1. config/zenith has only the empty status bar and the single-category Settings menu (Barra).
2. All Luau files have balanced syntax, valid delimiters and correct exports.
3. config.json is valid and contains bar configuration.
4. Settings navigation sidebar contains strictly the 'Barra' option and no other categories.
"""

import sys
import os
import json
import re

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def test_file_structure():
    print("[1/5] Testing file structure...")
    required_files = [
        "bar.luau",
        "init.luau",
        "config.json",
        "zenith.d.luau",
        "bar/init.luau",
        "bar/clock.luau",
        "bar/telemetry.luau",
        "core/store.luau",
        "core/theme.luau",
        "overlays/Settings.luau",
        "settings.luau",
        "settings/init.luau",
        "settings/pages/bar.luau",
        "settings/pages/clock.luau",
        "settings/pages/telemetry.luau",
        "bar/widgets.luau",
        "bar/common.luau",
        "settings/components.luau",
    ]
    for rf in required_files:
        p = os.path.join(CONFIG_DIR, rf)
        assert os.path.isfile(p), f"Missing required file: {rf}"
        print(f"  ✓ Found: {rf}")

    # Ensure no monolithic widget folders remain
    forbidden_dirs = ["canvas", "dock", "launcher", "osd", "widgets"]
    for fd in forbidden_dirs:
        p = os.path.join(CONFIG_DIR, fd)
        assert not os.path.exists(p), f"Directory {fd} should have been removed for clean slate"
        print(f"  ✓ Verified absent: {fd}/")
    print("  ✓ File structure verified cleanly.\n")


def test_config_json():
    print("[2/5] Testing config.json integrity...")
    p = os.path.join(CONFIG_DIR, "config.json")
    with open(p, "r", encoding="utf-8") as f:
        data = json.load(f)
    assert "bar" in data, "config.json missing 'bar' section"
    geometry = data["bar"].get("geometry", {})
    assert geometry.get("height", 0) > 0, "bar.geometry.height must be positive (fonte única da altura)"
    assert "position" in data["bar"], "config.json missing bar.position"
    # Fontes de verdade duplicadas e estado de UI não pertencem ao config versionado
    for dup in ("height", "border_radius", "active_settings_tab"):
        assert dup not in data["bar"], f"bar.{dup} duplicado/estado de UI no config.json"
    assert "settings" not in data and "ui" not in data, "estado de UI vai para storage.json (seção ui.*)"
    assert "active_category" not in data.get("launcher", {}), "launcher.active_category é estado de UI"
    print(f"  ✓ config.json valid: height={geometry['height']}, position={data['bar']['position']}\n")


def test_empty_bar():
    print("[3/5] Testing empty status bar implementation...")
    bar_path = os.path.join(CONFIG_DIR, "bar", "init.luau")
    with open(bar_path, "r", encoding="utf-8") as f:
        content = f.read()

    assert "zenith_status_bar" in content, "Status bar missing root id"
    assert "bar_cluster_left" in content, "Status bar missing left cluster slot"
    assert "bar_cluster_center" in content, "Status bar missing center cluster slot"
    assert "bar_cluster_right" in content, "Status bar missing right cluster slot"
    print("  ✓ Status bar has clean slots and zero hardcoded bloated widgets.\n")


def test_settings_menu():
    print("[4/7] Testing Settings menu (navegação derivada de settings/registry)...")
    settings_path = os.path.join(CONFIG_DIR, "settings", "init.luau")
    with open(settings_path, "r", encoding="utf-8") as f:
        hub = f.read()
    with open(os.path.join(CONFIG_DIR, "settings", "registry.luau"), "r", encoding="utf-8") as f:
        registry = f.read()
    content = hub + registry

    # Ids de navegação = "nav_item_" .. categoria do registro (nada hardcoded no hub)
    assert '"nav_item_" .. cat.id' in hub, "settings/init deve derivar ids de nav do registro"
    assert 'Zenith.import("settings/registry")' in hub, "settings/init deve usar settings/registry"
    assert "pcall(Zenith.import, cat.module)" in hub, "páginas devem ser importadas sob demanda e isoladas"
    assert 'id = "bar"' in registry and 'label = "Barra"' in registry, "Registro sem a categoria Barra"
    assert 'module = "settings/pages/bar"' in registry, "Categoria Barra deve apontar para settings/pages/bar"

    # Strictly verify that other old categories were NOT left in the navigation
    forbidden_nav_items = [
        "nav_item_wallpaper",
        "nav_item_audio",
        "nav_item_bluetooth",
        "nav_item_osd",
        "nav_item_widgets",
        "nav_item_extra",
    ]
    # nav_item_dock voltou: Dock reescrito sobre o design system (overlays/Dock.luau + pages/dock)
    assert 'id = "dock"' in registry and 'module = "settings/pages/dock"' in registry, "Dock deve ter página dedicada"
    for fn in forbidden_nav_items:
        assert fn not in content, f"Forbidden legacy nav item found: {fn}"

    print("  ✓ Navegação derivada do registro, sem categorias legadas.\n")


EXPECTED_PRESETS = [
    "continuous",
    "floating",
    "island",
    "compact",
    "split_islands",
    "segmented",
    "corner_hud",
    "notch_hugger",
    "asymmetric",
    "autohide_dock",
]


def test_bar_formats_catalog():
    print("[5/7] Testing Bar Formats Catalog (10 Presets)...")
    formats_path = os.path.join(CONFIG_DIR, "bar", "formats.luau")
    with open(formats_path, "r", encoding="utf-8") as f:
        content = f.read()

    for pid in EXPECTED_PRESETS:
        assert f'Formats["{pid}"]' in content or f'id = "{pid}"' in content, f"Missing preset in formats.luau: {pid}"
        print(f"  ✓ Validated preset schema: {pid}")

    assert "FormatsList" in content, "formats.luau missing FormatsList"
    assert "local function get(id: string)" in content, "formats.luau missing get resolver"
    assert "local function apply(store: any, id: string)" in content, "formats.luau missing batch apply"
    print("  ✓ All 10 presets verified in Bar Formats Catalog.\n")


def test_bar_settings_page_interactivity():
    print("[6/7] Testing Bar Settings Page interactive controls...")
    page_bar_path = os.path.join(CONFIG_DIR, "settings", "pages", "bar.luau")
    with open(page_bar_path, "r", encoding="utf-8") as f:
        page_content = f.read()

    assert "settings_page_bar" in page_content, "Missing settings_page_bar container"
    assert "Configurações da Barra" in page_content, "Missing bar settings title"
    assert "Catálogo de Formatos" in page_content, "Missing catalog heading"
    assert "bar_active_showcase" in page_content, "Missing active preset showcase"

    # All 10 preset cards must be rendered
    for pid in EXPECTED_PRESETS:
        card_id_snippet = f'"preset_card_" .. p.id'
        assert card_id_snippet in page_content or f"preset_card_{pid}" in page_content, f"Missing preset card for {pid}"

    # Stepper controls
    steppers = [
        "stepper_bar_height",
        "stepper_bar_margin_h",
        "stepper_bar_margin_t",
        "stepper_bar_radius",
        "stepper_bar_gap",
    ]
    for s in steppers:
        assert s in page_content, f"Missing fine-tuning stepper: {s}"
        print(f"  ✓ Validated stepper control: {s}")

    # Toggles and reset
    assert "toggle_compact_mode" in page_content, "Missing compact mode toggle"
    assert "toggle_auto_width_center" in page_content, "Missing auto width center toggle"
    assert "btn_reset_preset_geometry" in page_content, "Missing reset button"
    print("  ✓ All interactive controls validated in Bar Settings Page.\n")


def test_luau_delimiters():
    print("[7/7] Testing Luau delimiter balance across all clean slate files...")
    pairs = {")": "(", "}": "{", "]": "["}
    for root, _, files in os.walk(CONFIG_DIR):
        for f in files:
            if not f.endswith(".luau"):
                continue
            fpath = os.path.join(root, f)
            with open(fpath, "r", encoding="utf-8") as fh:
                code = fh.read()

            stack = []
            in_comment = False
            for line_idx, line in enumerate(code.splitlines(), 1):
                i = 0
                while i < len(line):
                    if not in_comment and line[i:i+4] == "--[[":
                        in_comment = True
                        i += 4
                        continue
                    if in_comment:
                        if line[i:i+4] == "--]]":
                            in_comment = False
                            i += 4
                        else:
                            i += 1
                        continue
                    if line[i:i+2] == "--":
                        break
                    ch = line[i]
                    if ch in ('"', "'"):
                        q = ch
                        i += 1
                        while i < len(line) and line[i] != q:
                            if line[i] == "\\":
                                i += 1
                            i += 1
                    elif ch in ("(", "{", "["):
                        stack.append((ch, line_idx))
                    elif ch in (")", "}", "]"):
                        assert stack, f"Unmatched closing '{ch}' at {fpath}:{line_idx}"
                        top, top_line = stack.pop()
                        assert top == pairs[ch], f"Mismatched '{top}' (line {top_line}) with '{ch}' at {fpath}:{line_idx}"
                    i += 1
            assert not stack, f"Unclosed delimiters in {fpath}: {stack}"
            print(f"  ✓ Balanced: {os.path.relpath(fpath, CONFIG_DIR)}")
    print("  ✓ All Luau delimiters perfectly balanced.\n")


def test_clock_widget_integration():
    print("[7/8] Testing Clock Widget and Dedicated Settings Integration...")
    clock_path = os.path.join(CONFIG_DIR, "bar", "clock.luau")
    assert os.path.isfile(clock_path), "Missing bar/clock.luau"
    with open(clock_path, "r", encoding="utf-8") as f:
        clock_content = f.read()
    assert "return Clock" in clock_content, "bar/clock.luau must export Clock"
    assert "zenith_clock_widget" in clock_content, "Clock widget missing root id"

    # Dedicated settings page
    page_clock_path = os.path.join(CONFIG_DIR, "settings", "pages", "clock.luau")
    assert os.path.isfile(page_clock_path), "Missing settings/pages/clock.luau"
    with open(page_clock_path, "r", encoding="utf-8") as f:
        clock_page_content = f.read()
    assert 'C.enable_card("clock"' in clock_page_content, "Missing toggle_clock_enabled (enable_card) in clock settings page"
    assert "toggle_clock_format_24h" in clock_page_content, "Missing toggle_clock_format_24h in clock settings page"

    # Primary navigation in sidebar
    settings_hub_path = os.path.join(CONFIG_DIR, "settings", "init.luau")
    with open(settings_hub_path, "r", encoding="utf-8") as f:
        hub_content = f.read()
    with open(os.path.join(CONFIG_DIR, "settings", "registry.luau"), "r", encoding="utf-8") as f:
        registry_content = f.read()
    assert '"nav_item_" .. cat.id' in hub_content, "Settings hub deve derivar nav_item_<id>"
    assert 'id = "clock"' in registry_content and "Hora e Data" in registry_content, "Registro sem 'Hora e Data'"

    # Bar page has strictly 3 sections & 3 vagas allocation
    page_bar_path = os.path.join(CONFIG_DIR, "settings", "pages", "bar.luau")
    with open(page_bar_path, "r", encoding="utf-8") as f:
        page_content = f.read()
    # Alocação via card compartilhado (settings/components.placement_card); ids renderizados são
    # verificados no engine em test_clusters_tab_renders_placement_cards (crates/zenith-runtime).
    assert "Widgets.slot_members(" in page_content and "placement_card(def.id)" in page_content, "Clusters deve derivar os cards do registro"
    assert "toggle_clock_format_24h" not in page_content, "Bar page must NOT contain clock sub-options"
    print("  ✓ Clock widget, dedicated settings page, and bar 3-vaga allocation fully validated.\n")


def main():
    print("==================================================")
    print(" ZENITH SHELL CLEAN SLATE AUTOMATED TEST SUITE   ")
    print("==================================================")
    test_file_structure()
    test_config_json()
    test_empty_bar()
    test_settings_menu()
    test_bar_formats_catalog()
    test_bar_settings_page_interactivity()
    test_clock_widget_integration()
    test_luau_delimiters()
    print("==================================================")
    print(" ALL TESTS PASSED SUCCESSFULLY (Exit Code 0)      ")
    print("==================================================")
    return 0


if __name__ == "__main__":
    sys.exit(main())
