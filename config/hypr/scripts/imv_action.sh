#!/usr/bin/env bash
# imv_action.sh - Productivity actions and desktop integrations for imv
set -euo pipefail

export PATH="/run/current-system/sw/bin:${HOME}/.nix-profile/bin:${PATH:-}"

if [[ "${1:-}" == "--self-test" ]]; then
    command -v wl-copy >/dev/null 2>&1 || { echo "missing wl-copy"; exit 1; }
    command -v notify-send >/dev/null 2>&1 || { echo "missing notify-send"; exit 1; }
    command -v file >/dev/null 2>&1 || { echo "missing file"; exit 1; }
    echo "ok"
    exit 0
fi

action="${1:-}"
target_file="${imv_current_file:-${2:-}}"

if [[ -z "$target_file" || ! -f "$target_file" ]]; then
    notify-send -a "imv" "Erro" "Nenhum arquivo de imagem válido selecionado"
    exit 1
fi

case "$action" in
    copy-image)
        mime="$(file -b --mime-type "$target_file" 2>/dev/null || echo "image/png")"
        if wl-copy -t "$mime" < "$target_file" 2>/dev/null; then
            notify-send -a "imv" -i "$target_file" "Clipboard" "Imagem copiada para a área de transferência"
        else
            wl-copy < "$target_file" 2>/dev/null || true
            notify-send -a "imv" "Clipboard" "Arquivo copiado para a área de transferência"
        fi
        ;;

    copy-path)
        printf "%s" "$target_file" | wl-copy
        notify-send -a "imv" -i "$target_file" "Clipboard" "Caminho copiado: $(basename "$target_file")"
        ;;

    set-wallpaper)
        script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
        if [[ -x "${script_dir}/random-wallpaper.sh" ]]; then
            "${script_dir}/random-wallpaper.sh" --file "$target_file"
        elif command -v awww >/dev/null 2>&1; then
            awww img "$target_file"
            notify-send -a "imv" -i "$target_file" "Wallpaper" "Papel de parede atualizado!"
        fi
        ;;

    ocr)
        if command -v tesseract >/dev/null 2>&1; then
            tmp_out="$(mktemp -u "${XDG_RUNTIME_DIR:-/tmp}/imv-ocr-XXXXXX")"
            if tesseract "$target_file" "$tmp_out" -l eng+por >/dev/null 2>&1 && [[ -f "${tmp_out}.txt" ]]; then
                text="$(tr '\n' ' ' < "${tmp_out}.txt" | sed 's/[[:space:]]\+/ /g' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
                rm -f "${tmp_out}.txt"
                if [[ -n "$text" ]]; then
                    printf "%s" "$text" | wl-copy
                    short_preview="${text:0:80}"
                    [[ ${#text} -gt 80 ]] && short_preview="${short_preview}…"
                    notify-send -a "imv" -i "edit-copy" "OCR Concluído" "$short_preview"
                else
                    notify-send -a "imv" "OCR" "Nenhum texto detectado na imagem"
                fi
            else
                rm -f "${tmp_out}.txt" 2>/dev/null || true
                notify-send -a "imv" "OCR" "Falha no reconhecimento óptico"
            fi
        else
            notify-send -a "imv" "Erro" "Tesseract OCR não está instalado"
        fi
        ;;

    edit)
        if command -v gimp >/dev/null 2>&1; then
            gimp "$target_file" >/dev/null 2>&1 &
            notify-send -a "imv" -i "$target_file" "Editor" "Abrindo no GIMP..."
        else
            xdg-open "$target_file" >/dev/null 2>&1 &
        fi
        ;;

    reveal)
        if command -v foot >/dev/null 2>&1 && command -v yazi >/dev/null 2>&1; then
            foot --app-id=floating-yazi -e yazi "$target_file" >/dev/null 2>&1 &
        else
            xdg-open "$(dirname "$target_file")" >/dev/null 2>&1 &
        fi
        ;;

    rotate-cw)
        if command -v magick >/dev/null 2>&1; then
            magick mogrify -rotate 90 "$target_file"
            notify-send -a "imv" -i "$target_file" "Rotação" "Imagem rotacionada 90° horário"
        else
            notify-send -a "imv" "Erro" "ImageMagick não disponível para rotação em disco"
        fi
        ;;

    rotate-ccw)
        if command -v magick >/dev/null 2>&1; then
            magick mogrify -rotate -90 "$target_file"
            notify-send -a "imv" -i "$target_file" "Rotação" "Imagem rotacionada 90° anti-horário"
        else
            notify-send -a "imv" "Erro" "ImageMagick não disponível para rotação em disco"
        fi
        ;;

    flip)
        if command -v magick >/dev/null 2>&1; then
            magick mogrify -flop "$target_file"
            notify-send -a "imv" -i "$target_file" "Espelhamento" "Imagem espelhada horizontalmente"
        else
            notify-send -a "imv" "Erro" "ImageMagick não disponível para espelhamento em disco"
        fi
        ;;

    trash)
        trash_dir="${XDG_DATA_HOME:-$HOME/.local/share}/Trash/files"
        mkdir -p "$trash_dir"
        file_name="$(basename "$target_file")"
        dest_file="${trash_dir}/${file_name}"
        if [[ -e "$dest_file" ]]; then
            dest_file="${trash_dir}/$(date +%s)_${file_name}"
        fi
        mv "$target_file" "$dest_file"
        notify-send -a "imv" "Lixeira" "Arquivo movido para a lixeira"
        if [[ -n "${imv_pid:-}" ]] && command -v imv-msg >/dev/null 2>&1; then
            imv-msg "$imv_pid" close 2>/dev/null || true
        fi
        ;;

    *)
        echo "Uso: $0 {copy-image|copy-path|set-wallpaper|ocr|edit|reveal|rotate-cw|rotate-ccw|flip|trash}" >&2
        exit 1
        ;;
esac
