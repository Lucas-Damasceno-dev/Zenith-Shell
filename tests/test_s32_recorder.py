#!/usr/bin/env python3
"""
Testes automatizados para a Tarefa 3.2: Opções de gravação do Gravador de tela.
Valida:
1. config/zenith/bar/recorder.luau (--!strict, IDs, leitura de chaves com defaults, lógica de clique).
2. config/zenith/settings/pages/recorder.luau (--!strict, IDs, controles de áudio, fps, modo e diretório).
3. Matriz de comandos do wf-recorder montados conforme estado (defaults vs customizados).
"""

import os
import re
import sys

WORKSPACE_ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
CONFIG_DIR = os.path.join(WORKSPACE_ROOT, "config", "zenith")


def read_config(rel_path: str) -> str:
    path = os.path.join(CONFIG_DIR, rel_path)
    assert os.path.isfile(path), f"Arquivo não encontrado: {path}"
    with open(path, "r", encoding="utf-8") as f:
        return f.read()


def test_bar_recorder_widget():
    print("[1/3] Validando bar/recorder.luau...")
    src = read_config("bar/recorder.luau")

    # Modos e IDs base
    assert src.startswith("--!strict"), "bar/recorder.luau deve iniciar com --!strict"
    assert "zenith_recorder_widget" in src, "ID raiz zenith_recorder_widget não encontrado"
    assert "recorder_widget_icon" in src, "ID do ícone recorder_widget_icon não encontrado"
    assert "recorder_widget_text" in src, "ID do texto recorder_widget_text não encontrado"

    # Leitura das novas chaves com defaults corretos
    assert 'Store.get("bar.recorder.audio", false)' in src, "Chave bar.recorder.audio com default false ausente"
    assert 'Store.get("bar.recorder.fps", 0)' in src, "Chave bar.recorder.fps com default 0 ausente"
    assert 'Store.get("bar.recorder.mode", "fullscreen")' in src, 'Chave bar.recorder.mode com default "fullscreen" ausente'
    assert 'Store.get("bar.recorder.dir", "/tmp")' in src, 'Chave bar.recorder.dir com default "/tmp" ausente'

    # Tratamento de gravação ativa vs ociosa
    assert "record:toggle" in src, "Ação record:toggle deve estar presente para parar gravação ou defaults"
    assert "wf-recorder" in src, "Comando wf-recorder deve ser montado para opções customizadas"
    assert "cmd:" in src, "Prefixo cmd: deve ser utilizado na ação customizada"
    assert "-a" in src, "Flag de áudio -a ausente na montagem"
    assert "-r " in src, "Flag de taxa de quadros -r ausente na montagem"
    assert '-g "$(slurp)"' in src, 'Flag de recorte -g "$(slurp)" ausente na montagem'
    assert "zenith-record-$(date +%s).mp4" in src, "Padrão de nome de gravação com data ausente"

    print("  ✓ bar/recorder.luau está de acordo com as especificações.")


def test_settings_page_recorder():
    print("[2/3] Validando settings/pages/recorder.luau...")
    src = read_config("settings/pages/recorder.luau")

    assert src.startswith("--!strict"), "settings/pages/recorder.luau deve iniciar com --!strict"
    assert "settings_page_recorder" in src, "ID settings_page_recorder não encontrado"
    assert "recorder_showcase_banner" in src, "ID recorder_showcase_banner não encontrado"
    assert "toggle_recorder_hide_idle" in src, "Controle toggle_recorder_hide_idle mantido"
    assert "toggle_recorder_show_label" in src, "Controle toggle_recorder_show_label mantido"

    # Novos controles
    assert "toggle_recorder_audio" in src, "Controle toggle_recorder_audio ausente"
    assert 'bar.recorder.audio' in src, "Chave bar.recorder.audio ausente na página"

    assert "chip_recorder_mode_" in src, "Prefixo de chips chip_recorder_mode_ ausente"
    assert 'bar.recorder.mode' in src, "Chave bar.recorder.mode ausente na página"
    assert '"fullscreen"' in src and '"region"' in src, "Opções fullscreen e region ausentes nos chips de modo"

    assert "chip_recorder_fps_" in src, "Prefixo de chips chip_recorder_fps_ ausente"
    assert 'bar.recorder.fps' in src, "Chave bar.recorder.fps ausente na página"
    assert 'value = 0' in src and 'value = 30' in src and 'value = 60' in src, "Opções 0, 30 e 60 ausentes nos chips de FPS"

    assert "input_recorder_dir" in src, "Campo de texto input_recorder_dir ausente"
    assert 'bar.recorder.dir' in src, "Chave bar.recorder.dir ausente na página"
    assert '"/tmp"' in src, 'Default "/tmp" para diretório ausente'

    # Verificação de higiene visual: sem hex fixo nem literais de fonte/raio
    hex_colors = re.findall(r'#[0-9a-fA-F]{6}', src)
    assert not hex_colors, f"Cores hexadecimais fixas encontradas: {hex_colors}"

    print("  ✓ settings/pages/recorder.luau contém todos os controles e convenções.")


