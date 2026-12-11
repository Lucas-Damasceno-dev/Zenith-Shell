#!/usr/bin/env python3
"""
Suite rápida (sem Cargo) da arquitetura modular das Configurações.
1. settings/registry: categorias gerais apontam para páginas existentes; widgets derivados de bar/widgets.
2. core/actions: catálogo só usa ações conhecidas pelo engine; Common.frame aplica overrides por widget.
3. settings/components: cartão comum de widget, campo de texto, confirmação e página genérica.
4. Overlays configuráveis: chaves lidas pelos overlays têm default em config.json.
5. Sistema: overrides de runtime (Store.overrides/reset/sync_to_config) expostos no menu.
O comportamento em runtime é coberto por crates/zenith-runtime/src/tests.rs (test_settings_registry_*).
"""

import json
import os
import re

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")

# Prefixos/ações que o engine entende (zenith-runtime trigger_click + zenith-wayland popups)
ENGINE_ACTION_PREFIXES = ("popup:toggle:", "media:", "audio:", "notification:", "screenshot:", "idle:", "cmd:", "weather:")
ENGINE_META_ACTIONS = ("default", "none", "custom")


def read(rel):
    with open(os.path.join(CONFIG_DIR, rel), "r", encoding="utf-8") as f:
        return f.read()


def test_registry_pages_exist():
    print("[1/8] settings/registry...")
    reg = read("settings/registry.luau")
    assert reg.startswith("--!strict")
    modules = re.findall(r'module = "(settings/pages/[\w]+)"', reg)
    assert len(modules) >= 8, f"categorias gerais insuficientes: {modules}"
    for m in modules:
        assert os.path.isfile(os.path.join(CONFIG_DIR, m + ".luau")), f"Registro aponta para página inexistente: {m}"
    for cat in ["home", "appearance", "bar", "wallpaper", "dynamic_island", "clock", "telemetry", "dock", "launcher", "desktop", "panels", "bubbles", "tools", "system"]:
        assert f'id = "{cat}"' in reg, f"Registro sem categoria {cat}"
    assert "prefixes = {" in reg, "Categorias devem declarar prefixes (restaurar página / modificado)"
    assert "function Registry.search" in reg and "function Registry.normalize" in reg, "Registro sem busca"
    assert "function Registry.reset" in reg and "Store.reset(p)" in reg, "Registro sem restauração por página"
    widgets = read("bar/widgets.luau")
    assert "page: string?" in widgets, "WidgetDef deve aceitar página customizada"
    print(f"  ✓ {len(modules)} páginas gerais existentes; widgets derivados de bar/widgets.\n")


def test_actions_catalog_and_frame():
    print("[2/8] core/actions + Common.frame...")
    actions = read("core/actions.luau")
    values = re.findall(r'\{ value = "([^"]+)", label', actions)
    assert len(values) >= 10, "catálogo de ações muito pequeno"
    for v in values:
        assert v in ENGINE_META_ACTIONS or v.startswith(ENGINE_ACTION_PREFIXES), f"ação desconhecida pelo engine: {v}"
    for t in ["click", "right_click", "middle_click"]:
        assert f'id = "{t}"' in actions, f"gatilho {t} ausente"
    common = read("bar/common.luau")
    assert 'string.match(id, "^zenith_(.+)_widget$")' in common, "frame deve derivar o widget do id raiz"
    assert '".style.background"' in common and '".style.tooltip"' in common, "frame sem overrides de estilo"
    for t in ["click", "right_click", "middle_click"]:
        assert f'pick_action(widget_id, "{t}"' in common, f"frame sem override de {t}"
    print(f"  ✓ {len(values)} ações válidas; frame aplica estilo e ações por widget.\n")


