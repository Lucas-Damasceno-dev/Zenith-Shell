--!strict
-- Zenith Desktop Shell — Settings: Clock & Date Customization Page
-- Dedicated settings page for system time, calendar formatting, precision, and telemetry

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")

local function ClockPage()
    -- Reactive settings from Store
    local clock_enabled = Store.get("bar.clock.enabled", true)
    local clock_position = Store.get("bar.clock.position", "center")
    local clock_slot = math.max(1, math.min(3, Store.get("bar.clock.slot", 1)))
    local clock_format_24h = Store.get("bar.clock.format_24h", true)
    local clock_show_seconds = Store.get("bar.clock.show_seconds", Store.get("secondPrecision", false))
    local clock_show_date = Store.get("bar.clock.show_date", true)
    local clock_date_format = Store.get("bar.clock.date_format", "standard")
    local clock_show_icon = Store.get("bar.clock.show_icon", true)
    local clock_click_action = Store.get("bar.clock.click_action", "popup:toggle:Settings")

    -- Query raw time & date from runtime if available
    local raw_time, raw_date = "12:00:00", "Ter, 03 Nov"
    pcall(function()
        if (Zenith :: any).Services and type((Zenith :: any).Services.time) == "function" then
            local t, d = (Zenith :: any).Services.time()
            if t then raw_time = t end
            if d then raw_date = d end
        end
    end)

    -- Resolve live preview strings
    local h_str = if #raw_time >= 2 then string.sub(raw_time, 1, 2) else "12"
    local m_str = if #raw_time >= 5 then string.sub(raw_time, 4, 5) else "00"
    local s_str = if #raw_time >= 8 then string.sub(raw_time, 7, 8) else "00"
    local hour_num = tonumber(h_str) or 12

    local live_time_str = ""
    if clock_format_24h then
        if clock_show_seconds then
            live_time_str = string.format("%02d:%s:%s", hour_num, m_str, s_str)
        else
            live_time_str = string.format("%02d:%s", hour_num, m_str)
        end
    else
        local suffix = if hour_num >= 12 then "PM" else "AM"
        local hour_12 = if hour_num == 0 then 12 elseif hour_num > 12 then hour_num - 12 else hour_num
        if clock_show_seconds then
            live_time_str = string.format("%d:%s:%s %s", hour_12, m_str, s_str, suffix)
        else
            live_time_str = string.format("%d:%s %s", hour_12, m_str, suffix)
        end
    end

    local live_date_str = if clock_date_format == "compact" then "03/11"
        elseif clock_date_format == "iso" then "2026-11-03"
        elseif clock_date_format == "extended" then "Terça-feira, 03 de Novembro"
        else "Ter, 03 Nov"

    local preview_children: { any } = {}
    if clock_show_icon then
        table.insert(preview_children, Zenith.Text({ text = "󰅐", font_size = 14, color = Theme.primary }))
    end
    table.insert(preview_children, Zenith.Text({
        text = live_time_str,
        font_size = 13,
        font_weight = "bold",
        color = Theme.text,
    }))
    if clock_show_date then
        table.insert(preview_children, Zenith.Box({ width = 1, height = 14, background = Theme.border, children = {} }))
        table.insert(preview_children, Zenith.Text({
            text = live_date_str,
            font_size = 12,
            font_weight = "medium",
            color = Theme.text_muted,
        }))
    end

    local function make_format_chip(fmt_id: string, label: string, example: string)
        local is_selected = (clock_date_format == fmt_id)
        return Zenith.Box({
            id = "chip_date_format_" .. fmt_id,
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 2,
            flex_grow = 1,
            height = 50,
            padding = { horizontal = 8, vertical = 4 },
            background = if is_selected then Theme.primary_container else Theme.surface_variant,
            border_width = 1,
            border_color = if is_selected then Theme.primary else Theme.border,
            border_radius = 8,
            cursor = "pointer",
            on_click = function()
                Store.set("bar.clock.date_format", fmt_id)
            end,
            children = {
                Zenith.Text({
                    text = label,
                    font_size = 10,
                    font_weight = if is_selected then "bold" else "medium",
                    color = if is_selected then Theme.primary else Theme.text,
                }),
                Zenith.Text({
                    text = example,
                    font_size = 9,
                    color = if is_selected then Theme.text else Theme.text_muted,
                }),
            },
        })
    end

    return Zenith.Box({
        id = "settings_page_clock",
        direction = "column",
        width = "100%",
        height = 584,
        overflow = "scroll",
        gap = 12,
        padding = { horizontal = 0, top = 2, bottom = 36 },
        children = {
            -- Page Header
            Zenith.Box({
                direction = "column",
                gap = 2,
                width = 740,
                children = {
                    Zenith.Text({
                        text = "Hora e Data",
                        font_size = 17,
                        font_weight = "bold",
                        color = Theme.text,
                    }),
                    Zenith.Text({
                        text = "Configuração do módulo de relógio, formato de exibição, precisão e estilo de calendário.",
                        font_size = 11,
                        color = Theme.text_muted,
                    }),
                },
            }),

            -- Showcase / Live Preview Banner
            Zenith.Box({
                id = "clock_showcase_banner",
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = 740,
                padding = { horizontal = 16, vertical = 14 },
                background = Theme.surface_container_low,
                border_width = 1,
                border_color = Theme.border,
                border_radius = 12,
                children = {
                    Zenith.Box({
                        direction = "column",
                        gap = 3,
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 6,
                                children = {
                                    Zenith.Text({ text = "󰅐", font_size = 15, color = Theme.primary }),
                                    Zenith.Text({ text = "Live Preview do Widget", font_size = 13, font_weight = "bold", color = Theme.text }),
                                },
                            }),
                            Zenith.Text({
                                text = "Renderização ao vivo com reatividade zero-delay",
                                font_size = 10,
                                color = Theme.text_muted,
                            }),
                        },
                    }),
                    -- Interactive pill preview
                    Zenith.Box({
                        id = "clock_preview_interactive_pill",
                        direction = "row",
                        align_items = "center",
                        justify_content = "center",
                        gap = 6,
                        padding = { horizontal = 14, vertical = 7 },
                        background = if clock_enabled then Theme.surface_variant else Theme.surface,
                        border_width = 1,
                        border_color = if clock_enabled then Theme.primary else Theme.border,
                        border_radius = 8,
                        children = if clock_enabled then preview_children else {
                            Zenith.Text({ text = "󰅐 [ Widget Desativado ]", font_size = 11, color = Theme.text_muted }),
                        },
                    }),
                },
            }),

            -- Section 1: Ativação Global & Ícone
            Zenith.Box({
                direction = "row",
                gap = 10,
                width = 740,
                children = {
                    Zenith.Box({
                        id = "toggle_clock_enabled",
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        flex_grow = 1,
                        height = 54,
                        padding = { horizontal = 12, vertical = 6 },
                        background = if clock_enabled then Theme.primary_container else Theme.surface_variant,
                        border_width = 1,
                        border_color = if clock_enabled then Theme.primary else Theme.border,
                        border_radius = 8,
                        cursor = "pointer",
                        on_click = function()
                            Store.set("bar.clock.enabled", not clock_enabled)
                        end,
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 8,
                                children = {
                                    Zenith.Text({ text = "󰅐", font_size = 16, color = Theme.primary }),
                                    Zenith.Box({
                                        direction = "column",
                                        gap = 1,
                                        children = {
                                            Zenith.Text({ text = "Exibir Relógio no Sistema", font_size = 11, font_weight = "bold", color = Theme.text }),
                                            Zenith.Text({ text = "Ativa o componente de data e hora", font_size = 9, color = Theme.text_muted }),
                                        },
                                    }),
                                },
                            }),
                            Zenith.Text({ text = if clock_enabled then "ATIVADO" else "DESATIVADO", font_size = 9, font_weight = "bold", color = if clock_enabled then Theme.primary else Theme.text_muted }),
                        },
                    }),

                    Zenith.Box({
                        id = "toggle_clock_show_icon",
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        flex_grow = 1,
                        height = 54,
                        padding = { horizontal = 12, vertical = 6 },
                        background = if clock_show_icon then Theme.primary_container else Theme.surface_variant,
                        border_width = 1,
                        border_color = if clock_show_icon then Theme.primary else Theme.border,
                        border_radius = 8,
                        cursor = "pointer",
                        on_click = function()
                            Store.set("bar.clock.show_icon", not clock_show_icon)
                        end,
                        children = {
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 8,
                                children = {
                                    Zenith.Text({ text = "󰋔", font_size = 16, color = Theme.primary }),
                                    Zenith.Box({
                                        direction = "column",
                                        gap = 1,
                                        children = {
                                            Zenith.Text({ text = "Ícone Decorativo", font_size = 11, font_weight = "bold", color = Theme.text }),
                                            Zenith.Text({ text = "Exibe glifo 󰅐 antes do horário", font_size = 9, color = Theme.text_muted }),
                                        },
                                    }),
                                },
                            }),
                            Zenith.Text({ text = if clock_show_icon then "VISÍVEL" else "OCULTO", font_size = 9, font_weight = "bold", color = if clock_show_icon then Theme.primary else Theme.text_muted }),
                        },
                    }),
                },
            }),

            -- Section 2: Formato de Horário & Segundos
            Zenith.Box({
                direction = "column",
                gap = 6,
                width = 740,
                children = {
                    Zenith.Text({ text = "Formato de Horário & Precisão", font_size = 12, font_weight = "bold", color = Theme.text }),
                    Zenith.Text({ text = "Escolha o padrão de representação de horas e a taxa de atualização contínua.", font_size = 10, color = Theme.text_muted }),
                    Zenith.Box({
                        direction = "row",
                        gap = 10,
                        width = "100%",
                        children = {
                            Zenith.Box({
                                id = "toggle_clock_format_24h",
                                direction = "row",
                                align_items = "center",
                                justify_content = "space_between",
                                flex_grow = 1,
                                height = 54,
                                padding = { horizontal = 12, vertical = 6 },
                                background = if clock_format_24h then Theme.primary_container else Theme.surface_variant,
                                border_width = 1,
                                border_color = if clock_format_24h then Theme.primary else Theme.border,
                                border_radius = 8,
                                cursor = "pointer",
                                on_click = function()
                                    Store.set("bar.clock.format_24h", not clock_format_24h)
                                end,
                                children = {
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        gap = 8,
                                        children = {
                                            Zenith.Text({ text = "󱑂", font_size = 16, color = Theme.primary }),
                                            Zenith.Box({
                                                direction = "column",
                                                gap = 1,
                                                children = {
                                                    Zenith.Text({ text = "Padrão 24 Horas", font_size = 11, font_weight = "bold", color = Theme.text }),
                                                    Zenith.Text({ text = if clock_format_24h then "Modo militar (Ex: 14:30)" else "Modo 12 horas (Ex: 2:30 PM)", font_size = 9, color = Theme.text_muted }),
                                                },
                                            }),
                                        },
                                    }),
                                    Zenith.Text({ text = if clock_format_24h then "24 HORAS" else "12H (AM/PM)", font_size = 9, font_weight = "bold", color = if clock_format_24h then Theme.primary else Theme.text_muted }),
                                },
                            }),

                            Zenith.Box({
                                id = "toggle_clock_seconds",
                                direction = "row",
                                align_items = "center",
                                justify_content = "space_between",
                                flex_grow = 1,
                                height = 54,
                                padding = { horizontal = 12, vertical = 6 },
                                background = if clock_show_seconds then Theme.primary_container else Theme.surface_variant,
                                border_width = 1,
                                border_color = if clock_show_seconds then Theme.primary else Theme.border,
                                border_radius = 8,
                                cursor = "pointer",
                                on_click = function()
                                    local n = not clock_show_seconds
                                    Store.set("bar.clock.show_seconds", n)
                                    Store.set("secondPrecision", n)
                                end,
                                children = {
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        gap = 8,
                                        children = {
                                            Zenith.Text({ text = "󱫿", font_size = 16, color = Theme.primary }),
                                            Zenith.Box({
                                                direction = "column",
                                                gap = 1,
                                                children = {
                                                    Zenith.Text({ text = "Precisão de Segundos", font_size = 11, font_weight = "bold", color = Theme.text }),
                                                    Zenith.Text({ text = "Atualiza o mostrador segundo a segundo", font_size = 9, color = Theme.text_muted }),
                                                },
                                            }),
                                        },
                                    }),
                                    Zenith.Text({ text = if clock_show_seconds then "ATIVADA" else "DESATIVADA", font_size = 9, font_weight = "bold", color = if clock_show_seconds then Theme.primary else Theme.text_muted }),
                                },
                            }),
                        },
                    }),
                },
            }),

            -- Section 3: Data & Calendário
            Zenith.Box({
                direction = "column",
                gap = 6,
                width = 740,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "space_between",
                        width = "100%",
                        children = {
                            Zenith.Box({
                                direction = "column",
                                gap = 1,
                                children = {
                                    Zenith.Text({ text = "Exibição de Data & Estilo de Calendário", font_size = 12, font_weight = "bold", color = Theme.text }),
                                    Zenith.Text({ text = "Selecione o estilo visual da data apresentada junto ao relógio.", font_size = 10, color = Theme.text_muted }),
                                },
                            }),
                            Zenith.Box({
                                id = "toggle_clock_show_date",
                                direction = "row",
                                align_items = "center",
                                gap = 6,
                                padding = { horizontal = 10, vertical = 4 },
                                background = if clock_show_date then Theme.primary_container else Theme.surface_variant,
                                border_width = 1,
                                border_color = if clock_show_date then Theme.primary else Theme.border,
                                border_radius = 6,
                                cursor = "pointer",
                                on_click = function()
                                    Store.set("bar.clock.show_date", not clock_show_date)
                                end,
                                children = {
                                    Zenith.Text({ text = if clock_show_date then "󰄲 DATA ATIVA" else "󰄱 DATA OCULTA", font_size = 9, font_weight = "bold", color = if clock_show_date then Theme.primary else Theme.text_muted }),
                                },
                            }),
                        },
                    }),

                    Zenith.Box({
                        direction = "row",
                        gap = 8,
                        width = "100%",
                        children = {
                            make_format_chip("standard", "Padrão", "Ter, 03 Nov"),
                            make_format_chip("compact", "Compacto", "03/11"),
                            make_format_chip("extended", "Extenso", "Terça-feira, 03 Nov"),
                            make_format_chip("iso", "ISO 8601", "2026-11-03"),
                        },
                    }),
                },
            }),

            -- Section 4: Ação ao Clicar
            Zenith.Box({
                direction = "column",
                gap = 6,
                width = 740,
                children = {
                    Zenith.Text({ text = "Interatividade & Ação de Clique", font_size = 12, font_weight = "bold", color = Theme.text }),
                    Zenith.Text({ text = "Comportamento ao disparar clique com botão esquerdo sobre o widget.", font_size = 10, color = Theme.text_muted }),
                    Zenith.Box({
                        direction = "row",
                        gap = 10,
                        width = "100%",
                        children = {
                            Zenith.Box({
                                id = "btn_clock_action_settings",
                                direction = "row",
                                align_items = "center",
                                justify_content = "space_between",
                                flex_grow = 1,
                                height = 46,
                                padding = { horizontal = 12, vertical = 6 },
                                background = if clock_click_action == "popup:toggle:Settings" then Theme.primary_container else Theme.surface_variant,
                                border_width = 1,
                                border_color = if clock_click_action == "popup:toggle:Settings" then Theme.primary else Theme.border,
                                border_radius = 8,
                                cursor = "pointer",
                                on_click = function()
                                    Store.set("bar.clock.click_action", "popup:toggle:Settings")
                                end,
                                children = {
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        gap = 6,
                                        children = {
                                            Zenith.Text({ text = "󰒓", font_size = 13, color = Theme.primary }),
                                            Zenith.Text({ text = "Abrir Menu de Configurações", font_size = 11, font_weight = "medium", color = Theme.text }),
                                        },
                                    }),
                                    Zenith.Text({ text = if clock_click_action == "popup:toggle:Settings" then "SELECIONADO" else "", font_size = 9, font_weight = "bold", color = Theme.primary }),
                                },
                            }),

                            Zenith.Box({
                                id = "btn_clock_action_calendar",
                                direction = "row",
                                align_items = "center",
                                justify_content = "space_between",
                                flex_grow = 1,
                                height = 46,
                                padding = { horizontal = 12, vertical = 6 },
                                background = if clock_click_action == "popup:toggle:Calendar" then Theme.primary_container else Theme.surface_variant,
                                border_width = 1,
                                border_color = if clock_click_action == "popup:toggle:Calendar" then Theme.primary else Theme.border,
                                border_radius = 8,
                                cursor = "pointer",
                                on_click = function()
                                    Store.set("bar.clock.click_action", "popup:toggle:Calendar")
                                end,
                                children = {
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        gap = 6,
                                        children = {
                                            Zenith.Text({ text = "󰸗", font_size = 13, color = Theme.primary }),
                                            Zenith.Text({ text = "Alternar Visualização de Calendário", font_size = 11, font_weight = "medium", color = Theme.text }),
                                        },
                                    }),
                                    Zenith.Text({ text = if clock_click_action == "popup:toggle:Calendar" then "SELECIONADO" else "", font_size = 9, font_weight = "bold", color = Theme.primary }),
                                },
                            }),
                        },
                    }),
                },
            }),

            -- Section 5: Telemetria & Informações Técnicas
            Zenith.Box({
                direction = "column",
                gap = 4,
                width = 740,
                padding = { horizontal = 14, vertical = 10 },
                background = Theme.surface_container_low,
                border_width = 1,
                border_color = Theme.border,
                border_radius = 10,
                children = {
                    Zenith.Text({ text = "Informações do Mecanismo de Tempo", font_size = 11, font_weight = "bold", color = Theme.text }),
                    Zenith.Box({
                        direction = "row",
                        justify_content = "space_between",
                        width = "100%",
                        children = {
                            Zenith.Text({ text = "• Motor Reativo: Zenith.Signals.Time (Zero VM Re-eval)", font_size = 9, color = Theme.text_muted }),
                            Zenith.Text({ text = "• Alocação Atual: Seção " .. (if clock_position == "center" then "Centro" elseif clock_position == "left" then "Esquerda" else "Direita") .. ", Vaga " .. tostring(clock_slot), font_size = 9, color = Theme.primary }),
                        },
                    }),
                },
            }),
        },
    })
end

return ClockPage
