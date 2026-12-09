#!/usr/bin/env python3
"""
Suite rápida (sem Cargo) dos widgets da barra registrados em bar/widgets.luau.
Verifica, para todos os widgets com página dedicada (WIDGETS):
1. Registro: id, módulo e alocação padrão declarados.
2. Widget: --!strict, id raiz, leitura de bar.<id>.enabled e uso de bar/common.
3. Página dedicada em settings/pages/<id>.luau com id raiz e toggle de habilitação.
4. Navegação derivada de settings/registry (bar/widgets → categorias) e Clusters derivada do registro.
5. Defaults em config.json (enabled, position, slot válidos).
O comportamento em runtime é coberto por crates/zenith-runtime/src/tests.rs (test_widget_*).
"""

import json
import os
import re

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")

WIDGETS = [
    "workspaces", "window", "volume", "network", "battery",
    "media", "tray", "bluetooth", "brightness", "keyboard", "notifications", "power",
    "weather", "clipboard", "recorder", "caffeine", "disk", "control_center", "usb",
]


def read(rel):
    with open(os.path.join(CONFIG_DIR, rel), "r", encoding="utf-8") as f:
        return f.read()


def test_registry():
    print("[1/5] Registro bar/widgets.luau...")
    reg = read("bar/widgets.luau")
    assert reg.startswith("--!strict")
    for w in WIDGETS + ["clock", "telemetry"]:
        assert f'id = "{w}"' in reg, f"Registro sem widget {w}"
        assert f'module = "bar/{w}"' in reg, f"Registro sem módulo bar/{w}"
    assert "pcall(render, props, def.id)" in reg, "render_at deve isolar erros de widget com pcall (e passar o id da instância)"
    print(f"  ✓ {len(WIDGETS) + 2} widgets registrados com módulo e isolamento de erro.\n")


def test_widget_modules():
    print("[2/5] Módulos dos widgets...")
    for w in WIDGETS:
        src = read(f"bar/{w}.luau")
        assert src.startswith("--!strict"), f"bar/{w}.luau sem --!strict"
        assert f'"zenith_{w}_widget"' in src, f"bar/{w}.luau sem id raiz zenith_{w}_widget"
        assert f'Store.get("bar.{w}.enabled"' in src, f"bar/{w}.luau não lê bar.{w}.enabled"
        assert 'Zenith.import("bar/common")' in src, f"bar/{w}.luau deve usar bar/common"
        assert re.search(r"^return \w+\s*$", src, re.M), f"bar/{w}.luau deve exportar a função do widget"
        print(f"  ✓ bar/{w}.luau")
    print()


def test_settings_pages():
    print("[3/5] Páginas dedicadas de configuração...")
    for w in WIDGETS:
        src = read(f"settings/pages/{w}.luau")
        assert src.startswith("--!strict")
        assert f'"settings_page_{w}"' in src, f"Página {w} sem id settings_page_{w}"
        assert f'C.enable_card("{w}"' in src, f"Página {w} sem card de habilitação"
        assert f'C.preview("{w}_showcase_banner", "{w}")' in src, f"Página {w} sem amostra ao vivo"
        print(f"  ✓ settings/pages/{w}.luau")
    print()


def test_navigation_and_placement():
    print("[4/5] Navegação e alocação 3×3...")
    hub = read("settings/init.luau")
    registry = read("settings/registry.luau")
    bar_page = read("settings/pages/bar.luau")
    # Categorias de widget saem de bar/widgets: página settings/pages/<id> ou genérica (C.auto_page)
    assert "for _, def in ipairs(Widgets.all())" in registry, "Registro deve derivar categorias de bar/widgets (fixos + personalizados)"
    assert '"settings/pages/" .. def.id' in registry, "Página padrão do widget = settings/pages/<id>"
    assert "C.auto_page(cat.widget)" in hub, "Widget sem página dedicada deve cair na página genérica"
    assert "Widgets.slot_members(" in bar_page and "WidgetSettings.placement_card(def.id)" in bar_page, \
        "Aba Clusters deve montar um card por widget do registro"
    for w in WIDGETS:
        assert os.path.isfile(os.path.join(CONFIG_DIR, "settings", "pages", f"{w}.luau")), f"Sem página {w}"
    # Opções internas dos widgets não vazam para a página da barra
    for leak in ["chip_ws_style_", "chip_volume_step_", "chip_network_label_", "chip_battery_low_", "chip_window_chars_"]:
        assert leak not in bar_page, f"Página da barra não deve conter {leak}"
    print(f"  ✓ {len(WIDGETS)} categorias navegáveis e cards de alocação na aba Clusters.\n")


