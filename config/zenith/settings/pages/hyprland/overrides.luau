--!strict
-- Zenith Desktop Shell — Configurações Hyprland: Aba Overrides (Persistência, Pendentes e Monitores)

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local HyprApply = Zenith.import("core/hypr_apply")
local Shared = Zenith.import("settings/pages/hyprland/shared")

local hypr_toggle = Shared.toggle

local function build_pending_row(item: any)
    local row_id = tostring(item.id or item.hypr_key)
    return Zenith.Box({
        id = "hypr_pending_" .. row_id,
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        gap = 8,
        width = "100%",
        padding = { horizontal = 12, vertical = 6 },
        background = Theme.surface,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Box({
                direction = "column",
                gap = 2,
                flex_grow = 1,
                flex_basis = 0,
                min_width = 0,
                children = {
                    Zenith.Text({ text = item.label, font_size = Theme.font.label, font_weight = "medium", color = Theme.text }),
                    Zenith.Text({ text = item.hypr_key, font_family = Theme.mono, font_size = Theme.font.caption, color = Theme.text_muted }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 10,
                children = {
                    Zenith.Box({
                        padding = { horizontal = 8, vertical = 2 },
                        background = Theme.primary_container,
                        border_radius = Theme.radius.sm,
                        children = {
                            Zenith.Text({ text = item.value, font_family = Theme.mono, font_size = Theme.font.caption, font_weight = "bold", color = Theme.primary }),
                        },
                    }),
                    C.button("btn_reset_key_" .. row_id, "󰦛", "Redefinir", function()
                        if string.sub(item.store_key, 1, 18) == "hyprland.monitors." then
                            HyprApply.reset_monitor(string.sub(item.store_key, 19))
                            return
                        end
                        if item.store_key == "hyprland.window_rules" and string.sub(item.id, 1, 13) == "windowrulev2_" then
                            local idx = tonumber(string.sub(item.id, 14))
                            if idx then
                                HyprApply.remove_window_rule(idx)
                                return
                            end
                        end
                        Store.reset(item.store_key)
                        HyprApply.apply_option(item.store_key, Store.get(item.store_key, nil))
                        if Store.get("hyprland.auto_save", true) == true then
                            HyprApply.save_overrides()
                        end
                    end),
                },
            }),
        },
    })
end

local SCALE_OPTIONS: { number } = { 1, 1.25, 1.5, 2 }

local function nearest_scale(v: any): number
    local n = tonumber(v) or 1
    local best = 1
    local best_diff = math.abs(n - 1)
    for _, opt in ipairs(SCALE_OPTIONS) do
        local d = math.abs(n - opt)
        if d < best_diff then
            best = opt
            best_diff = d
        end
    end
    return best
end

local function parse_monitor_spec(spec: any, fallback_res: string, fallback_scale: number): (string, string, number)
    if type(spec) ~= "string" or spec == "" then
        return fallback_res, "auto", fallback_scale
    end
    local parts = string.split(spec, ",")
    local res = if parts[1] and parts[1] ~= "" then parts[1] else fallback_res
    local pos = if parts[2] and parts[2] ~= "" then parts[2] else "auto"
    local sc = if parts[3] then nearest_scale(parts[3]) else fallback_scale
    return res, pos, sc
end

local function build_output_row(o: any)
    local name_str = if type(o.name) == "string" and o.name ~= "" then o.name else "Monitor"
    local safe_id = string.gsub(name_str, "[^%w_%-]", "_")
    local w = tonumber(o.width) or 0
    local h = tonumber(o.height) or 0
    local hz = math.floor((tonumber(o.refresh_rate) or 60) + 0.5)
    local res_str = string.format("%d×%d", w, h)
    local extra_str = ""
    if o.refresh_rate then
        extra_str = string.format(" @ %dHz", hz)
    elseif o.scale then
        extra_str = string.format(" (escala %.2fx)", tonumber(o.scale) or 1)
    end

    local fallback_res = if w > 0 and h > 0 then string.format("%dx%d@%d", w, h, hz) else "1920x1080@60"
    local fallback_scale = nearest_scale(o.scale)
    local saved_spec = Store.get("hyprland.monitors." .. name_str, nil)
    local def_res, def_pos, def_scale = parse_monitor_spec(saved_spec, fallback_res, fallback_scale)

    local res_key = "ephemeral:hypr.mon." .. safe_id .. ".res"
    local scale_key = "ephemeral:hypr.mon." .. safe_id .. ".scale"
    local pos_key = "ephemeral:hypr.mon." .. safe_id .. ".pos"

    local res_presets = { "preferred", "1920x1080@60", "1920x1080@144", "2560x1440@144", "3840x2160@60" }
    local res_options: { any } = {}
    local seen_res: { [string]: boolean } = {}
    if not seen_res[def_res] then
        seen_res[def_res] = true
        table.insert(res_options, { value = def_res, label = def_res })
    end
    for _, rp in ipairs(res_presets) do
        if not seen_res[rp] then
            seen_res[rp] = true
            table.insert(res_options, { value = rp, label = if rp == "preferred" then "Preferida" else rp })
        end
    end

    local row_actions: { any } = {
        C.button("btn_mon_apply_" .. safe_id, "󰄬", "Aplicar", function()
            local cur_res = tostring(Store.get(res_key, def_res) or def_res)
            local cur_pos = tostring(Store.get(pos_key, def_pos) or def_pos)
            local cur_scale = tonumber(Store.get(scale_key, def_scale)) or def_scale
            if cur_res == "" then
                cur_res = def_res
            end
            if cur_pos == "" then
                cur_pos = "auto"
            end
            local spec = string.format("%s,%s,%s", cur_res, cur_pos, tostring(cur_scale))
            HyprApply.apply_monitor(name_str, spec)
        end, true),
    }
    if type(saved_spec) == "string" and saved_spec ~= "" then
        table.insert(row_actions, C.button("btn_mon_reset_" .. safe_id, "󰦛", "Padrão", function()
            Store.reset(res_key)
            Store.reset(pos_key)
            Store.reset(scale_key)
            HyprApply.reset_monitor(name_str)
        end))
    end

    return Zenith.Box({
        id = "hypr_monitor_" .. name_str,
        direction = "column",
        gap = Theme.space.xs,
        width = "100%",
        padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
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
                        gap = Theme.space.xs,
                        children = {
                            Zenith.Text({ text = "󰍹", font_size = Theme.font.title, color = Theme.primary }),
                            Zenith.Text({ text = name_str, font_family = Theme.mono, font_size = Theme.font.label, font_weight = "bold", color = Theme.text }),
                        },
                    }),
                    Zenith.Text({
                        text = res_str .. extra_str,
                        font_family = Theme.mono,
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                    }),
                },
            }),
            C.chips("chip_mon_res_" .. safe_id .. "_", res_key, def_res, res_options),
            C.row({
                C.text_field("field_mon_res_" .. safe_id, res_key, def_res, "󰍹", "Resolução/Hz", fallback_res),
                C.text_field("field_mon_pos_" .. safe_id, pos_key, def_pos, "󰆤", "Posição", "auto"),
            }),
            Zenith.Text({ text = "Escala", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
            C.chips("chip_mon_scale_" .. safe_id .. "_", scale_key, def_scale, {
                { value = 1, label = "1" },
                { value = 1.25, label = "1.25" },
                { value = 1.5, label = "1.5" },
                { value = 2, label = "2" },
            }),
            C.row(row_actions),
        },
    })
