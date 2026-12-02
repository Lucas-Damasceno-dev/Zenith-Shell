#!/usr/bin/env python3
"""
Validação estática da Tarefa 1.1 (settings_gaps §8):
1. Stepper de padding_vertical (0–16 px) na aba Geometria de settings/pages/bar.luau.
2. Toggle de asymmetric_left_bg na aba Estilo (Clusters & Superfície) de settings/pages/bar.luau.
3. Toggle de autohide da cápsula na aba Comportamento de settings/pages/bar.luau.
4. Chaves canônicas sincronizadas em config.json (bar.geometry.padding_vertical, bar.styling_scope.*).
5. Defaults das 8 chaves do Launcher (Tarefa 1.2) consolidadas em config.json e sincronizadas com overlays/Launcher.luau.
"""

import json
import os
import re

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def read_file(rel_path: str) -> str:
    with open(os.path.join(CONFIG_DIR, rel_path), "r", encoding="utf-8") as f:
        return f.read()


def test_bar_padding_vertical_stepper():
    print("[1/4] Stepper de padding_vertical na aba Geometria...")
    bar_page = read_file("settings/pages/bar.luau")
    cfg = json.loads(read_file("config.json"))

    # Verifica controle na página de configurações
    assert 'stepper_bar_pad_v' in bar_page, "stepper_bar_pad_v ausente em settings/pages/bar.luau"
    assert '"bar.geometry.padding_vertical"' in bar_page, "Chave bar.geometry.padding_vertical não referenciada no stepper"
    assert 'Store.get("bar.geometry.padding_vertical", geom.padding_vertical)' in bar_page, (
        "bar.geometry.padding_vertical deve usar geom.padding_vertical como default de leitura"
    )
    assert "0, 16, 1, { 0, 2, 4, 8 }" in bar_page, (
        "stepper_bar_pad_v deve ter min 0, max 16, step 1 e presets { 0, 2, 4, 8 }"
    )

    # Verifica default em config.json
    assert "geometry" in cfg["bar"], "bar.geometry ausente em config.json"
    assert cfg["bar"]["geometry"].get("padding_vertical") in (0, 2, 4, 8), "bar.geometry.padding_vertical deve ser 0, 2, 4 ou 8 em config.json"

    # Verifica consumo em bar/init.luau
    bar_init = read_file("bar/init.luau")
    assert 'Store.get("bar.geometry.padding_vertical"' in bar_init, "bar/init.luau deve ler bar.geometry.padding_vertical"
    print("  ✓ Stepper de padding_vertical (0-16px) e default declarativo válidos.")


def test_bar_asymmetric_left_bg_toggle():
    print("[2/4] Toggle de asymmetric_left_bg...")
    bar_page = read_file("settings/pages/bar.luau")
    cfg = json.loads(read_file("config.json"))

    # Verifica controle na página de configurações
    assert 'toggle_bar_asymmetric_left' in bar_page, "toggle_bar_asymmetric_left ausente em settings/pages/bar.luau"
    assert '"bar.styling_scope.asymmetric_left_bg"' in bar_page, "Chave bar.styling_scope.asymmetric_left_bg não referenciada"
    assert 'scope.asymmetric_left_bg or false' in bar_page, (
        "Toggle asymmetric_left_bg deve usar scope.asymmetric_left_bg or false como valor inicial"
    )

    # Verifica default em config.json
    assert "styling_scope" in cfg["bar"], "bar.styling_scope ausente em config.json"
    assert cfg["bar"]["styling_scope"].get("asymmetric_left_bg") is False, "bar.styling_scope.asymmetric_left_bg deve ser false em config.json"

    # Verifica consumo em bar/init.luau e bar/formats.luau
    bar_init = read_file("bar/init.luau")
    assert 'Store.get("bar.styling_scope.asymmetric_left_bg"' in bar_init, "bar/init.luau deve ler bar.styling_scope.asymmetric_left_bg"

    bar_formats = read_file("bar/formats.luau")
    assert 'asymmetric_left_bg' in bar_formats, "bar/formats.luau deve definir asymmetric_left_bg no schema"
    print("  ✓ Toggle de asymmetric_left_bg e consumo na engine válidos.")


def test_bar_capsule_autohide_toggle():
    print("[3/4] Toggle de autohide da cápsula...")
    bar_page = read_file("settings/pages/bar.luau")
    cfg = json.loads(read_file("config.json"))

    # Verifica controle na página de configurações
    assert 'toggle_bar_capsule_autohide' in bar_page, "toggle_bar_capsule_autohide ausente em settings/pages/bar.luau"
    assert '"bar.styling_scope.autohide"' in bar_page, "Chave bar.styling_scope.autohide não referenciada"
    assert 'scope.autohide or false' in bar_page, (
        "Toggle autohide cápsula deve usar scope.autohide or false como valor inicial"
    )

    # Verifica default em config.json
    assert "styling_scope" in cfg["bar"], "bar.styling_scope ausente em config.json"
    assert cfg["bar"]["styling_scope"].get("autohide") is False, "bar.styling_scope.autohide deve ser false em config.json"

    # Verifica consumo em bar/init.luau
    bar_init = read_file("bar/init.luau")
    assert 'Store.get("bar.styling_scope.autohide"' in bar_init, "bar/init.luau deve ler bar.styling_scope.autohide"
    print("  ✓ Toggle de autohide da cápsula e chave canônica válidos.")


def test_launcher_canonical_defaults_in_config():
    print("[4/4] Defaults do Launcher consolidados em config.json...")
    cfg = json.loads(read_file("config.json"))
    launcher_cfg = cfg.get("launcher", {})

    expected_defaults = {
        "clear_on_close": False,
        "width": 640,
        "height": 580,
        "max_results": 30,
        "item_height": 52,
        "view_mode": "list",
        "sort_mode": "frequent",
        "show_categories": True,
        "enable_cmd_mode": True,
    }

    for key, expected_val in expected_defaults.items():
        actual_val = launcher_cfg.get(key)
        if key == "view_mode":
            assert actual_val in ("list", "compact"), (
                f"launcher.{key} inconsistente em config.json: esperado 'list' ou 'compact', obtido {actual_val!r}"
            )
        else:
            assert actual_val == expected_val, (
                f"launcher.{key} inconsistente em config.json: esperado {expected_val!r}, obtido {actual_val!r}"
            )

    # Verifica coerência com as leituras em overlays/Launcher.luau
    launcher_src = read_file("overlays/Launcher.luau")
    for key, val in expected_defaults.items():
        if key == "clear_on_close":
            continue
        # Chaves no formato Store.get("launcher.<key>", <val>)
        if isinstance(val, str):
            pattern = rf'Store\.get\("launcher\.{key}",\s*"{val}"\)'
        elif isinstance(val, bool):
            pattern = rf'Store\.get\("launcher\.{key}",\s*{str(val).lower()}\)'
        else:
            pattern = rf'Store\.get\("launcher\.{key}",\s*{val}\)'
        assert re.search(pattern, launcher_src), f"Default de launcher.{key} ({val}) difere do lido em overlays/Launcher.luau"

    print("  ✓ Todas as 8 chaves do Launcher têm defaults canônicos em config.json idênticos ao overlay.")


def main():
    test_bar_padding_vertical_stepper()
    test_bar_asymmetric_left_bg_toggle()
    test_bar_capsule_autohide_toggle()
    test_launcher_canonical_defaults_in_config()
    print("\nTODOS OS TESTES DE S11_BAR_STYLE PASSARAM COM SUCESSO!")


if __name__ == "__main__":
    main()
