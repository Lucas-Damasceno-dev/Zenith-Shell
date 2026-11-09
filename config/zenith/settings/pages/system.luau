--!strict
-- Zenith Desktop Shell — Configurações: Sistema & Backup
-- Camadas de persistência (config.json ⊕ overrides de runtime): o que mudou, salvar no config.json,
-- descartar por chave/página/tudo; perfis nomeados; e os comandos externos usados pelos widgets.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")

local SECTION_NAMES: { [string]: string } = {
    appearance = "Aparência",
    bar = "Barra",
    dock = "Dock",
    launcher = "Launcher",
    notifications = "Notificações",
    overlays = "Overlays",
    services = "Serviços",
}

local function section_title(sec: string): string
    local name = SECTION_NAMES[sec]
    if name then
        return name
    end
    if #sec == 0 then
        return sec
    end
    return string.upper(string.sub(sec, 1, 1)) .. string.sub(sec, 2)
end

local function value_text(v: any): string
    if type(v) == "table" then
        return string.format("[%d itens]", #v)
    end
    local s = tostring(v)
    return if #s > 34 then string.sub(s, 1, 33) .. "…" else s
end

local function SystemPage()
    -- Importado aqui: settings/registry importa as páginas indiretamente via settings/init
    local Registry = Zenith.import("settings/registry")
    local flat = Store.overrides()
    local keys: { string } = {}
    for k in pairs(flat) do
        table.insert(keys, k)
    end
    table.sort(keys)

    local groups: { [string]: { string } } = {}
    local group_names: { string } = {}
    for _, k in ipairs(keys) do
        local sec = string.match(k, "^[^%.]+") or k
        if not groups[sec] then
            groups[sec] = {}
            table.insert(group_names, sec)
        end
        table.insert(groups[sec], k)
    end
    table.sort(group_names)

    local rows: { any } = {}
    local row_index = 0
    -- Chaves agrupadas por seção (em ordem alfabética) com subtítulo legível e contagem
    for _, sec in ipairs(group_names) do
        local group_keys = groups[sec]
        table.insert(rows, Zenith.Box({
            id = "system_group_" .. sec,
            direction = "row",
            align_items = "center",
            width = "100%",
            padding = { top = 6, bottom = 2 },
            children = {
                Zenith.Text({
                    id = "system_group_title_" .. sec,
                    text = string.format("%s (%d)", section_title(sec), #group_keys),
                    font_size = Theme.font.label,
                    font_weight = "bold",
                    color = Theme.primary,
                }),
            },
        }))
        for _, k in ipairs(group_keys) do
            row_index += 1
            local idx = row_index
            table.insert(rows, Zenith.Box({
                id = "system_override_row_" .. tostring(idx),
                direction = "row",
                align_items = "center",
                gap = 10,
                width = "100%",
                height = 30,
                padding = { horizontal = 10, vertical = 2 },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.border,
                border_radius = Theme.radius.sm,
                children = {
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                        Zenith.Text({ text = k, font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
                    } }),
                    Zenith.Text({ text = value_text(flat[k]), font_size = Theme.font.caption, font_weight = "bold", color = Theme.text }),
                    Zenith.Box({
                        id = "btn_system_reset_key_" .. tostring(idx),
                        direction = "row",
                        align_items = "center",
                        justify_content = "center",
                        width = 24,
                        height = 24,
                        border_radius = Theme.radius.sm,
                        hover_background = Theme.hover,
                        cursor = "pointer",
                        tooltip = "Voltar ao valor do config.json",
                        on_click = function()
                            Store.set("ephemeral:settings.sync_msg", "")
                            Store.reset(k)
                        end,
                        children = { Zenith.Text({ text = "󰑓", font_size = Theme.font.body, color = Theme.primary }) },
                    }),
                },
            }))
        end
    end
    if #keys == 0 then
        table.insert(rows, Zenith.Text({ id = "system_no_overrides", text = "Nenhuma alteração: o estado é exatamente o config.json.", font_size = Theme.font.label, color = Theme.text_muted }))
    end

    -- Páginas com alterações (atalho para cada uma)
    local pages: { any } = {}
    for _, cat in ipairs(Registry.all()) do
        local n = Store.modified_count(cat.prefixes, flat)
        if n > 0 then
            table.insert(pages, C.button("btn_system_goto_" .. cat.id, cat.icon, string.format("%s (%d)", cat.label, n), function()
                Store.set("ui.settings.category", cat.id)
            end))
        end
    end

    local sync_msg = tostring(Store.get("ephemeral:settings.sync_msg", ""))
    local actions: { any } = {
        C.button("btn_system_sync", "󰆓", "Salvar no config.json", function()
            local n_keys = #keys
            Store.set("ephemeral:settings.profile_msg", "")
            local ok, err = Store.sync_to_config()
            if ok then
                Store.set("ephemeral:settings.sync_msg", string.format("Salvo no config.json (%d %s).", n_keys, if n_keys == 1 then "chave" else "chaves"))
            else
                local msg = err or "Falha ao gravar no disco"
                Store.set("ephemeral:settings.sync_msg", "Erro ao salvar no config.json: " .. msg)
            end
        end, #keys > 0),
    }
    if #keys > 0 then
        table.insert(actions, C.confirm_button("btn_system_discard_all", "󰩺", "Descartar tudo", function()
            Store.set("ephemeral:settings.sync_msg", "")
            local sections: { [string]: boolean } = {}
            for _, k in ipairs(keys) do
                sections[string.match(k, "^[^%.]+") or k] = true
            end
            Store.batch("Descartar tudo", function()
                for section in pairs(sections) do
                    Store.reset(section)
                end
            end)
        end))
    end

    local overview: { any } = { C.row(actions) }
    if sync_msg ~= "" then
        local is_err = string.find(sync_msg, "^Erro") ~= nil
        table.insert(overview, Zenith.Text({
            id = "system_sync_msg",
            text = sync_msg,
            font_size = Theme.font.caption,
            color = if is_err then Theme.error else Theme.success,
        }))
    end
    if #pages > 0 then
        table.insert(overview, Zenith.Box({ direction = "row", flex_wrap = "wrap", gap = 6, width = "100%", children = pages }))
    end

    -- Perfis: conjuntos nomeados de overrides ($XDG_STATE_HOME/zenith/profiles/<nome>.json)
    local profile_msg = tostring(Store.get("ephemeral:settings.profile_msg", ""))
    local profile_rows: { any } = {
        C.row({
            C.action_field("input_profile_name", "󰆓", "Salvar estado atual como perfil", "ex.: trabalho, jogo, notebook", function(name: string)
                Store.set("ephemeral:settings.sync_msg", "")
                local ok, err = Store.save_profile(name)
                Store.set("ephemeral:settings.profile_msg", if ok then "Perfil '" .. name .. "' salvo." else "Erro: " .. tostring(err))
            end),
        }),
    }
    for i, name in ipairs(Store.profiles()) do
        local profile = name
        table.insert(profile_rows, Zenith.Box({
            id = "system_profile_row_" .. tostring(i),
            direction = "row",
            align_items = "center",
            gap = 8,
            width = "100%",
            height = 40,
            padding = { horizontal = 10, vertical = 3 },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.border,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Text({ text = "󰉖", font_size = Theme.font.title, color = Theme.primary }),
                Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                    Zenith.Text({ text = profile, font_size = Theme.font.label, font_weight = "bold", color = Theme.text, truncate = true }),
                } }),
                C.button("btn_profile_load_" .. tostring(i), "󰑐", "Aplicar", function()
                    local ok, err = Store.load_profile(profile)
                    Store.set("ephemeral:settings.profile_msg", if ok then "Perfil '" .. profile .. "' aplicado (Ctrl+Z desfaz)." else "Erro: " .. tostring(err))
                end, true),
                C.confirm_button("btn_profile_delete_" .. tostring(i), "󰆴", "Excluir", function()
                    Store.delete_profile(profile)
                    Store.set("ephemeral:settings.profile_msg", "Perfil '" .. profile .. "' excluído.")
                end),
            },
        }))
    end
    if profile_msg ~= "" then
        table.insert(profile_rows, Zenith.Text({ id = "system_profile_msg", text = profile_msg, font_size = Theme.font.caption, color = Theme.primary }))
    end

    return C.page("settings_page_system", "Sistema & Backup", "O menu grava overrides em storage.json ($XDG_STATE_HOME/zenith) até você salvar no config.json.", {
        C.section(string.format("Alterações em Runtime (%d)", #keys), "Salvar promove para o config.json (zenith settings sync). Descartar volta ao config.json.", overview),
        C.section("Perfis", "Guarda as alterações atuais com um nome e troca entre conjuntos (também: zenith settings profile save|load|list|delete).", profile_rows),
        C.section("Chaves Alteradas", "Valor atual de cada override; 󰑓 desfaz só aquela chave.", rows),
        C.section("Comandos & Serviços", "Programas externos abertos pelos widgets e overlays (services.*).", {
            C.row({
                C.text_field("input_services_monitor", "services.systemMonitor", "foot -e btop", "󰍛", "Monitor do sistema", "foot -e btop"),
                C.text_field("input_services_network", "services.networkSettings", "foot -e nmtui", "󰤨", "Ajustes de rede", "foot -e nmtui"),
            }),
            C.row({
                C.text_field("input_services_bluetooth", "services.bluetoothSettings", "foot -e bluetoothctl", "󰂯", "Parear Bluetooth", "foot -e bluetoothctl"),
                C.text_field("input_services_weather_city", "services.weatherCity", "", "󰖐", "Cidade do clima", "vazio = por IP"),
            }),
        }),
    })
end

return SystemPage