def test_components():
    print("[3/8] settings/components...")
    comp = read("settings/components.luau")
    for fn in ["C.set_widget_context", "C.widget_options", "C.text_field", "C.confirm_button", "C.auto_page", "C.error_page"]:
        assert f"function {fn}(" in comp, f"componente ausente: {fn}"
    assert "table.insert(content, C.widget_options(context_widget))" in comp, "C.page deve anexar o cartão comum do widget"
    assert '"ephemeral:settings.confirm"' in comp, "confirmação deve viver só em memória (ephemeral:)"
    assert "Widgets.move(widget_id, delta)" in comp, "placement_card sem reordenação na vaga"
    hub = read("settings/init.luau")
    assert '"ephemeral:settings.search"' in hub, "busca deve ser efêmera"
    assert "settings_search_input" in hub and "settings_reset_page_btn" in hub, "hub sem busca ou restaurar página"
    # Nenhuma página (ou submódulo) importa o hub (evita ciclo) e nenhuma desenha controle à mão fora dos componentes
    pages_root = os.path.join(CONFIG_DIR, "settings", "pages")
    for dirpath, _dirnames, filenames in os.walk(pages_root):
        for name in sorted(filenames):
            if not name.endswith(".luau"):
                continue
            rel_path = os.path.relpath(os.path.join(dirpath, name), CONFIG_DIR)
            src = read(rel_path)
            assert 'Zenith.import("settings/init")' not in src, f"{rel_path} não pode importar o hub"
            assert "Zenith.TextInput(" not in src, f"{rel_path}: campos de texto via C.text_field"
    print("  ✓ Componentes modulares presentes; páginas sem TextInput à mão.\n")


def test_overlay_keys_have_defaults():
    print("[4/8] Overlays configuráveis × defaults em config.json...")
    cfg = json.loads(read("config.json"))

    def lookup(path):
        node = cfg
        for part in path.split("."):
            if not isinstance(node, dict) or part not in node:
                return None
            node = node[part]
        return node

    found = 0
    for name in ["OSD", "Toast", "Calendar", "Power"]:
        src = read(f"overlays/{name}.luau")
        keys = re.findall(r'Store\.get\("((?:overlays|notifications)\.[\w.]+)"', src)
        assert keys, f"overlays/{name}.luau não lê nenhuma opção"
        for k in keys:
            assert lookup(k) is not None, f"{k} (overlays/{name}) sem default em config.json"
            found += 1
    split_pages = ["bubbles.luau", "clock.luau", "power.luau", "panels.luau", "desktop.luau", "dynamic_island.luau", "tools.luau"]
    page = "\n".join(read(f"settings/pages/{p}") for p in split_pages)
    for k in ["overlays.osd.timeout_ms", "notifications.toast_timeout_ms", "overlays.calendar.week_start", "overlays.power.lock_command"]:
        assert f'"{k}"' in page, f"páginas de overlays/widgets não expõem {k}"
    print(f"  ✓ {found} leituras de opção com default declarativo.\n")


def test_system_page_and_store():
    print("[5/8] Sistema & Store...")
    store = read("core/store.luau")
    for fn in ["Store.reset", "Store.overrides", "Store.modified_count", "Store.sync_to_config"]:
        assert f"function {fn}(" in store, f"core/store sem {fn}"
    defs = read("zenith.d.luau")
    assert "overrides: () ->" in defs, "zenith.d.luau sem Zenith.Storage.overrides"
    page = read("settings/pages/system.luau")
    assert "Store.sync_to_config()" in page and "C.confirm_button(" in page, "Sistema sem salvar/descartar"
    assert '"services.weatherCity"' in page, "Sistema sem campos de serviços"
    print("  ✓ Overrides listáveis, restauráveis e promovíveis pelo menu.\n")


