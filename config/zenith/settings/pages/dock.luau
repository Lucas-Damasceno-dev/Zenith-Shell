--!strict
-- Zenith Desktop Shell — Configurações: Dock
-- Liga a superfície do dock (overlays/Dock.luau), ocultação, ampliação e apps fixados.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local DockPins = Zenith.import("core/dock_pins")

local function pinned(): { any }
    local list = Store.get("dock.pinned", nil)
    return if type(list) == "table" then list else {}
end

local function move_pin(from_idx: number, to_idx: number)
    local list = table.clone(pinned())
    if from_idx < 1 or from_idx > #list or to_idx < 1 or to_idx > #list or from_idx == to_idx then
        return
    end
    local item = list[from_idx]
    list[from_idx] = list[to_idx]
    list[to_idx] = item
    local function apply()
        Store.set("dock.pinned", list)
    end
    if type(Store.batch) == "function" then
        Store.batch("Reordenar fixados do dock", apply)
    else
        apply()
    end
end

local function unpin(idx: number)
    local list = table.clone(pinned())
    if idx < 1 or idx > #list then
        return
    end
    table.remove(list, idx)
    local function apply()
        Store.set("dock.pinned", list)
    end
    if type(Store.batch) == "function" then
        Store.batch("Desafixar app do dock", apply)
    else
        apply()
    end
end

local function pin_action_btn(id: string, icon: string, label: string, can: boolean, on_click: () -> ())
    return Zenith.Box({
        id = id,
        direction = "row",
        align_items = "center",
        justify_content = "center",
        gap = Theme.space.xs,
        height = 32,
        padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
        background = Theme.surface,
        border_width = 1,
        border_color = Theme.border,
        border_radius = Theme.radius.md,
        hover_border_color = if can then Theme.outline else nil,
        cursor = if can then "pointer" else nil,
        tooltip = if can then label else nil,
        on_click = if can then on_click else nil,
        children = {
            Zenith.Text({
                text = icon,
                font_size = Theme.font.label,
                color = if can then Theme.primary else Theme.border,
            }),
            Zenith.Text({
                text = label,
                font_size = Theme.font.caption,
                font_weight = "bold",
                color = if can then Theme.text else Theme.border,
                truncate = true,
            }),
        },
    })
end

