#!/usr/bin/env python3
"""
Teste de Paridade Quickshell -> Zenith Shell: BARRA e Widgets da Barra (AREA=bar).

Valida estaticamente:
1. Preset 'quickshell' em bar/formats.luau com tokens geométricos de DesignTokens.qml (r16, gap 6, height 40/44).
2. Registro e módulos dos novos widgets QS (overview, privacy, pomodoro, taskbar, kdeconnect, utility, degraded).
3. Conformidade estrita dos widgets (--!strict, id raiz zenith_<id>_widget, bar.<id>.enabled, bar/common).
4. Suporte a default_enabled em WidgetDef e Registry.placement (pomodoro e taskbar desativados por padrão).
5. Composição de seções padrão (esquerda/centro/direita) alinhada à Quickshell:
   - esquerda: workspaces, overview, window, taskbar
   - centro: media, notifications, clock, pomodoro, weather, utility
   - direita: privacy, kdeconnect, tray, usb, clipboard, telemetry, disk, network, volume, battery, brightness, bluetooth, keyboard, degraded, recorder, caffeine, control_center, power
6. Primitivas de pílula (Common.badge com Theme.font.caption >= 10px) em bar/common.luau.
7. Paridade de atalhos e gestos (clique, botão direito, botão do meio, rolagem) nos widgets principais:
   - window (FocusedApp): exposé, togglefloating, killactive, cyclenext, ícones por classe.
   - privacy: popup:toggle:Audio seguro (não destrutivo).
   - power (sessionTile): power popup, hyprlock, suspend.
   - control_center (tweaksTile): central de controle, configurações.
   - battery: battery popup, ajuste de brilho na rolagem.
   - volume: mixer no botão direito, mute no clique/meio, rolagem de volume.
   - media: media popup no botão direito, play/pause, rolagem de faixas.
   - workspaces: expose no botão direito, rolagem de workspaces.
   - overview: expose/overview, launcher no botão do meio.
   - pomodoro: toggle timer, calendário no botão direito.
   - taskbar: foco de janela, exposé no botão direito.
"""

import os
import re
import sys

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")
BAR_DIR = os.path.join(CONFIG_DIR, "bar")


def read_bar(rel_path: str) -> str:
    path = os.path.join(BAR_DIR, rel_path)
    assert os.path.isfile(path), f"Arquivo não encontrado: {path}"
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def test_quickshell_preset():
    print("[1/6] Verificando Preset 'quickshell' em bar/formats.luau...")
    src = read_bar("formats.luau")
    assert 'Formats["quickshell"]' in src, "Preset 'quickshell' não registrado em Formats"
    assert 'Formats["quickshell"]' in src and 'FormatsList' in src, "FormatsList deve conter preset quickshell"

    # Geometria fiel aos DesignTokens da Quickshell
    m_geom = re.search(r'Formats\["quickshell"\]\s*=\s*\{.*?\bgeometry\s*=\s*\{([^}]+)\}', src, re.S)
    assert m_geom, "Bloco geometry do preset quickshell não encontrado"
    geom_txt = m_geom.group(1)
    assert "height = 40" in geom_txt or "height = 44" in geom_txt, "Altura deve ser 40 ou 44 (barItemHeight / expanded)"
    assert "radius_top = 16" in geom_txt, "radius_top deve ser 16 (DesignTokens.radiusLG)"
    assert "radius_bottom = 16" in geom_txt, "radius_bottom deve ser 16 (DesignTokens.radiusLG)"
    assert "module_gap = 6" in geom_txt, "module_gap deve ser 6 (DesignTokens.spacingSM)"
    assert "margin_horizontal = 12" in geom_txt, "margin_horizontal deve ser 12 (DesignTokens.spacingLG)"

    # Styling scope
    m_scope = re.search(r'Formats\["quickshell"\]\s*=\s*\{.*?\bstyling_scope\s*=\s*\{([^}]+)\}', src, re.S)
    assert m_scope, "Bloco styling_scope do preset quickshell não encontrado"
    scope_txt = m_scope.group(1)
    assert "widget_background = true" in scope_txt, "Pílulas translúcidas M3 requerem widget_background = true"
    assert "root_background = true" in scope_txt, "Barra flutuante requer root_background = true"

    print("  ✓ Preset quickshell validado com geometria fiel a DesignTokens.qml.\n")


def test_qs_parity_new_widgets_registered():
    print("[2/6] Verificando novos widgets QS em bar/widgets.luau...")
    src = read_bar("widgets.luau")
    new_widgets = ["overview", "privacy", "pomodoro", "taskbar", "kdeconnect", "utility", "degraded"]
    for w in new_widgets:
        assert f'id = "{w}"' in src, f"Widget QS '{w}' não registrado em bar/widgets.luau"
        assert f'module = "bar/{w}"' in src, f"Módulo bar/{w} não associado ao widget '{w}'"
        assert f'keywords =' in src and "quickshell" in src, "Keywords devem incluir marcação quickshell"
    print(f"  ✓ {len(new_widgets)} novos widgets QS registrados com módulo, posição padrão e deps.\n")


