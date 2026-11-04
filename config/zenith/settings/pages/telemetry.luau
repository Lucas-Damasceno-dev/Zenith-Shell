--!strict
-- Zenith Desktop Shell — Settings: System Telemetry Customization Page
-- Dedicated settings page for CPU & RAM monitoring, alerting thresholds, units, and interactivity

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")

local function TelemetryPage()
    -- Reactive settings from Store
    local telemetry_enabled = Store.get("bar.telemetry.enabled", true)
    local telemetry_position = Store.get("bar.telemetry.position", "right")
    local telemetry_slot = math.max(1, math.min(3, Store.get("bar.telemetry.slot", 1)))
    local show_cpu = Store.get("bar.telemetry.show_cpu", true)
    local show_memory = Store.get("bar.telemetry.show_memory", true)
    local show_icons = Store.get("bar.telemetry.show_icons", true)
    local memory_format = Store.get("bar.telemetry.memory_format", "percent")
    local alert_threshold = math.max(50, math.min(99, Store.get("bar.telemetry.alert_threshold", 85)))
    local click_action = Store.get("bar.telemetry.click_action", "popup:toggle:Settings")

    -- Fallback static queries
    local raw_cpu_pct = 18
    local raw_mem_pct = 45
    local raw_mem_used_mb = 3680
    local raw_mem_total_mb = 16000

    pcall(function()
        if (Zenith :: any).Services and type((Zenith :: any).Services.cpu) == "function" then
            local c = (Zenith :: any).Services.cpu()
            if type(c) == "table" and c.percent then
                raw_cpu_pct = c.percent
            end
        end
        if (Zenith :: any).Services and type((Zenith :: any).Services.memory) == "function" then
            local m = (Zenith :: any).Services.memory()
            if type(m) == "table" then
                if m.percent then raw_mem_pct = m.percent end
                if m.used_mb then raw_mem_used_mb = m.used_mb end
                if m.total_mb then raw_mem_total_mb = m.total_mb end
            end
        end
    end)

    -- Dynamic alert colors
    local cpu_alert = raw_cpu_pct >= alert_threshold
    local mem_alert = raw_mem_pct >= alert_threshold
    local cpu_color = if cpu_alert then Theme.error else Theme.primary
    local mem_color = if mem_alert then Theme.error else Theme.primary

    -- Preview Strings
    local preview_cpu_str = string.format("%d%%", raw_cpu_pct)
    local preview_mem_str = if memory_format == "gigabytes"
        then string.format("%.1f GB", raw_mem_used_mb / 1024.0)
        else string.format("%d%%", raw_mem_pct)

    -- Live preview box
    local preview_children: { any } = {}
    if not telemetry_enabled then
        table.insert(preview_children, Zenith.Text({
            text = "󰍛 Widget de Telemetria Desativado",
            font_size = 12,
            font_weight = "medium",
            color = Theme.text_muted,
        }))
    else
        if show_cpu then
            local cpu_items: { any } = {}
            if show_icons then
                table.insert(cpu_items, Zenith.Text({ text = "󰍛", font_size = 13, color = cpu_color }))
            end
            table.insert(cpu_items, Zenith.Text({ text = preview_cpu_str, font_size = 12, font_weight = "bold", color = Theme.text }))
            table.insert(preview_children, Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 5,
                children = cpu_items,
            }))
        end

        if show_cpu and show_memory then
            table.insert(preview_children, Zenith.Box({ width = 1, height = 14, background = Theme.border, children = {} }))
        end

        if show_memory then
            local mem_items: { any } = {}
            if show_icons then
                table.insert(mem_items, Zenith.Text({ text = "󰘚", font_size = 13, color = mem_color }))
            end
            table.insert(mem_items, Zenith.Text({ text = preview_mem_str, font_size = 12, font_weight = "bold", color = Theme.text }))
            table.insert(preview_children, Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 5,
                children = mem_items,
            }))
        end

        if not show_cpu and not show_memory then
            table.insert(preview_children, Zenith.Text({
                text = "Nenhuma métrica selecionada para exibição",
                font_size = 11,
                color = Theme.text_muted,
            }))
        end
    end

    local function make_unit_chip(unit_id: string, label: string, example: string)
        local is_selected = (memory_format == unit_id)
        return Zenith.Box({
            id = "chip_mem_format_" .. unit_id,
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
                Store.set("bar.telemetry.memory_format", unit_id)
            end,
            children = {
                Zenith.Text({
                    text = label,
                    font_size = 10,
                    font_weight = "bold",
                    color = if is_selected then Theme.primary else Theme.text,
                }),
                Zenith.Text({
                    text = example,
                    font_size = 9,
                    color = if is_selected then Theme.primary else Theme.text_muted,
                }),
            },
        })
    end

    local function make_threshold_chip(thresh_val: number, label: string)
        local is_selected = (alert_threshold == thresh_val)
        return Zenith.Box({
            id = "chip_threshold_" .. tostring(thresh_val),
            direction = "column",
            align_items = "center",
            justify_content = "center",
            gap = 2,
            flex_grow = 1,
            height = 46,
            padding = { horizontal = 8, vertical = 4 },
            background = if is_selected then Theme.primary_container else Theme.surface_variant,
            border_width = 1,
            border_color = if is_selected then Theme.primary else Theme.border,
            border_radius = 8,
            cursor = "pointer",
            on_click = function()
                Store.set("bar.telemetry.alert_threshold", thresh_val)
            end,
            children = {
                Zenith.Text({
                    text = label,
                    font_size = 11,
                    font_weight = "bold",
                    color = if is_selected then Theme.primary else Theme.text,
                }),
                Zenith.Text({
                    text = if thresh_val >= 90 then "Crítico" elseif thresh_val >= 80 then "Padrão" else "Sensível",
                    font_size = 8,
                    color = if is_selected then Theme.primary else Theme.text_muted,
                }),
            },
        })
    end

    return Zenith.Box({
        id = "page_telemetry_settings",
        direction = "column",
        gap = 14,
        padding = { horizontal = 18, vertical = 14 },
        children = {
            -- Header
            Zenith.Box({
                direction = "column",
                gap = 2,
                children = {
                    Zenith.Text({ text = "Telemetria & Recursos do Sistema", font_size = 16, font_weight = "bold", color = Theme.text }),
                    Zenith.Text({ text = "Configure as métricas de CPU e RAM, alertas de alta carga e formato dos dados.", font_size = 11, color = Theme.text_muted }),
                },
            }),

            -- Live Preview Banner
            Zenith.Box({
                id = "telemetry_showcase_banner",
                direction = "column",
                align_items = "center",
                justify_content = "center",
                width = 740,
                height = 76,
                gap = 6,
                padding = { horizontal = 14, vertical = 8 },
                background = Theme.surface_container_low,
                border_width = 1,
                border_color = Theme.border,
                border_radius = 12,
                children = {
                    Zenith.Text({
                        text = "AMOSTRA DO WIDGET EM TEMPO REAL",
                        font_size = 8,
                        font_weight = "bold",
                        color = Theme.text_muted,
                    }),
                    Zenith.Box({
                        id = "telemetry_live_preview_box",
                        direction = "row",
                        align_items = "center",
                        gap = 10,
                        padding = { horizontal = 14, vertical = 6 },
                        background = Theme.alpha(Theme.surface, 0.95),
                        border_width = 1,
                        border_color = Theme.border,
                        border_radius = 8,
                        children = preview_children,
                    }),
                },
            }),

            -- Section 1: Habilitação e Visibilidade de Métricas
            Zenith.Box({
                direction = "column",
                gap = 8,
                width = 740,
                padding = { horizontal = 14, vertical = 10 },
                background = Theme.surface_variant,
                border_width = 1,
                border_color = Theme.border,
                border_radius = 10,
                children = {
                    Zenith.Box({
                        direction = "row",
                        justify_content = "space_between",
                        align_items = "center",
                        width = "100%",
                        children = {
                            Zenith.Box({
                                direction = "column",
                                gap = 2,
                                children = {
                                    Zenith.Text({ text = "Exibição do Widget na Barra", font_size = 12, font_weight = "bold", color = Theme.text }),
                                    Zenith.Text({ text = "Habilita ou oculta o widget de telemetria sem perder suas preferências.", font_size = 10, color = Theme.text_muted }),
                                },
                            }),
                            Zenith.Box({
                                id = "toggle_telemetry_enabled",
                                direction = "row",
                                align_items = "center",
                                padding = { horizontal = 10, vertical = 4 },
                                background = if telemetry_enabled then Theme.primary_container else Theme.surface,
                                border_width = 1,
                                border_color = if telemetry_enabled then Theme.primary else Theme.border,
                                border_radius = 6,
                                cursor = "pointer",
                                on_click = function()
                                    Store.set("bar.telemetry.enabled", not telemetry_enabled)
                                end,
                                children = {
                                    Zenith.Text({
                                        text = if telemetry_enabled then "󰄲 HABILITADO" else "󰄱 DESABILITADO",
                                        font_size = 10,
                                        font_weight = "bold",
                                        color = if telemetry_enabled then Theme.primary else Theme.text_muted,
                                    }),
                                },
                            }),
                        },
                    }),

                    Zenith.Box({ width = "100%", height = 1, background = Theme.border, children = {} }),

                    -- Toggle CPU, RAM e Ícones
                    Zenith.Box({
                        direction = "row",
                        gap = 10,
                        width = "100%",
                        children = {
                            Zenith.Box({
                                id = "toggle_telemetry_cpu",
                                direction = "row",
                                align_items = "center",
                                justify_content = "space_between",
                                flex_grow = 1,
                                height = 40,
                                padding = { horizontal = 10, vertical = 4 },
                                background = if show_cpu then Theme.primary_container else Theme.surface,
                                border_width = 1,
                                border_color = if show_cpu then Theme.primary else Theme.border,
                                border_radius = 6,
                                cursor = "pointer",
                                on_click = function()
                                    Store.set("bar.telemetry.show_cpu", not show_cpu)
                                end,
                                children = {
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        gap = 6,
                                        children = {
                                            Zenith.Text({ text = "󰍛", font_size = 12, color = Theme.primary }),
                                            Zenith.Text({ text = "Carga de CPU", font_size = 11, font_weight = "medium", color = Theme.text }),
                                        },
                                    }),
                                    Zenith.Text({ text = if show_cpu then "󰄲" else "󰄱", font_size = 12, color = if show_cpu then Theme.primary else Theme.text_muted }),
                                },
                            }),

                            Zenith.Box({
                                id = "toggle_telemetry_memory",
                                direction = "row",
                                align_items = "center",
                                justify_content = "space_between",
                                flex_grow = 1,
                                height = 40,
                                padding = { horizontal = 10, vertical = 4 },
                                background = if show_memory then Theme.primary_container else Theme.surface,
                                border_width = 1,
                                border_color = if show_memory then Theme.primary else Theme.border,
                                border_radius = 6,
                                cursor = "pointer",
                                on_click = function()
                                    Store.set("bar.telemetry.show_memory", not show_memory)
                                end,
                                children = {
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        gap = 6,
                                        children = {
                                            Zenith.Text({ text = "󰘚", font_size = 12, color = Theme.primary }),
                                            Zenith.Text({ text = "Uso de Memória RAM", font_size = 11, font_weight = "medium", color = Theme.text }),
                                        },
                                    }),
                                    Zenith.Text({ text = if show_memory then "󰄲" else "󰄱", font_size = 12, color = if show_memory then Theme.primary else Theme.text_muted }),
                                },
                            }),

                            Zenith.Box({
                                id = "toggle_telemetry_icons",
                                direction = "row",
                                align_items = "center",
                                justify_content = "space_between",
                                flex_grow = 1,
                                height = 40,
                                padding = { horizontal = 10, vertical = 4 },
                                background = if show_icons then Theme.primary_container else Theme.surface,
                                border_width = 1,
                                border_color = if show_icons then Theme.primary else Theme.border,
                                border_radius = 6,
                                cursor = "pointer",
                                on_click = function()
                                    Store.set("bar.telemetry.show_icons", not show_icons)
                                end,
                                children = {
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        gap = 6,
                                        children = {
                                            Zenith.Text({ text = "󰋔", font_size = 12, color = Theme.primary }),
                                            Zenith.Text({ text = "Ícones Indicadores", font_size = 11, font_weight = "medium", color = Theme.text }),
                                        },
                                    }),
                                    Zenith.Text({ text = if show_icons then "󰄲" else "󰄱", font_size = 12, color = if show_icons then Theme.primary else Theme.text_muted }),
                                },
                            }),
                        },
                    }),
                },
            }),

            -- Section 2: Formato de Memória
            Zenith.Box({
                direction = "column",
                gap = 8,
                width = 740,
                children = {
                    Zenith.Text({ text = "Unidade & Formato da Memória RAM", font_size = 12, font_weight = "bold", color = Theme.text }),
                    Zenith.Text({ text = "Escolha se a quantidade de memória será exibida em porcentagem relativa ou em gigabytes alocados.", font_size = 10, color = Theme.text_muted }),
                    Zenith.Box({
                        direction = "row",
                        gap = 10,
                        width = "100%",
                        children = {
                            make_unit_chip("percent", "Porcentagem (%)", "ex: 45%"),
                            make_unit_chip("gigabytes", "Gigabytes Alocados (GB)", "ex: 3.6 GB"),
                        },
                    }),
                },
            }),

            -- Section 3: Limiar de Alerta
            Zenith.Box({
                direction = "column",
                gap = 8,
                width = 740,
                children = {
                    Zenith.Text({ text = "Limiar de Alerta Visual (Carga Crítica)", font_size = 12, font_weight = "bold", color = Theme.text }),
                    Zenith.Text({ text = "A cor dos ícones de CPU e RAM muda para o tom de aviso quando a utilização ultrapassar esta porcentagem.", font_size = 10, color = Theme.text_muted }),
                    Zenith.Box({
                        direction = "row",
                        gap = 10,
                        width = "100%",
                        children = {
                            make_threshold_chip(70, "70% de Carga"),
                            make_threshold_chip(80, "80% de Carga"),
                            make_threshold_chip(85, "85% (Recomendado)"),
                            make_threshold_chip(90, "90% de Carga"),
                        },
                    }),
                },
            }),

            -- Section 4: Ação de Clique
            Zenith.Box({
                direction = "column",
                gap = 6,
                width = 740,
                children = {
                    Zenith.Text({ text = "Interatividade & Ação de Clique", font_size = 12, font_weight = "bold", color = Theme.text }),
                    Zenith.Text({ text = "Comportamento ao clicar com botão esquerdo sobre o widget de telemetria.", font_size = 10, color = Theme.text_muted }),
                    Zenith.Box({
                        direction = "row",
                        gap = 10,
                        width = "100%",
                        children = {
                            Zenith.Box({
                                id = "btn_telemetry_action_settings",
                                direction = "row",
                                align_items = "center",
                                justify_content = "space_between",
                                flex_grow = 1,
                                height = 46,
                                padding = { horizontal = 12, vertical = 6 },
                                background = if click_action == "popup:toggle:Settings" then Theme.primary_container else Theme.surface_variant,
                                border_width = 1,
                                border_color = if click_action == "popup:toggle:Settings" then Theme.primary else Theme.border,
                                border_radius = 8,
                                cursor = "pointer",
                                on_click = function()
                                    Store.set("bar.telemetry.click_action", "popup:toggle:Settings")
                                end,
                                children = {
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        gap = 6,
                                        children = {
                                            Zenith.Text({ text = "󰒓", font_size = 13, color = Theme.primary }),
                                            Zenith.Text({ text = "Abrir Configurações do Sistema", font_size = 11, font_weight = "medium", color = Theme.text }),
                                        },
                                    }),
                                    Zenith.Text({ text = if click_action == "popup:toggle:Settings" then "SELECIONADO" else "", font_size = 9, font_weight = "bold", color = Theme.primary }),
                                },
                            }),

                            Zenith.Box({
                                id = "btn_telemetry_action_monitor",
                                direction = "row",
                                align_items = "center",
                                justify_content = "space_between",
                                flex_grow = 1,
                                height = 46,
                                padding = { horizontal = 12, vertical = 6 },
                                background = if click_action == "app:system-monitor" then Theme.primary_container else Theme.surface_variant,
                                border_width = 1,
                                border_color = if click_action == "app:system-monitor" then Theme.primary else Theme.border,
                                border_radius = 8,
                                cursor = "pointer",
                                on_click = function()
                                    Store.set("bar.telemetry.click_action", "app:system-monitor")
                                end,
                                children = {
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        gap = 6,
                                        children = {
                                            Zenith.Text({ text = "󱕍", font_size = 13, color = Theme.primary }),
                                            Zenith.Text({ text = "Monitor do Sistema (Task Manager)", font_size = 11, font_weight = "medium", color = Theme.text }),
                                        },
                                    }),
                                    Zenith.Text({ text = if click_action == "app:system-monitor" then "SELECIONADO" else "", font_size = 9, font_weight = "bold", color = Theme.primary }),
                                },
                            }),
                        },
                    }),
                },
            }),

            -- Section 5: Telemetria & Detalhes do Hardware / Engine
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
                    Zenith.Text({ text = "Informações do Motor de Telemetria", font_size = 11, font_weight = "bold", color = Theme.text }),
                    Zenith.Box({
                        direction = "row",
                        justify_content = "space_between",
                        width = "100%",
                        children = {
                            Zenith.Text({ text = "• Motor Reativo: Zenith.Signals.Cpu & Zenith.Signals.Memory (Zero Luau GC/Poll)", font_size = 9, color = Theme.text_muted }),
                            Zenith.Text({ text = "• Alocação Atual: Seção " .. (if telemetry_position == "center" then "Centro" elseif telemetry_position == "left" then "Esquerda" else "Direita") .. ", Vaga " .. tostring(telemetry_slot), font_size = 9, color = Theme.primary }),
                        },
                    }),
                },
            }),
        },
    })
end

return TelemetryPage