local function DockPage()
    local enabled = Store.get("dock.enabled", false) == true
    local active_tab = Store.get("ui.settings.dock_tab", "all")
    local pin_list = pinned()
    local total = #pin_list
    local rows: { any } = {}
    for i, p in ipairs(pin_list) do
        local class = tostring(p.class or "")
        local can_up = i > 1
        local can_down = i < total
        table.insert(rows, Zenith.Box({
            id = "dock_pin_row_" .. tostring(i),
            direction = "row",
            align_items = "center",
            gap = Theme.space.sm,
            width = "100%",
            height = 40,
            padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.border,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Image({ src = tostring(p.icon or string.lower(class)), width = 24, height = 24 }),
                Zenith.Box({ direction = "column", flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                    Zenith.Text({ text = tostring(p.name or class), font_size = Theme.font.label, font_weight = "medium", color = Theme.text, truncate = true }),
                    Zenith.Text({ text = tostring(p.exec or class), font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
                } }),
                pin_action_btn("btn_dock_pin_up_" .. tostring(i), "󰁝", "Subir", can_up, function()
                    move_pin(i, i - 1)
                end),
                pin_action_btn("btn_dock_pin_down_" .. tostring(i), "󰁅", "Descer", can_down, function()
                    move_pin(i, i + 1)
                end),
                C.button("dock_unpin_" .. tostring(i), "󰐃", "Desafixar", function()
                    unpin(i)
                end),
            },
        }))
    end
    if #rows == 0 then
        table.insert(rows, Zenith.Text({ text = "Nenhum aplicativo fixado. Clique direito num ícone do dock fixa ou desafixa.", font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }))
    end

    -- Saída do dock: escolha do compositor, monitor focado (acompanha o foco) ou uma saída fixa
    local function monitor_options(): { any }
        local opts: { any } = {
            { value = "", label = "Automático", hint = "Saída escolhida pelo compositor" },
            { value = "focused", label = "Monitor focado", hint = "Acompanha o foco entre monitores" },
        }
        local ok, outs = pcall(function()
            return (Zenith :: any).Services.outputs()
        end)
        if ok and type(outs) == "table" then
            for _, o in ipairs(outs) do
                if type(o.name) == "string" and o.name ~= "" then
                    table.insert(opts, { value = o.name, label = o.name })
                end
            end
        end
        return opts
    end

    local function make_tab_button(tab_id: string, label: string, icon: string)
        local is_current = active_tab == tab_id
        return Zenith.Box({
            id = "tab_btn_dock_" .. tab_id,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = Theme.space.xs,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            height = 32,
            background = if is_current then Theme.primary_container else "transparent",
            gradient = if is_current then Theme.gradient("soft") else nil,
            border_width = 1,
            border_color = if is_current then Theme.alpha(Theme.primary, 0.48) else "transparent",
            border_radius = Theme.radius.md,
            hover_background = if is_current then nil else Theme.hover,
            cursor = "pointer",
            on_click = function()
                Store.set("ui.settings.dock_tab", tab_id)
            end,
            children = {
                Zenith.Text({ text = icon, font_size = Theme.font.title, color = if is_current then Theme.primary else Theme.text_muted }),
                Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = if is_current then "bold" else "medium", color = if is_current then Theme.primary else Theme.text, truncate = true }),
            },
        })
    end

    local show_general = active_tab == "all" or active_tab == "general"
    local show_behavior = active_tab == "all" or active_tab == "behavior"
    local show_pinned = active_tab == "all" or active_tab == "pinned"

    local children: { any } = {
        C.section("Dock", "Superfície própria na base da tela, com apps fixados e abertos.", {
            C.overlay_preview("preview_dock", "Dock"),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                gap = Theme.space.sm,
                width = "100%",
                padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
                background = Theme.surface_container_low,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = Theme.space.sm,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = if enabled then "󰄲 Dock Ativo" else "󰄱 Dock Oculto",
                                font_size = Theme.font.label,
                                font_weight = "bold",
                                color = if enabled then Theme.primary else Theme.text_muted,
                                truncate = true,
                            }),
                            Zenith.Text({
                                text = string.format("• %d apps fixados", total),
                                font_size = Theme.font.caption,
                                color = Theme.text_muted,
                                truncate = true,
                            }),
                        },
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = Theme.space.xs,
                        children = {
                            C.button("btn_dock_toggle_enable", if enabled then "󰘸 Ocultar" else "󱂬 Ativar", function()
                                Store.set("dock.enabled", not enabled)
                            end),
                            C.button("btn_dock_open_context_menu", "󰍜", "Menu de Contexto", function()
                                Zenith.action("popup:toggle:DockMenu")
                            end),
                        },
                    }),
                },
            }),
            Zenith.Box({
                direction = "row",
                gap = Theme.space.xs,
                width = "100%",
                padding = { top = Theme.space.xxs, bottom = Theme.space.xxs },
                children = {
                    make_tab_button("all", "Tudo", "󰕮"),
                    make_tab_button("general", "Geral & Estilo", "󱂬"),
                    make_tab_button("behavior", "Comportamento", "󰘵"),
                    make_tab_button("pinned", string.format("Fixados (%d)", total), "󰐃"),
                },
            }),
            C.row({
                C.toggle("toggle_dock_enabled", "dock.enabled", false, "󱂬", "Mostrar dock", "Cria ou remove a superfície na hora"),
                C.toggle("toggle_dock_autohide", "dock.autoHide", true, "󰘸", "Ocultar automaticamente", "Aparece ao encostar o cursor na base"),
            }),
            C.chips("chip_dock_autohide_mode_", "dock.autohide_mode", "intellihide", {
                { value = "intellihide", label = "Com janelas", hint = "Oculta se houver janela sob o dock" },
                { value = "always", label = "Sempre", hint = "Oculta sempre que o cursor sair" },
            }),
            C.chips("chip_dock_position_", "dock.position", "bottom", {
                { value = "bottom", label = "󱔓  Base" },
                { value = "left", label = "󱂪  Esquerda" },
                { value = "right", label = "󱂫  Direita" },
            }),
            C.chips("chip_dock_monitor_", "dock.monitor", "", monitor_options()),
            C.stepper("stepper_dock_autohide_delay", "Atraso para ocultar (ms)", "󱫡", tonumber(Store.get("dock.autohide_delay_ms", 350)) or 350, 0, 2000, 50, { 150, 350, 600, 1000 }, function(v: number)
                Store.set("dock.autohide_delay_ms", v)
            end, function(v: number)
                return tostring(v) .. " ms"
            end),
        }),
    }

    if show_general then
        table.insert(children, C.section("Aparência", "Tamanho dos ícones e comportamento sob o cursor.", {
            C.row({
                C.toggle("toggle_dock_magnification", "dock.magnification", true, "󰍉", "Ampliar sob o cursor", "Ícones crescem perto do ponteiro"),
                C.toggle("toggle_dock_running", "dock.show_running", true, "󰖯", "Mostrar abertos", "Apps não fixados à direita do divisor"),
            }),
            C.row({
                C.slider("slider_dock_magnification_scale", "dock.magnification_scale", 1.55, 1.0, 2.0, 0.05, "󰍉", "Intensidade da ampliação",
                    function(v: number) return string.format("%.2fx", v) end),
                C.slider("slider_dock_magnification_radius", "dock.magnification_radius", 130, 40, 400, 5, "󰺕", "Raio de influência (px)",
                    function(v: number) return string.format("%d px", math.floor(v + 0.5)) end),
            }),
            C.grid({
                C.stepper("stepper_dock_icon", "Ícones (px)", "󰀻", tonumber(Store.get("dock.icon_size", 40)) or 40, 28, 64, 4, { 32, 40, 48, 56 }, function(v: number)
                    Store.set("dock.icon_size", v)
                end),
                C.stepper("stepper_dock_height", "Altura da superfície (px)", "󰘵", tonumber(Store.get("dock.height", 58)) or 58, 44, 96, 2, { 52, 58, 64, 72 }, function(v: number)
                    Store.set("dock.height", v)
                end),
            }, 2),
            C.chips("chip_dock_multi_window_indicator_", "dock.multi_window_indicator", "dots", {
                { value = "dots", label = "Pontos (até 3)", hint = "Exibe até 3 pontos sob o ícone" },
                { value = "bar", label = "Barra única", hint = "Exibe barra horizontal sob o ícone" },
            }),
        }))
    end

    if show_behavior then
        table.insert(children, C.section("Comportamento", "Ação ao clicar com o botão do meio num ícone do dock.", {
            C.toggle("toggle_dock_context_menu", "dock.enable_context_menu", true, "", "Menu de contexto", "Clique direito abre opções do app"),
            C.chips("chip_dock_middle_click_", "dock.middle_click_action", "new_instance", {
                { value = "new_instance", label = "Nova janela", hint = "Abre nova janela" },
                { value = "close_window", label = "Fechar janela", hint = "Fecha a janela focada" },
                { value = "none", label = "Nada", hint = "Ignora o clique" },
            }),
        }))

        table.insert(children, C.section("Acessórios e Módulos", "Módulos e atalhos integrados ao dock.", {
            C.row({
                C.toggle("toggle_dock_mpris", "dock.show_mpris", true, "󰝚", "Pílula de Mídia (MPRIS)", "Controles e faixa atual no dock"),
                C.toggle("toggle_dock_trash", "dock.show_trash", true, "󰩺", "Lixeira", "Ícone com contador e esvaziamento rápido"),
            }),
            C.row({
                C.toggle("toggle_dock_recent_files", "dock.show_recent_files", true, "󰉋", "Arquivos Recentes", "Atalho para histórico de arquivos"),
                C.toggle("toggle_dock_scratchpad", "dock.show_scratchpad", true, "󰖲", "Scratchpad", "Acesso rápido a janelas minimizadas"),
            }),
            C.row({
                C.toggle("toggle_dock_utilities", "dock.show_utilities", false, "󰈊", "Utilitários Rápidos", "Seletor de cor, captura de tela e atalhos"),
            }),
        }))
    end

    if show_pinned then
        local fixados_content: { any } = {}
        for _, r in ipairs(rows) do
            table.insert(fixados_content, r)
        end
        table.insert(fixados_content, C.row({
            C.button("btn_dock_save_layout", "󰆓", "Salvar layout", function()
                local p_list = pinned()
                if #p_list > 0 then
                    Store.set("dock.saved_layout", p_list)
                end
            end),
            C.confirm_button("btn_dock_reset_layout", "󰦛", "Restaurar padrão", function()
                if type(DockPins.DEFAULT_PINNED) == "table" then
                    Store.set("dock.pinned", DockPins.DEFAULT_PINNED)
                end
            end),
        }))
        table.insert(children, C.section("Fixados", "Ordem do dock. Clique direito num ícone do dock fixa ou desafixa o app.", fixados_content))
    end

    return C.page("settings_page_dock", "Dock", "Lançador de apps na base da tela com ampliação e controles avançados.", children)
end

return DockPage
