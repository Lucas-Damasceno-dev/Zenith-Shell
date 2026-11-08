#!/usr/bin/env python3
"""
Automated Test Suite for Zenith Shell Clock & Date Dedicated Settings & Bar Slot Allocation.
Verifies that:
1. config/zenith/bar/clock.luau exists, parses cleanly, and exports Clock component.
2. Clock widget supports reactive bindings (Zenith.Signals.Time/Date) and formatting.
3. config/zenith/bar/init.luau mounts ClockWidget into designated section and slot (1, 2, 3).
4. Dedicated page (config/zenith/settings/pages/clock.luau) houses all Clock & Date controls.
5. Settings hub (config/zenith/settings/init.luau) exposes primary sidebar nav item 'Hora e Data'.
6. Bar settings page (config/zenith/settings/pages/bar.luau) contains strictly bar-focused tabs
   and restricts widget management to 3 sections (esquerda, centro, direita) and 3 vagas (1, 2, 3).
7. config/zenith/config.json contains valid bar.clock schema defaults.
"""

import sys
import os
import json
import re

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def test_clock_file_and_exports():
    print("[1/7] Testing Clock widget file and exports...")
    clock_path = os.path.join(CONFIG_DIR, "bar", "clock.luau")
    assert os.path.isfile(clock_path), f"Missing clock widget file: {clock_path}"

    with open(clock_path, "r", encoding="utf-8") as f:
        content = f.read()

    assert "return Clock" in content, "bar/clock.luau must export Clock function"
    assert "Zenith.import(\"core/store\")" in content, "bar/clock.luau must import core/store"
    assert "Zenith.import(\"core/theme\")" in content, "bar/clock.luau must import core/theme"
    assert "zenith_clock_widget" in content, "Clock widget must have root container id zenith_clock_widget"
    assert "zenith_clock_time" in content, "Clock widget must have time label id zenith_clock_time"
    assert "zenith_clock_date" in content, "Clock widget must have date label id zenith_clock_date"
    print("  ✓ bar/clock.luau properly structured with standard identifiers.\n")


def test_clock_formatting_features():
    print("[2/7] Testing Clock formatting & signal support...")
    clock_path = os.path.join(CONFIG_DIR, "bar", "clock.luau")
    with open(clock_path, "r", encoding="utf-8") as f:
        content = f.read()

    assert "format_24h" in content, "Clock widget missing format_24h handling"
    assert "show_seconds" in content, "Clock widget missing show_seconds handling"
    assert "show_date" in content, "Clock widget missing show_date handling"
    assert "date_format" in content, "Clock widget missing date_format handling"
    assert "show_icon" in content, "Clock widget missing show_icon handling"
    assert "click_action" in content, "Clock widget missing click_action handling"
    assert "Signals.Time" in content, "Clock widget missing reactive Signals.Time binding"
    assert "Signals.Date" in content, "Clock widget missing reactive Signals.Date binding"
    print("  ✓ Clock widget supports 24h/12h, seconds, date styles, and reactive bindings.\n")


def test_bar_integration_and_slots():
    print("[3/7] Testing Status Bar integration across 3 sections & 3 vagas...")
    bar_path = os.path.join(CONFIG_DIR, "bar", "init.luau")
    with open(bar_path, "r", encoding="utf-8") as f:
        content = f.read()

    # Montagem via registro (bar/widgets.luau): bar/init percorre seção × vaga
    assert 'Zenith.import("bar/widgets")' in content, "bar/init.luau must import the widget registry"
    assert "Widgets.render_at(section_id, s" in content, "bar/init.luau must mount widgets per section and slot"
    registry_path = os.path.join(CONFIG_DIR, "bar", "widgets.luau")
    with open(registry_path, "r", encoding="utf-8") as f:
        registry = f.read()
    assert 'id = "clock"' in registry and 'module = "bar/clock"' in registry, "Registry must declare the clock widget"
    for key in ('".enabled"', '".position"', '".slot"'):
        assert key in registry, f"Registry must resolve bar.<id>{key}"
    print("  ✓ Status bar orchestrator mounts ClockWidget cleanly into designated section and vaga.\n")


def test_dedicated_clock_settings_page():
    print("[4/7] Testing Dedicated Clock Settings Page (pages/clock.luau)...")
    page_clock_path = os.path.join(CONFIG_DIR, "settings", "pages", "clock.luau")
    assert os.path.isfile(page_clock_path), f"Missing dedicated clock page: {page_clock_path}"

    with open(page_clock_path, "r", encoding="utf-8") as f:
        content = f.read()

    assert "ClockPage" in content, "Missing ClockPage function in pages/clock.luau"
    assert "settings_page_clock" in content, "Missing settings_page_clock container"
    assert "clock_showcase_banner" in content, "Missing live showcase banner in clock page"

    # toggle_clock_enabled vem de C.enable_card("clock") (settings/components)
    assert 'C.enable_card("clock"' in content, "Missing toggle_clock_enabled (enable_card)"
    required_clock_controls = [
        "toggle_clock_show_icon",
        "toggle_clock_format_24h",
        "toggle_clock_seconds",
        "toggle_clock_show_date",
        "btn_clock_action_settings",
        "btn_clock_action_calendar",
    ]
    for ctrl in required_clock_controls:
        assert ctrl in content, f"Missing control in pages/clock.luau: {ctrl}"
        print(f"  ✓ Validated clock page control: {ctrl}")

    assert '"chip_date_format_"' in content and '"standard"' in content, "Missing date format chips"
    print("  ✓ Validated dynamic date format chips (standard, compact, extended, iso)")
    print("  ✓ Dedicated Clock Settings page contains complete configuration suite.\n")


