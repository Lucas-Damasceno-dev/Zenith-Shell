#!/usr/bin/env python3
"""
Validação de higiene dos widgets da barra (bar widget hygiene):
1. Contadores/números dinâmicos com width_template + font_family = Theme.mono.
2. Battery width_template compatível com show_time e sem scroll de brilho (sem conflito).
3. Cliques úteis:
   - overview.luau clique direito -> popup:toggle:WorkspaceSwitcher
   - privacy.luau clique direito -> ToggleSourceMute
   - pomodoro.luau clique direito -> PomoEngine.reset()
4. Execução de comandos e shell seguro:
   - kdeconnect.luau --ring por argv (Zenith.spawn) em função de callback
   - recorder.luau caminho via Strings.shell_quote
   - disk.luau open: com HOME quando disponível
   - caffeine.luau Zenith.action para desligar inibição
"""

import os
import re

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
BAR_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith", "bar")


def read_bar(filename: str) -> str:
    path = os.path.join(BAR_DIR, filename)
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def test_item_1_dynamic_counters_width_template():
    print("[Item 1] Contadores/números dinâmicos com width_template e Theme.mono...")

    clip_src = read_bar("clipboard.luau")
    assert 'width_template = "00"' in clip_src, "clipboard.luau deve definir width_template = '00'"
    assert "font_family = Theme.mono" in clip_src, "clipboard.luau deve usar Theme.mono"

    usb_src = read_bar("usb.luau")
    assert 'width_template = "0"' in usb_src, "usb.luau deve definir width_template = '0'"
    assert "font_family = Theme.mono" in usb_src, "usb.luau deve usar Theme.mono"

    notif_src = read_bar("notifications.luau")
    assert 'width_template = "00+"' in notif_src, "notifications.luau deve definir width_template = '00+'"
    assert "font_family = Theme.mono" in notif_src, "notifications.luau deve usar Theme.mono"

    kdec_src = read_bar("kdeconnect.luau")
    assert 'width_template = "100%"' in kdec_src, "kdeconnect.luau deve definir width_template = '100%'"
    assert "font_family = Theme.mono" in kdec_src, "kdeconnect.luau deve usar Theme.mono"

    weather_src = read_bar("weather.luau")
    assert '"-00°C"' in weather_src, "weather.luau deve conter template de largura com -00°C"
    assert "font_family = Theme.mono" in weather_src, "weather.luau deve usar Theme.mono"

    ws_src = read_bar("workspaces.luau")
    assert '"0"' in ws_src, "workspaces.luau deve usar template '0' para rótulos numéricos"
    assert "Theme.mono" in ws_src, "workspaces.luau deve aplicar Theme.mono quando o rótulo for número"
    assert "is_num" in ws_src or "tonumber" in ws_src, "workspaces.luau deve checar se o rótulo é número"

    bat_src = read_bar("battery.luau")
    assert "100% (00h00m)" in bat_src, "battery.luau deve ter width_template compatível com show_time"

    print("  ✓ Item 1 validado: contadores e números com largura estável e Theme.mono.")


def test_item_3_battery_no_scroll_brightness():
    print("[Item 3] Bateria sem rolagem de ajuste de brilho...")
    bat_src = read_bar("battery.luau")
    assert "on_scroll_up" not in bat_src, "battery.luau não deve conter handler on_scroll_up"
    assert "on_scroll_down" not in bat_src, "battery.luau não deve conter handler on_scroll_down"
    assert 'Common.service("StepBrightness"' not in bat_src, "battery.luau não deve invocar StepBrightness"
    assert "Rolagem: Ajustar brilho" not in bat_src, "battery.luau tooltip não deve citar rolagem de brilho"
    print("  ✓ Item 3 validado: scroll de brilho removido da bateria.")


def test_item_5_useful_clicks():
    print("[Item 5] Cliques úteis nos widgets...")

    overview_src = read_bar("overview.luau")
    assert 'on_right_click = "popup:toggle:WorkspaceSwitcher"' in overview_src, (
        "overview.luau clique direito deve abrir WorkspaceSwitcher"
    )

    privacy_src = read_bar("privacy.luau")
    assert 'Common.service("ToggleSourceMute")' in privacy_src, (
        "privacy.luau clique direito deve alternar mudo com ToggleSourceMute"
    )

    pomodoro_src = read_bar("pomodoro.luau")
    assert "PomoEngine.reset()" in pomodoro_src, (
        "pomodoro.luau clique direito deve reiniciar pomodoro com PomoEngine.reset()"
    )

    print("  ✓ Item 5 validado: cliques úteis em overview, privacy e pomodoro.")


def test_item_6_safe_shell_and_actions():
    print("[Item 6] Execução segura de comandos e shell...")

    kdec_src = read_bar("kdeconnect.luau")
    assert 'cmd:kdeconnect-cli --ring' not in kdec_src, (
        "kdeconnect.luau não deve usar cmd:kdeconnect-cli --ring via shell"
    )
    assert 'kdeconnect-cli' in kdec_src and '--ring' in kdec_src, (
        "kdeconnect.luau deve invocar kdeconnect-cli --ring por argv"
    )

    rec_src = read_bar("recorder.luau")
    assert 'Zenith.import("core/strings")' in rec_src, "recorder.luau deve importar core/strings"
    assert "Strings.shell_quote(" in rec_src, "recorder.luau deve usar Strings.shell_quote para o caminho"

    disk_src = read_bar("disk.luau")
    assert 'Zenith.env("HOME")' in disk_src or "Zenith.env" in disk_src, (
        "disk.luau deve consultar Zenith.env('HOME')"
    )
    assert '"open:"' in disk_src, "disk.luau deve usar a ação open: com caminho absoluto do HOME"

    caff_src = read_bar("caffeine.luau")
    # Desligar a inibição roda no timer (Zenith.delay): o event loop drena Zenith.action após poll_async_tasks
    assert '"idle:uninhibit:" .. REASON' in caff_src and "Zenith" in caff_src and ".action" in caff_src, (
        "caffeine.luau deve desligar a inibição via Zenith.action drenada no event loop"
    )

    print("  ✓ Item 6 validado: shell seguro e ações nativas.")


def test_item_7_widget_deps():
    print("[Item 7] Deps em bar/widgets.luau...")
    widgets_src = read_bar("widgets.luau")
    expected_deps = {
        "pomodoro": r'\{\s*"tick:pomodoro"\s*\}',
        "kdeconnect": r'\{\s*"tick:20s"\s*\}',
        "degraded": r'\{\s*"tick:30s"\s*\}',
        "caffeine": r'\{\s*\}',
        "control_center": r'\{\s*\}',
    }
    for widget_id, dep_pat in expected_deps.items():
        pattern = rf'id\s*=\s*"{widget_id}"[^\n]+deps\s*=\s*{dep_pat}'
        assert re.search(pattern, widgets_src), (
            f"widgets.luau deve declarar deps esperado ({dep_pat}) para {widget_id}"
        )
    print("  ✓ Item 7 validado: deps declarados (incluindo ticks periódicos em pomodoro/kdeconnect/degraded).")


if __name__ == "__main__":
    test_item_1_dynamic_counters_width_template()
    test_item_3_battery_no_scroll_brightness()
    test_item_5_useful_clicks()
    test_item_6_safe_shell_and_actions()
    test_item_7_widget_deps()
    print("\nTodos os testes de higiene dos widgets da barra passaram com sucesso! ✓")
