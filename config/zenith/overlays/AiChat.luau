--!strict
-- Zenith Desktop Shell — Overlay Assistente de IA Lateral (AiChat)
-- Paridade visual e funcional estrita com AiChatSidebar.qml, AiMarkdownRenderer.qml e AiChatUtils.js da Quickshell.
-- Painel lateral alto ancorado à direita, seletor de backends reais do runner da QS (agy/Gemini, Ollama),
-- renderizador Markdown estruturado (títulos, listas com marcadores, blocos de código com cópia monoespaçados),
-- histórico conversacional, campo de entrada de prompt, botões de copiar resposta e limpar conversa com confirmação,
-- estado "Pensando...", e integração com backend real via Zenith.spawn("agy") / Zenith.spawn("ollama").

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Keys = Zenith.import("core/keys")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10, list gap = 8)
local _PAD_Y = 28
local _GAP = 10
local _LIST_GAP = 8
local _TITLE_H = 30
local DEFAULT_WIDTH = 420
local DEFAULT_HEIGHT = 680

type Message = {
    role: "user" | "assistant",
    text: string,
    timestamp: string,
    model: string?,
}

type ModelSpec = {
    id: string,
    name: string,
    provider: string,
    icon: string,
    cmd: string,
}

type MarkdownBlock = {
    kind: "header" | "text" | "code",
    content: string,
    language: string?,
    level: number?,
}

local MODELS: { ModelSpec } = {
    {
        id = "gemini",
        name = "Gemini (agy)",
        provider = "Google",
        icon = "󰚩",
        cmd = "agy",
    },
    {
        id = "ollama",
        name = "Llama 3.2",
        provider = "Ollama",
        icon = "󰡄",
        cmd = "ollama",
    },
}

local function get_model_spec(id: string?): ModelSpec
    local target = id or "gemini"
    for _, m in ipairs(MODELS) do
        if m.id == target then
            return m
        end
    end
    return MODELS[1]
end

-- Amostras isoladas estritamente para o modo de prévia (Overlay.is_preview)
local SAMPLE_MESSAGES: { Message } = {
    {
        role = "user",
        text = "Como verificar o status do PipeWire e configurar o áudio?",
        timestamp = "14:30",
        model = "gemini",
    },
    {
        role = "assistant",
        text = "# Gerenciamento de Áudio PipeWire\n\nComandos recomendados para inspecionar dispositivos e ajustar volumes:\n\n```bash\n# Exibir status completo do PipeWire e WirePlumber\nwpctl status\n\n# Ajustar volume da saída padrão\nwpctl set-volume @DEFAULT_AUDIO_SINK@ 5%+\n```\n\n- O painel de áudio do Zenith possui controle individual por aplicativo.\n- Equalizador paramétrico e supressão de ruído RNNoise integrados.",
        timestamp = "14:31",
        model = "gemini",
    },
}

local function parse_markdown_blocks(raw: string): { MarkdownBlock }
    local blocks: { MarkdownBlock } = {}
    local lines = string.split(raw, "\n")
    local in_code = false
    local code_lines: { string } = {}
    local code_lang = ""
    local text_lines: { string } = {}

    local function flush_text()
        if #text_lines > 0 then
            local text_content = table.concat(text_lines, "\n")
            if string.match(text_content, "%S") then
                table.insert(blocks, {
                    kind = "text",
                    content = text_content,
                })
            end
            text_lines = {}
        end
    end

    local function flush_code()
        local code_content = table.concat(code_lines, "\n")
        table.insert(blocks, {
            kind = "code",
            content = code_content,
            language = if code_lang ~= "" then code_lang else "code",
        })
        code_lines = {}
        code_lang = ""
    end

    for _, line in ipairs(lines) do
        local fence_lang = string.match(line, "^%s*```([%w%-_]*)")
        if fence_lang ~= nil then
            if in_code then
                in_code = false
                flush_code()
            else
                flush_text()
                in_code = true
                code_lang = fence_lang
            end
        elseif in_code then
            table.insert(code_lines, line)
        else
            local h3 = string.match(line, "^%s*###%s+(.+)$")
            local h2 = string.match(line, "^%s*##%s+(.+)$")
            local h1 = string.match(line, "^%s*#%s+(.+)$")
            if h3 or h2 or h1 then
                flush_text()
                local lvl = if h3 then 3 elseif h2 then 2 else 1
                local h_val = h3 or h2 or h1 or ""
                table.insert(blocks, {
                    kind = "header",
                    content = h_val,
                    level = lvl,
                })
            else
                local bullet_item = string.match(line, "^%s*[%*%-%+]%s+(.+)$")
                if bullet_item then
                    table.insert(text_lines, "  • " .. bullet_item)
                else
                    table.insert(text_lines, line)
                end
            end
        end
    end

    if in_code then
        flush_code()
    else
        flush_text()
    end

    return blocks