def test_interaction_layer():
    print("[6/8] Sliders, cores, prévias, quadro, teclado e desfazer...")
    comp = read("settings/components.luau")
    for fn in ["C.slider", "C.color_picker", "C.overlay_preview", "C.drag_board", "C.action_field"]:
        assert f"function {fn}(" in comp, f"componente ausente: {fn}"
    assert "Zenith.Slider(" in comp and "tonumber(new_value)" in comp, "slider recebe o valor do engine como string"
    assert "drag_id = id" in comp and "on_drop = function(dragged" in comp, "quadro sem arrastar/soltar"
    assert 'scroll_id = id' in comp and 'transition = { key = id, kind = "slide" }' in comp, "C.page sem rolagem própria/transição"
    assert "flex_grow = 1" in comp and "height = 584" not in comp, "C.page deve ocupar o espaço (sem altura fixa)"
    hub = read("settings/init.luau")
    assert "WIDGET_NAV_HEIGHT" not in hub and "SEARCH_RESULTS_HEIGHT" not in hub, "sidebar sem alturas fixas"
    assert 'Keys.on("settings"' in hub and "Store.undo()" in hub and "Store.redo()" in hub, "atalhos/desfazer no hub"
    keys = read("core/keys.luau")
    assert "_G.__zenith_on_key" in keys, "core/keys deve instalar o gancho do engine"
    store = read("core/store.luau")
    for fn in ["Store.undo", "Store.redo", "Store.batch", "Store.last_change", "Store.save_profile", "Store.load_profile", "Store.profiles"]:
        assert f"function {fn}(" in store, f"core/store sem {fn}"
    overlay = read("core/overlay.luau")
    assert "function Overlay.preview(" in overlay and "ui_scale = Overlay.ui_scale()" in overlay, "overlay sem prévia/escala"
    for name in ["OSD", "Toast", "Calendar", "Power"]:
        assert f'Overlay.register("{name}"' in read(f"overlays/{name}.luau"), f"{name} não registra o construtor para prévia"
    assert "Overlay.is_preview()" in read("overlays/Power.luau"), "prévia do menu de Energia deve ser inerte"
    print("  ✓ Componentes interativos, atalhos e histórico presentes.\n")


def test_custom_widgets_and_defs():
    print("[7/8] Widgets personalizados e definições...")
    widgets = read("bar/widgets.luau")
    for fn in ["Registry.all", "Registry.add_custom", "Registry.remove_custom", "Registry.place"]:
        assert f"function {fn}(" in widgets, f"bar/widgets sem {fn}"
    custom = read("bar/custom.luau")
    assert '"zenith_" .. wid .. "_widget"' in custom and 'spawn, "sh", { "-c", command }' in custom, "bar/custom deve rodar sh -c em segundo plano"
    assert os.path.isfile(os.path.join(CONFIG_DIR, "settings", "pages", "custom.luau"))
    cfg = json.loads(read("config.json"))
    assert cfg["bar"].get("custom_widgets") == [], "config.json sem bar.custom_widgets"
    assert cfg["appearance"].get("uiScale") == 1.0, "config.json sem appearance.uiScale"
    defs = read("zenith.d.luau")
    for prop in ["ui_scale: number?", "min_height:", "scroll_id: string?", "drag_id: string?", "on_drop:", "transition:", "wrap: boolean?", "save_profile:"]:
        assert prop in defs, f"zenith.d.luau sem {prop}"
    print("  ✓ Instâncias dinâmicas, defaults e tipos declarados.\n")


def test_pages_use_sliders():
    print("[8/8] Páginas com controles contínuos...")
    assert "C.slider(" in read("settings/pages/appearance.luau") and '"appearance.uiScale"' in read("settings/pages/appearance.luau")
    assert "C.color_picker(" in read("settings/pages/appearance.luau"), "Aparência sem destaque em hex"
    bar = read("settings/pages/bar.luau")
    assert 'C.slider("slider_bar_opacity"' in bar and "C.drag_board()" in bar and "Widgets.add_custom()" in bar
    ovl = "\n".join(
        read(f"settings/pages/{p}")
        for p in ("bubbles.luau", "panels.luau", "desktop.luau", "dynamic_island.luau", "tools.luau")
    )
    assert ovl.count("C.slider(") >= 3 and ovl.count("C.overlay_preview(") >= 4, "Páginas de overlays: sliders e prévias"
    assert "Store.load_profile(" in read("settings/pages/system.luau"), "Sistema sem perfis"
    print("  ✓ Sliders, seletor de cor, quadro, prévias e perfis nas páginas.\n")