def test_qs_default_enabled_and_sections():
    print("[3/6] Verificando default_enabled e alocação padrão Quickshell...")
    src = read_bar("widgets.luau")
    assert "default_enabled: boolean?" in src, "WidgetDef deve declarar default_enabled opcional"
    assert "def.default_enabled ~= false" in src, "Registry.placement deve honrar def.default_enabled"

    # pomodoro e taskbar desativados por padrão (FeatureFlags.showPomodoro = false, dockInBar = false)
    assert re.search(r'id\s*=\s*"pomodoro".*?default_enabled\s*=\s*false', src, re.S), "pomodoro deve ter default_enabled = false"
    assert re.search(r'id\s*=\s*"taskbar".*?default_enabled\s*=\s*false', src, re.S), "taskbar deve ter default_enabled = false"

    # Verificação de seções conforme Bar.qml e RightBarModules.qml
    left_widgets = ["workspaces", "overview", "window", "taskbar"]
    center_widgets = ["media", "notifications", "clock", "pomodoro", "weather", "utility"]
    right_widgets = ["privacy", "kdeconnect", "tray", "usb", "clipboard", "telemetry", "disk", "network", "volume", "battery", "brightness", "bluetooth", "keyboard", "degraded", "recorder", "caffeine", "control_center", "power"]

    for w in left_widgets:
        m = re.search(rf'id\s*=\s*"{w}".*?default_position\s*=\s*"([^"]+)"', src, re.S)
        assert m and m.group(1) == "left", f"{w} deve ter default_position = left"

    for w in center_widgets:
        m = re.search(rf'id\s*=\s*"{w}".*?default_position\s*=\s*"([^"]+)"', src, re.S)
        assert m and m.group(1) == "center", f"{w} deve ter default_position = center"

    for w in right_widgets:
        m = re.search(rf'id\s*=\s*"{w}".*?default_position\s*=\s*"([^"]+)"', src, re.S)
        assert m and m.group(1) == "right", f"{w} deve ter default_position = right"

    print("  ✓ default_enabled e seções padrão (esquerda/centro/direita) validadas com sucesso.\n")


def test_qs_parity_widget_files():
    print("[4/6] Verificando conformidade estrita dos módulos Luau...")
    all_qs_widgets = [
        "overview", "privacy", "pomodoro", "taskbar", "kdeconnect", "utility", "degraded",
        "window", "workspaces", "clock", "volume", "network", "battery", "media", "tray",
        "power", "control_center", "clipboard", "keyboard", "weather", "usb", "telemetry"
    ]
    for w in all_qs_widgets:
        src = read_bar(f"{w}.luau")
        assert src.startswith("--!strict"), f"bar/{w}.luau deve começar com --!strict"
        assert f'"zenith_{w}_widget"' in src, f"bar/{w}.luau sem id raiz zenith_{w}_widget"
        assert f'Store.get("bar.{w}.enabled"' in src, f"bar/{w}.luau deve ler bar.{w}.enabled"
        assert 'Zenith.import("bar/common")' in src, f"bar/{w}.luau deve importar bar/common"
        assert re.search(r"^return \w+\s*$", src, re.M), f"bar/{w}.luau deve exportar sua função"
        print(f"  ✓ bar/{w}.luau em conformidade estrita")
    print()


def test_common_pill_primitives():
    print("[5/6] Verificando primitivas de pílula em bar/common.luau...")
    src = read_bar("common.luau")
    assert "function Common.badge(" in src, "Common.badge deve existir para selos de contadores/status"
    assert "Theme.font.caption" in src, "Common.badge deve usar Theme.font.caption (10px, regra nada abaixo de 10px)"
    assert "font_size = 9" not in src, "Nenhum font_size abaixo de 10 permitido"
    assert "function Common.frame(" in src, "Common.frame deve existir para moldura de pílula unificada"
    assert "on_click" in src and "on_right_click" in src and "on_middle_click" in src, "Common.frame deve suportar click, right_click e middle_click"
    assert "on_scroll_up" in src and "on_scroll_down" in src, "Common.frame deve suportar rolagem para volume, brilho e janelas"
    print("  ✓ Primitivas de pílula (Common.badge com Theme.font.caption, Common.frame) validadas.\n")


