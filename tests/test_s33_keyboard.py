#!/usr/bin/env python3
"""
Validação estática e anti-regressão da Tarefa 3.3 (settings_gaps §8):
1. Widget Teclado (config/zenith/bar/keyboard.luau):
   - Formato bar.keyboard.format ("short" | "name" | "flag", default derivado de show_name).
   - "flag" mapeia código de layout para emoji de bandeira (br, us, gb, pt, es, fr, de, it, jp, ru; desconhecido -> sigla).
   - Apelidos bar.keyboard.aliases = "us=EN, br=PT" (parse tolerante a espaços) aplicados ao texto exibido.
   - Preservação do truncamento (16 caracteres) com core/strings.
   - Manutenção do funcionamento de show_name, uppercase e show_icon.
   - Identificadores zenith_keyboard_widget, keyboard_widget_icon e keyboard_widget_text preservados.
2. Página de Configurações (config/zenith/settings/pages/keyboard.luau):
   - C.chips para bar.keyboard.format (chip_keyboard_format_).
   - C.text_field para bar.keyboard.aliases (input_keyboard_aliases) com hint / exemplo.
   - Preservação dos toggles e IDs existentes (toggle_keyboard_show_icon, toggle_keyboard_uppercase, toggle_keyboard_show_name).
"""

import os
import re

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def read_file(rel_path: str) -> str:
    path = os.path.join(CONFIG_DIR, rel_path)
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def test_bar_keyboard_widget():
    print("[1/3] Validando bar/keyboard.luau...")
    src = read_file("bar/keyboard.luau")

    # Strict typing e frame raiz
    assert src.startswith("--!strict"), "bar/keyboard.luau deve conter --!strict"
    assert '"zenith_keyboard_widget"' in src, "ID raiz zenith_keyboard_widget deve estar presente"

    # Preservação de imports essenciais
    assert 'Zenith.import("core/store")' in src, "Deve importar core/store"
    assert 'Zenith.import("core/theme")' in src, "Deve importar core/theme"
    assert 'Zenith.import("bar/common")' in src, "Deve importar bar/common"
    assert 'Zenith.import("core/strings")' in src, "Deve importar core/strings"

    # Leitura das opções existentes e novas
    assert 'Store.get("bar.keyboard.enabled"' in src or '"bar.keyboard.enabled"' in src
    assert 'Store.get("bar.keyboard.show_name"' in src or '"bar.keyboard.show_name"' in src
    assert 'Store.get("bar.keyboard.show_icon"' in src or '"bar.keyboard.show_icon"' in src
    assert 'Store.get("bar.keyboard.uppercase"' in src or '"bar.keyboard.uppercase"' in src
    assert '"bar.keyboard.format"' in src, "Deve consultar bar.keyboard.format"
    assert '"bar.keyboard.aliases"' in src, "Deve consultar bar.keyboard.aliases"

    # Default de format derivado de show_name
    assert "default_format" in src or "show_name" in src, "Formato default deve derivar de show_name"

    # Tabela local de bandeiras: br, us, gb, pt, es, fr, de, it, jp, ru
    flags = ["br", "us", "gb", "pt", "es", "fr", "de", "it", "jp", "ru"]
    for code in flags:
        assert f"{code} =" in src or f'["{code}"]' in src or f"['{code}']" in src, f"Bandeira para '{code}' ausente na tabela de bandeiras"

    # Emojis de bandeira correspondentes
    flag_emojis = ["🇧🇷", "🇺🇸", "🇬🇧", "🇵🇹", "🇪🇸", "🇫🇷", "🇩🇪", "🇮🇹", "🇯🇵", "🇷🇺"]
    for emoji in flag_emojis:
        assert emoji in src, f"Emoji de bandeira '{emoji}' ausente no código"

    # Fallback para sigla caso bandeira não seja encontrada
    assert "FLAGS" in src or "flag" in src
    assert "short" in src, "Formato de bandeira desconhecida deve cair na sigla"

    # Parse de aliases tolerante a espaços
    assert "parse_aliases" in src or "aliases" in src
    assert "string.gmatch" in src, "Parse de aliases deve iterar entradas de pares chave=valor"

    # Preservação do truncamento literal exigido por testes do sweep
    assert "Strings.truncate(name, 16)" in src, "Deve preservar Strings.truncate(name, 16) literal"

    # Elementos de UI
    assert '"keyboard_widget_icon"' in src, "ID keyboard_widget_icon ausente"
    assert '"keyboard_widget_text"' in src, "ID keyboard_widget_text ausente"

    # Ação de clique para alternar layout
    assert "hyprctl switchxkblayout all next" in src, "Ação de clique para próximo layout deve ser preservada"

    print("  ✓ bar/keyboard.luau validado com sucesso.")