end

local function copy_to_clipboard(text: string, feedback_key: string?)
    if Overlay.is_preview() then
        return
    end
    local spawn = (Zenith :: any).spawn
    if type(spawn) == "function" then
        pcall(spawn, "wl-copy", { text }, 2000)
    end
    if feedback_key then
        Store.set(feedback_key, true)
        local delay = (Zenith :: any).delay
        if type(delay) == "function" then
            local ok, d = pcall(delay, 2000)
            if ok and d and type(d.finally) == "function" then
                d:finally(function()
                    Store.set(feedback_key, false)
                end)
            end
        end
    end
end

local function clear_chat()
    if Overlay.is_preview() then
        return
    end
    Store.set("ephemeral:aichat.messages", {})
    Store.set("ephemeral:aichat.confirm_clear", false)
    Store.set("ephemeral:aichat.is_generating", false)
    Store.set("ephemeral:aichat.status", "Pronto")
    Store.set("ephemeral:aichat.input", "")
end

local function stop_generating()
    if Overlay.is_preview() then
        return
    end
    Store.set("ephemeral:aichat.is_generating", false)
    Store.set("ephemeral:aichat.status", "Pronto")
end

local function send_prompt(prompt_text: string)
    if Overlay.is_preview() then
        return
    end
    prompt_text = string.gsub(prompt_text, "^%s+", "")
    prompt_text = string.gsub(prompt_text, "%s+$", "")
    if prompt_text == "" then
        return
    end

    local model_id = tostring(Store.get("overlays.aichat.model", "gemini") or "gemini")
    local spec = get_model_spec(model_id)
    local cur_messages: { Message } = Store.get("ephemeral:aichat.messages", {}) or {}
    local time_str = os.date("%H:%M")

    table.insert(cur_messages, {
        role = "user",
        text = prompt_text,
        timestamp = time_str,
        model = model_id,
    })

    Store.set("ephemeral:aichat.input", "")
    Store.set("ephemeral:aichat.messages", cur_messages)
    Store.set("ephemeral:aichat.is_generating", true)
    Store.set("ephemeral:aichat.status", "Pensando…")

    -- Montagem do prompt com o histórico recente para contexto conversacional
    local history_lines: { string } = {}
    local start_idx = math.max(1, #cur_messages - 6)
    for i = start_idx, #cur_messages do
        local m = cur_messages[i]
        local speaker = if m.role == "user" then "Usuário" else "Assistente"
        table.insert(history_lines, speaker .. ": " .. m.text)
    end
    local full_prompt = table.concat(history_lines, "\n\n")

    local cmd = spec.cmd
    local args: { string }
    if model_id == "ollama" then
        args = { "run", "llama3.2", full_prompt }
    else
        args = { "-p", full_prompt }
    end

    local spawn = (Zenith :: any).spawn
    if type(spawn) ~= "function" then
        table.insert(cur_messages, {
            role = "assistant",
            text = "Backend não disponível no ambiente atual.",
            timestamp = os.date("%H:%M"),
            model = model_id,
        })
        Store.set("ephemeral:aichat.messages", cur_messages)
        Store.set("ephemeral:aichat.is_generating", false)
        Store.set("ephemeral:aichat.status", "Pronto")
        return
    end

    local ok, promise = pcall(spawn, cmd, args, 45000)
    if not ok or type(promise) ~= "table" then
        table.insert(cur_messages, {
            role = "assistant",
            text = "Falha ao iniciar comando: " .. cmd,
            timestamp = os.date("%H:%M"),
            model = model_id,
        })
        Store.set("ephemeral:aichat.messages", cur_messages)
        Store.set("ephemeral:aichat.is_generating", false)
        Store.set("ephemeral:aichat.status", "Pronto")
        return
    end

    promise:andThen(function(res: any): any
        local out_text = ""
        if res and type(res.stdout) == "string" and #res.stdout > 0 then
            out_text = res.stdout
        elseif res and type(res.stderr) == "string" and #res.stderr > 0 then
            out_text = "Erro retornado pelo backend:\n```\n" .. res.stderr .. "\n```"
        else
            out_text = "Sem resposta do backend (" .. cmd .. "). Verifique se o serviço está ativo."
        end

        out_text = string.gsub(out_text, "^%s+", "")
        out_text = string.gsub(out_text, "%s+$", "")

        table.insert(cur_messages, {
            role = "assistant",
            text = out_text,
            timestamp = os.date("%H:%M"),
            model = model_id,
        })
        Store.set("ephemeral:aichat.messages", cur_messages)
        Store.set("ephemeral:aichat.is_generating", false)
        Store.set("ephemeral:aichat.status", "Pronto")
        return nil
    end, function(err: any): any
        table.insert(cur_messages, {
            role = "assistant",
            text = "Erro durante a execução do assistente: " .. tostring(err),
            timestamp = os.date("%H:%M"),
            model = model_id,
        })
        Store.set("ephemeral:aichat.messages", cur_messages)
        Store.set("ephemeral:aichat.is_generating", false)
        Store.set("ephemeral:aichat.status", "Pronto")
        return nil
    end)
end

Keys.on("aichat", function(key: string, mods: any): any
    if (key == "l" or key == "L") and mods and mods.ctrl then
        clear_chat()
        return true
    end
    if key == "Escape" or key == "Esc" then
        if Store.get("ephemeral:aichat.confirm_clear", false) == true then
            Store.set("ephemeral:aichat.confirm_clear", false)
            return true
        end
        local current_in = tostring(Store.get("ephemeral:aichat.input", "") or "")
        if #current_in > 0 then
            Store.set("ephemeral:aichat.input", "")
            return true
        end
        return "close"
    end
    return nil
end)

local function AiChatOverlay(): any
    local is_preview = Overlay.is_preview()
    local selected_model = tostring(Store.get("overlays.aichat.model", "gemini") or "gemini")
    local is_generating = not is_preview and Store.get("ephemeral:aichat.is_generating", false) == true
    local status_text = if is_generating then "Pensando…" else tostring(Store.get("ephemeral:aichat.status", "Pronto") or "Pronto")
    local confirm_clear = not is_preview and Store.get("ephemeral:aichat.confirm_clear", false) == true

    local messages: { Message } = if is_preview then SAMPLE_MESSAGES else (Store.get("ephemeral:aichat.messages", {}) or {})

    -- ── Cabeçalho do Overlay ──
    local header_children: { any } = {
        Overlay.badge("✨"),
        Zenith.Box({
            direction = "column",
            gap = 1,
            flex_grow = 1,
            children = {
                Zenith.Text({
                    text = "Assistente de IA",
                    font_size = Theme.font.title,
                    font_weight = "bold",
                    color = Theme.text,
                }),
                Zenith.Text({
                    text = status_text,
                    font_size = Theme.font.caption,
                    color = if is_generating then Theme.warning else Theme.text_muted,
                }),
            },
        }),
    }

    if confirm_clear then
        table.insert(header_children, Overlay.button("aichat_clear_confirm", "󰆴", "Confirmar?", if is_preview then nil else clear_chat, { danger = true, accent = true }))
    else
        table.insert(header_children, Overlay.icon_button("aichat_clear_btn", "󰆴", if is_preview then nil else function()
            if #messages > 0 then
                Store.set("ephemeral:aichat.confirm_clear", true)
            end
        end, "Limpar conversa"))
    end

    table.insert(header_children, Overlay.icon_button("aichat_close_btn", "󰅖", "popup:close", "Fechar"))

    local header = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 10,
        width = "100%",
        children = header_children,
    })

    -- ── Seletor de Modelo (Chips) ──
    local model_chips: { any } = {}
    for _, m in ipairs(MODELS) do
        local is_sel = selected_model == m.id
        table.insert(model_chips, Zenith.Box({
            id = "aichat_model_" .. m.id,
            direction = "row",
            align_items = "center",
            gap = 6,
            padding = { horizontal = 12, vertical = 5 },
            background = if is_sel then Theme.primary else Theme.surface_container_low,
            gradient = if is_sel then Theme.gradient("accent") else nil,
            border_width = 1,
            border_color = if is_sel then Theme.primary else Theme.hairline,
            border_radius = Theme.radius.full,
            hover_background = if is_sel then nil else Theme.hover,
            hover_border_color = if is_sel then nil else Theme.alpha(Theme.outline, 0.42),
            cursor = "pointer",
            on_click = function()
                Store.set("overlays.aichat.model", m.id)
            end,
            children = {
                Zenith.Text({
                    text = m.icon,
                    font_size = Theme.font.caption,
                    color = if is_sel then Theme.on_primary else Theme.primary,
                }),
                Zenith.Text({
                    text = m.name,
                    font_size = Theme.font.caption,
                    font_weight = if is_sel then "bold" else "normal",
                    color = if is_sel then Theme.on_primary else Theme.text,
                }),
            },
        }))
    end

    local model_selector = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 8,
        width = "100%",
        children = model_chips,
    })

    -- ── Lista de Mensagens do Chat ──
    local message_items: { any } = {}

    if #messages == 0 then
        local function build_suggestion(sug: string)
            return Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                width = "100%",
                padding = { horizontal = 12, vertical = 8 },
                background = Theme.surface_container_low,
                gradient = Theme.gradient("control"),
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.sm,
                hover_background = Theme.hover,
                hover_border_color = Theme.alpha(Theme.primary, 0.45),
                cursor = "pointer",
                on_click = function()
                    if not is_preview then
                        send_prompt(sug)
                    end
                end,
                children = {
                    Zenith.Text({ text = "󰘳", font_size = Theme.font.body, color = Theme.primary }),
                    Zenith.Text({ text = sug, font_size = Theme.font.body, color = Theme.text, flex_grow = 1, truncate = true }),
                },
            })
        end

        local empty_card = Zenith.Box({
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 12,
            width = "100%",
            flex_grow = 1,
            padding = { horizontal = 16, vertical = 24 },
            children = {
                Zenith.Text({
                    text = "💬",
                    font_size = Theme.font.display,
                }),
                Zenith.Text({
                    text = "Como posso ajudar?",
                    font_size = Theme.font.title,
                    font_weight = "bold",
                    color = Theme.text,
                }),
                Zenith.Text({
                    text = "Pergunte algo, solicite comandos NixOS ou envie trechos de código para análise.",
                    font_size = Theme.font.body,
                    color = Theme.text_muted,
                    wrap = true,
                }),
                Zenith.Box({
                    direction = "column",
                    gap = 8,
                    width = "100%",
                    children = {
                        build_suggestion("Como compilar o flake do sistema?"),
                        build_suggestion("Verificar status do áudio e PipeWire"),
                        build_suggestion("Explicar atalhos do Hyprland"),
                    },
                }),
            },
        })
        table.insert(message_items, empty_card)
    else
        for i, m in ipairs(messages) do
            if m.role == "user" then
                table.insert(message_items, Zenith.Box({
                    id = "aichat_msg_" .. i,
                    direction = "column",
                    gap = 4,
                    width = "100%",
                    align_items = "flex_end",
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 6,
                            children = {
                                Zenith.Text({
                                    text = "Você",
                                    font_size = Theme.font.caption,
                                    font_weight = "bold",
                                    color = Theme.primary,
                                }),
                                Zenith.Text({
                                    text = m.timestamp,
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
                                }),
                            },
                        }),
                        Zenith.Box({
                            direction = "column",
                            padding = { horizontal = 12, vertical = 8 },
                            background = Theme.primary_container,
                            border_width = 1,
                            border_color = Theme.primary,
                            border_radius = Theme.radius.lg,
                            children = {
                                Zenith.Text({
                                    text = m.text,
                                    font_size = Theme.font.body,
                                    color = Theme.text,
                                    wrap = true,
                                }),
                            },
                        }),
                    },
                }))
            else
                local copied_key = "ephemeral:aichat.copied." .. i
                local is_copied = not is_preview and Store.get(copied_key, false) == true
                local model_display = get_model_spec(m.model).name
                local blocks = parse_markdown_blocks(m.text)
                local block_nodes: { any } = {}

                for j, block in ipairs(blocks) do
                    if block.kind == "header" then
                        local h_font = if block.level == 1 then Theme.font.headline elseif block.level == 2 then Theme.font.title else Theme.font.body
                        table.insert(block_nodes, Zenith.Text({
                            text = block.content,
                            font_size = h_font,
                            font_weight = "bold",
                            color = Theme.text,
                            wrap = true,
                        }))
                    elseif block.kind == "code" then
                        local code_copied_key = "ephemeral:aichat.copied.code_" .. i .. "_" .. j
                        local is_code_copied = not is_preview and Store.get(code_copied_key, false) == true
                        table.insert(block_nodes, Zenith.Box({
                            direction = "column",
                            gap = 6,
                            width = "100%",
                            padding = 8,
                            background = Theme.surface_container_high,
                            border_width = 1,
                            border_color = Theme.hairline,
                            border_radius = Theme.radius.sm,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    gap = 8,
                                    width = "100%",
                                    children = {
                                        Zenith.Text({
                                            text = string.upper(block.language or "CODE"),
                                            font_size = Theme.font.caption,
                                            font_weight = "bold",
                                            color = Theme.primary,
                                        }),
                                        Zenith.Box({ flex_grow = 1 }),
                                        Overlay.icon_button(
                                            "aichat_code_copy_" .. i .. "_" .. j,
                                            if is_code_copied then "✓" else "󰆏",
                                            if is_preview then nil else function()
                                                copy_to_clipboard(block.content, code_copied_key)
                                            end,
                                            if is_code_copied then "Copiado!" else "Copiar código"
                                        ),
                                    },
                                }),
                                Zenith.Text({
                                    text = block.content,
                                    font_size = Theme.font.caption,
                                    font_family = Theme.mono or "monospace",
                                    color = Theme.text,
                                    wrap = true,
                                }),
                            },
                        }))
                    else
                        table.insert(block_nodes, Zenith.Text({
                            text = block.content,
                            font_size = Theme.font.body,
                            color = Theme.text,
                            wrap = true,
                        }))
                    end
                end

                table.insert(message_items, Zenith.Box({
                    id = "aichat_msg_" .. i,
                    direction = "column",
                    gap = 4,
                    width = "100%",
                    align_items = "flex_start",
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 6,
                            width = "100%",
                            children = {
                                Zenith.Text({
                                    text = model_display,
                                    font_size = Theme.font.caption,
                                    font_weight = "bold",
                                    color = Theme.primary,
                                }),
                                Zenith.Text({
                                    text = m.timestamp,
                                    font_size = Theme.font.caption,
                                    color = Theme.text_muted,
                                }),
                                Zenith.Box({ flex_grow = 1 }),
                                Overlay.icon_button(
                                    "aichat_copy_resp_" .. i,
                                    if is_copied then "✓" else "󰆏",
                                    if is_preview then nil else function()
                                        copy_to_clipboard(m.text, copied_key)
                                    end,
                                    if is_copied then "Copiado!" else "Copiar resposta"
                                ),
                            },
                        }),
                        Zenith.Box({
                            direction = "column",
                            gap = 8,
                            width = "100%",
                            padding = { horizontal = 12, vertical = 10 },
                            background = Theme.surface_container_low,
                            border_width = 1,
                            border_color = Theme.hairline,
                            border_radius = Theme.radius.lg,
                            children = block_nodes,
                        }),
                    },
                }))
            end
        end
    end

    if is_generating then
        table.insert(message_items, Zenith.Box({
            id = "aichat_generating_indicator",
            direction = "row",
            align_items = "center",
            gap = 8,
            width = "100%",
            padding = { horizontal = 12, vertical = 10 },
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.warning,
            border_radius = Theme.radius.lg,
            children = {
                Zenith.Text({
                    text = "󱚤",
                    font_size = Theme.font.title,
                    color = Theme.warning,
                }),
                Zenith.Text({
                    text = "Pensando… gerando resposta...",
                    font_size = Theme.font.body,
                    color = Theme.text_muted,
                }),
            },
        }))
    end

    local message_list = Overlay.list("aichat_messages_list", message_items)

    -- ── Barra Inferior de Entrada (Input Bar) ──
    local prompt_input = tostring(Store.get("ephemeral:aichat.input", "") or "")

    local input_bar_children: { any } = {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            flex_grow = 1,
            height = 36,
            padding = { horizontal = 10, vertical = 4 },
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = if #prompt_input > 0 then Theme.primary else Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Zenith.TextInput({
                    id = "aichat_prompt_input",
                    placeholder = "Pergunte algo ou solicite um comando...",
                    text = prompt_input,
                    font_size = Theme.font.body,
                    color = Theme.text,
                    accent_color = Theme.alpha(Theme.primary, 0),
                    on_change = function(new_text: string)
                        Store.set("ephemeral:aichat.input", new_text)
                    end,
                    on_submit = function(submitted: string)
                        if not is_generating then
                            send_prompt(submitted)
                        end
                    end,
                } :: any),
            },
        }),
    }

    if is_generating then
        table.insert(input_bar_children, Overlay.button(
            "aichat_stop_btn",
            "󰓛",
            "Parar",
            if is_preview then nil else stop_generating,
            { danger = true, accent = true }
        ))
    else
        table.insert(input_bar_children, Overlay.button(
            "aichat_send_btn",
            "󰅂",
            "Enviar",
            if is_preview then nil else function()
                send_prompt(prompt_input)
            end,
            { accent = #prompt_input > 0 }
        ))
    end

    local input_bar = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 8,
        width = "100%",
        children = input_bar_children,
    })

    local win_width = math.max(360, math.min(600, tonumber(Store.get("overlays.aichat.width", DEFAULT_WIDTH)) or DEFAULT_WIDTH))
    local win_height = math.max(480, math.min(1000, tonumber(Store.get("overlays.aichat.height", DEFAULT_HEIGHT)) or DEFAULT_HEIGHT))

    return Overlay.window({
        side = "right",
        width = win_width,
        height = win_height,
        focus = "aichat_prompt_input",
        keyboard = "on_demand",
        overlay_name = "aichat",
    }, {
        header,
        model_selector,
        Zenith.Box({ width = "100%", height = 1, background = Theme.hairline }),
        message_list,
        Zenith.Box({ width = "100%", height = 1, background = Theme.hairline }),
        input_bar,
    })
end

Overlay.register("aichat", AiChatOverlay)
Overlay.register("AiChat", AiChatOverlay)

return AiChatOverlay()
