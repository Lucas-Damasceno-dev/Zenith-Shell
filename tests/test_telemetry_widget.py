#!/usr/bin/env python3
"""
Automated Test Suite for Zenith Shell System Telemetry Widget & Settings Architecture.
Verifies:
1. bar/telemetry.luau widget exports and zero-cost signal bindings (Cpu & Memory).
2. settings/pages/telemetry.luau dedicated page structure and interactive controls.
3. settings/init.luau primary sidebar navigation item (nav_item_telemetry) and view routing.
4. settings/pages/bar.luau strict boundary (only 3x3 slot allocation card, no sub-options).
5. bar/init.luau orchestrator placement in clusters and slots.
6. config.json defaults and schema.
"""

import sys
import os
import json
import re

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def test_telemetry_widget_component():
    print("[1/6] Testing bar/telemetry.luau widget component...")
    widget_path = os.path.join(CONFIG_DIR, "bar", "telemetry.luau")
    assert os.path.isfile(widget_path), "Missing bar/telemetry.luau"

    with open(widget_path, "r", encoding="utf-8") as f:
        content = f.read()

    # Verify reactive signals
    assert "Signals.Cpu" in content, "Missing Signals.Cpu zero-overhead binding"
    assert "Signals.Memory" in content, "Missing Signals.Memory zero-overhead binding"

    # Verify fallback service calls
    assert "Services.cpu" in content, "Missing Services.cpu fallback query"
    assert "Services.memory" in content, "Missing Services.memory fallback query"

    # Verify configuration reads from Store
    assert 'Store.get("bar.telemetry.enabled"' in content or 'Store.get("bar.telemetry.enabled", true)' in content
    assert 'Store.get("bar.telemetry.show_cpu"' in content
    assert 'Store.get("bar.telemetry.show_memory"' in content
    assert 'Store.get("bar.telemetry.show_icons"' in content
    assert 'Store.get("bar.telemetry.memory_format"' in content
    assert 'Store.get("bar.telemetry.alert_threshold"' in content

    # Verify widget ID
    assert 'id = "zenith_telemetry_widget"' in content

    # Verify strict typing
    assert content.startswith("--!strict"), "Missing --!strict pragma in bar/telemetry.luau"
    print("  ✓ bar/telemetry.luau correctly implements reactive engine bindings & fallbacks.\n")


def test_telemetry_dedicated_settings_page():
    print("[2/6] Testing settings/pages/telemetry.luau dedicated page...")
    page_path = os.path.join(CONFIG_DIR, "settings", "pages", "telemetry.luau")
    assert os.path.isfile(page_path), "Missing settings/pages/telemetry.luau"

    with open(page_path, "r", encoding="utf-8") as f:
        content = f.read()

    assert content.startswith("--!strict"), "Missing --!strict pragma in telemetry.luau"
    assert 'id = "page_telemetry_settings"' in content, "Missing page_telemetry_settings container"
    assert 'id = "telemetry_showcase_banner"' in content, "Missing live showcase banner"
    assert 'id = "telemetry_live_preview_box"' in content, "Missing live preview box"

    # Toggles
    assert 'id = "toggle_telemetry_enabled"' in content, "Missing toggle_telemetry_enabled control"
    assert 'id = "toggle_telemetry_cpu"' in content, "Missing toggle_telemetry_cpu control"
    assert 'id = "toggle_telemetry_memory"' in content, "Missing toggle_telemetry_memory control"
    assert 'id = "toggle_telemetry_icons"' in content, "Missing toggle_telemetry_icons control"

    # Memory formats
    assert 'chip_mem_format_' in content, "Missing memory format chips"
    assert "percent" in content
    assert "gigabytes" in content

    # Alert threshold chips
    assert 'chip_threshold_' in content, "Missing threshold selector chips"

    # Actions
    assert 'id = "btn_telemetry_action_settings"' in content, "Missing btn_telemetry_action_settings"
    assert 'id = "btn_telemetry_action_monitor"' in content, "Missing btn_telemetry_action_monitor"

    print("  ✓ Dedicated Telemetry settings page has all required controls & showcase banner.\n")