def test_config_defaults():
    print("[5/5] Defaults em config.json...")
    bar = json.loads(read("config.json"))["bar"]
    for w in WIDGETS:
        assert w in bar, f"config.json sem bar.{w}"
        cfg = bar[w]
        assert isinstance(cfg.get("enabled"), bool)
        assert cfg.get("position") in ("left", "center", "right")
        assert cfg.get("slot") in (1, 2, 3)
        print(f"  ✓ bar.{w}: {cfg['position']} / vaga {cfg['slot']}")
    print()


def test_bar_ui_polishing():
    print("[6/6] Polimento de widgets e presets da barra (audit §6)...")
    # 1. bar/power.luau: ícone em repouso usa Theme.text
    power_src = read("bar/power.luau")
    assert 'id = "power_widget_icon"' in power_src and "color = Theme.text" in power_src
    assert 'id = "power_widget_icon", text = "󰐥", font_size = Common.icon_size(compact), color = Theme.error' not in power_src

    # 2. bar/telemetry.luau: tooltip coerente com a ação padrão popup:toggle:Settings
    telem_src = read("bar/telemetry.luau")
    assert 'local click_desc = if click_action == "app:system-monitor" then "Monitor no terminal" elseif click_action == "popup:toggle:SystemMonitor" then "Painel do sistema" else "Configurações"' in telem_src
    assert "• Clique: %s" in telem_src

    # 3. Ações primárias padrão
    battery_src = read("bar/battery.luau")
    assert 'on_click = "popup:toggle:Battery"' in battery_src
    assert "Clique: Detalhes da bateria" in battery_src

    disk_src = read("bar/disk.luau")
    assert 'on_click = "cmd:xdg-open ~"' in disk_src
    assert "Clique: Abrir gerenciador de arquivos" in disk_src

    actions_src = read("core/actions.luau")
    assert '{ value = "cmd:xdg-open ~", label = "Arquivos", icon = "󰉋" }' in actions_src

    # 4. bar/widgets.luau: disk com deps = { "Disk" }
    reg_src = read("bar/widgets.luau")
    assert re.search(r'id = "disk"[^}]+deps = \{\s*"Disk"\s*\}', reg_src), "disk deve declarar deps = { 'Disk' }"

    # 5. formats.luau: asymmetric margem superior 8
    formats_src = read("bar/formats.luau")
    assert re.search(r'Formats\["asymmetric"\]\s*=\s*\{[\s\S]*?margin_top\s*=\s*8', formats_src)

    # 6. autohide_dock com flush_radius (raio 0 no lado da tela, normal no lado de dentro)
    assert re.search(r'Formats\["autohide_dock"\]\s*=\s*\{[\s\S]*?radius_top\s*=\s*0[\s\S]*?radius_bottom\s*=\s*16', formats_src)
    init_src = read("bar/init.luau")
    assert "is_autohide_capsule" in init_src
    assert "is_flush_capsule" in init_src

    # 7. bar/tray.luau: tamanho dos ícones via Common.px(...)
    tray_src = read("bar/tray.luau")
    assert "icon_px = Common.px(icon_size)" in tray_src
    assert "width = icon_px, height = icon_px" in tray_src
    print("  ✓ Todos os 7 itens de polimento da barra verificados com sucesso.\n")


def test_slot_boundary_gap():
    with open(os.path.join(CONFIG_DIR, "bar", "init.luau"), encoding="utf-8") as f:
        init = f.read()
    assert 'node.width == 0 and node.height == 0' in init, "widgets ocultos (0x0) não devem entrar na lista para não gerar gap vazio"
    assert '_slot_gap_' not in init, "distância entre widgets deve ser uniforme (module_gap)"
    print("✓ Espaçamento uniforme entre widgets\n")