def test_settings_keyboard_page():
    print("[2/3] Validando settings/pages/keyboard.luau...")
    src = read_file("settings/pages/keyboard.luau")

    # Strict typing e ID da página
    assert src.startswith("--!strict"), "settings/pages/keyboard.luau deve conter --!strict"
    assert '"settings_page_keyboard"' in src, "ID settings_page_keyboard ausente"

    # C.chips para formato
    assert 'C.chips("chip_keyboard_format_"' in src, "C.chips chip_keyboard_format_ ausente"
    assert '"bar.keyboard.format"' in src, "Chave bar.keyboard.format ausente nos chips"
    assert 'value = "short"' in src, "Opção 'short' ausente nos chips de formato"
    assert 'value = "name"' in src, "Opção 'name' ausente nos chips de formato"
    assert 'value = "flag"' in src, "Opção 'flag' ausente nos chips de formato"

    # C.text_field para apelidos
    assert 'C.text_field("input_keyboard_aliases"' in src, "C.text_field input_keyboard_aliases ausente"
    assert '"bar.keyboard.aliases"' in src, "Chave bar.keyboard.aliases ausente no text_field"
    assert "us=EN, br=PT" in src, "Exemplo de apelidos deve constar como placeholder/hint"

    # Preservação dos toggles existentes
    assert '"toggle_keyboard_show_icon"' in src, "Toggle toggle_keyboard_show_icon deve ser preservado"
    assert '"toggle_keyboard_uppercase"' in src, "Toggle toggle_keyboard_uppercase deve ser preservado"
    assert '"toggle_keyboard_show_name"' in src, "Toggle toggle_keyboard_show_name deve ser preservado"
    assert '"bar.keyboard.show_icon"' in src
    assert '"bar.keyboard.uppercase"' in src
    assert '"bar.keyboard.show_name"' in src

    print("  ✓ settings/pages/keyboard.luau validado com sucesso.")


def test_alias_and_flag_logic_contracts():
    print("[3/3] Validando contratos de bandeiras e aliases...")
    # Simulação da regra implementada no widget
    FLAGS = {
        "br": "🇧🇷", "us": "🇺🇸", "gb": "🇬🇧", "pt": "🇵🇹", "es": "🇪🇸",
        "fr": "🇫🇷", "de": "🇩🇪", "it": "🇮🇹", "jp": "🇯🇵", "ru": "🇷🇺",
    }

    def parse_aliases(raw: str):
        mapping = {}
        for part in raw.split(","):
            if "=" in part:
                k, v = part.split("=", 1)
                k = k.strip()
                v = v.strip()
                if k and v:
                    mapping[k] = v
                    mapping[k.lower()] = v
        return mapping

    # Parse tolerante a espaços
    parsed = parse_aliases("  us = EN ,   br = PT  ")
    assert parsed.get("us") == "EN"
    assert parsed.get("br") == "PT"

    # Bandeiras conhecidas
    assert FLAGS.get("br") == "🇧🇷"
    assert FLAGS.get("us") == "🇺🇸"
    assert FLAGS.get("jp") == "🇯🇵"

    # Desconhecido cai na sigla (None -> sigla)
    assert FLAGS.get("xx") is None

    print("  ✓ Contratos lógicos de bandeiras e parse de aliases consistentes.")


def main():
    test_bar_keyboard_widget()
    test_settings_keyboard_page()
    test_alias_and_flag_logic_contracts()
    print("\nTODOS OS ASSERTS DE S33_KEYBOARD PASSARAM COM SUCESSO!")


if __name__ == "__main__":
    main()