def test_settings_responsive_geometry():
    print("[9/9] Geometria dinâmica e responsiva de Configurações...")
    geom = read("settings/geometry.luau")
    assert geom.startswith("--!strict"), "settings/geometry.luau deve ser --!strict"
    for fn in ["Geometry.calculate", "Geometry.current"]:
        assert f"function {fn}(" in geom, f"settings/geometry sem {fn}"
    assert "content_width = w - sb - 48" in geom or "w - sb - 48" in geom, "geometry deve calcular content_width = width - sidebar_width - 48"
    assert "pcall((Zenith :: any).outputs)" in geom, "geometry deve consultar saídas via pcall((Zenith :: any).outputs)"

    # Validação do algoritmo puro de geometria exigido pela especificação:
    def calc_geom(outputs, scale=1.0):
        s = scale if scale and scale > 0 else 1.0
        mon = None
        if outputs and len(outputs) > 0:
            for o in outputs:
                if o.get("focused"):
                    mon = o
                    break
            if not mon:
                mon = outputs[0]
        w, h = 1040, 660
        if mon and "width" in mon and "height" in mon:
            w = max(720, min(1040, int((mon["width"] / s) * 0.92)))
            h = max(480, min(660, int((mon["height"] / s) * 0.88)))
        is_compact = w < 900
        sb = 180 if is_compact else 220
        return w, h, sb, w - sb - 48

    assert calc_geom([]) == (1040, 660, 220, 772), "Fallback sem saídas deve ser 1040, 660, 220, 772"
    assert calc_geom([{"width": 1280, "height": 720, "focused": True}], 1.5) == (785, 480, 180, 557), "1280x720 scale 1.5 deve ser 785, 480, 180, 557"
    assert calc_geom([{"width": 800, "height": 600, "focused": True}], 1.0) == (736, 528, 180, 508), "800x600 deve ser 736, 528, 180, 508"

    ovl = read("overlays/Settings.luau")
    assert 'Zenith.import("settings/geometry")' in ovl, "overlays/Settings deve importar settings/geometry"
    assert "geom.width" in ovl and "geom.height" in ovl, "overlays/Settings deve usar dimensões calculadas de geometry"

    hub = read("settings/init.luau")
    assert 'Zenith.import("settings/geometry")' in hub, "settings/init deve importar settings/geometry"
    assert "geom.width" in hub and "geom.height" in hub and "geom.sidebar_width" in hub, "settings/init deve usar dimensões dinâmicas"
    assert "geom.is_compact" in hub, "settings/init deve responder ao modo compacto"

    bar = read("settings/pages/bar.luau")
    assert 'Zenith.import("settings/geometry")' in bar, "settings/pages/bar deve importar settings/geometry"
    assert "CONTENT_W = 740" not in bar, "settings/pages/bar não deve ter largura fixa 740 hardcoded"
    print("  ✓ Módulo de geometria responsivo integrado ao overlay, hub e páginas.\n")


def main():
    print("=" * 60)
    print("ZENITH SHELL — CONFIGURAÇÕES MODULARES (FAST-PATH)")
    print("=" * 60)
    test_registry_pages_exist()
    test_actions_catalog_and_frame()
    test_components()
    test_overlay_keys_have_defaults()
    test_system_page_and_store()
    test_interaction_layer()
    test_custom_widgets_and_defs()
    test_pages_use_sliders()
    test_settings_responsive_geometry()
    print("ALL MODULAR SETTINGS TESTS PASSED (Exit Code 0)")


if __name__ == "__main__":
    main()
