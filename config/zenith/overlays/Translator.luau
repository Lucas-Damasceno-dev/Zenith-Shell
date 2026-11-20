--!strict
-- Zenith Desktop Shell — Overlay Tradutor Rápido (Inline Translator HUD)
-- Paridade Quickshell: TranslatorPopup.qml + TranslatorService.qml + translator.sh
-- Tradução neural rápida, seleção primária / clipboard (wl-paste), troca de idiomas, cópia (wl-copy)
-- e atalhos rápidos com suporte a Translate Shell (trans) e fallback curl + jq.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Keys = Zenith.import("core/keys")

local PAD_Y = 28
local GAP = 10
local TITLE_H = 30
local DEFAULT_WIDTH = 500

local KEY_INPUT = "ephemeral:translator.input_text"
local KEY_ORIGINAL = "ephemeral:translator.original_text"
local KEY_TRANSLATED = "ephemeral:translator.translated_text"
local KEY_SOURCE = "ephemeral:translator.source_lang"
local KEY_TARGET = "ephemeral:translator.target_lang"
local KEY_TRANSLATING = "ephemeral:translator.is_translating"
local KEY_STATUS = "ephemeral:translator.status_text"

local function get_target_lang(): string
    local def = tostring(Store.get("overlays.translator.target_lang", "pt") or "pt")
    local val = Store.get(KEY_TARGET, def)
    if val == nil or val == "" then
        return def
    end
    return tostring(val)
end

local SAMPLE_ORIGINAL = "Wayland is a communication protocol that specifies the communication between a display server and its clients."
local SAMPLE_TRANSLATED = "Wayland é um protocolo de comunicação que especifica a comunicação entre um servidor de exibição e seus clientes."

local TARGET_LANG_CHIPS = { "pt", "en", "es", "de", "ja", "fr" }

local TRANSLATION_SCRIPT = [===[
set -euo pipefail
TEXT="${1:-}"
TARGET_LANG="${2:-pt}"
SOURCE_LANG="${3:-auto}"

if [ -z "$TEXT" ]; then
    printf ""
    exit 0
fi

if command -v trans >/dev/null 2>&1; then
    OUT="$(trans -b -s "$SOURCE_LANG" -t "$TARGET_LANG" "$TEXT" 2>/dev/null || true)"
    if [ -n "$OUT" ]; then
        printf "%s" "$OUT"
        exit 0
    fi
fi

if command -v curl >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
    ENCODED="$(printf "%s" "$TEXT" | jq -sRr @uri 2>/dev/null || true)"
    URL="https://translate.googleapis.com/translate_a/single?client=gtx&sl=${SOURCE_LANG}&tl=${TARGET_LANG}&dt=t&q=${ENCODED}"
    RAW="$(curl -s --connect-timeout 3 --max-time 5 -A "Mozilla/5.0" "$URL" 2>/dev/null || true)"
    if [ -n "$RAW" ]; then
        PARSED="$(printf "%s" "$RAW" | jq -r 'if type=="array" and (.[0]|type=="array") then [ .[0][][0] ] | join("") else empty end' 2>/dev/null || true)"
        if [ -n "$PARSED" ]; then
            printf "%s" "$PARSED"
            exit 0
        fi
    fi
fi

# Sem tradutor disponível (trans/curl+jq) ou sem rede: saída vazia => "Sem resposta" na UI
exit 0
]===]

