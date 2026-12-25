--!strict
-- Zenith Desktop Shell — Settings: Workspaces
-- Estilo dos indicadores, quantidade exibida e interação por rolagem.

local Store = Zenith.import("core/store")
local Common = Zenith.import("bar/common")
local C = Zenith.import("settings/components")

local WS_ICON_PRESETS: { [string]: { [string]: string } } = {
    default = {
        ["1"] = "󰞷", ["2"] = "󰈹", ["3"] = "󰨞", ["4"] = "󰉋", ["5"] = "󰍡",
        ["6"] = "󰝚", ["7"] = "󰇮", ["8"] = "󰓓", ["9"] = "󰒓", ["10"] = "󰖲",
    },
    dev = {
        ["1"] = "󰞷", ["2"] = "󰖟", ["3"] = "󰅩", ["4"] = "󰉋", ["5"] = "󰭹",
        ["6"] = "󰎆", ["7"] = "󰇮", ["8"] = "󰊗", ["9"] = "󰒓", ["10"] = "󰖲",
    },
    numbers = {
        ["1"] = "󰎤", ["2"] = "󰎧", ["3"] = "󰎪", ["4"] = "󰎭", ["5"] = "󰎱",
        ["6"] = "󰎳", ["7"] = "󰎶", ["8"] = "󰎹", ["9"] = "󰎼", ["10"] = "󰿩",
    },
}

local function apply_icons_preset(label: string, preset: { [string]: string })
    Store.batch("Ícones: " .. label, function()
        Store.reset("bar.workspaces.icons")
        Store.set("bar.workspaces.icons", table.clone(preset))
    end)
end

local function preview_subtitle(mode: string, fixed_count: number): string
    if mode == "fixed" then
        return string.format("Fixo • %d %s", fixed_count, if fixed_count == 1 then "vaga" else "vagas")
    end
    local ws_count = 0
    local snap = Common.service("Workspaces")
    if type(snap) == "table" and type(snap.workspaces) == "table" then
        for _, ws in ipairs(snap.workspaces) do
            local wid = tonumber(ws.id)
            if wid and wid > 0 then
                ws_count += 1
            end
        end
    end
    return string.format("Dinâmico • %d %s", ws_count, if ws_count == 1 then "ativo" else "ativos")
end

local function WorkspacesPage()
    local mode = Store.get("bar.workspaces.count_mode", "fixed")
    local style = tostring(Store.get("bar.workspaces.style", "pills"))
    local fixed_count = math.max(1, math.min(10, tonumber(Store.get("bar.workspaces.fixed_count", 5)) or 5))
    local subtitle = preview_subtitle(mode, fixed_count)
    local preview_banner = C.preview("workspaces_showcase_banner", "workspaces")
    if type(preview_banner) == "table" and type(preview_banner.children) == "table" and preview_banner.children[1] then
        preview_banner.children[1].text = "Prévia • " .. subtitle
    end

    local count_children: { any } = {
        C.chips("chip_ws_mode_", "bar.workspaces.count_mode", "fixed", {
            { value = "fixed", label = "Fixa", hint = "sempre 1..N" },
            { value = "dynamic", label = "Dinâmica", hint = "só existentes" },
        }),
    }
    if mode == "fixed" then
        table.insert(count_children, C.chips("chip_ws_count_", "bar.workspaces.fixed_count", 5, {
            { value = 3, label = "3" },
            { value = 5, label = "5" },
            { value = 7, label = "7" },
            { value = 10, label = "10" },
        }))
    elseif mode == "dynamic" then
        table.insert(count_children, C.row({
            C.toggle("toggle_ws_hide_empty", "bar.workspaces.hide_empty", false, "󰈉", "Ocultar vazios", "Mantém o ativo"),
        }))
    end

    local icon_fields: { any } = {}
    for i = 1, 5 do
        local idx_str = tostring(i)
        local def_icon = WS_ICON_PRESETS.default[idx_str] or "󰖲"
        table.insert(icon_fields, C.text_field(
            "input_ws_icon_" .. idx_str,
            "bar.workspaces.icons." .. idx_str,
            def_icon,
            def_icon,
            "WS " .. idx_str,
            def_icon,
            function(text: string)
                if text == "" then
                    Store.reset("bar.workspaces.icons." .. idx_str)
                else
                    Store.set("bar.workspaces.icons." .. idx_str, text)
                end
            end
        ))
    end

    return C.page("settings_page_workspaces", "Workspaces", "", {
        preview_banner,
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_workspace_switcher", "WorkspaceSwitcher"),
        }),
        C.enable_card("workspaces", ""),
        C.section("Estilo", "", {
            C.chips("chip_ws_style_", "bar.workspaces.style", "pills", {
                { value = "pills", label = "Pílulas" },
                { value = "dots", label = "Pontos" },
                { value = "numbers", label = "Números", hint = "1 2 3" },
                { value = "roman", label = "Romanos", hint = "I II III" },
                { value = "icons", label = "Ícones" },
            }),
        }),
        C.accordion("ws_acc_custom_icons", "Ícones personalizados", "Presets e edição rápida para estilo Ícones", style == "icons", {
            C.grid({
                C.button("btn_ws_icons_preset_default", "󰞷", "Padrão", function()
                    apply_icons_preset("Padrão", WS_ICON_PRESETS.default)
                end),
                C.button("btn_ws_icons_preset_dev", "󰅩", "Dev / Web / Term", function()
                    apply_icons_preset("Dev / Web / Term", WS_ICON_PRESETS.dev)
                end),
                C.button("btn_ws_icons_preset_numbers", "󰎤", "Números circulares", function()
                    apply_icons_preset("Números circulares", WS_ICON_PRESETS.numbers)
                end),
                C.button("btn_ws_icons_clear", "󰑓", "Limpar ícones", function()
                    Store.reset("bar.workspaces.icons")
                end),
            }, 2),
            C.grid(icon_fields, 5),
        }),
        C.section("Quantidade", "", count_children),
        C.section("Comportamento", "", {
            C.row({
                C.toggle("toggle_ws_show_occupied", "bar.workspaces.show_occupied", true, "󰖲", "Destacar ocupados", nil),
                C.toggle("toggle_ws_scroll_switch", "bar.workspaces.scroll_switch", true, "󰍽", "Rolar para trocar", nil),
            }),
            C.row({
                C.toggle("toggle_ws_per_monitor", "bar.workspaces.per_monitor", true, "󰍹", "Por monitor", nil),
                C.toggle("toggle_ws_show_window_count", "bar.workspaces.show_window_count", false, "󰎤", "Contagem de janelas", nil),
            }),
            C.row({
                C.toggle("toggle_ws_scroll_empty", "bar.workspaces.scroll_empty", false, "󰍽", "Rolar por vazios", "Modo dinâmico"),
                C.toggle("toggle_workspaces_app_icons", "bar.workspaces.show_app_icons", false, "grid", "Ícones dos apps", "Mostra até 2 ícones de janelas abertas na pílula"),
            }),
        }),
        C.section("Ações rápidas", "", {
            C.grid({
                C.button("btn_ws_open_switcher", "󰖲", "Workspaces", "popup:toggle:WorkspaceSwitcher"),
                C.button("btn_ws_open_expose", "󱂬", "Exposé", "popup:toggle:Expose"),
                C.confirm_button("btn_ws_reset", "󰦨", "Redefinir", function()
                    Store.reset("bar.workspaces")
                end),
            }, 2),
        }),
    })
end

return WorkspacesPage
