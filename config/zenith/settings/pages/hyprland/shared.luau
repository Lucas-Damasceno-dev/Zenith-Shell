--!strict
-- Zenith Desktop Shell — Configurações Hyprland: helpers compartilhados e queries ao engine

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local WidgetSettings = Zenith.import("settings/components")
local HyprApply = Zenith.import("core/hypr_apply")

local C = WidgetSettings
local Shared = {}

-- Invoca um serviço em Zenith.Services com guarda pcall e fallback PascalCase/snake_case
local function call_service(pascal_name: string, snake_name: string): any
    local services = (Zenith :: any).Services
    if not services then
        return nil
    end
    local fn = services[pascal_name] or services[snake_name]
    if type(fn) ~= "function" then
        return nil
    end
    local ok, res = pcall(fn)
    if ok then
        return res
    end
    return nil
end

-- Moldura compartilhada para chips de escolha única e curvas Bézier
function Shared.chip_box(id: string, selected: boolean, height: number, flex_basis: number, on_click: () -> (), labels: { any })
    return Zenith.Box({
        id = id,
        direction = "column",
        align_items = "center",
        justify_content = "center",
        gap = 2,
        flex_grow = 1,
        flex_basis = flex_basis,
        min_width = 0,
        overflow = "hidden",
        height = height,
        padding = { horizontal = 8, vertical = 4 },
        background = if selected then Theme.primary_container else Theme.surface,
        border_width = 1,
        border_color = if selected then Theme.alpha(Theme.primary, 0.6) else Theme.hairline,
        border_radius = Theme.radius.md,
        hover_border_color = if selected then nil else Theme.outline,
        cursor = "pointer",
        on_click = on_click,
        children = {
            Zenith.Box({
                direction = "column",
                align_items = "center",
                justify_content = "center",
                gap = 2,
                width = "100%",
                min_width = 0,
                children = labels,
            }),
        },
    })
end

-- Chips de escolha única com live apply e auto-save
function Shared.chips(id_prefix: string, key: string, default_val: any, options: { any })
    local current = Store.get(key, default_val)
    local items: { any } = {}
    local basis = if #options > 4 then 80 else 0
    for _, opt in ipairs(options) do
        local selected = current == opt.value
        local value = opt.value
        local labels: { any } = {
            Zenith.Text({
                text = opt.label,
                font_size = Theme.font.caption,
                font_weight = "bold",
                color = if selected then Theme.primary else Theme.text,
                truncate = true,
            }),
        }
        if opt.hint then
            table.insert(labels, Zenith.Text({
                text = opt.hint,
                font_size = Theme.font.caption,
                color = if selected then Theme.primary else Theme.text_muted,
                truncate = true,
            }))
        end
        table.insert(items, Shared.chip_box(
            opt.id or (id_prefix .. tostring(opt.value)),
            selected,
            if opt.hint then 48 else 36,
            basis,
            function()
                HyprApply.set_and_apply(key, value)
            end,
            labels
        ))
    end
    if #options > 4 then
        return Zenith.Box({
            direction = "row",
            flex_wrap = "wrap",
            gap = 10,
            width = "100%",
            children = items,
        })
    end
    return C.row(items)
end

-- Ajuste numérico (stepper) com live apply e auto-save
function Shared.stepper(id: string, key: string, label: string, icon: string, default_val: number, min_v: number, max_v: number, step: number, quick: { number }?, fmt: ((number) -> string)?)
    local val = tonumber(Store.get(key, default_val)) or default_val
    return C.stepper(id, label, icon, val, min_v, max_v, step, quick, function(new_v: number)
        HyprApply.set_and_apply(key, new_v)
    end, fmt)
end

-- Toggle booleano com live apply e auto-save
function Shared.toggle(id: string, key: string, default_val: boolean, icon: string, label: string, hint: string?)
    return C.toggle(id, key, default_val, icon, label, hint, function(new_v: boolean)
        HyprApply.set_and_apply(key, new_v)
    end)
end

-- Cartão compacto de estado vazio para listas dinâmicas
function Shared.empty_notice(icon: string, text: string, icon_color: string?)
    return Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = Theme.space.sm,
        padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
        background = Theme.surface,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Text({ text = icon, font_size = Theme.font.title, color = icon_color or Theme.text_muted }),
            Zenith.Text({
                text = text,
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }),
        },
    })
end

-- Lista de monitores de forma resiliente
function Shared.outputs(): { any }
    local outs = nil
    local z_outputs = (Zenith :: any).outputs
    if type(z_outputs) == "function" then
        local ok, res = pcall(z_outputs)
        if ok then outs = res end
    elseif type(z_outputs) == "table" then
        outs = z_outputs
    end
    if not outs then
        outs = call_service("Outputs", "outputs")
    end
    return if type(outs) == "table" then outs else {}
end

-- Metadados do compositor ativo
function Shared.compositor(): { kind: string, name: string, supports_hypr_config: boolean }
    local comp = call_service("Compositor", "compositor")
    if type(comp) == "table" then
        return {
            kind = tostring(comp.kind or "hyprland"),
            name = tostring(comp.name or "Hyprland"),
            supports_hypr_config = if comp.supports_hypr_config ~= nil then comp.supports_hypr_config else true,
        }
    end
    return { kind = "hyprland", name = "Hyprland", supports_hypr_config = true }
end

-- Janelas e clientes ativos
function Shared.clients(): { any }
    local cls = call_service("Clients", "clients")
    return if type(cls) == "table" then cls else {}
end

-- Banner condicional caso o hyprland.lua ainda não carregue o zenith-overrides.lua no boot
function Shared.persistence_banner()
    return Zenith.Box({
        id = "hypr_nixos_persistence_banner",
        direction = "column",
        gap = 6,
        width = "100%",
        max_width = C.content_width(),
        padding = { horizontal = 12, vertical = 10 },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                gap = 8,
                width = "100%",
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 8,
                        children = {
                            Zenith.Text({ text = "󰋼", font_size = Theme.font.title, color = Theme.warning }),
                            Zenith.Text({
                                text = "Persistência no Boot",
                                font_size = Theme.font.label,
                                font_weight = "bold",
                                color = Theme.text,
                            }),
                        },
                    }),
                    C.button("btn_copy_dofile_snippet", "󰆏", "Copiar", "copy:" .. HyprApply.DOFILE_SNIPPET, true),
                },
            }),
            Zenith.Text({
                text = "Inclua no hyprland.lua para carregar ~/.config/hypr/zenith-overrides.lua no boot:",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
                wrap = true,
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                width = "100%",
                padding = { horizontal = 10, vertical = 6 },
                background = Theme.surface_container_low,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.sm,
                children = {
                    Zenith.Text({
                        text = HyprApply.DOFILE_SNIPPET,
                        font_family = Theme.mono,
                        font_size = Theme.font.caption,
                        color = Theme.primary,
                        wrap = true,
                    }),
                },
            }),
        },
    })
end

return Shared