local function translate_text(text: string, target_lang: string, source_lang: string, is_preview: boolean)
    local trimmed = string.match(text, "^%s*(.-)%s*$") or ""
    if #trimmed == 0 then
        return
    end

    Store.set(KEY_ORIGINAL, trimmed)
    Store.set(KEY_INPUT, trimmed)
    Store.set(KEY_TRANSLATING, true)
    Store.set(KEY_STATUS, "Traduzindo...")

    if is_preview then
        Store.set(KEY_TRANSLATED, SAMPLE_TRANSLATED)
        Store.set(KEY_TRANSLATING, false)
        Store.set(KEY_STATUS, "Pronto")
        return
    end

    local t_lang = if #target_lang > 0 then target_lang else "pt"
    local s_lang = if #source_lang > 0 then source_lang else "auto"

    local p = Zenith.spawn("bash", { "-c", TRANSLATION_SCRIPT, "--", trimmed, t_lang, s_lang }, 8000)
    p:andThen(function(res: any): any
        local out = string.match(tostring(res.stdout or ""), "^%s*(.-)%s*$") or ""
        if #out > 0 then
            Store.set(KEY_TRANSLATED, out)
            Store.set(KEY_TRANSLATING, false)
            Store.set(KEY_STATUS, "Pronto")
        else
            Store.set(KEY_TRANSLATED, "")
            Store.set(KEY_TRANSLATING, false)
            Store.set(KEY_STATUS, "Sem resposta (offline ou sem trans/curl+jq)")
        end
        return nil
    end, function(_err: any): any
        Store.set(KEY_TRANSLATING, false)
        Store.set(KEY_STATUS, "Erro na tradução")
        return nil
    end)
end

local function copy_translation(text: string, is_preview: boolean)
    local trimmed = string.match(text, "^%s*(.-)%s*$") or ""
    if #trimmed == 0 or trimmed == "Traduzindo..." then
        return
    end
    if not is_preview then
        Zenith.spawn("wl-copy", { "--", trimmed }, 2000)
    end
    Store.set(KEY_STATUS, "Copiado!")
end

local function paste_from_clipboard(primary: boolean, is_preview: boolean)
    if is_preview then
        Store.set(KEY_INPUT, SAMPLE_ORIGINAL)
        translate_text(SAMPLE_ORIGINAL, "pt", "auto", true)
        return
    end

    Store.set(KEY_STATUS, "Obtendo seleção...")
    local p = Zenith.spawn("wl-paste", if primary then { "--primary", "--no-newline" } else { "--no-newline" }, 2000)
    p:andThen(function(res: any): any
        local text = string.match(tostring(res.stdout or ""), "^%s*(.-)%s*$") or ""
        if #text > 0 then
            Store.set(KEY_INPUT, text)
            local t_lang = get_target_lang()
            local s_lang = tostring(Store.get(KEY_SOURCE, "auto") or "auto")
            translate_text(text, t_lang, s_lang, false)
        else
            Store.set(KEY_STATUS, "Nenhum texto selecionado")
        end
        return nil
    end, function(_err: any): any
        Store.set(KEY_STATUS, "Falha ao ler clipboard")
        return nil
    end)
end

local function swap_languages(is_preview: boolean)
    local current_target = get_target_lang()
    local current_source = tostring(Store.get(KEY_SOURCE, "auto") or "auto")

    local new_target = "pt"
    local new_source = "auto"

    if current_target == "pt" then
        new_target = if current_source ~= "auto" and current_source ~= "pt" then current_source else "en"
        new_source = "pt"
    else
        new_target = "pt"
        new_source = current_target
    end

    Store.set(KEY_TARGET, new_target)
    Store.set(KEY_SOURCE, new_source)

    local original = tostring(Store.get(KEY_ORIGINAL, "") or "")
    if #original > 0 and original ~= "Aguardando seleção..." then
        translate_text(original, new_target, new_source, is_preview)
    end
end