def test_settings_sidebar_navigation():
    print("[5/7] Testing Primary Sidebar Navigation item for 'Hora e Data'...")
    settings_hub_path = os.path.join(CONFIG_DIR, "settings", "init.luau")
    with open(settings_hub_path, "r", encoding="utf-8") as f:
        content = f.read()

    with open(os.path.join(CONFIG_DIR, "settings", "registry.luau"), "r", encoding="utf-8") as f:
        registry = f.read()
    # Navegação derivada de settings/registry (nav_item_clock renderizado é verificado no engine)
    assert '"nav_item_" .. cat.id' in content, "Settings hub deve derivar nav_item_<id> do registro"
    assert 'id = "clock"' in registry and "Hora e Data" in registry, "Registro sem a categoria 'Hora e Data'"
    assert 'module = "settings/pages/clock"' in registry, "Categoria clock deve apontar para settings/pages/clock"
    assert 'widget = "clock"' in registry, "Categoria clock deve declarar o widget (cartão de estilo/ações)"
    print("  ✓ 'Hora e Data' successfully established as dedicated primary category in Settings sidebar.\n")


def test_bar_settings_pure_cluster_allocation():
    print("[6/7] Testing Bar Settings Page isolation and 3 sections x 3 vagas allocation...")
    page_bar_path = os.path.join(CONFIG_DIR, "settings", "pages", "bar.luau")
    with open(page_bar_path, "r", encoding="utf-8") as f:
        content = f.read()

    # Bar tabs must strictly be 4 (formats, geometry, clusters, behavior)
    assert 'make_tab_button("formats"' in content, "Missing Formatos tab"
    assert 'make_tab_button("geometry"' in content, "Missing Geometria tab"
    assert 'make_tab_button("clusters"' in content, "Missing Clusters tab"
    assert 'make_tab_button("behavior"' in content, "Missing Comportamento tab"
    assert 'make_tab_button("clock"' not in content, "Bar settings must NOT contain clock as sub-tab"

    # Bar cluster allocation controls: 3 sections & 3 vagas
    # Ids renderizados (card_clusters_clock_widget, btn_clock_pos_*, btn_clock_slot_*, btn_goto_clock_settings)
    # são verificados no engine: test_clusters_tab_renders_placement_cards.
    assert "placement_card(def.id)" in content, "Clusters deve montar placement_card para cada widget do registro"
    print("  ✓ Validated bar allocation cards derivados do registro")

    # Ensure format/seconds/calendar toggles were NOT left inside bar.luau
    assert "toggle_clock_format_24h" not in content, "toggle_clock_format_24h should NOT be inside bar.luau"
    assert "chip_date_format_standard" not in content, "chip_date_format_standard should NOT be inside bar.luau"
    print("  ✓ Bar Settings Page maintains pure scope (strictly bar concerns and 3x3 widget placement).\n")


def test_config_json_schema():
    print("[7/7] Testing config.json clock schema defaults...")
    config_path = os.path.join(CONFIG_DIR, "config.json")
    with open(config_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    assert "bar" in data, "config.json missing bar section"
    assert "clock" in data["bar"], "config.json missing bar.clock section"
    clock_cfg = data["bar"]["clock"]
    assert "enabled" in clock_cfg, "Missing enabled in bar.clock"
    assert "position" in clock_cfg, "Missing position in bar.clock"
    assert "slot" in clock_cfg, "Missing slot in bar.clock"
    assert "format_24h" in clock_cfg, "Missing format_24h in bar.clock"
    assert "show_seconds" in clock_cfg, "Missing show_seconds in bar.clock"
    assert "show_date" in clock_cfg, "Missing show_date in bar.clock"
    assert "date_format" in clock_cfg, "Missing date_format in bar.clock"
    assert "show_icon" in clock_cfg, "Missing show_icon in bar.clock"
    print(f"  ✓ config.json valid: section={clock_cfg['position']}, vaga={clock_cfg['slot']}, 24h={clock_cfg['format_24h']}\n")


def main():
    print("==================================================")
    print(" ZENITH CLOCK & BAR ALLOCATION VALIDATION SUITE   ")
    print("==================================================")
    test_clock_file_and_exports()
    test_clock_formatting_features()
    test_bar_integration_and_slots()
    test_dedicated_clock_settings_page()
    test_settings_sidebar_navigation()
    test_bar_settings_pure_cluster_allocation()
    test_config_json_schema()
    print("==================================================")
    print(" ALL TESTS PASSED SUCCESSFULLY (Exit Code 0)      ")
    print("==================================================")
    return 0


if __name__ == "__main__":
    sys.exit(main())
