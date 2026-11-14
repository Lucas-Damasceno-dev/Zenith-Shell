#!/usr/bin/env python3
"""
Validação estática da varredura do backlog de auditoria da barra (audit_bar_ui.md §6).
Verifica os 11 itens permitidos da auditoria em config/zenith/bar/:
1. Truncate nos textos de widgets com truncamento (window, media, network, bluetooth, custom)
2. Truncamento de clima (20 chars) e layout de teclado (16 chars)
3. Base do notch limitada a 680px (min(46% da saída, 680))
4. Preservação do contrato de centralização das laterais (flex_grow=1, flex_basis=0 conforme AGENTS.md §4.2)
5. Defaults de clique do relógio (Calendar) e telemetria (popup:toggle:Settings)
7. Ações de clique primário em widgets estáticos (battery, weather, disk)
9. Margem inferior = 8 em presets flutuantes (floating, split_islands, segmented, corner_hud, asymmetric)
10. Margem superior = 8 no preset asymmetric
11. Cor do ícone de energia em repouso (Theme.text)
13. Raio por canto no preset autohide_dock (radius_top = 0, flush_radius no init)
14. Ícones da bandeja escalados via Common.px(icon_size)
"""

import os
import re

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
BAR_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith", "bar")


def read_bar(filename: str) -> str:
    path = os.path.join(BAR_DIR, filename)
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def test_item_1_truncate_in_widgets():
    print("[Item 1] Truncate nos textos de widgets...")
    window_src = read_bar("window.luau")
    assert "truncate = true" in window_src, "window.luau deve conter truncate = true"
    assert "Strings.truncate(label, max_chars)" in window_src
    assert "Strings.truncate(class, 18)" in window_src

    media_src = read_bar("media.luau")
    assert "truncate = true" in media_src, "media.luau deve conter truncate = true"
    assert "Strings.truncate(label, max_chars)" in media_src

    network_src = read_bar("network.luau")
    assert "truncate = true" in network_src, "network.luau deve conter truncate = true"
    assert "Strings.truncate(label, max_chars)" in network_src

    bt_src = read_bar("bluetooth.luau")
    assert "truncate = true" in bt_src, "bluetooth.luau deve conter truncate = true"
    assert "Strings.truncate(snap.device_name, 16)" in bt_src

    custom_src = read_bar("custom.luau")
    assert "truncate = true" in custom_src, "custom.luau deve conter truncate = true"
    assert "Strings.truncate(output, max_chars)" in custom_src
    print("  ✓ Item 1 validado: truncate = true presente em todos os textos truncados.")


def test_item_2_weather_keyboard_truncate():
    print("[Item 2] Truncamento clima e teclado...")
    weather_src = read_bar("weather.luau")
    assert "Strings.truncate(condition, 20)" in weather_src, "weather.luau deve truncar condição em 20 chars"
    assert "truncate = true" in weather_src

    kb_src = read_bar("keyboard.luau")
    assert 'Zenith.import("core/strings")' in kb_src, "keyboard.luau deve importar core/strings"
    assert "Strings.truncate(name, 16)" in kb_src, "keyboard.luau deve truncar name em 16 chars"
    assert "truncate = true" in kb_src
    print("  ✓ Item 2 validado: weather (20 chars) e keyboard (16 chars) truncados.")


def test_item_3_notch_max_width():
    print("[Item 3] Largura máx. do notch_hugger...")
    init_src = read_bar("init.luau")
    # O teto de 680px limita a BASE (min(46% da saída, 680)); o conteúdo pode alargar a moldura
    # (telas estreitas: o max_width fixo fazia os widgets vazarem — test_notch_capsule_wraps_content...)
    assert "math.min(math.floor(screen_w * 0.46), sc(680))" in init_src, (
        "init.luau deve limitar a base do notch a 680px"
    )
    assert "flex_basis = capsule_basis" in init_src
    assert "max_width = capsule_max_width" in init_src
    print("  ✓ Item 3 validado: base do notch limitada a 680px.")


def test_item_4_island_flexbox_contract():
    print("[Item 4] Contrato de centralização das laterais (AGENTS.md §4.2)...")
    init_src = read_bar("init.luau")
    assert "flex_grow = 1" in init_src
    assert "flex_basis = 0" in init_src
    print("  ✓ Item 4 validado: laterais preservam flex_grow=1 e flex_basis=0 para manter o centro centralizado.")


