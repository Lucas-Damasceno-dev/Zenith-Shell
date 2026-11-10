#!/usr/bin/env python3
"""
Validação estática da Tarefa 2.1 (settings_gaps §8):
1. Widget Bluetooth (bar/bluetooth.luau):
   - Suporte a bar.bluetooth.format ('icon' | 'name' | 'name_battery', default compatível com show_device/name).
   - Extração de bateria de devices[].battery de Zenith.Services.Bluetooth().
   - Formatação name_battery com nome e porcentagem de carga do periférico ativo.
   - Bateria baixa (<= 20%) destacada com Theme.warning no ícone e texto.
   - Tooltip listando dispositivos conectados com indicação de bateria.
2. Página de Configurações (settings/pages/bluetooth.luau):
   - Seletor C.chips para bar.bluetooth.format com as 3 opções (icon, name, name_battery).
   - Preservação dos controles e IDs existentes (toggle_bluetooth_show_device, toggle_bluetooth_hide_off).
   - Validação de estrito Luau (--!strict) em ambos os módulos.
"""

import os
import re

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def read_file(rel_path: str) -> str:
    path = os.path.join(CONFIG_DIR, rel_path)
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def test_bar_bluetooth_widget():
    print("[1/2] bar/bluetooth.luau...")
    src = read_file("bar/bluetooth.luau")

    # Strict typing e identificador raiz
    assert src.startswith("--!strict"), "bar/bluetooth.luau deve iniciar com --!strict"
    assert '"zenith_bluetooth_widget"' in src, "ID raiz zenith_bluetooth_widget deve estar presente"

    # Leitura e suporte a bar.bluetooth.format
    assert '"bar.bluetooth.format"' in src, "Chave bar.bluetooth.format deve ser consultada via Store.get"
    assert '"name_battery"' in src, "Formato name_battery deve ser suportado"
    assert '"icon"' in src, "Formato icon deve ser suportado"
    assert '"name"' in src, "Formato name deve ser suportado"

    # Leitura de bateria dos dispositivos do serviço Bluetooth
    assert "snap.devices" in src or "d.battery" in src, "Deve iterar sobre devices e extrair battery"
    assert "tonumber(d.battery)" in src, "Deve converter bateria de forma segura com tonumber"

    # Regra de bateria baixa (<= 20) usando Theme.warning
    assert "<= 20" in src, "Limiar de bateria baixa (<= 20%) deve ser verificado"
    assert "Theme.warning" in src, "Theme.warning deve ser aplicado quando bateria baixa"

    # Elementos de UI
    assert '"bluetooth_widget_icon"' in src, "ID bluetooth_widget_icon deve estar presente"
    assert '"bluetooth_widget_text"' in src, "ID bluetooth_widget_text deve estar presente"

    # Tooltip informativa com lista de dispositivos conectados e bateria
    assert "tooltip" in src, "Tooltip deve ser gerada para o frame"
    assert "•" in src, "Tooltip deve listar dispositivos com marcadores"

    print("  ✓ bar/bluetooth.luau suporta format (icon/name/name_battery), devices.battery e Theme.warning.")


def test_settings_bluetooth_page():
    print("[2/2] settings/pages/bluetooth.luau...")
    src = read_file("settings/pages/bluetooth.luau")

    # Strict typing e ID da página
    assert src.startswith("--!strict"), "settings/pages/bluetooth.luau deve iniciar com --!strict"
    assert '"settings_page_bluetooth"' in src, "ID settings_page_bluetooth ausente"

    # Chips de bar.bluetooth.format
    assert 'C.chips("chip_bluetooth_format_"' in src, "C.chips para bar.bluetooth.format deve estar presente"
    assert '"bar.bluetooth.format"' in src, "Chave bar.bluetooth.format referenciada nos chips"
    assert 'value = "icon"' in src, "Opção icon deve estar presente nos chips"
    assert 'value = "name"' in src, "Opção name deve estar presente nos chips"
    assert 'value = "name_battery"' in src, "Opção name_battery deve estar presente nos chips"

    # Preservação de toggles e IDs existentes
    assert '"toggle_bluetooth_show_device"' in src, "Toggle toggle_bluetooth_show_device deve ser preservado"
    assert '"toggle_bluetooth_hide_off"' in src, "Toggle toggle_bluetooth_hide_off deve ser preservado"
    assert '"bar.bluetooth.show_device"' in src, "Chave bar.bluetooth.show_device deve ser preservada"
    assert '"bar.bluetooth.hide_when_off"' in src, "Chave bar.bluetooth.hide_when_off deve ser preservada"

    print("  ✓ settings/pages/bluetooth.luau expõe C.chips de formato e preserva toggles existentes.")


def main():
    test_bar_bluetooth_widget()
    test_settings_bluetooth_page()
    print("\nTODOS OS ASSERTS DE S21_BLUETOOTH PASSARAM COM SUCESSO!")


if __name__ == "__main__":
    main()