end

local function render(): { any }
    local hypr_enabled = Shared.compositor().supports_hypr_config ~= false
    local pending = HyprApply.pending_entries()
    local pending_nodes: { any } = {}
    if #pending == 0 then
        table.insert(pending_nodes, Shared.empty_notice("󰄲", "Nenhuma alteração pendente.", Theme.success))
    else
        for _, item in ipairs(pending) do
            table.insert(pending_nodes, build_pending_row(item))
        end
    end

    local outputs = Shared.outputs()
    local output_nodes: { any } = {}
    if #outputs == 0 then
        table.insert(output_nodes, Shared.empty_notice("󰍹", "Nenhum monitor detectado."))
    else
        for _, o in ipairs(outputs) do
            table.insert(output_nodes, build_output_row(o))
        end
    end

    return {
        C.section("Persistência", "", {
            hypr_toggle("toggle_hypr_auto_save", "hyprland.auto_save", true, "󰆓", "Salvar automático em disco", "zenith-overrides.lua"),
            Zenith.Box({
                direction = "row",
                flex_wrap = "wrap",
                gap = 8,
                width = "100%",
                children = {
                    C.button("btn_hypr_save_now", "󰆓", "Salvar", function()
                        HyprApply.save_overrides()
                    end, true),
                    C.button("btn_hypr_apply_all", "󰑮", if hypr_enabled then "Aplicar tudo" else "Aplicar tudo (somente leitura)", if hypr_enabled then function()
                        HyprApply.apply_all()
                    end else function() end),
                    C.button("btn_hypr_sync_from", "󰓦", "Importar do Hyprland", function()
                        HyprApply.sync_from_hyprland()
                    end),
                    C.button("btn_hypr_reload_comp", "󰑓", if hypr_enabled then "Recarregar" else "Recarregar (somente leitura)", if hypr_enabled then function()
                        HyprApply.reload()
                    end else function() end),
                    C.confirm_button("btn_hypr_reset_defaults", "󰦛", "Restaurar", function()
                        Store.reset("hyprland")
                        HyprApply.save_overrides()
                    end),
                },
            }),
        }),
        C.section("Alterações Pendentes", "", pending_nodes),
        C.section("Monitores", "", output_nodes),
    }
end

return render