def test_item_5_clock_telemetry_click_defaults():
    print("[Item 5] Defaults de clique do relógio e telemetria...")
    clock_src = read_bar("clock.luau")
    assert 'Store.get("bar.clock.click_action", "popup:toggle:Calendar")' in clock_src, (
        "clock.luau default deve ser popup:toggle:Calendar"
    )

    telem_src = read_bar("telemetry.luau")
    assert 'Store.get("bar.telemetry.click_action", "popup:toggle:SystemMonitor")' in telem_src, (
        "telemetry.luau default deve ser popup:toggle:SystemMonitor"
    )
    print("  ✓ Item 5 validado: clock -> Calendar e telemetry -> popup:toggle:SystemMonitor.")


def test_item_7_static_widgets_primary_clicks():
    print("[Item 7] Ações de clique primário em widgets estáticos...")
    battery_src = read_bar("battery.luau")
    assert 'on_click = "popup:toggle:Battery"' in battery_src

    weather_src = read_bar("weather.luau")
    assert "on_click = primary_click" in weather_src and '"popup:toggle:Weather"' in weather_src

    disk_src = read_bar("disk.luau")
    assert 'on_click = "cmd:xdg-open ~"' in disk_src
    print("  ✓ Item 7 validado: battery, weather e disk têm clique primário interativo.")


def test_item_9_floating_presets_margin_bottom():
    print("[Item 9] Margem inferior nos presets flutuantes...")
    formats_src = read_bar("formats.luau")
    floating_presets = ["floating", "split_islands", "segmented", "corner_hud", "asymmetric"]
    for preset in floating_presets:
        m = re.search(rf'Formats\["{preset}"\]\s*=\s*\{{([^}}]+)\}}', formats_src)
        assert m, f"Preset {preset} não encontrado em formats.luau"
        block = m.group(1)
        assert re.search(r"margin_bottom\s*=\s*8", block), f"Preset {preset} deve ter margin_bottom = 8"
    print("  ✓ Item 9 validado: margin_bottom = 8 em todos os presets flutuantes.")


def test_item_10_asymmetric_margin_top():
    print("[Item 10] Margem superior no preset asymmetric...")
    formats_src = read_bar("formats.luau")
    m = re.search(r'Formats\["asymmetric"\]\s*=\s*\{([^}]+)\}', formats_src)
    assert m, "Preset asymmetric não encontrado"
    block = m.group(1)
    assert re.search(r"margin_top\s*=\s*8", block), "asymmetric deve ter margin_top = 8"
    print("  ✓ Item 10 validado: margin_top = 8 no asymmetric.")


def test_item_11_power_idle_icon_color():
    print("[Item 11] Cor do ícone de energia em repouso...")
    power_src = read_bar("power.luau")
    assert 'id = "power_widget_icon"' in power_src
    assert "color = Theme.text" in power_src, "power_widget_icon deve usar Theme.text em repouso"
    print("  ✓ Item 11 validado: power_widget_icon usa Theme.text.")


def test_item_13_autohide_dock_flush_radius():
    print("[Item 13] Raio por canto autohide_dock...")
    formats_src = read_bar("formats.luau")
    m = re.search(r'Formats\["autohide_dock"\]\s*=\s*\{([^}]+)\}', formats_src)
    assert m, "Preset autohide_dock não encontrado"
    block = m.group(1)
    assert re.search(r"radius_top\s*=\s*0", block), "autohide_dock deve ter radius_top = 0"
    assert re.search(r"radius_bottom\s*=\s*16", block), "autohide_dock deve ter radius_bottom = 16"

    init_src = read_bar("init.luau")
    assert "is_autohide_capsule" in init_src
    assert "flush_radius" in init_src
    print("  ✓ Item 13 validado: autohide_dock com raio 0 na face da borda e flush_radius no init.")


def test_item_14_tray_icon_scale():
    print("[Item 14] Ícones da bandeja escalados...")
    tray_src = read_bar("tray.luau")
    assert "local icon_px = Common.px(icon_size)" in tray_src, "tray.luau deve calcular icon_px com Common.px"
    assert "width = icon_px, height = icon_px" in tray_src, "Zenith.Image deve usar icon_px"
    print("  ✓ Item 14 validado: tray icons escalados via Common.px(icon_size).")


if __name__ == "__main__":
    test_item_1_truncate_in_widgets()
    test_item_2_weather_keyboard_truncate()
    test_item_3_notch_max_width()
    test_item_4_island_flexbox_contract()
    test_item_5_clock_telemetry_click_defaults()
    test_item_7_static_widgets_primary_clicks()
    test_item_9_floating_presets_margin_bottom()
    test_item_10_asymmetric_margin_top()
    test_item_11_power_idle_icon_color()
    test_item_13_autohide_dock_flush_radius()
    test_item_14_tray_icon_scale()
    print("\nTodos os 11 testes de varredura da auditoria da barra passaram!")
