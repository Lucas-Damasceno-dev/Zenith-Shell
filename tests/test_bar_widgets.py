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
    "weather", "clipboard", "recorder", "caffeine", "disk",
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
    assert 'local click_desc = if click_action == "app:system-monitor" then "Monitor do Sistema" else "Configurações"' in telem_src
    assert "• Clique: %s" in telem_src

    # 3. Ações primárias padrão
    battery_src = read("bar/battery.luau")
    assert 'on_click = "popup:toggle:Power"' in battery_src
    assert "Clique: Menu de energia" in battery_src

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
    assert '_slot_gap_' in init, "vagas com widgets visíveis devem ter respiro extra entre si"
    assert 'slot_has_visible and visible > 0' in init, "respiro só entre vagas visíveis (nunca antes da 1ª)"
    print("✓ Respiro entre vagas")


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
    print("ALL BAR WIDGET TESTS PASSED (Exit Code 0)")


if __name__ == "__main__":
    main()
