--!strict
-- Zenith Desktop Shell — Configurações: Widget personalizado (saída de comando)
-- Catálogo de modelos e gerenciamento de instâncias (bar.custom_widgets).
-- Se nenhuma instância específica estiver selecionada (ou nenhuma existir), exibe o catálogo com modelos prontos.
-- Opções em bar.custom_<n>.*; estilo/ações comuns vêm do cartão C.widget_options (via contexto).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local Widgets = Zenith.import("bar/widgets")

type Template = {
    id: string,
    label: string,
    icon: string,
    description: string,
    command: string,
    interval_s: number,
}

local TEMPLATES: { Template } = {
    {
        id = "uptime",
        label = "Uptime",
        icon = "󰔟",
        description = "Tempo em atividade do sistema",
        command = "uptime -p",
        interval_s = 60,
    },
    {
        id = "public_ip",
        label = "IP Público",
        icon = "󰩠",
        description = "Endereço IP externo via ifconfig.me",
        command = "curl -s ifconfig.me",
        interval_s = 300,
    },
    {
        id = "vpn",
        label = "Status VPN",
        icon = "󰖂",
        description = "Conexões de rede VPN ativas",
        command = "nmcli -t -f NAME,TYPE con show --active | grep -c vpn",
        interval_s = 15,
    },
    {
        id = "cpu_temp",
        label = "Temperatura da CPU",
        icon = "󰔏",
        description = "Sensor térmico da CPU via thermal_zone ou sensors",
        command = "awk '{printf \"%d°C\", $1/1000}' /sys/class/thermal/thermal_zone0/temp 2>/dev/null || sensors 2>/dev/null | awk '/Package id 0/ {print $4}'",
        interval_s = 10,
    },
    {
        id = "kernel",
        label = "Kernel",
        icon = "󰌽",
        description = "Versão do kernel em execução",
        command = "uname -r",
        interval_s = 3600,
    },
    {
        id = "weather",
        label = "Clima simples",
        icon = "󰖐",
        description = "Condições do tempo resumidas via wttr.in",
        command = "curl -s 'wttr.in/?format=%c%t'",
        interval_s = 900,
    },
}

local function apply_template(tmpl: Template)
    local new_id = Widgets.add_custom()
    local prefix = "bar." .. new_id
    Store.batch("Modelo " .. tmpl.label, function()
        Store.set(prefix .. ".label", tmpl.label)
        Store.set(prefix .. ".icon", tmpl.icon)
        Store.set(prefix .. ".command", tmpl.command)
        Store.set(prefix .. ".interval_s", tmpl.interval_s)
    end)
    Store.set("ui.settings.category", new_id)
end

local function create_blank()
    local new_id = Widgets.add_custom()
    Store.set("ui.settings.category", new_id)
end

local function render_template_card(tmpl: Template): any
    local interval_label = if tmpl.interval_s >= 60
        then string.format("%d min", math.floor(tmpl.interval_s / 60))
        else string.format("%d s", tmpl.interval_s)

    return Zenith.Box({
        id = "card_template_" .. tmpl.id,
        direction = "column",
        gap = 8,
        flex_grow = 1,
        flex_basis = 0,
        min_width = 0,
        padding = 12,
        background = Theme.surface,
        border_width = 1,
        border_color = Theme.border,
        border_radius = Theme.radius.lg,
        hover_border_color = Theme.outline,
        hover_background = Theme.surface_container_high,
        cursor = "pointer",
        on_click = function()
            apply_template(tmpl)
        end,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                gap = 6,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 8,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = tmpl.icon,
                                font_size = Theme.font.title,
                                color = Theme.primary,
                            }),
                            Zenith.Text({
                                text = tmpl.label,
                                font_size = Theme.font.body,
                                font_weight = "bold",
                                color = Theme.text,
                                truncate = true,
                            }),
                        },
                    }),
                    Zenith.Text({
                        text = interval_label,
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                    }),
                },
            }),
            Zenith.Text({
                text = tmpl.description,
                font_size = Theme.font.caption,
                color = Theme.text_muted,
                truncate = true,
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                width = "100%",
                padding = { horizontal = 8, vertical = 4 },
                background = Theme.surface_container_high,
                border_radius = Theme.radius.sm,
                children = {
                    Zenith.Text({
                        text = tmpl.command,
                        font_size = Theme.font.caption,
                        color = Theme.text,
                        truncate = true,
                    }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "flex_end",
                width = "100%",
                children = {
                    Zenith.Text({
                        text = "Usar modelo 󰁔",
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        color = Theme.primary,
                    }),
                },
            }),
        },
    })
end

