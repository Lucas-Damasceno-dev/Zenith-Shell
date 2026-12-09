--!strict
-- Zenith Desktop Shell — Configurações: Sistema & Backup
-- Camadas de persistência (config.json ⊕ overrides de runtime): o que mudou, salvar no config.json,
-- descartar por chave/página/tudo; perfis nomeados; e os comandos externos usados pelos widgets.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Strings = Zenith.import("core/strings")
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

local VISUAL_ROOTS = { "appearance", "wallpaper", "overlays", "notifications" }
local BAR_GLOBAL_EXACT = {
    "bar.format_preset",
    "bar.geometry",
    "bar.position",
    "bar.layer",
    "bar.opacity",
    "bar.styling_scope",
    "bar.exclusive_zone",
    "bar.monitor_mode",
    "bar.icon_tint",
    "bar.tooltips",
    "bar.trigger_height",
}
local BAR_GLOBAL_GLOBS = {
    "bar.autoHide",
    "bar.autohide",
    "bar.cluster_",
    "bar.border_",
}

local function matches_prefix(k: string, prefix: string): boolean
    return k == prefix or string.sub(k, 1, #prefix + 1) == prefix .. "."
end

local function key_domain(k: string): string
    for _, root in ipairs(VISUAL_ROOTS) do
        if matches_prefix(k, root) then
            return "visual"
        end
    end
    for _, p in ipairs(BAR_GLOBAL_EXACT) do
        if matches_prefix(k, p) then
            return "barra"
        end
    end
    for _, p in ipairs(BAR_GLOBAL_GLOBS) do
        if string.sub(k, 1, #p) == p then
            return "barra"
        end
    end
    if matches_prefix(k, "bar") then
        return "widgets"
    end
    if matches_prefix(k, "hyprland") then
        return "hypr"
    end
    return "system"
end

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

local function value_text(v: any, max_chars: number?): string
    if v == nil then
        return "—"
    end
    if type(v) == "table" then
        if #v > 0 then
            return string.format("[%d itens]", #v)
        end
        local count = 0
        for _ in pairs(v) do
            count += 1
        end
        return if count > 0 then string.format("{%d chaves}", count) else "[0 itens]"
    end
    local s = tostring(v)
    if s == "" then
        return '""'
    end
    return Strings.truncate(s, max_chars or 18)
end

local resolved_state_dir: string? = nil
local resolved_downloads_dir: string? = nil
local resolved_home_dir: string? = nil

local function resolve_dirs(cb: (state_dir: string, downloads_dir: string, home_dir: string) -> ())
    if resolved_state_dir and resolved_downloads_dir and resolved_home_dir then
        cb(resolved_state_dir, resolved_downloads_dir, resolved_home_dir)
        return
    end
    -- Resolve XDG_STATE_HOME (fallback ~/.local/state), ~/Downloads e $HOME
    local p = Zenith.spawn("sh", { "-c", 'printf \'%s|%s|%s\' "${XDG_STATE_HOME:-$HOME/.local/state}" "${HOME}/Downloads" "$HOME"' }, 3000)
    p:andThen(function(res: any)
        local out = if res and res.stdout then res.stdout else ""
        local parts = string.split(out, "|")
        local s = if parts[1] and parts[1] ~= "" then parts[1] else "/tmp"
        local d = if parts[2] and parts[2] ~= "" then parts[2] else "/tmp"
        local h = if parts[3] and parts[3] ~= "" then parts[3] else "/tmp"
        resolved_state_dir = s
        resolved_downloads_dir = d
        resolved_home_dir = h
        cb(s, d, h)
        return nil
    end):catch(function()
        cb(resolved_state_dir or "/tmp", resolved_downloads_dir or "/tmp", resolved_home_dir or "/tmp")
        return nil
    end)
end

resolve_dirs(function() end)

local function do_export(name: string)
    Store.set("ephemeral:settings.sync_msg", "")
    Store.set("ephemeral:system.sync_result", "")
    local safe_name = string.gsub(name, "[^%w_%-]", "_")
    if safe_name == "" then
        safe_name = "perfil"
    end
    resolve_dirs(function(state_dir: string, downloads_dir: string, _)
        local src = state_dir .. "/zenith/profiles/" .. name .. ".json"
        local dest = downloads_dir .. "/zenith-profile-" .. safe_name .. ".json"
        local p = Zenith.spawn("cp", { src, dest }, 3000)
        p:andThen(function(res: any)
            if res and res.code == 0 then
                Store.set("ephemeral:settings.profile_msg", "Exportado para ~/Downloads/zenith-profile-" .. safe_name .. ".json")
            else
                local err_text = if res and res.stderr and res.stderr ~= "" then res.stderr else "falha ao copiar"
                Store.set("ephemeral:settings.profile_msg", "Erro ao exportar perfil: " .. err_text)
            end
            return nil
        end):catch(function(err: any)
            Store.set("ephemeral:settings.profile_msg", "Erro ao exportar perfil: " .. tostring(err))
            return nil
        end)
    end)
end

local function do_import(path_opt: string?)
    Store.set("ephemeral:settings.sync_msg", "")
    Store.set("ephemeral:system.sync_result", "")
    local raw_path = if path_opt and path_opt ~= "" then path_opt else tostring(Store.get("ephemeral:settings.import_profile_path", "") or "")
    if raw_path == "" and type((Zenith :: any).get_input_text) == "function" then
        raw_path = tostring((Zenith :: any).get_input_text("input_profile_import_path") or "")
    end
    local path = string.match(raw_path, "^%s*(.-)%s*$") or ""
    if path == "" then
        Store.set("ephemeral:settings.profile_msg", "Erro: informe o caminho do arquivo .json.")
        return
    end
    if not string.find(path, "%.json$") then
        Store.set("ephemeral:settings.profile_msg", "Erro: o arquivo deve terminar em .json.")
        return
    end
    local filename = string.match(path, "([^/\\]+)%.json$")
    if not filename or filename == "" then
        Store.set("ephemeral:settings.profile_msg", "Erro: caminho de arquivo inválido.")
        return
    end
    local safe_name = string.gsub(filename, "[^%w_%-]", "_")
    if safe_name == "" then
        safe_name = "perfil"
    end
    resolve_dirs(function(state_dir: string, _, home_dir: string)
        local src = path
        if string.sub(src, 1, 2) == "~/" then
            src = home_dir .. string.sub(src, 2)
        end
        local dest_dir = state_dir .. "/zenith/profiles"
        local dest = dest_dir .. "/" .. safe_name .. ".json"
        local p_mkdir = Zenith.spawn("mkdir", { "-p", dest_dir }, 1000)
        local function copy_file()
            local p = Zenith.spawn("cp", { src, dest }, 3000)
            p:andThen(function(res: any)
                if res and res.code == 0 then
                    Store.set("ephemeral:settings.profile_msg", "Perfil '" .. safe_name .. "' importado.")
                    Store.set("ephemeral:settings.import_profile_path", "")
                else
                    local err_text = if res and res.stderr and res.stderr ~= "" then res.stderr else "arquivo não encontrado"
                    Store.set("ephemeral:settings.profile_msg", "Erro ao importar perfil: " .. err_text)
                end
                return nil
            end):catch(function(err: any)
                Store.set("ephemeral:settings.profile_msg", "Erro ao importar perfil: " .. tostring(err))
                return nil
            end)
        end
        p_mkdir:finally(copy_file)
    end)
end

-- Detecção defensiva de distribuição Linux e metadados NixOS
local function get_distro(): { id: string, name: string, version: string, is_nixos: boolean, generation: string, nixos_config_path: string }
    local d = nil
    if (Zenith :: any).Services then
        local s = (Zenith :: any).Services
        local fn = s.Distro or s.distro
        if type(fn) == "function" then
            local ok, res = pcall(fn)
            if ok and type(res) == "table" then
                d = res
            end
        end
    end
    if d then
        return {
            id = tostring(d.id or "linux"),
            name = tostring(d.name or "Linux"),
            version = tostring(d.version or ""),
            is_nixos = if d.is_nixos ~= nil then d.is_nixos else (d.id == "nixos"),
            generation = tostring(d.generation or ""),
            nixos_config_path = tostring(d.nixos_config_path or "/etc/nixos"),
        }
    end
    return {
        id = "nixos",
        name = "NixOS",
        version = "",
        is_nixos = true,
        generation = "142",
        nixos_config_path = "/etc/nixos",
    }
end

-- Detecção defensiva de compositor ativo
local function get_compositor(): { kind: string, name: string, supports_hypr_config: boolean }
    local comp = nil
    if (Zenith :: any).Services then
        local s = (Zenith :: any).Services
        local fn = s.Compositor or s.compositor
        if type(fn) == "function" then
            local ok, res = pcall(fn)
            if ok and type(res) == "table" then
                comp = res
            end
        end
    end
    if comp then
        return {
            kind = tostring(comp.kind or "hyprland"),
            name = tostring(comp.name or "Hyprland"),
            supports_hypr_config = if comp.supports_hypr_config ~= nil then comp.supports_hypr_config else true,
        }
    end
    return { kind = "hyprland", name = "Hyprland", supports_hypr_config = true }
end

local function SystemPage()
    -- Importado aqui: settings/registry importa as páginas indiretamente via settings/init
    local Registry = Zenith.import("settings/registry")
    local tab = tostring(Store.get("ephemeral:settings.system_tab", "all") or "all")
    if tab ~= "session" and tab ~= "profiles" and tab ~= "overrides" and tab ~= "services" then
        tab = "all"
    end
    local show_session = tab == "all" or tab == "session"
    local show_profiles = tab == "all" or tab == "profiles"
    local show_overrides = tab == "all" or tab == "overrides"
    local show_services = tab == "all" or tab == "services"

    local flat = Store.overrides()
    local keys: { string } = {}
    for k in pairs(flat) do
        table.insert(keys, k)
    end
    table.sort(keys)

    local diff_domain = tostring(Store.get("ephemeral:settings.system_diff_domain", "all") or "all")
    local filtered_keys: { string } = {}
    for _, k in ipairs(keys) do
        if diff_domain == "all" or key_domain(k) == diff_domain then
            table.insert(filtered_keys, k)
        end
    end

    local groups: { [string]: { string } } = {}
    local group_names: { string } = {}
    for _, k in ipairs(filtered_keys) do
        local sec = string.match(k, "^[^%.]+") or k
        if not groups[sec] then
            groups[sec] = {}
            table.insert(group_names, sec)
        end
        table.insert(groups[sec], k)
    end
    table.sort(group_names)

    local rows: { any } = {
        C.chips("chip_system_diff_domain_", "ephemeral:settings.system_diff_domain", "all", {
            { value = "all", label = "Todos" },
            { value = "visual", label = "Visual" },
            { value = "barra", label = "Barra" },
            { value = "widgets", label = "Widgets" },
            { value = "hypr", label = "Hypr" },
            { value = "system", label = "Sistema" },
        }),
    }
    local row_index = 0
    -- Chaves agrupadas por seção (em ordem alfabética) com subtítulo legível e contagem
    for _, sec in ipairs(group_names) do
        local group_keys = groups[sec]
        local section = sec
        table.insert(rows, Zenith.Box({
            id = "system_group_" .. sec,
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            gap = Theme.space.sm,
            width = "100%",
            padding = { top = Theme.space.sm, bottom = Theme.space.xxs },
            children = {
                Zenith.Text({
                    id = "system_group_title_" .. sec,
                    text = string.format("%s (%d)", section_title(sec), #group_keys),
                    font_size = Theme.font.label,
                    font_weight = "bold",
                    color = Theme.primary,
                    truncate = true,
                }),
                C.confirm_button("btn_system_reset_section_" .. sec, "󰑓", "Restaurar seção", function()
                    Store.set("ephemeral:settings.sync_msg", "")
                    Store.set("ephemeral:system.sync_result", "")
                    Store.batch("Restaurar " .. section, function()
                        if diff_domain == "all" then
                            Store.reset(section)
                        else
                            for _, gk in ipairs(group_keys) do
                                Store.reset(gk)
                            end
                        end
                    end)
                end),
            },
        }))
        for _, k in ipairs(group_keys) do
            row_index += 1
            local idx = row_index
            local def_val = Store.default_of(k)
            local cur_val = flat[k]
            local diff_text = value_text(def_val, 16) .. " → " .. value_text(cur_val, 18)
            local diff_full = value_text(def_val, 120) .. " → " .. value_text(cur_val, 120)
            table.insert(rows, Zenith.Box({
                id = "system_override_row_" .. tostring(idx),
                direction = "row",
                align_items = "center",
                gap = Theme.space.sm,
                width = "100%",
                height = 30,
                padding = { horizontal = Theme.space.sm, vertical = Theme.space.xxs },
                background = Theme.surface,
                border_width = 1,
                border_color = Theme.border,
                border_radius = Theme.radius.sm,
                children = {
                    Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                        Zenith.Text({ text = k, font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
                    } }),
                    Zenith.Box({
                        id = "system_override_diff_box_" .. tostring(idx),
                        direction = "row",
                        align_items = "center",
                        flex_shrink = 1,
                        min_width = 0,
                        max_width = 280,
                        tooltip = diff_full,
                        children = {
                            Zenith.Text({
                                id = "system_override_diff_" .. tostring(idx),
                                text = diff_text,
                                font_size = Theme.font.caption,
                                font_family = Theme.mono,
                                font_weight = "bold",
                                color = Theme.text,
                                truncate = true,
                            }),
                        },
                    }),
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
                        tooltip = "Restaurar valor padrão",
                        on_click = function()
                            Store.set("ephemeral:settings.sync_msg", "")
                            Store.set("ephemeral:system.sync_result", "")
                            Store.reset(k)
                        end,
                        children = { Zenith.Text({ text = "󰑓", font_size = Theme.font.body, color = Theme.primary }) },
                    }),
                },
            }))
        end
    end
    if #keys == 0 then
        table.insert(rows, Zenith.Text({ id = "system_no_overrides", text = "Nenhuma alteração.", font_size = Theme.font.label, color = Theme.text_muted, truncate = true }))
    elseif #filtered_keys == 0 then
        table.insert(rows, Zenith.Text({ id = "system_no_overrides_filtered", text = "Nenhuma alteração neste domínio.", font_size = Theme.font.label, color = Theme.text_muted, truncate = true }))
    end

    -- Páginas com alterações (atalho para cada uma)
    local pages: { any } = {}
    for _, cat in ipairs(Registry.all()) do
        local n = Registry.modified_count(cat, flat)
        if n > 0 then
            table.insert(pages, C.button("btn_system_goto_" .. cat.id, cat.icon, string.format("%s (%d)", cat.label, n), function()
                Store.set("ui.settings.category", cat.id)
            end))
        end
    end

    local sync_res = tostring(Store.get("ephemeral:system.sync_result", "") or "")
    local sync_msg = if sync_res ~= "" then sync_res else tostring(Store.get("ephemeral:settings.sync_msg", "") or "")
    local actions: { any } = {
        C.button("btn_system_sync", "󰆓", "Salvar como padrão", function()
            local n_keys = #keys
            Store.set("ephemeral:settings.profile_msg", "")
            local ok, err = Store.sync_to_config()
            local msg = ""
            if ok then
                msg = if n_keys > 0
                    then string.format("Salvo ✓ (%d %s).", n_keys, if n_keys == 1 then "chave" else "chaves")
                    else "Salvo ✓"
            else
                local msg_err = err or "Falha ao gravar no disco"
                msg = "Erro ao salvar alterações: " .. msg_err
            end
            Store.set("ephemeral:system.sync_result", msg)
            Store.set("ephemeral:settings.sync_msg", msg)
            local d = Zenith.delay(4000)
            if d and type((d :: any).finally) == "function" then
                (d :: any):finally(function()
                    Store.set("ephemeral:system.sync_result", "")
                    Store.set("ephemeral:settings.sync_msg", "")
                end)
            end
        end, #keys > 0),
    }
    if #keys > 0 then
        table.insert(actions, C.confirm_button("btn_system_discard_all", "󰩺", "Descartar tudo", function()
            Store.set("ephemeral:settings.sync_msg", "")
            Store.set("ephemeral:system.sync_result", "")
            local sections: { [string]: boolean } = {}
            for _, k in ipairs(keys) do
                sections[string.match(k, "^[^%.]+") or k] = true
            end
            Store.batch("Descartar alterações", function()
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
            truncate = true,
        }))
    end
    if #pages > 0 then
        table.insert(overview, Zenith.Box({ direction = "row", flex_wrap = "wrap", gap = Theme.space.xs, width = "100%", children = pages }))
    end

    -- Perfis: conjuntos nomeados de overrides ($XDG_STATE_HOME/zenith/profiles/<nome>.json)
    local profile_msg = tostring(Store.get("ephemeral:settings.profile_msg", ""))
    local profile_rows: { any } = {
        C.row({
            C.action_field("input_profile_name", "󰆓", "Salvar como perfil", "trabalho, jogo, notebook", function(name: string)
                Store.set("ephemeral:settings.sync_msg", "")
                Store.set("ephemeral:system.sync_result", "")
                local ok, err = Store.save_profile(name)
                Store.set("ephemeral:settings.profile_msg", if ok then "Perfil '" .. name .. "' salvo." else "Erro: " .. tostring(err))
            end),
        }),
        Zenith.Box({
            direction = "row",
            align_items = "flex_end",
            gap = Theme.space.sm,
            width = "100%",
            children = {
                C.text_field("input_profile_import_path", "ephemeral:settings.import_profile_path", "", "󰉍", "Importar perfil (.json)", "~/Downloads/zenith-profile-trabalho.json", function(path: string)
                    do_import(path)
                end),
                C.button("btn_profile_import", "󰉍", "Importar", function()
                    do_import()
                end),
            },
        }),
    }
    for i, name in ipairs(Store.profiles()) do
        local profile = name
        table.insert(profile_rows, Zenith.Box({
            id = "system_profile_row_" .. tostring(i),
            direction = "row",
            align_items = "center",
            gap = Theme.space.sm,
            width = "100%",
            height = 40,
            padding = { horizontal = Theme.space.sm, vertical = Theme.space.xxs },
            background = Theme.surface,
            border_width = 1,
            border_color = Theme.border,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Text({ text = "󰉖", font_size = Theme.font.title, color = Theme.primary }),
                Zenith.Box({ direction = "row", flex_grow = 1, flex_basis = 0, min_width = 0, children = {
                    Zenith.Text({ text = profile, font_size = Theme.font.label, font_weight = "bold", color = Theme.text, truncate = true }),
                } }),
                C.button("btn_profile_export_" .. tostring(i), "󰛀", "Exportar", function()
                    do_export(profile)
                end),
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
        table.insert(profile_rows, Zenith.Text({ id = "system_profile_msg", text = profile_msg, font_size = Theme.font.caption, color = Theme.primary, truncate = true }))
    end

    local distro = get_distro()
    local comp = get_compositor()
    local distro_label = distro.name
    if distro.is_nixos and distro.generation ~= "" then
        distro_label = distro_label .. " (geração #" .. distro.generation .. ")"
    end

    local env_card = Zenith.Box({
        id = "system_env_card",
        direction = "column",
        gap = Theme.space.sm,
        width = "100%",
        padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.lg,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                gap = Theme.space.sm,
                width = "100%",
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = Theme.space.sm,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({ text = "󱄅", font_size = Theme.font.headline, color = Theme.primary }),
                            Zenith.Box({
                                direction = "column",
                                flex_grow = 1,
                                children = {
                                    Zenith.Text({ text = "Ambiente Detectado", font_size = Theme.font.label, font_weight = "bold", color = Theme.text, truncate = true }),
                                    Zenith.Text({
                                        text = string.format("Distro: %s  •  Compositor: %s", distro_label, comp.name),
                                        font_size = Theme.font.caption,
                                        color = Theme.primary,
                                        truncate = true,
                                    }),
                                },
                            }),
                        },
                    }),
                },
            }),
        },
    })

    local nixos_actions: { any } = {
        C.button("btn_nixos_switch", "󰑐", "Rebuild Switch", function()
            Zenith.spawn("foot", { "--app-id", "floating-term", "-e", "sudo", "nixos-rebuild", "switch", "--flake", distro.nixos_config_path })
        end, true),
        C.button("btn_nixos_test", "󰑮", "Rebuild Test", function()
            Zenith.spawn("foot", { "--app-id", "floating-term", "-e", "sudo", "nixos-rebuild", "test", "--flake", distro.nixos_config_path })
        end),
        C.button("btn_nixos_update_flake", "󰑓", "Atualizar Flake", function()
            Zenith.spawn("foot", { "--app-id", "floating-term", "-e", "sudo", "nix", "flake", "update", "--flake", distro.nixos_config_path })
        end),
        C.button("btn_nixos_gc", "󰩺", "Limpar Store (7d)", function()
            Zenith.spawn("foot", { "--app-id", "floating-term", "-e", "sudo", "nix-collect-garbage", "--delete-older-than", "7d" })
        end),
        C.button("btn_nixos_generations", "󰆓", "Gerações", function()
            Zenith.spawn("foot", { "--app-id", "floating-term", "-e", "nixos-rebuild", "list-generations" })
        end),
        C.button("btn_nixos_open_dir", "󰉖", "Abrir /etc/nixos", function()
            Zenith.spawn("foot", { "--app-id", "floating-yazi", "-e", "yazi", distro.nixos_config_path })
        end),
    }

    local nixos_section = C.section(
        "NixOS & Declaração do Sistema",
        string.format("Geração ativa: #%s  •  Caminho: %s", if distro.generation ~= "" then distro.generation else "142", distro.nixos_config_path),
        {
            C.grid(nixos_actions, 3),
        }
    )

    local function make_tab_button(tab_id: string, label: string, icon: string)
        local is_current = tab == tab_id
        return Zenith.Box({
            id = "tab_btn_system_" .. tab_id,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = Theme.space.xs,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            height = Theme.control.height,
            background = if is_current then Theme.primary_container else "transparent",
            gradient = if is_current then Theme.gradient("soft") else nil,
            border_width = 1,
            border_color = if is_current then Theme.alpha(Theme.primary, 0.48) else "transparent",
            border_radius = Theme.radius.md,
            hover_background = if is_current then nil else Theme.hover,
            cursor = "pointer",
            on_click = function()
                Store.set("ephemeral:settings.system_tab", tab_id)
            end,
            children = {
                Zenith.Text({ text = icon, font_size = Theme.font.title, color = if is_current then Theme.primary else Theme.text_muted }),
                Zenith.Text({ text = label, font_size = Theme.font.label, font_weight = if is_current then "bold" else "medium", color = if is_current then Theme.primary else Theme.text, truncate = true }),
            },
        })
    end

    local tab_bar = Zenith.Box({
        id = "system_tab_bar",
        direction = "row",
        gap = Theme.space.xs,
        width = "100%",
        max_width = C.content_width(),
        padding = Theme.space.xxs,
        background = Theme.surface_variant,
        border_radius = Theme.radius.lg,
        children = {
            make_tab_button("all", "Tudo", "󰕮"),
            make_tab_button("session", "Sessão", "󰆓"),
            make_tab_button("profiles", "Perfis", "󰉖"),
            make_tab_button("overrides", "Alterações", "󰑓"),
            make_tab_button("services", "Serviços", "󰒓"),
        },
    })

    local diag_card = Zenith.Box({
        direction = "column",
        gap = Theme.space.sm,
        width = "100%",
        padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
        background = Theme.surface_container_low,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.lg,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                gap = Theme.space.sm,
                width = "100%",
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = Theme.space.sm,
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({ text = "󰒓", font_size = Theme.font.headline, color = Theme.primary }),
                            Zenith.Box({
                                direction = "column",
                                flex_grow = 1,
                                children = {
                                    Zenith.Text({ text = "Diagnóstico", font_size = Theme.font.label, font_weight = "bold", color = Theme.text, truncate = true }),
                                    Zenith.Text({
                                        text = string.format("Overrides: %d  •  Perfis: %d  •  %s", #keys, #Store.profiles(), if #keys == 0 then "Sincronizado ✓" else "Em runtime"),
                                        font_size = Theme.font.caption,
                                        color = if #keys == 0 then Theme.text_muted else Theme.primary,
                                        truncate = true,
                                    }),
                                },
                            }),
                        },
                    }),
                },
            }),
        },
    })

    local page_children: { any } = { tab_bar }

    if tab == "all" then
        table.insert(page_children, env_card)
        table.insert(page_children, diag_card)
    end
    if show_session then
        table.insert(page_children, C.section(string.format("Sessão (%d)", #keys), "Salvar grava no config.json.", overview))
    end
    if show_profiles then
        table.insert(page_children, C.section("Perfis", "", profile_rows))
    end
    if show_overrides then
        table.insert(page_children, C.section("Opções Modificadas", "", rows))
    end
    if show_services then
        table.insert(page_children, C.section("Comandos & Serviços", "", {
            C.row({
                C.text_field("input_services_monitor", "services.systemMonitor", "foot -e btop", "󰍛", "Monitor", "foot -e btop"),
                C.text_field("input_services_network", "services.networkSettings", "foot -e nmtui", "󰤨", "Rede", "foot -e nmtui"),
            }),
            C.row({
                C.text_field("input_services_bluetooth", "services.bluetoothSettings", "foot -e bluetoothctl", "󰂯", "Bluetooth", "foot -e bluetoothctl"),
                C.text_field("input_services_weather_city", "services.weatherCity", "", "󰖐", "Cidade do clima", "vazio = por IP"),
            }),
        }))
        if distro.is_nixos then
            table.insert(page_children, nixos_section)
        end
        table.insert(page_children, C.section("Manutenção", "", {
            C.row({
                C.button("btn_system_open_errorlog", "󰀦", "Log de Erros", function()
                    Zenith.action("popup:toggle:ErrorLog")
                end),
            }),
        }))
    end

    return C.page("settings_page_system", "Sistema", "Sessão, perfis e serviços.", page_children)
end

return SystemPage