def test_small_widgets_new_options():
    print("[8/8] Novas opções para widgets pequenos (caffeine, recorder, keyboard, battery, disk, weather)...")
    config_bar = json.loads(read("config.json"))["bar"]

    # 1. caffeine: bar.caffeine.show_label (false)
    caf_src = read("bar/caffeine.luau")
    caf_page = read("settings/pages/caffeine.luau")
    assert 'Store.get("bar.caffeine.show_label"' in caf_src, "caffeine deve ler bar.caffeine.show_label"
    assert "caffeine_widget_text" in caf_src, "caffeine deve ter nó de texto para o rótulo"
    assert "toggle_caffeine_show_label" in caf_page, "Página caffeine sem toggle_caffeine_show_label"
    assert "bar.caffeine.show_label" in caf_page, "Página caffeine sem chave bar.caffeine.show_label"
    assert config_bar["caffeine"].get("show_label") is False, "Default de bar.caffeine.show_label deve ser false"

    # 2. recorder: bar.recorder.show_label (false)
    rec_src = read("bar/recorder.luau")
    rec_page = read("settings/pages/recorder.luau")
    assert 'Store.get("bar.recorder.show_label"' in rec_src, "recorder deve ler bar.recorder.show_label"
    assert "recorder_widget_text" in rec_src, "recorder deve ter nó de texto para REC"
    assert "toggle_recorder_show_label" in rec_page, "Página recorder sem toggle_recorder_show_label"
    assert "bar.recorder.show_label" in rec_page, "Página recorder sem chave bar.recorder.show_label"
    assert config_bar["recorder"].get("show_label") is False, "Default de bar.recorder.show_label deve ser false"

    # 3. keyboard: bar.keyboard.show_icon (true), bar.keyboard.uppercase (true)
    kb_src = read("bar/keyboard.luau")
    kb_page = read("settings/pages/keyboard.luau")
    assert 'Store.get("bar.keyboard.show_icon"' in kb_src, "keyboard deve ler bar.keyboard.show_icon"
    assert 'Store.get("bar.keyboard.uppercase"' in kb_src, "keyboard deve ler bar.keyboard.uppercase"
    assert "string.upper" in kb_src, "keyboard deve usar string.upper quando uppercase=true"
    assert "toggle_keyboard_show_icon" in kb_page, "Página keyboard sem toggle_keyboard_show_icon"
    assert "toggle_keyboard_uppercase" in kb_page, "Página keyboard sem toggle_keyboard_uppercase"
    assert "bar.keyboard.show_icon" in kb_page and "bar.keyboard.uppercase" in kb_page
    assert config_bar["keyboard"].get("show_icon") is True, "Default de bar.keyboard.show_icon deve ser true"
    assert config_bar["keyboard"].get("uppercase") is True, "Default de bar.keyboard.uppercase deve ser true"

    # 4. battery: bar.battery.show_time (false)
    bat_src = read("bar/battery.luau")
    bat_page = read("settings/pages/battery.luau")
    assert 'Store.get("bar.battery.show_time"' in bat_src, "battery deve ler bar.battery.show_time"
    assert "time_remaining" in bat_src, "battery deve tratar time_remaining"
    assert "toggle_battery_show_time" in bat_page, "Página battery sem toggle_battery_show_time"
    assert "bar.battery.show_time" in bat_page, "Página battery sem chave bar.battery.show_time"
    assert config_bar["battery"].get("show_time") is False, "Default de bar.battery.show_time deve ser false"

    # 5. disk: bar.disk.display ("percent")
    disk_src = read("bar/disk.luau")
    disk_page = read("settings/pages/disk.luau")
    assert 'Store.get("bar.disk.display"' in disk_src, "disk deve ler bar.disk.display"
    assert "chip_disk_display_" in disk_page, "Página disk sem chips chip_disk_display_"
    assert "bar.disk.display" in disk_page, "Página disk sem chave bar.disk.display"
    assert config_bar["disk"].get("display") == "percent", "Default de bar.disk.display deve ser percent"

    # 6. weather: bar.weather.show_city (false)
    wth_src = read("bar/weather.luau")
    wth_page = read("settings/pages/weather.luau")
    assert 'Store.get("bar.weather.show_city"' in wth_src, "weather deve ler bar.weather.show_city"
    assert "truncate = true" in wth_src, "weather deve ter truncate = true no texto"
    assert "toggle_weather_show_city" in wth_page, "Página weather sem toggle_weather_show_city"
    assert "bar.weather.show_city" in wth_page, "Página weather sem chave bar.weather.show_city"
    assert config_bar["weather"].get("show_city") is False, "Default de bar.weather.show_city deve ser false"

    print("  ✓ Todas as novas opções dos 6 widgets verificadas no código, páginas e defaults.\n")


def test_qs_parity_widgets():
    print("[9/9] Widgets de paridade Quickshell (overview, privacy, pomodoro, taskbar, kdeconnect, utility, degraded)...")
    reg = read("bar/widgets.luau")
    qs_widgets = ["overview", "privacy", "pomodoro", "taskbar", "kdeconnect", "utility", "degraded"]
    for w in qs_widgets:
        assert f'id = "{w}"' in reg, f"Widget {w} não registrado em bar/widgets.luau"
        assert f'module = "bar/{w}"' in reg, f"Módulo bar/{w} não registrado em bar/widgets.luau"
        src = read(f"bar/{w}.luau")
        assert src.startswith("--!strict"), f"bar/{w}.luau sem --!strict"
        assert f'"zenith_{w}_widget"' in src, f"bar/{w}.luau sem id raiz zenith_{w}_widget"
        assert f'Store.get("bar.{w}.enabled"' in src, f"bar/{w}.luau não lê bar.{w}.enabled"
        assert 'Zenith.import("bar/common")' in src, f"bar/{w}.luau deve usar bar/common"
        assert re.search(r"^return \w+\s*$", src, re.M), f"bar/{w}.luau deve exportar a função"
        print(f"  ✓ Widget QS bar/{w}.luau verificado")
    print("  ✓ Todos os widgets de paridade Quickshell verificados com sucesso.\n")


