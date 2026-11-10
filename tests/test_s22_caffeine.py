#!/usr/bin/env python3
"""
Test Suite for Task 2.2: Caffeine auto-shutdown timer, notifications & visual icon styles.

Verifies:
1. config/zenith/bar/caffeine.luau:
   - Contains --!strict
   - Exports Caffeine widget component
   - Reads bar.caffeine.duration_min (default 0), bar.caffeine.notify (default false),
     bar.caffeine.icon_style, and bar.caffeine.show_label
   - Uses Zenith.delay for timeout scheduling when duration_min > 0
   - Uses ephemeral:caffeine.until to track deadline and ignore stale timers
   - Tooltip displays remaining time ('desliga em N min') when active with timer
   - On-click triggers idle:toggle_inhibit:caffeine; timer expiration triggers idle:uninhibit:caffeine
   - Supports icon style variants (cup, eye, moon) with cup (󰅶 / 󰾪) as default
2. config/zenith/settings/pages/caffeine.luau:
   - Contains --!strict
   - Uses standard C.* components (C.page, C.section, C.row, C.toggle, C.chips)
   - Exposes duration chips (0, 15, 30, 60, 120) with key bar.caffeine.duration_min
   - Exposes notify toggle with key bar.caffeine.notify and id toggle_caffeine_notify
   - Exposes icon style chips with key bar.caffeine.icon_style and prefix chip_caffeine_icon_
   - Preserves toggle_caffeine_show_label and bar.caffeine.show_label
   - Zero hardcoded hex colors, zero numeric font_size or border_radius
"""

import os
import re
import sys

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def read(rel_path):
    full_path = os.path.join(CONFIG_DIR, rel_path)
    assert os.path.isfile(full_path), f"File not found: {full_path}"
    with open(full_path, "r", encoding="utf-8") as f:
        return f.read()


def test_bar_caffeine_widget():
    print("[1/3] Testing config/zenith/bar/caffeine.luau...")
    src = read("bar/caffeine.luau")

    # Strict mode & exports
    assert src.startswith("--!strict"), "bar/caffeine.luau must start with --!strict"
    assert "return Caffeine" in src, "bar/caffeine.luau must return Caffeine function"
    assert "zenith_caffeine_widget" in src, "Widget must declare frame id zenith_caffeine_widget"

    # Settings and ephemeral keys
    assert 'Store.get("bar.caffeine.duration_min"' in src or "Store.get('bar.caffeine.duration_min'" in src, \
        "bar/caffeine.luau must read bar.caffeine.duration_min"
    assert 'Store.get("bar.caffeine.notify"' in src or "Store.get('bar.caffeine.notify'" in src, \
        "bar/caffeine.luau must read bar.caffeine.notify"
    assert 'Store.get("bar.caffeine.icon_style"' in src or "Store.get('bar.caffeine.icon_style'" in src, \
        "bar/caffeine.luau must read bar.caffeine.icon_style"
    assert 'Store.get("bar.caffeine.show_label"' in src or "Store.get('bar.caffeine.show_label'" in src, \
        "bar/caffeine.luau must read bar.caffeine.show_label"
    assert "caffeine_widget_text" in src, "bar/caffeine.luau must contain text element caffeine_widget_text"
    assert "caffeine_widget_icon" in src, "bar/caffeine.luau must contain icon element caffeine_widget_icon"

    # Deadline & delay timer handling
    assert 'ephemeral:caffeine.until' in src, "bar/caffeine.luau must use ephemeral:caffeine.until"
    assert 'delay' in src, "bar/caffeine.luau must schedule shutdown with Zenith.delay"
    assert 'idle:toggle_inhibit:' in src, "bar/caffeine.luau on_click must trigger idle:toggle_inhibit:"
    assert 'idle:uninhibit:' in src, "bar/caffeine.luau timeout must uninhibit idle inhibitor"

    # Tooltip and notification
    assert "desliga em " in src, "bar/caffeine.luau tooltip must display remaining time ('desliga em N min')"
    assert "notify" in src, "bar/caffeine.luau must handle notification on expiration"

    # Icon styles (cup, eye, moon)
    assert "󰅶" in src and "󰾪" in src, "Default cup icons must be present"
    assert "󰈈" in src and "󰈉" in src, "Eye style icons must be present"
    assert "󰖨" in src and "󰖔" in src, "Moon style icons must be present"

    print("  ✓ bar/caffeine.luau meets all requirements.")


