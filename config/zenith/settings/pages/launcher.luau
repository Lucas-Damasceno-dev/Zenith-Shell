--!strict
-- Zenith Desktop Shell — Settings: Launcher Configuration Page
-- Ajustes visuais, dimensões, visualização, ordenação e atalhos do Launcher

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")

local function LauncherPage()
    local launcher_w = Store.get("launcher.width", 640)
    local launcher_h = Store.get("launcher.height", 580)
    local max_results = Store.get("launcher.max_results", 30)
    local item_h = Store.get("launcher.item_height", 52)
    local view_mode = Store.get("launcher.view_mode", "list")
    local sort_mode = Store.get("launcher.sort_mode", "frequent")
    local show_categories = Store.get("launcher.show_categories", true)
    local enable_cmd_mode = Store.get("launcher.enable_cmd_mode", true)
    local clear_on_close = Store.get("launcher.clear_on_close", true)

    -- Helper de Stepper com Chips Rápidos (365px para grade de 2 colunas)
    local function make_stepper(id: string, label: string, icon: string, current_val: number, unit: string, min_v: number, max_v: number, step: number, quick_presets: { number }?, on_change: (number) -> ())
        local chips: { any } = {}
        if quick_presets then
            for _, qv in ipairs(quick_presets) do
                local is_selected = (qv == current_val)
                table.insert(chips, Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    padding = { horizontal = 6, vertical = 2 },
                    background = if is_selected then Theme.primary else Theme.surface,
                    border_width = 1,
                    border_color = if is_selected then Theme.primary else Theme.border,
                    border_radius = 5,
                    cursor = "pointer",
                    on_click = function()
                        on_change(qv)
                    end,
                    children = {
                        Zenith.Text({
                            text = tostring(qv),
                            font_size = 9,
                            font_weight = if is_selected then "bold" else "medium",
                            color = if is_selected then Theme.on_primary else Theme.text_muted,
                        }),
                    },
                }))
            end
        end

        return Zenith.Box({
            id = id,
            direction = "column",
            justify_content = "space_between",
            width = 365,
            height = 70,
            padding = { horizontal = 12, vertical = 7 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.border,
            border_radius = 8,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 8,
                            max_width = 210,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "center",
                                    width = 24,
                                    height = 24,
                                    background = Theme.surface,
                                    border_radius = 6,
                                    border_width = 1,
                                    border_color = Theme.border,
                                    children = {
                                        Zenith.Text({ text = icon, font_size = 13, color = Theme.primary }),
                                    },
                                }),
                                Zenith.Box({
                                    direction = "column",
                                    gap = 1,
                                    max_width = 175,
                                    children = {
                                        Zenith.Text({ text = label, font_size = 11, font_weight = "semibold", color = Theme.text }),
                                        Zenith.Text({ text = string.format("%d %s", current_val, unit), font_size = 9, color = Theme.text_muted }),
                                    },
                                }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 4,
                            children = {
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "center",
                                    width = 24,
                                    height = 24,
                                    background = Theme.surface,
                                    border_radius = 6,
                                    border_width = 1,
                                    border_color = Theme.border,
                                    cursor = "pointer",
                                    on_click = function() on_change(math.max(min_v, current_val - step)) end,
                                    children = { Zenith.Text({ text = "−", font_size = 13, font_weight = "bold", color = Theme.text }) },
                                }),
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "center",
                                    width = 24,
                                    height = 24,
                                    background = Theme.surface,
                                    border_radius = 6,
                                    border_width = 1,
                                    border_color = Theme.border,
                                    cursor = "pointer",
                                    on_click = function() on_change(math.min(max_v, current_val + step)) end,
                                    children = { Zenith.Text({ text = "+", font_size = 13, font_weight = "bold", color = Theme.text }) },
                                }),
                            },
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    width = "100%",
                    children = chips,
                }),
            },
        })
    end

    -- Helper de Toggle Card (365px)
    local function make_toggle(id: string, label: string, icon: string, desc_on: string, desc_off: string, is_active: boolean, on_toggle: () -> ())
        return Zenith.Box({
            id = id,
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = 365,
            height = 70,
            padding = { horizontal = 12, vertical = 7 },
            background = if is_active then Theme.primary_container else Theme.surface_variant,
            border_width = 1,
            border_color = if is_active then Theme.primary else Theme.border,
            border_radius = 8,
            cursor = "pointer",
            on_click = on_toggle,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    max_width = 240,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            justify_content = "center",
                            width = 24,
                            height = 24,
                            background = Theme.surface,
                            border_radius = 6,
                            border_width = 1,
                            border_color = Theme.border,
                            children = {
                                Zenith.Text({ text = icon, font_size = 13, color = Theme.primary }),
                            },
                        }),
                        Zenith.Box({
                            direction = "column",
                            gap = 1,
                            children = {
                                Zenith.Text({ text = label, font_size = 11, font_weight = "semibold", color = Theme.text }),
                                Zenith.Text({ text = if is_active then desc_on else desc_off, font_size = 9, color = Theme.text_muted }),
                            },
                        }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    padding = { horizontal = 6, vertical = 2 },
                    background = Theme.primary,
                    border_radius = 4,
                    children = {
                        Zenith.Text({
                            text = if is_active then "ATIVADO" else "DESATIVADO",
                            font_size = 9,
                            font_weight = "bold",
                            color = Theme.on_primary,
                        }),
                    },
                }),
            },
        })
    end

    -- Helper de Segmented Selector Card (365px)
    local function make_selector(id: string, label: string, icon: string, current_opt: string, options: { { id: string, label: string } }, on_select: (string) -> ())
        local opt_buttons = {}
        for _, opt in ipairs(options) do
            local is_selected = (opt.id == current_opt)
            table.insert(opt_buttons, Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "center",
                flex_grow = 1,
                height = 24,
                padding = { horizontal = 6 },
                background = if is_selected then Theme.primary else Theme.surface,
                border_width = 1,
                border_color = if is_selected then Theme.primary else Theme.border,
                border_radius = 5,
                cursor = "pointer",
                on_click = function() on_select(opt.id) end,
                children = {
                    Zenith.Text({
                        text = opt.label,
                        font_size = 9,
                        font_weight = if is_selected then "bold" else "medium",
                        color = if is_selected then Theme.on_primary else Theme.text_muted,
                    }),
                },
            }))
        end

        return Zenith.Box({
            id = id,
            direction = "column",
            justify_content = "space_between",
            width = 365,
            height = 70,
            padding = { horizontal = 12, vertical = 7 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.border,
            border_radius = 8,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            justify_content = "center",
                            width = 24,
                            height = 24,
                            background = Theme.surface,
                            border_radius = 6,
                            border_width = 1,
                            border_color = Theme.border,
                            children = {
                                Zenith.Text({ text = icon, font_size = 13, color = Theme.primary }),
                            },
                        }),
                        Zenith.Text({ text = label, font_size = 11, font_weight = "semibold", color = Theme.text }),
                    },
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    width = "100%",
                    children = opt_buttons,
                }),
            },
        })
    end

    -- Mini Wireframe Preview do Launcher (740px)
    local function make_live_preview()
        local preview_ratio = 0.55
        local p_width = math.floor(launcher_w * preview_ratio)
        local p_item_h = if view_mode == "compact" then 22 else 28

        return Zenith.Box({
            id = "launcher_live_preview_card",
            direction = "column",
            align_items = "center",
            width = 740,
            padding = 12,
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.border,
            border_radius = 10,
            gap = 8,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "space_between",
                    width = "100%",
                    children = {
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            gap = 6,
                            children = {
                                Zenith.Text({ text = "󰍉", font_size = 13, color = Theme.primary }),
                                Zenith.Text({ text = "Prévia em Tempo Real da Cápsula", font_size = 11, font_weight = "bold", color = Theme.text }),
                            },
                        }),
                        Zenith.Text({
                            text = string.format("%d×%d px • Modo: %s", launcher_w, launcher_h, if view_mode == "compact" then "Compacto" else "Detalhado"),
                            font_size = 9,
                            color = Theme.text_muted,
                        }),
                    },
                }),

                -- Container da Janela em Miniatura
                Zenith.Box({
                    direction = "column",
                    width = p_width,
                    padding = 8,
                    background = Theme.background,
                    border_width = 1,
                    border_color = Theme.primary,
                    border_radius = 12,
                    gap = 6,
                    children = {
                        -- Mini Search Bar
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            width = "100%",
                            height = 24,
                            padding = { horizontal = 8 },
                            background = Theme.surface_variant,
                            border_width = 1,
                            border_color = Theme.primary,
                            border_radius = 8,
                            children = {
                                Zenith.Text({ text = "󰍉", font_size = 11, color = Theme.primary }),
                                Zenith.Text({ text = "  Pesquise aplicativos...", font_size = 9, color = Theme.text_muted }),
                            },
                        }),

                        -- Mini Categories (se ativado)
                        if show_categories then
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                gap = 4,
                                width = "100%",
                                height = 16,
                                children = {
                                    Zenith.Box({ padding = { horizontal = 6, vertical = 1 }, background = Theme.primary, border_radius = 8, children = { Zenith.Text({ text = "Todos", font_size = 7, color = "#fff" }) } }),
                                    Zenith.Box({ padding = { horizontal = 6, vertical = 1 }, background = Theme.surface_variant, border_radius = 8, children = { Zenith.Text({ text = "Dev", font_size = 7, color = Theme.text_muted }) } }),
                                    Zenith.Box({ padding = { horizontal = 6, vertical = 1 }, background = Theme.surface_variant, border_radius = 8, children = { Zenith.Text({ text = "Web", font_size = 7, color = Theme.text_muted }) } }),
                                },
                            })
                        else nil,

                        -- Mini Items
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            width = "100%",
                            height = p_item_h,
                            padding = { horizontal = 6 },
                            background = Theme.primary_container,
                            border_width = 1,
                            border_color = Theme.primary,
                            border_radius = 6,
                            children = {
                                Zenith.Text({ text = "󰖟", font_size = 12, color = Theme.primary }),
                                Zenith.Text({ text = "  Brave Browser", font_size = 9, font_weight = "bold", color = Theme.text }),
                            },
                        }),
                        Zenith.Box({
                            direction = "row",
                            align_items = "center",
                            width = "100%",
                            height = p_item_h,
                            padding = { horizontal = 6 },
                            background = "transparent",
                            border_radius = 6,
                            children = {
                                Zenith.Text({ text = "󰞷", font_size = 12, color = Theme.text_muted }),
                                Zenith.Text({ text = "  Terminal Alacritty", font_size = 9, color = Theme.text }),
                            },
                        }),
                    },
                }),
            },
        })
    end

    return Zenith.Box({
        id = "settings_page_launcher",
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
                        text = "Configurações do Launcher",
                        font_size = 17,
                        font_weight = "bold",
                        color = Theme.text,
                    }),
                    Zenith.Text({
                        text = "Personalize dimensões, modos de exibição, filtros e atalhos rápidos do Launcher.",
                        font_size = 11,
                        color = Theme.text_muted,
                    }),
                },
            }),

            -- Prévia ao vivo da cápsula
            make_live_preview(),

            -- Seção 1: Geometria & Dimensões
            Zenith.Box({
                direction = "column",
                gap = 8,
                width = 740,
                children = {
                    Zenith.Text({ text = "GEOMETRIA & DIMENSÕES", font_size = 10, font_weight = "bold", color = Theme.primary }),
                    Zenith.Box({
                        direction = "row",
                        gap = 10,
                        width = "100%",
                        children = {
                            make_stepper("stepper_launcher_width", "Largura da Janela", "󰹑", launcher_w, "px", 500, 840, 20, { 560, 640, 720, 800 }, function(val)
                                Store.set("launcher.width", val)
                            end),
                            make_stepper("stepper_launcher_height", "Altura da Janela", "󰹑", launcher_h, "px", 440, 760, 20, { 500, 580, 660, 720 }, function(val)
                                Store.set("launcher.height", val)
                            end),
                        },
                    }),
                    Zenith.Box({
                        direction = "row",
                        gap = 10,
                        width = "100%",
                        children = {
                            make_stepper("stepper_launcher_max_results", "Limite de Resultados", "󰍉", max_results, "apps", 10, 80, 5, { 15, 30, 45, 60 }, function(val)
                                Store.set("launcher.max_results", val)
                            end),
                            make_stepper("stepper_launcher_item_height", "Altura dos Cards", "󰆤", item_h, "px", 40, 64, 4, { 44, 48, 52, 60 }, function(val)
                                Store.set("launcher.item_height", val)
                            end),
                        },
                    }),
                },
            }),

            -- Seção 2: Visualização & Ordenação
            Zenith.Box({
                direction = "column",
                gap = 8,
                width = 740,
                children = {
                    Zenith.Text({ text = "VISUALIZAÇÃO & ORDENAÇÃO", font_size = 10, font_weight = "bold", color = Theme.primary }),
                    Zenith.Box({
                        direction = "row",
                        gap = 10,
                        width = "100%",
                        children = {
                            make_selector("selector_launcher_view_mode", "Modo de Exibição", "󰕰", view_mode, {
                                { id = "list", label = "Detalhado" },
                                { id = "compact", label = "Compacto" },
                            }, function(val)
                                Store.set("launcher.view_mode", val)
                            end),
                            make_selector("selector_launcher_sort_mode", "Ordenação Padrão", "󰒺", sort_mode, {
                                { id = "frequent", label = "Mais Usados" },
                                { id = "alphabetical", label = "A-Z" },
                            }, function(val)
                                Store.set("launcher.sort_mode", val)
                            end),
                        },
                    }),
                },
            }),

            -- Seção 3: Comportamento & Atalhos
            Zenith.Box({
                direction = "column",
                gap = 8,
                width = 740,
                children = {
                    Zenith.Text({ text = "COMPORTAMENTO & RECURSOS", font_size = 10, font_weight = "bold", color = Theme.primary }),
                    Zenith.Box({
                        direction = "row",
                        gap = 10,
                        width = "100%",
                        children = {
                            make_toggle("toggle_launcher_show_categories", "Pílulas de Categoria", "󰀻", "Barra de categorias ativa", "Barra de categorias oculta", show_categories, function()
                                Store.set("launcher.show_categories", not show_categories)
                            end),
                            make_toggle("toggle_launcher_cmd_mode", "Modo de Comandos (:)", "󰞷", "Atalhos de terminal ativos", "Comandos rápidos desativados", enable_cmd_mode, function()
                                Store.set("launcher.enable_cmd_mode", not enable_cmd_mode)
                            end),
                        },
                    }),
                    Zenith.Box({
                        direction = "row",
                        gap = 10,
                        width = "100%",
                        children = {
                            make_toggle("toggle_launcher_clear_close", "Limpar Busca ao Fechar", "󰦨", "Reseta o termo ao fechar", "Mantém a última busca salva", clear_on_close, function()
                                Store.set("launcher.clear_on_close", not clear_on_close)
                            end),

                            -- Card de Atalho
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                justify_content = "space_between",
                                width = 365,
                                height = 70,
                                padding = { horizontal = 12, vertical = 7 },
                                background = Theme.surface_variant,
                                border_width = 1,
                                border_color = Theme.border,
                                border_radius = 8,
                                children = {
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        gap = 8,
                                        children = {
                                            Zenith.Box({
                                                direction = "row",
                                                align_items = "center",
                                                justify_content = "center",
                                                width = 24,
                                                height = 24,
                                                background = Theme.surface,
                                                border_radius = 6,
                                                border_width = 1,
                                                border_color = Theme.border,
                                                children = {
                                                    Zenith.Text({ text = "󰌌", font_size = 13, color = Theme.primary }),
                                                },
                                            }),
                                            Zenith.Box({
                                                direction = "column",
                                                gap = 1,
                                                children = {
                                                    Zenith.Text({ text = "Atalho Global", font_size = 11, font_weight = "semibold", color = Theme.text }),
                                                    Zenith.Text({ text = "Tecla Super ou Super+Espaço", font_size = 9, color = Theme.text_muted }),
                                                },
                                            }),
                                        },
                                    }),
                                    Zenith.Box({
                                        direction = "row",
                                        align_items = "center",
                                        padding = { horizontal = 6, vertical = 2 },
                                        background = Theme.surface,
                                        border_radius = 4,
                                        border_width = 1,
                                        border_color = Theme.border,
                                        children = {
                                            Zenith.Text({ text = "SUPER", font_size = 9, font_weight = "bold", color = Theme.primary }),
                                        },
                                    }),
                                },
                            }),
                        },
                    }),
                },
            }),
        },
    })
end

return LauncherPage