def test_ux_v2_shell_improvements():
    print("[10/10] Melhorias UX v2 (autohide smart, network ícone, app_launcher, launcher minimalista)...")
    cfg = json.loads(read("config.json"))
    bar = cfg["bar"]
    launcher_cfg = cfg["launcher"]

    # 1. Auto-hide da barra em modo smart
    assert bar.get("autohide_mode") == "smart", f"bar.autohide_mode deve ser 'smart', obtido {bar.get('autohide_mode')!r}"

    # 2. Rede sem texto por padrão (apenas ícone) e nenhum preset em formats.luau sobrescrevendo label_mode
    net_cfg = bar["network"]
    assert net_cfg.get("label_mode") == "none", f"bar.network.label_mode deve ser 'none', obtido {net_cfg.get('label_mode')!r}"
    assert net_cfg.get("show_signal") is False, "bar.network.show_signal deve ser false"
    formats_src = read("bar/formats.luau")
    assert "label_mode" not in formats_src, "bar/formats.luau não deve sobrescrever bar.network.label_mode"

    # 3. Widget app_launcher no topo-esquerdo (1º item de Registry.list, left slot 1)
    reg_src = read("bar/widgets.luau")
    m_list = re.search(r"Registry\.list\s*=\s*\{([\s\S]+?)\n\}", reg_src)
    assert m_list, "Registry.list não encontrado em bar/widgets.luau"
    first_id = re.search(r'\bid\s*=\s*"([^"]+)"', m_list.group(1))
    assert first_id and first_id.group(1) == "app_launcher", (
        f"app_launcher deve ser o primeiro item de Registry.list, obtido {first_id.group(1) if first_id else None!r}"
    )
    assert re.search(
        r'id = "app_launcher"[^\n]*default_position = "left"[^\n]*default_slot = 1[^\n]*default_enabled = true[^\n]*module = "bar/app_launcher"[^\n]*deps = \{\s*\}',
        reg_src,
    ), "app_launcher deve estar em left slot 1 com deps = {} e default_enabled = true"

    al_src = read("bar/app_launcher.luau")
    assert al_src.startswith("--!strict"), "bar/app_launcher.luau sem --!strict"
    assert '"zenith_app_launcher_widget"' in al_src
    assert 'Store.get("bar.app_launcher.enabled"' in al_src
    assert 'Common.hidden("zenith_app_launcher_widget")' in al_src
    assert 'Store.get("bar.app_launcher.icon", "")' in al_src
    assert "Common.icon_size(compact)" in al_src
    assert "Common.icon_color()" in al_src
    assert 'on_click = "popup:toggle:Launcher"' in al_src
    assert "Launcher de Aplicativos" in al_src
    assert re.search(r"^return AppLauncher\s*$", al_src, re.M), "bar/app_launcher.luau deve exportar AppLauncher"

    al_cfg = bar.get("app_launcher", {})
    assert al_cfg == {"enabled": True, "icon": "", "position": "left", "slot": 1}, (
        f"bar.app_launcher divergente em config.json: {al_cfg!r}"
    )

    # 4. Launcher minimalista quando pesquisa está vazia
    assert launcher_cfg.get("show_results_when_empty") is False, (
        "launcher.show_results_when_empty deve ser false em config.json"
    )
    launcher_src = read("overlays/Launcher.luau")
    assert 'Store.get("launcher.show_results_when_empty", false) == true' in launcher_src
    assert "local has_query = #query > 0" in launcher_src
    assert "local show_results = is_prev or has_query or cfg.show_results_when_empty" in launcher_src
    assert "if not show_results then" in launcher_src
    assert "if not is_prev and show_results then" in launcher_src
    assert "if show_results and show_preview then" in launcher_src
    assert "local win_h = if show_results then base_h else 78" in launcher_src

    launcher_page_src = read("settings/pages/launcher.luau")
    assert '"toggle_launcher_show_results_when_empty"' in launcher_page_src
    assert '"launcher.show_results_when_empty"' in launcher_page_src
    print("  ✓ Todas as 4 melhorias UX v2 verificadas.\n")


def main():
    print("=" * 60)
    print("ZENITH SHELL — WIDGETS DA BARRA (FAST-PATH)")
    print("=" * 60)
    test_registry()
    test_widget_modules()
    test_settings_pages()
    test_navigation_and_placement()
    test_config_defaults()
    test_bar_ui_polishing()
    test_slot_boundary_gap()
    test_small_widgets_new_options()
    test_qs_parity_widgets()
    test_ux_v2_shell_improvements()
    print("ALL BAR WIDGET TESTS PASSED (Exit Code 0)")


if __name__ == "__main__":
    main()
