#!/usr/bin/env python3
"""
Testes automatizados para a Tarefa 2.3: Catálogo e modelos de widget personalizado.
Valida:
1. config/zenith/settings/pages/custom.luau (--!strict, ausência de hex/tamanhos literais, imports).
2. Ponto de entrada e descoberta do catálogo quando nenhuma instância está selecionada ou nenhuma existe.
3. Botão "Criar widget" chamando Widgets.add_custom() e navegando para a nova instância.
4. Presença de 4-6 modelos prontos (uptime, IP público, VPN, CPU temp, atualizações, clima) com IDs estáveis.
5. Aplicação de modelos preenchendo bar.custom_<n>.{command,interval_s,icon,label} sem executar comandos na criação/prévia.
6. Preservação de todos os controles e IDs da página de edição de instância individual.
"""

import os
import re
import sys

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")
PAGE_PATH = os.path.join(CONFIG_DIR, "settings", "pages", "custom.luau")


def read_page_source() -> str:
    assert os.path.isfile(PAGE_PATH), f"Arquivo não encontrado: {PAGE_PATH}"
    with open(PAGE_PATH, "r", encoding="utf-8") as f:
        return f.read()


def test_strict_and_hygiene():
    print("[1/5] Validando tipagem, convenções e tokens de design...")
    src = read_page_source()

    assert src.startswith("--!strict"), "custom.luau deve iniciar com --!strict"

    # Imports essenciais
    assert 'Zenith.import("core/store")' in src, "Import core/store ausente"
    assert 'Zenith.import("core/theme")' in src, "Import core/theme ausente"
    assert 'Zenith.import("settings/components")' in src, "Import settings/components ausente"
    assert 'Zenith.import("bar/widgets")' in src, "Import bar/widgets ausente"

    # Ausência de hex fixo
    hex_matches = re.findall(r'["\']#[0-9a-fA-F]{3,8}["\']', src)
    assert not hex_matches, f"Cores hex literais encontradas: {hex_matches}"

    # Ausência de literais de font_size e border_radius numéricos fixos
    bad_font = re.findall(r'font_size\s*=\s*\d+', src)
    assert not bad_font, f"font_size numérico fixo encontrado: {bad_font}"
    bad_radius = re.findall(r'border_radius\s*=\s*\d+', src)
    assert not bad_radius, f"border_radius numérico fixo encontrado: {bad_radius}"

    # Comandos NÃO devem ser executados na página de configurações / prévia
    assert "Zenith.spawn" not in src, "custom.luau não deve executar comandos diretamente (Zenith.spawn)"
    assert "maybe_run" not in src, "custom.luau não deve conter loop de execução de comandos"
    print("  ✓ Tipagem estrita, tokens de design e isolamento de execução validados.")


def test_catalog_discovery():
    print("[2/5] Validando detecção de catálogo e botão de criação de widget...")
    src = read_page_source()

    # ID da página de catálogo
    assert '"settings_page_custom"' in src, "ID de página settings_page_custom ausente"

    # Detecção se há instância selecionada e válida
    assert "Widgets.custom_ids()" in src, "custom.luau deve consultar Widgets.custom_ids() para validar instâncias"
    assert "^custom_%d+$" in src, "custom.luau deve validar padrão de ID de instância custom_<n>"

    # Botão de criar widget com rótulo 'Criar widget'
    assert '"btn_create_custom_widget"' in src, "ID btn_create_custom_widget ausente"
    assert '"Criar widget"' in src, "Rótulo 'Criar widget' ausente no botão de criação"

    # Chamada a Widgets.add_custom() e navegação
    assert "Widgets.add_custom()" in src, "Botão deve invocar Widgets.add_custom()"
    assert 'Store.set("ui.settings.category", new_id)' in src or 'Store.set("ui.settings.category",' in src, (
        "Criação deve navegar para ui.settings.category da nova instância"
    )
    print("  ✓ Ponto de entrada do catálogo e criação direta verificados.")


def test_template_catalog():
    print("[3/5] Validando catálogo de modelos prontos...")
    src = read_page_source()

    # Modelos requeridos pelo brief (4 a 6 modelos)
    required_templates = [
        ("uptime", "uptime -p"),
        ("public_ip", "ifconfig.me"),
        ("vpn", "vpn"),
        ("cpu_temp", "thermal_zone"),
        ("kernel", "uname -r"),
        ("weather", "wttr.in"),
    ]

    for tmpl_id, keyword in required_templates:
        assert f'id = "{tmpl_id}"' in src, f"Modelo {tmpl_id} não encontrado na lista de modelos"
        assert keyword in src, f"Comando com '{keyword}' esperado para modelo {tmpl_id}"

    # Validação do preenchimento das 4 chaves requeridas ao aplicar modelo
    assert '".label"' in src, "Aplicação de modelo deve definir prefix .. '.label'"
    assert '".icon"' in src, "Aplicação de modelo deve definir prefix .. '.icon'"
    assert '".command"' in src, "Aplicação de modelo deve definir prefix .. '.command'"
    assert '".interval_s"' in src, "Aplicação de modelo deve definir prefix .. '.interval_s'"

    # Card com ID estável e C.grid
    assert '"card_template_"' in src, "Cards de modelo devem possuir prefixo estável card_template_"
    assert "C.grid(" in src, "Modelos devem ser apresentados em grade via C.grid"
    print("  ✓ 6 modelos prontos e preenchimento de parâmetros validados.")


def test_existing_instances_in_catalog():
    print("[4/5] Validando listagem de instâncias existentes no catálogo...")
    src = read_page_source()

    assert "custom_existing_card_" in src, "Cards de instâncias existentes devem ter ID custom_existing_card_"
    assert "btn_edit_" in src, "Botões de edição devem ter ID btn_edit_"
    print("  ✓ Gestão de instâncias existentes no catálogo validada.")


def test_instance_editor_preservation():
    print("[5/5] Validando preservação dos controles da página de edição...")
    src = read_page_source()

    expected_controls = [
        "input_\" .. id .. \"_command",
        "slider_\" .. id .. \"_interval",
        "slider_\" .. id .. \"_chars",
        "input_\" .. id .. \"_label",
        "input_\" .. id .. \"_icon",
        "toggle_\" .. id .. \"_show_icon",
        "toggle_\" .. id .. \"_show_label",
        "btn_\" .. id .. \"_remove",
        "btn_\" .. id .. \"_catalog",
    ]

    for ctrl in expected_controls:
        assert ctrl in src, f"Controle {ctrl} ausente na página da instância"

    print("  ✓ Todos os controles da página de edição individual preservados.")


def main():
    print("=" * 60)
    print("ZENITH SHELL — TESTES DO CATÁLOGO DE WIDGET CUSTOMIZADO (R2.2)")
    print("=" * 60)

    test_strict_and_hygiene()
    test_catalog_discovery()
    test_template_catalog()
    test_existing_instances_in_catalog()
    test_instance_editor_preservation()

    print("=" * 60)
    print("TODOS OS TESTES DO CATÁLOGO PASSARAM COM SUCESSO (Exit Code 0)")
    print("=" * 60)


if __name__ == "__main__":
    main()