local function render_catalog_page(custom_ids: { string }): any
    local sections: { any } = {
        C.section("Criar widget", "Adicione um indicador em branco para configurar seu próprio comando e opções.", {
            C.row({
                C.button("btn_create_custom_widget", "󰐕", "Criar widget", create_blank, true),
            }),
        }),
    }

    local template_cards: { any } = {}
    for _, tmpl in ipairs(TEMPLATES) do
        table.insert(template_cards, render_template_card(tmpl))
    end
    table.insert(sections, C.section("Modelos prontos", "Configurações prontas para comandos frequentes. Clique em um modelo para criá-lo automaticamente.", {
        C.grid(template_cards, 2),
    }))

    if #custom_ids > 0 then
        local existing_items: { any } = {}
        for _, cid in ipairs(custom_ids) do
            local cprefix = "bar." .. cid
            local clabel = tostring(Store.get(cprefix .. ".label", cid))
            local cicon = tostring(Store.get(cprefix .. ".icon", "󰘦"))
            local ccmd = tostring(Store.get(cprefix .. ".command", "—"))
            local is_enabled = Store.get(cprefix .. ".enabled", true) ~= false
            table.insert(existing_items, Zenith.Box({
                id = "custom_existing_card_" .. cid,
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                padding = 10,
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.border,
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 8,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = cicon,
                                font_size = Theme.font.title,
                                color = if is_enabled then Theme.primary else Theme.text_muted,
                            }),
                            Zenith.Box({
                                direction = "column",
                                gap = 2,
                                flex_grow = 1,
                                flex_basis = 0,
                                min_width = 0,
                                children = {
                                    Zenith.Text({
                                        text = clabel,
                                        font_size = Theme.font.body,
                                        font_weight = "bold",
                                        color = Theme.text,
                                        truncate = true,
                                    }),
                                    Zenith.Text({
                                        text = ccmd,
                                        font_size = Theme.font.caption,
                                        color = Theme.text_muted,
                                        truncate = true,
                                    }),
                                },
                            }),
                        },
                    }),
                    C.button("btn_edit_" .. cid, "󰒓", "Editar", function()
                        Store.set("ui.settings.category", cid)
                    end),
                },
            }))
        end
        table.insert(sections, C.section("Widgets configurados", "Instâncias personalizadas cadastradas na barra.", existing_items))
    end

    return C.page(
        "settings_page_custom",
        "Widgets personalizados",
        "Execute comandos de shell (sh -c) e exiba a saída diretamente na barra de status.",
        sections
    )
end

local function CustomPage(): any
    local id = tostring(Store.get("ui.settings.category", ""))
    local custom_ids = Widgets.custom_ids()
    local is_instance = string.match(id, "^custom_%d+$") ~= nil and table.find(custom_ids, id) ~= nil

    if not is_instance then
        return render_catalog_page(custom_ids)
    end

    local prefix = "bar." .. id
    local output = tostring(Store.get("ephemeral:custom." .. id .. ".output", "—"))
    local err = Store.get("ephemeral:custom." .. id .. ".error", nil)
    return C.page("settings_page_" .. id, tostring(Store.get(prefix .. ".label", "Personalizado")),
        "Mostra a 1ª linha da saída de um comando (sh -c) e atualiza no intervalo escolhido. Clique no widget: atualizar agora.", {
            C.preview(id .. "_showcase_banner", id),
            C.enable_card(id, "Habilita ou oculta este widget sem perder o comando."),
            C.section("Comando", "Roda em segundo plano (5 s de limite) — não bloqueia a barra.", {
                C.row({ C.text_field("input_" .. id .. "_command", prefix .. ".command", "", "󰆍", "Comando", "ex.: curl -s wttr.in/?format=%t") }),
                Zenith.Text({ id = id .. "_last_output", text = "Última saída: " .. output .. (if err then " • " .. tostring(err) else ""), font_size = Theme.font.caption, color = Theme.text_muted, wrap = true }),
                C.row({
                    C.slider("slider_" .. id .. "_interval", prefix .. ".interval_s", 30, 1, 600, 1, "󱎫", "Intervalo",
                        function(v: number) return if v >= 60 then string.format("%d min %02d s", math.floor(v / 60), v % 60) else string.format("%d s", v) end),
                    C.slider("slider_" .. id .. "_chars", prefix .. ".max_chars", 24, 4, 80, 1, "󰬁", "Máx. caracteres",
                        function(v: number) return tostring(math.floor(v)) end),
                }),
            }),
            C.section("Aparência", "Rótulo (nome na barra e no menu) e ícone Nerd Font.", {
                C.row({
                    C.text_field("input_" .. id .. "_label", prefix .. ".label", "Personalizado", "󰑕", "Rótulo", "Personalizado"),
                    C.text_field("input_" .. id .. "_icon", prefix .. ".icon", "󰘦", "󰀻", "Ícone", "󰘦"),
                }),
                C.row({
                    C.toggle("toggle_" .. id .. "_show_icon", prefix .. ".show_icon", true, "󰀻", "Mostrar ícone"),
                    C.toggle("toggle_" .. id .. "_show_label", prefix .. ".show_label", false, "󰑕", "Rótulo antes da saída"),
                }),
            }),
            C.section("Remover", "Apaga este widget e as opções dele (Ctrl+Z desfaz).", {
                C.row({
                    C.button("btn_" .. id .. "_catalog", "󰘦", "Catálogo", function()
                        Store.set("ui.settings.category", "custom")
                    end),
                    C.confirm_button("btn_" .. id .. "_remove", "󰆴", "Remover widget", function()
                        Widgets.remove_custom(id)
                        Store.set("ui.settings.category", "bar")
                    end),
                }),
            }),
        })
end

return CustomPage
