#!/usr/bin/env python3
"""Paridade Quickshell -> Zenith: Tradutor (TranslatorPopup.qml + scripts/ui/translator.sh)."""
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SRC = os.path.join(ROOT, "config", "zenith", "overlays", "Translator.luau")


def main():
    src = open(SRC, encoding="utf-8").read()
    assert src.startswith("--!strict")
    assert "Overlay.window(" in src and "Overlay.register(" in src
    # Mesmo backend da Quickshell: Google Translate (gtx) via curl + jq, trans como alternativa
    assert "translate.googleapis.com/translate_a/single?client=gtx" in src
    assert "trans -b" in src
    # Texto e idiomas como argumentos posicionais, nunca concatenados no script
    assert 'Zenith.spawn("bash", { "-c", TRANSLATION_SCRIPT, "--", trimmed, t_lang, s_lang }' in src
    # Sem traduções fictícias de fallback
    assert "[Offline]" not in src and "Olá" not in src
    # Clipboard/seleção sem shell
    assert 'Zenith.spawn("wl-paste"' in src
    for lang in ('"pt"', '"en"', '"es"'):
        assert lang in src
    print("ALL QUICKSHELL TRANSLATOR PARITY TESTS PASSED (Exit Code 0)")


if __name__ == "__main__":
    main()