Keys.on("translator", function(key: string, mods: any): any
    if (key == "c" or key == "C") and mods and mods.ctrl and not (mods.input == true) then
        local trans_res = tostring(Store.get(KEY_TRANSLATED, "") or "")
        copy_translation(trans_res, false)
        return true
    end
    if (key == "v" or key == "V") and mods and mods.ctrl and not (mods.input == true) then
        paste_from_clipboard(false, false)
        return true
    end
    if (key == "s" or key == "S") and mods and mods.ctrl then
        swap_languages(false)
        return true
    end
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

local function TranslatorOverlay()
    local is_preview = Overlay.is_preview()

    local input_text = if is_preview
        then SAMPLE_ORIGINAL
        else tostring(Store.get(KEY_INPUT, "") or "")

    local translated_text = if is_preview
        then SAMPLE_TRANSLATED
        else tostring(Store.get(KEY_TRANSLATED, "") or "")

    local source_lang = if is_preview
        then "EN"
        else string.upper(tostring(Store.get(KEY_SOURCE, "auto") or "auto"))

    local target_lang = if is_preview
        then "PT"
        else string.upper(get_target_lang())

    local is_translating = if is_preview
        then false
        else (Store.get(KEY_TRANSLATING, false) == true)

    local status_text = if is_preview
        then "Pronto"
        else tostring(Store.get(KEY_STATUS, if is_translating then "Traduzindo..." else "Pronto") or "Pronto")

    local body: { any } = {}

    -- ─── 1. Header (Ícone, Títulos, Troca de Idioma, Fechar) ─────────────
    local swap_controls = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 6,
        children = {
            -- Source Language Badge
            Zenith.Box({
                height = 24,
                padding = { horizontal = 8 },
                border_radius = Theme.radius.full,
                background = Theme.surface_variant,
                border_width = 1,
                border_color = Theme.hairline,
                justify_content = "center",
                align_items = "center",
                children = {
                    Zenith.Text({
                        text = source_lang,
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        color = Theme.text,
                    }),
                },
            }),

            -- Swap Button
            Zenith.Box({
                id = "translator_swap_btn",
                width = 24,
                height = 24,
                border_radius = Theme.radius.full,
                background = Theme.surface_variant,
                hover_background = Theme.primary_container,
                border_width = 1,
                border_color = Theme.hairline,
                hover_border_color = Theme.primary,
                justify_content = "center",
                align_items = "center",
                cursor = "pointer",
                on_click = function()
                    swap_languages(is_preview)
                end,
                children = {
                    Zenith.Text({
                        text = "󰯬",
                        font_size = Theme.font.caption,
                        color = Theme.primary,
                    }),
                },
            }),

            -- Target Language Badge
            Zenith.Box({
                height = 24,
                padding = { horizontal = 8 },
                border_radius = Theme.radius.full,
                background = Theme.primary_container,
                border_width = 1,
                border_color = Theme.primary,
                justify_content = "center",
                align_items = "center",
                children = {
                    Zenith.Text({
                        text = target_lang,
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        color = Theme.primary,
                    }),
                },
            }),
        },
    })

    local close_btn = Zenith.Box({
        id = "translator_close_btn",
        width = 24,
        height = 24,
        border_radius = Theme.radius.full,
        background = Theme.surface_variant,
        hover_background = Theme.alpha(Theme.error, 0.2),
        justify_content = "center",
        align_items = "center",
        cursor = "pointer",
        on_click = "popup:close",
        children = {
            Zenith.Text({
                text = "󰅖",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }),
        },
    })

    table.insert(body, Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = TITLE_H,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                children = {
                    Overlay.badge("󰗊"),
                    Zenith.Box({
                        direction = "column",
                        gap = 1,
                        children = {
                            Zenith.Text({
                                text = "Tradutor Rápido",
                                font_size = Theme.font.title,
                                font_weight = "bold",
                                color = Theme.text,
                            }),
                            Zenith.Text({
                                text = status_text,
                                font_size = Theme.font.caption,
                                color = if is_translating then Theme.primary else Theme.text_muted,
                            }),
                        },
                    }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                children = {
                    swap_controls,
                    close_btn,
                },
            }),
        },
    }))

    -- Divisor
    table.insert(body, Zenith.Box({
        width = "100%",
        height = 1,
        background = Theme.hairline,
    }))

    -- ─── 2. Caixa de Texto Original ─────────────────────────────────────
    local orig_header = Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        children = {
            Zenith.Text({
                text = "TEXTO ORIGINAL (" .. source_lang .. ")",
                font_size = Theme.font.caption,
                font_weight = "bold",
                color = Theme.text_muted,
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                children = {
                    -- Colar Seleção Primária
                    Zenith.Box({
                        id = "translator_paste_primary_btn",
                        direction = "row",
                        align_items = "center",
                        gap = 4,
                        padding = { horizontal = 6, vertical = 2 },
                        border_radius = Theme.radius.sm,
                        background = Theme.surface_variant,
                        border_width = 1,
                        border_color = Theme.hairline,
                        hover_border_color = Theme.alpha(Theme.outline, 0.42),
                        hover_background = Theme.surface_container_high,
                        cursor = "pointer",
                        on_click = function()
                            paste_from_clipboard(true, is_preview)
                        end,
                        children = {
                            Zenith.Text({ text = "󰅌", font_size = Theme.font.caption, color = Theme.primary }),
                            Zenith.Text({ text = "Seleção", font_size = Theme.font.caption, color = Theme.text }),
                        },
                    }),
                    -- Colar Clipboard
                    Zenith.Box({
                        id = "translator_paste_clip_btn",
                        direction = "row",
                        align_items = "center",
                        gap = 4,
                        padding = { horizontal = 6, vertical = 2 },
                        border_radius = Theme.radius.sm,
                        background = Theme.surface_variant,
                        border_width = 1,
                        border_color = Theme.hairline,
                        hover_border_color = Theme.alpha(Theme.outline, 0.42),
                        hover_background = Theme.surface_container_high,
                        cursor = "pointer",
                        on_click = function()
                            paste_from_clipboard(false, is_preview)
                        end,
                        children = {
                            Zenith.Text({ text = "󰅍", font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Text({ text = "Clipboard", font_size = Theme.font.caption, color = Theme.text }),
                        },
                    }),
                },
            }),
        },
    })

    local orig_input_box = Zenith.Box({
        width = "100%",
        padding = 8,
        border_radius = Theme.radius.md,
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.hairline,
        children = {
            Zenith.TextInput({
                id = "translator_text_input",
                placeholder = "Digite ou cole um texto para traduzir (Enter para enviar)...",
                text = input_text,
                color = Theme.text,
                font_size = Theme.font.body,
                accent_color = Theme.primary,
                on_change = function(new_val: string)
                    Store.set(KEY_INPUT, new_val)
                end,
                on_submit = function(sub_val: string)
                    local t_lang = get_target_lang()
                    local s_lang = tostring(Store.get(KEY_SOURCE, "auto") or "auto")
                    translate_text(sub_val, t_lang, s_lang, is_preview)
                end,
            }),
        },
    })

    table.insert(body, Zenith.Box({
        direction = "column",
        gap = 4,
        width = "100%",
        children = {
            orig_header,
            orig_input_box,
        },
    }))

    -- ─── 3. Caixa de Resultado da Tradução ──────────────────────────────
    local trans_header = Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        children = {
            Zenith.Text({
                text = "TRADUÇÃO (" .. target_lang .. ")",
                font_size = Theme.font.caption,
                font_weight = "bold",
                color = Theme.primary,
            }),
            if #translated_text > 0 and translated_text ~= "Traduzindo..." then
                Zenith.Text({
                    text = "Pronto para cópia",
                    font_size = Theme.font.caption,
                    color = Theme.text_muted,
                })
            else nil,
        },
    })

    local display_trans = if #translated_text > 0
        then translated_text
        else (if is_translating then "Traduzindo..." else "Aguardando texto para traduzir...")

    local trans_result_box = Zenith.Box({
        width = "100%",
        min_height = 68,
        padding = 10,
        border_radius = Theme.radius.md,
        background = Theme.primary_container,
        gradient = Theme.gradient("soft"),
        border_width = 1,
        border_color = Theme.alpha(Theme.primary, 0.35),
        children = {
            Zenith.Text({
                text = display_trans,
                font_size = Theme.font.body,
                font_weight = "bold",
                color = Theme.text,
                wrap = true,
            }),
        },
    })

    table.insert(body, Zenith.Box({
        direction = "column",
        gap = 4,
        width = "100%",
        children = {
            trans_header,
            trans_result_box,
        },
    }))

    -- ─── 4. Rodapé e Controles Rápidos (Chips de Idioma, Traduzir, Copiar) ─
    local lang_chips: { any } = {}
    for _, code in ipairs(TARGET_LANG_CHIPS) do
        local is_active = (string.lower(target_lang) == code)
        table.insert(lang_chips, Zenith.Box({
            id = "translator_chip_" .. code,
            width = 32,
            height = 24,
            border_radius = Theme.radius.sm,
            background = if is_active then Theme.primary else Theme.surface_variant,
            gradient = if is_active then Theme.gradient("accent") else nil,
            border_width = 1,
            border_color = if is_active then Theme.primary else Theme.hairline,
            hover_background = if is_active then Theme.primary else Theme.surface_container_high,
            hover_border_color = if is_active then nil else Theme.alpha(Theme.outline, 0.42),
            justify_content = "center",
            align_items = "center",
            cursor = "pointer",
            on_click = function()
                Store.set(KEY_TARGET, code)
                local current_txt = tostring(Store.get(KEY_INPUT, "") or "")
                if #current_txt > 0 then
                    local s_lang = tostring(Store.get(KEY_SOURCE, "auto") or "auto")
                    translate_text(current_txt, code, s_lang, is_preview)
                end
            end,
            children = {
                Zenith.Text({
                    text = string.upper(code),
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    color = if is_active then Theme.on_primary else Theme.text_muted,
                }),
            },
        }))
    end

    local action_buttons = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 8,
        children = {
            -- Botão Traduzir
            Zenith.Box({
                id = "translator_action_translate",
                direction = "row",
                align_items = "center",
                gap = 6,
                height = 28,
                padding = { horizontal = 10 },
                border_radius = Theme.radius.md,
                background = Theme.surface_variant,
                hover_background = Theme.surface_container_high,
                hover_border_color = Theme.alpha(Theme.outline, 0.42),
                border_width = 1,
                border_color = Theme.hairline,
                cursor = "pointer",
                on_click = function()
                    local cur = tostring(Store.get(KEY_INPUT, "") or "")
                    local t_lang = get_target_lang()
                    local s_lang = tostring(Store.get(KEY_SOURCE, "auto") or "auto")
                    translate_text(cur, t_lang, s_lang, is_preview)
                end,
                children = {
                    Zenith.Text({ text = "󰗊", font_size = Theme.font.caption, color = Theme.primary }),
                    Zenith.Text({ text = "Traduzir", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text }),
                },
            }),

            -- Botão Copiar
            Zenith.Box({
                id = "translator_action_copy",
                direction = "row",
                align_items = "center",
                gap = 6,
                height = 28,
                padding = { horizontal = 12 },
                border_radius = Theme.radius.md,
                background = Theme.primary,
                gradient = Theme.gradient("accent"),
                hover_background = Theme.alpha(Theme.primary, 0.85),
                cursor = "pointer",
                on_click = function()
                    local t_to_copy = if is_preview then SAMPLE_TRANSLATED else tostring(Store.get(KEY_TRANSLATED, "") or "")
                    copy_translation(t_to_copy, is_preview)
                end,
                children = {
                    Zenith.Text({ text = "󰆏", font_size = Theme.font.caption, color = Theme.on_primary }),
                    Zenith.Text({ text = "Copiar", font_size = Theme.font.caption, font_weight = "bold", color = Theme.on_primary }),
                },
            }),
        },
    })

    table.insert(body, Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 4,
                children = lang_chips,
            }),
            action_buttons,
        },
    }))

    local win_height = PAD_Y + TITLE_H + 20 + 74 + 92 + 28 + (4 * GAP)
    return Overlay.window({
        side = "center",
        width = DEFAULT_WIDTH,
        height = win_height,
        focus = "translator_text_input",
    }, body)
end

Overlay.register("Translator", TranslatorOverlay)
return TranslatorOverlay()
