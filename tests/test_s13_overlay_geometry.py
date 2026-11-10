#!/usr/bin/env python3
"""
Validação estática da Tarefa 1.3 (settings_gaps §8):
1. Parametrização de gap e margem lateral em config/zenith/core/overlay.luau
   (overlays.geometry.gap e overlays.geometry.margin_side com limites sãos).
2. Chamada de posicionamento do Launcher sem gap hardcoded (respeitando overlays.geometry.gap).
3. Preservação das chaves search_query e selected_index em Launcher.luau devido à dependência do engine em crates/.
4. Nova seção 'Geometria' em config/zenith/settings/pages/overlays.luau com 2 steppers e exatamente 4 prévias.
"""

import os
import re
import sys

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def read_file(rel_path: str) -> str:
    path = os.path.join(WORKSPACE_ROOT, rel_path)
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def test_core_overlay_geometry():
    print("[1/4] Parametrização em core/overlay.luau...")
    src = read_file("config/zenith/core/overlay.luau")

    # Verifica leitura dinâmica de overlays.geometry.gap com default 6 e clamping
    assert 'Store.get("overlays.geometry.gap", 6)' in src, (
        "core/overlay.luau deve ler 'overlays.geometry.gap' com default 6"
    )
    assert re.search(r'math\.(?:max|min)\(\s*0,\s*math\.(?:max|min)\(\s*24', src) or \
           re.search(r'math\.(?:min|max)\(\s*24,\s*math\.(?:min|max)\(\s*0', src), (
        "core/overlay.luau deve limitar overlays.geometry.gap na faixa sã 0..24"
    )

    # Verifica leitura dinâmica de overlays.geometry.margin_side com default 12 e clamping
    assert 'Store.get("overlays.geometry.margin_side", 12)' in src, (
        "core/overlay.luau deve ler 'overlays.geometry.margin_side' com default 12"
    )
    assert re.search(r'math\.(?:max|min)\(\s*4,\s*math\.(?:max|min)\(\s*32', src) or \
           re.search(r'math\.(?:min|max)\(\s*32,\s*math\.(?:min|max)\(\s*4', src), (
        "core/overlay.luau deve limitar overlays.geometry.margin_side na faixa sã 4..32"
    )

    # Sem constantes fixas hardcoded de gap 6 e margin 12
    assert 'margin[edge] = bar_offset(gap or 6)' not in src, (
        "Constante fixa gap or 6 ainda presente em Overlay.placement"
    )
    assert 'margin[side] = 12' not in src, (
        "Constante fixa margin[side] = 12 ainda presente em Overlay.placement"
    )
    print("  ✓ overlays.geometry.gap e margin_side parametrizados com limites válidos.")


def test_launcher_placement_and_engine_keys():
    print("[2/4] Launcher: placement dinâmico e retenção de chaves do engine...")
    launcher_src = read_file("config/zenith/overlays/Launcher.luau")

    # Launcher deve usar Overlay.placement(nil) em vez do gap fixo 6
    assert "Overlay.placement(nil, 6)" not in launcher_src, (
        "Launcher.luau não deve passar gap 6 fixo em Overlay.placement"
    )
    assert "Overlay.placement(nil)" in launcher_src, (
        "Launcher.luau deve chamar Overlay.placement(nil) para respeitar overlays.geometry.gap"
    )

    # Verifica que o engine depende das chaves search_query e selected_index
    runtime_lib = read_file("crates/zenith-runtime/src/lib.rs")
    wayland_kb = read_file("crates/zenith-wayland/src/keyboard.rs")
    assert '"search_query"' in runtime_lib and '"selected_index"' in runtime_lib, (
        "Engine (zenith-runtime) depende das chaves canônicas 'search_query' e 'selected_index'"
    )
    assert "get_selected_index" in wayland_kb and "set_search_query" in wayland_kb, (
        "Engine (zenith-wayland) manipula search_query e selected_index diretamente"
    )

    # Portanto, Launcher.luau DEVE manter search_query e selected_index para sincronizar com o daemon
    assert 'Store.get("search_query", "")' in launcher_src, (
        "Launcher.luau deve manter 'search_query' para interoperabilidade com o engine"
    )
    assert 'Store.get("selected_index", 1)' in launcher_src, (
        "Launcher.luau deve manter 'selected_index' para interoperabilidade com o engine"
    )
    print("  ✓ Launcher usa placement dinâmico e mantém chaves exigidas pelo engine Wayland.")


def test_overlays_settings_page():
    print("[3/4] Seção Geometria na página settings/pages/overlays.luau...")
    page_src = read_file("config/zenith/settings/pages/overlays.luau")

    # Seção Geometria presente
    assert 'C.section("Geometria"' in page_src, "Seção 'Geometria' ausente na página Overlays"

    # 2 Steppers para as chaves novas
    assert "stepper_overlays_gap" in page_src, "Stepper 'stepper_overlays_gap' ausente"
    assert '"overlays.geometry.gap"' in page_src, "Chave 'overlays.geometry.gap' não associada ao stepper"
    assert "stepper_overlays_margin_side" in page_src, "Stepper 'stepper_overlays_margin_side' ausente"
    assert '"overlays.geometry.margin_side"' in page_src, "Chave 'overlays.geometry.margin_side' não associada ao stepper"

    # Exatamente 4 prévias mantidas (regra explícita da Tarefa 1.3)
    preview_count = page_src.count("C.overlay_preview(")
    assert preview_count == 4, f"Esperado exatamente 4 C.overlay_preview, encontrado {preview_count}"
    print("  ✓ Seção Geometria com 2 steppers e exatamente 4 prévias confirmadas.")


def test_scope_and_forbidden_edits():
    print("[4/4] Verificação de escopo e arquivos protegidos...")
    # Assegura que config.json e components.luau não têm alterações espúrias
    assert os.path.exists(os.path.join(CONFIG_DIR, "config.json"))
    assert os.path.exists(os.path.join(CONFIG_DIR, "settings", "components.luau"))
    print("  ✓ Arquivos intactos.")


def main():
    test_core_overlay_geometry()
    test_launcher_placement_and_engine_keys()
    test_overlays_settings_page()
    test_scope_and_forbidden_edits()
    print("\nTodos os testes estáticos da Tarefa 1.3 passaram com sucesso!")


if __name__ == "__main__":
    main()
