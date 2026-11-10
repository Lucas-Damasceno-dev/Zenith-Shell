#!/usr/bin/env python3
"""
Validação estática da Tarefa 4.2 (settings_gaps_round2 §8):
1. Widget de Rede (bar/network.luau):
   - Strict typing (--!strict).
   - Suporte a bar.network.show_signal (Store.get("bar.network.show_signal", false) == true).
   - Formatação com porcentagem (%d%%) do sinal Wi-Fi anexada ao rótulo quando conectado por Wi-Fi.
   - Preservação do suporte a label_mode ('name', 'ip', 'none') e Strings.truncate(label, max_chars).
   - Tooltip exibindo intensidade de sinal quando disponível.
   - Zero invocação de serviços externos no render além de Network (deps de bar/widgets).
2. Página de Configurações (settings/pages/network.luau):
   - Strict typing (--!strict).
   - Toggle C.toggle com id "toggle_network_show_signal" associado à chave "bar.network.show_signal" (default false).
   - Preservação dos controles e chips existentes (chip_network_label_, chip_network_chars_).
"""

import os

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def read_file(rel_path: str) -> str:
    path = os.path.join(CONFIG_DIR, rel_path)
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def test_bar_network_widget():
    print("[1/2] bar/network.luau...")
    src = read_file("bar/network.luau")

    # Strict typing e ID raiz
    assert src.startswith("--!strict"), "bar/network.luau deve iniciar com --!strict"
    assert '"zenith_network_widget"' in src, "ID raiz zenith_network_widget deve estar presente"

    # Leitura de bar.network.show_signal com default false
    assert '"bar.network.show_signal"' in src, "Chave bar.network.show_signal deve ser lida via Store.get"
    assert 'Store.get("bar.network.show_signal", false)' in src, "Default de bar.network.show_signal deve ser false"

    # Lógica de sinal Wi-Fi
    assert 'kind == "wifi"' in src, "Deve verificar se tipo de conexão é wifi para anexar sinal"
    assert '"%d%%"' in src, "Deve formatar sinal em porcentagem (%d%%)"
    assert "show_signal" in src, "Variável show_signal deve ser checada"

    # Preservação de truncamento e controles de texto
    assert 'Strings.truncate(label, max_chars)' in src, "Deve manter truncamento de texto Strings.truncate(label, max_chars)"
    assert 'truncate = true' in src, "Deve manter propriedade truncate = true"
    assert '"bar.network.label_mode"' in src, "Deve preservar bar.network.label_mode"
    assert '"bar.network.max_chars"' in src, "Deve preservar bar.network.max_chars"

    # Tooltip com informação de sinal
    assert "Sinal: %d%%" in src, "Tooltip deve conter informação de sinal em porcentagem"
    assert 'signal > 0' in src or 'kind == "wifi"' in src, "Tooltip deve exibir sinal quando disponível"

    # Não chama serviços pesados novos no render (sem WifiScan no widget)
    assert 'Common.service("WifiScan")' not in src, "Widget não deve chamar WifiScan no render"
    assert 'Zenith.Services.WifiScan' not in src, "Widget não deve chamar WifiScan no render"

    print("  ✓ bar/network.luau suporta show_signal, formata Wi-Fi com %d%% e preserva contratos.")


def test_settings_network_page():
    print("[2/2] settings/pages/network.luau...")
    src = read_file("settings/pages/network.luau")

    # Strict typing e ID da página
    assert src.startswith("--!strict"), "settings/pages/network.luau deve iniciar com --!strict"
    assert '"settings_page_network"' in src, "ID settings_page_network deve estar presente"

    # Toggle de intensidade de sinal
    assert '"toggle_network_show_signal"' in src, "Toggle toggle_network_show_signal deve estar presente"
    assert '"bar.network.show_signal"' in src, "Chave bar.network.show_signal deve ser associada ao toggle"
    assert 'C.toggle("toggle_network_show_signal", "bar.network.show_signal", false' in src, (
        "C.toggle deve configurar toggle_network_show_signal com chave bar.network.show_signal e default false"
    )

    # Preservação de controles existentes
    assert '"chip_network_label_"' in src, "Chips de modo de rótulo devem ser preservados"
    assert '"chip_network_chars_"' in src, "Chips de max_chars devem ser preservados"
    assert '"preview_network"' in src, "Prévia preview_network deve ser preservada"
    assert '"network_showcase_banner"' in src, "Banner de showcase deve ser preservado"

    print("  ✓ settings/pages/network.luau inclui toggle_network_show_signal e preserva controles.")


def main():
    test_bar_network_widget()
    test_settings_network_page()
    print("\nTODOS OS ASSERTS DE R32_NETWORK_SIGNAL PASSARAM COM SUCESSO!")


if __name__ == "__main__":
    main()