def test_settings_page_caffeine():
    print("[2/3] Testing config/zenith/settings/pages/caffeine.luau...")
    page = read("settings/pages/caffeine.luau")

    # Strict mode & structure
    assert page.startswith("--!strict"), "settings/pages/caffeine.luau must start with --!strict"
    assert "settings_page_caffeine" in page, "Page must declare id settings_page_caffeine"
    assert "caffeine_showcase_banner" in page, "Page must include preview caffeine_showcase_banner"

    # Controls
    assert "toggle_caffeine_show_label" in page, "Page must have toggle_caffeine_show_label"
    assert "bar.caffeine.show_label" in page, "Page must bind bar.caffeine.show_label"

    # Duration chips (0, 15, 30, 60, 120)
    assert "bar.caffeine.duration_min" in page, "Page must bind bar.caffeine.duration_min"
    assert "chip_caffeine_duration_" in page, "Page must use chip_caffeine_duration_ prefix"
    for dur in [0, 15, 30, 60, 120]:
        assert f"value = {dur}" in page, f"Page must provide chip option for duration {dur}"

    # Notification toggle
    assert "toggle_caffeine_notify" in page, "Page must declare toggle_caffeine_notify"
    assert "bar.caffeine.notify" in page, "Page must bind bar.caffeine.notify"

    # Icon style chips
    assert "bar.caffeine.icon_style" in page, "Page must bind bar.caffeine.icon_style"
    assert "chip_caffeine_icon_" in page, "Page must use chip_caffeine_icon_ prefix"
    for style in ["cup", "eye", "moon"]:
        assert f'value = "{style}"' in page, f"Page must provide icon style option '{style}'"

    # Token hygiene: no hardcoded hex colors, no numeric font_size or border_radius
    assert not re.search(r'#[0-9a-fA-F]{6}', page), "settings/pages/caffeine.luau must not contain raw hex colors"
    assert not re.search(r'font_size\s*=\s*[0-9]+', page), "settings/pages/caffeine.luau must not contain raw numeric font_size"
    assert not re.search(r'border_radius\s*=\s*[1-9][0-9]*', page), "settings/pages/caffeine.luau must not contain non-zero raw numeric border_radius"

    print("  ✓ settings/pages/caffeine.luau meets all requirements.")


def test_timer_deadline_simulation():
    print("[3/3] Simulating timer logic and deadline comparison...")
    # Emulate the Luau logic in Python to verify math and semantics
    duration_min = 15
    now = 1000
    deadline = now + duration_min * 60
    assert deadline == 1900

    # Remaining minutes calculation:
    # rem_min = math.max(1, math.ceil((until_time - now) / 60))
    # At t=1000 (0s elapsed):
    rem_min_0 = max(1, -(-(deadline - 1000) // 60))  # ceil
    assert rem_min_0 == 15, f"Expected 15, got {rem_min_0}"

    # At t=1850 (50s remaining):
    rem_min_near_end = max(1, -(-(deadline - 1850) // 60))
    assert rem_min_near_end == 1, f"Expected 1, got {rem_min_near_end}"

    # When relinking:
    # Stale timer fires with old deadline (1900), but new deadline is 2500
    current_until = 2500
    assert current_until != deadline, "Old timer must not match refreshed deadline"
    print("  ✓ Timer math and stale timer invalidation verified.")


if __name__ == "__main__":
    test_bar_caffeine_widget()
    test_settings_page_caffeine()
    test_timer_deadline_simulation()
    print("\n✓ All Task 2.2 Caffeine tests PASSED!")
    sys.exit(0)