def test_settings_hub_navigation():
    print("[3/6] Testing settings/init.luau primary navigation...")
    hub_path = os.path.join(CONFIG_DIR, "settings", "init.luau")
    with open(hub_path, "r", encoding="utf-8") as f:
        content = f.read()

    assert 'Zenith.import("settings/pages/telemetry")' in content, "Missing TelemetryPage import in settings/init.luau"
    assert 'id = "nav_item_telemetry"' in content, "Missing nav_item_telemetry in sidebar"
    assert "Telemetria" in content, "Missing Telemetria sidebar label"
    assert 'active_category == "telemetry"' in content, "Missing telemetry active_category resolver"
    assert "TelemetryPage()" in content, "Missing TelemetryPage() view invocation"

    print("  ✓ Settings navigation hub successfully routes 'Telemetria' as a primary category.\n")


def test_bar_settings_strict_boundary():
    print("[4/6] Testing settings/pages/bar.luau strict boundaries (3x3 allocation card only)...")
    bar_page_path = os.path.join(CONFIG_DIR, "settings", "pages", "bar.luau")
    with open(bar_page_path, "r", encoding="utf-8") as f:
        content = f.read()

    # Must contain the telemetry cluster placement card
    assert 'id = "card_clusters_telemetry_widget"' in content, "Missing card_clusters_telemetry_widget in bar clusters tab"
    assert 'id = "btn_goto_telemetry_settings"' in content, "Missing quick-jump button to telemetry menu"

    # Must have the 3 sections controls
    assert 'id = "btn_telem_pos_left"' in content
    assert 'id = "btn_telem_pos_center"' in content
    assert 'id = "btn_telem_pos_right"' in content

    # Must have the 3 vagas (slots 1, 2, 3) controls
    assert 'id = "btn_telem_slot_1"' in content
    assert 'id = "btn_telem_slot_2"' in content
    assert 'id = "btn_telem_slot_3"' in content

    # Must NOT have telemetry internal options inside bar page
    forbidden_bar_options = [
        "toggle_telemetry_cpu",
        "toggle_telemetry_memory",
        "chip_mem_format_gigabytes",
        "chip_threshold_85",
    ]
    for fo in forbidden_bar_options:
        assert fo not in content, f"Bar page must not leak widget-internal option: {fo}"

    print("  ✓ Bar settings page strictly adheres to the 3-section x 3-vaga placement contract.\n")


def test_bar_orchestrator_integration():
    print("[5/6] Testing bar/init.luau cluster orchestrator...")
    bar_init_path = os.path.join(CONFIG_DIR, "bar", "init.luau")
    with open(bar_init_path, "r", encoding="utf-8") as f:
        content = f.read()

    assert 'Zenith.import("bar/telemetry")' in content, "Missing bar/telemetry import in bar/init.luau"
    assert "TelemetryWidget(" in content, "Missing TelemetryWidget instantiation in bar/init.luau"
    assert "bar.telemetry.position" in content, "Missing telemetry position check in bar/init.luau"
    assert "bar.telemetry.slot" in content, "Missing telemetry slot check in bar/init.luau"

    print("  ✓ Status bar orchestrator mounts TelemetryWidget dynamically according to section and slot.\n")


def test_config_json_schema():
    print("[6/6] Testing config.json bar.telemetry schema...")
    config_path = os.path.join(CONFIG_DIR, "config.json")
    with open(config_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    assert "bar" in data, "Missing 'bar' in config.json"
    assert "telemetry" in data["bar"], "Missing 'telemetry' in config.json under bar"

    telem = data["bar"]["telemetry"]
    assert "enabled" in telem
    assert "position" in telem
    assert telem["position"] in ["left", "center", "right"]
    assert "slot" in telem
    assert telem["slot"] in [1, 2, 3]
    assert "show_cpu" in telem
    assert "show_memory" in telem
    assert "show_icons" in telem
    assert "memory_format" in telem
    assert telem["memory_format"] in ["percent", "gigabytes"]
    assert "alert_threshold" in telem
    assert 50 <= telem["alert_threshold"] <= 99

    print("  ✓ config.json contains valid bar.telemetry schema defaults.\n")


def main():
    print("=" * 70)
    print("ZENITH SHELL — SYSTEM TELEMETRY WIDGET TEST SUITE")
    print("=" * 70)
    test_telemetry_widget_component()
    test_telemetry_dedicated_settings_page()
    test_settings_hub_navigation()
    test_bar_settings_strict_boundary()
    test_bar_orchestrator_integration()
    test_config_json_schema()
    print("=" * 70)
    print("ALL TELEMETRY TESTS PASSED SUCCESSFULLY! (EXIT CODE: 0)")
    print("=" * 70)


if __name__ == "__main__":
    main()