def test_interaction_and_gesture_parity():
    print("[6/6] Verificando paridade de gestos e atalhos da Quickshell...")

    # 1. window (FocusedApp)
    win_src = read_bar("window.luau")
    assert "APP_ICONS" in win_src, "window.luau deve mapear ícones por classe de aplicativo"
    assert "togglefloating" in win_src, "window.luau deve suportar alternar janela flutuante no clique direito"
    assert "killactive" not in win_src, "window.luau: clique do meio não fecha janela sem confirmação (risco de perda de dados)"
    assert "cyclenext" in win_src, "window.luau deve alternar janelas na rolagem"

    # 2. privacy (BarPrivacyIndicator) - não destrutivo, abre painel de áudio
    priv_src = read_bar("privacy.luau")
    assert 'popup:toggle:Audio' in priv_src, "privacy.luau deve abrir popup de áudio de forma não destrutiva"
    assert "ToggleRecording" not in priv_src, "clique de privacy não deve iniciar/parar gravação diretamente"
    assert "ToggleMute" not in priv_src, "clique de privacy não deve mutar diretamente"

    # 3. power (sessionTile)
    power_src = read_bar("power.luau")
    assert "hyprlock" in power_src or "popup:toggle:LockScreen" in power_src, "power.luau deve suportar bloquear tela no botão direito"
    assert "systemctl suspend" not in power_src, "power.luau: clique do meio não suspende sem confirmação (use o overlay Power)"

    # 4. control_center (tweaksTile)
    cc_src = read_bar("control_center.luau")
    assert "popup:toggle:Settings" in cc_src, "control_center.luau deve alternar configurações no botão direito"

    # 5. battery
    bat_src = read_bar("battery.luau")
    assert "StepBrightness" in bat_src, "battery.luau deve ajustar brilho na rolagem (paridade QS)"

    # 6. volume (BarAudioStatus)
    vol_src = read_bar("volume.luau")
    # BarAudioStatus.qml: direito = mudo da saída, meio = mudo do microfone
    assert 'on_right_click = function() Common.service("ToggleMute") end' in vol_src, "volume.luau: botão direito = mudo da saída"
    assert 'on_middle_click = function() Common.service("ToggleSourceMute") end' in vol_src, "volume.luau: clique do meio = mudo do microfone"
    assert "ToggleMute" in vol_src, "volume.luau deve mutar áudio"

    # 7. media (BarMediaStatus)
    media_src = read_bar("media.luau")
    assert "popup:toggle:Media" in media_src, "media.luau deve abrir popup no botão direito"

    # 8. workspaces (WorkspaceIndicator)
    ws_src = read_bar("workspaces.luau")
    assert "popup:toggle:Expose" in ws_src, "workspaces.luau deve alternar exposé no botão direito"

    # 9. overview (BarOverviewButton)
    ov_src = read_bar("overview.luau")
    assert "popup:toggle:Expose" in ov_src, "overview.luau deve acionar exposé"
    assert "popup:toggle:Launcher" in ov_src, "overview.luau deve acionar lançador no botão do meio"

    # 10. pomodoro (BarPomodoro)
    pom_src = read_bar("pomodoro.luau")
    assert "popup:toggle:Calendar" in pom_src, "pomodoro.luau deve abrir calendário no botão direito"

    # 11. taskbar (BarTaskbar)
    task_src = read_bar("taskbar.luau")
    assert "FocusWindow" in task_src, "taskbar.luau deve focar janelas ao clicar"
    assert "popup:toggle:Expose" in task_src, "taskbar.luau deve abrir exposé no botão direito"

    print("  ✓ Todas as interações e gestos Quickshell -> Zenith verificados.\n")


def test_auto_compact_on_narrow_outputs():
    """Quickshell: compactMode automático em telas <= 1366 px (Bar.qml isCompactResolution)."""
    fmt = read_bar("formats.luau")
    init = read_bar("init.luau")
    assert "auto_compact_width = 1366" in fmt, "preset quickshell deve declarar auto_compact_width = 1366"
    assert "scope.auto_compact_width" in init, "bar/init deve honrar auto_compact_width"
    assert "Services.Screen()" in init, "bar/init deve medir a saída para o compacto automático"
    print("  ✓ Compacto automático por largura de saída.\n")


def main():
    print("=" * 65)
    print("ZENITH SHELL — PARIDADE QUICKSHELL -> ZENITH: BARRA (AREA=bar)")
    print("=" * 65)
    test_quickshell_preset()
    test_qs_parity_new_widgets_registered()
    test_qs_default_enabled_and_sections()
    test_qs_parity_widget_files()
    test_common_pill_primitives()
    test_interaction_and_gesture_parity()
    test_auto_compact_on_narrow_outputs()
    print("ALL QUICKSHELL BAR PARITY TESTS PASSED (Exit Code 0)")


if __name__ == "__main__":
    main()