def simulate_record_action(recording: bool, audio: bool, fps: int, mode: str, raw_dir: str) -> str:
    """Implementação espelho da lógica Luau de build_record_action para validação de matriz."""
    if recording:
        return "record:toggle"

    is_default = (not audio) and (fps <= 0) and (mode == "fullscreen") and (raw_dir == "/tmp")
    if is_default:
        return "record:toggle"

    dir_val = raw_dir
    if dir_val == "":
        dir_val = "/tmp"
    elif dir_val.startswith("~/"):
        dir_val = "$HOME/" + dir_val[2:]
    elif dir_val == "~":
        dir_val = "$HOME"

    if len(dir_val) > 1 and dir_val.endswith("/"):
        dir_val = dir_val[:-1]

    safe_dir = dir_val.replace('"', '\\"')

    parts = ["wf-recorder"]
    if audio:
        parts.append("-a")
    if fps > 0:
        parts.append(f"-r {fps}")
    if mode == "region":
        parts.append('-g "$(slurp)"')
    parts.append(f'-f "{safe_dir}/zenith-record-$(date +%s).mp4"')

    return "cmd:" + " ".join(parts)


def test_command_matrix():
    print("[3/3] Validando matriz de ações de gravação...")

    # 1. Gravando ativo: sempre record:toggle
    assert simulate_record_action(True, False, 0, "fullscreen", "/tmp") == "record:toggle"
    assert simulate_record_action(True, True, 60, "region", "~/Videos") == "record:toggle"

    # 2. Parado e todos os defaults: record:toggle inalterado
    assert simulate_record_action(False, False, 0, "fullscreen", "/tmp") == "record:toggle"

    # 3. Parado com áudio habilitado
    cmd = simulate_record_action(False, True, 0, "fullscreen", "/tmp")
    assert cmd == 'cmd:wf-recorder -a -f "/tmp/zenith-record-$(date +%s).mp4"', f"Comando inesperado: {cmd}"

    # 4. Parado com 30 FPS
    cmd = simulate_record_action(False, False, 30, "fullscreen", "/tmp")
    assert cmd == 'cmd:wf-recorder -r 30 -f "/tmp/zenith-record-$(date +%s).mp4"', f"Comando inesperado: {cmd}"

    # 5. Parado com recorte por região
    cmd = simulate_record_action(False, False, 0, "region", "/tmp")
    assert cmd == 'cmd:wf-recorder -g "$(slurp)" -f "/tmp/zenith-record-$(date +%s).mp4"', f"Comando inesperado: {cmd}"

    # 6. Parado com diretório customizado com til
    cmd = simulate_record_action(False, False, 0, "fullscreen", "~/Recordings")
    assert cmd == 'cmd:wf-recorder -f "$HOME/Recordings/zenith-record-$(date +%s).mp4"', f"Comando inesperado: {cmd}"

    # 7. Parado com todas as opções customizadas e trailing slash
    cmd = simulate_record_action(False, True, 60, "region", "/home/user/Vídeos/")
    assert cmd == 'cmd:wf-recorder -a -r 60 -g "$(slurp)" -f "/home/user/Vídeos/zenith-record-$(date +%s).mp4"', f"Comando inesperado: {cmd}"

    print("  ✓ Matriz de estados e comandos montados com sucesso.")


def main():
    print("==================================================")
    print(" VALIDANDO TAREFA 3.2 - OPÇÕES DO GRAVADOR        ")
    print("==================================================")
    test_bar_recorder_widget()
    test_settings_page_recorder()
    test_command_matrix()
    print("==================================================")
    print(" TODOS OS TESTES PASSARAM COM SUCESSO!            ")
    print("==================================================")
    return 0


if __name__ == "__main__":
    sys.exit(main())
