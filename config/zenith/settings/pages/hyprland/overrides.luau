--!strict
-- Zenith Desktop Shell — Configurações Hyprland: Aba Overrides (Persistência, Pendentes e Monitores)

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local HyprApply = Zenith.import("core/hypr_apply")
local Shared = Zenith.import("settings/pages/hyprland/shared")

local hypr_toggle = Shared.toggle

local function build_pending_row(item: any)
    return Zenith.Box({
        id = "hypr_pending_" .. item.hypr_key,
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
                    C.button("btn_reset_key_" .. item.hypr_key, "󰦛", "Redefinir", function()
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

local function build_output_row(o: any)
    local name_str = if type(o.name) == "string" and o.name ~= "" then o.name else "Monitor"
    local w = tonumber(o.width) or 0
    local h = tonumber(o.height) or 0
    local res_str = string.format("%d×%d", w, h)
    local extra_str = ""
    if o.refresh_rate then
        extra_str = string.format(" @ %dHz", math.floor(tonumber(o.refresh_rate) or 60))
    elseif o.scale then
        extra_str = string.format(" (escala %.2fx)", tonumber(o.scale) or 1)
    end

    return Zenith.Box({
        id = "hypr_monitor_" .. name_str,
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        padding = { horizontal = 12, vertical = 8 },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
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
    })
end

local function render(): { any }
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
                    C.button("btn_hypr_apply_all", "󰑮", "Aplicar tudo", function()
                        HyprApply.apply_all()
                    end),
                    C.button("btn_hypr_sync_from", "󰓦", "Importar do Hyprland", function()
                        HyprApply.sync_from_hyprland()
                    end),
                    C.button("btn_hypr_reload_comp", "󰑓", "Recarregar", function()
                        HyprApply.reload()
                    end),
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
