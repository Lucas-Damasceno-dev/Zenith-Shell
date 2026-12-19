--!strict
-- Zenith Desktop Shell — Configurações: Início
-- Visão geral do ambiente, terminal padrão, modo baixo consumo, alterações e perfis rápidos.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local C = Zenith.import("settings/components")
local HyprApply = Zenith.import("core/hypr_apply")

local function read_distro(): { name: string, is_nixos: boolean, generation: string }
    local services = (Zenith :: any).Services
    local fn = if services then services.Distro or services.distro else nil
    if type(fn) == "function" then
        local ok, res = pcall(fn)
        if ok and type(res) == "table" then
            return {
                name = tostring(res.name or "Linux"),
                is_nixos = res.is_nixos == true or res.id == "nixos",
                generation = tostring(res.generation or ""),
            }
        end
    end
    return { name = "Linux", is_nixos = false, generation = "" }
end

local function read_compositor(): string
    local services = (Zenith :: any).Services
    local fn = if services then services.Compositor or services.compositor else nil
    if type(fn) == "function" then
        local ok, res = pcall(fn)
        if ok and type(res) == "table" and res.name then
            return tostring(res.name)
        end
    end
    return "Wayland"
end

local function read_outputs(): { any }
    local services = (Zenith :: any).Services
    local fn = if services then services.Outputs or services.outputs else nil
    if type(fn) == "function" then
        local ok, res = pcall(fn)
        if ok and type(res) == "table" then
            return res
        end
    end
    local direct = (Zenith :: any).outputs
    if type(direct) == "function" then
        local ok, res = pcall(direct)
        if ok and type(res) == "table" then
            return res
        end
    end
    return {}
end

local function format_outputs_summary(outputs: { any }): string
    if #outputs == 0 then
        return "Nenhuma saída detectada"
    end
    local primary = outputs[1]
    for _, o in ipairs(outputs) do
        if o.focused == true then
            primary = o
            break
        end
    end
    local name = tostring(primary.name or "Monitor")
    local w = tonumber(primary.width) or 0
    local h = tonumber(primary.height) or 0
    local hz = math.floor((tonumber(primary.refresh_rate) or 60) + 0.5)
    local head = if w > 0 and h > 0 then string.format("%s · %d×%d @ %dHz", name, w, h, hz) else name
    if #outputs == 1 then
        return head
    end
    return string.format("%d saídas (%s)", #outputs, head)
end

local function HomePage()
    local Registry = Zenith.import("settings/registry")
    local distro = read_distro()
    local comp_name = read_compositor()
    local outputs = read_outputs()
    local distro_text = if distro.is_nixos and distro.generation ~= ""
        then string.format("%s (gen #%s)", distro.name, distro.generation)
        else distro.name
    local outputs_text = format_outputs_summary(outputs)

    local overrides = Store.overrides()
    local total_modified = 0
    for _ in pairs(overrides) do
        total_modified += 1
    end

    local modified_chips: { any } = {}
    for _, cat in ipairs(Registry.all()) do
        local n = Registry.modified_count(cat, overrides)
        if n > 0 then
            local target_id = cat.id
            table.insert(modified_chips, C.button("btn_home_mod_" .. target_id, cat.icon, string.format("%s (%d)", cat.label, n), function()
                Store.set("ui.settings.category", target_id)
            end))
        end
    end

    local mod_children: { any } = {
        Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            gap = Theme.space.sm,
            width = "100%",
            children = {
                Zenith.Text({
                    id = "home_modified_summary",
                    text = if total_modified > 0
                        then string.format("Modificados (%d)", total_modified)
                        else "Modificados (0) — Tudo no padrão",
                    font_size = Theme.font.label,
                    font_weight = "semibold",
                    color = if total_modified > 0 then Theme.primary else Theme.text_muted,
                    truncate = true,
                }),
                C.button("btn_home_goto_overrides", "󰑓", "Ver em Sistema › Alterações", function()
                    Store.set("ephemeral:settings.tree.system", true)
                    Store.set("ephemeral:settings.system_tab", "overrides")
                    Store.set("ui.settings.category", "system")
                end, total_modified > 0),
            },
        }),
    }
    if #modified_chips > 0 then
        table.insert(mod_children, Zenith.Box({
            direction = "row",
            flex_wrap = "wrap",
            gap = Theme.space.xs,
            width = "100%",
            children = modified_chips,
        }))
    end

    local profiles = Store.list_profiles()
    local profile_msg = tostring(Store.get("ephemeral:settings.home_profile_msg", "") or "")
    local profile_children: { any } = {}
    if #profiles == 0 then
        table.insert(profile_children, Zenith.Text({
            id = "home_profiles_empty",
            text = "Nenhum perfil salvo ainda.",
            font_size = Theme.font.caption,
            color = Theme.text_muted,
        }))
    else
        for i, name in ipairs(profiles) do
            local profile = name
            table.insert(profile_children, Zenith.Box({
                id = "home_profile_row_" .. tostring(i),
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
                        gap = Theme.space.xs,
                        flex_grow = 1,
                        min_width = 0,
                        children = {
                            Zenith.Text({ text = "󰉖", font_size = Theme.font.body, color = Theme.primary }),
                            Zenith.Text({ text = profile, font_size = Theme.font.label, font_weight = "medium", color = Theme.text, truncate = true }),
                        },
                    }),
                    C.button("btn_home_profile_apply_" .. tostring(i), "󰑐", "Aplicar", function()
                        local ok, err = Store.load_profile(profile)
                        Store.set("ephemeral:settings.home_profile_msg", if ok then "Perfil '" .. profile .. "' aplicado." else "Erro: " .. tostring(err))
                    end, true),
                },
            }))
        end
    end
    if profile_msg ~= "" then
        table.insert(profile_children, Zenith.Text({
            id = "home_profile_msg",
            text = profile_msg,
            font_size = Theme.font.caption,
            color = Theme.primary,
            truncate = true,
        }))
    end
    table.insert(profile_children, C.row({
        C.button("btn_home_goto_profiles", "󰉖", "Gerenciar perfis em Sistema", function()
            Store.set("ephemeral:settings.tree.system", true)
            Store.set("ephemeral:settings.system_tab", "profiles")
            Store.set("ui.settings.category", "system")
        end),
    }))

    local env_card = Zenith.Box({
        id = "home_env_card",
        direction = "column",
        gap = Theme.space.xs,
        width = "100%",
        max_width = C.content_width(),
        padding = { horizontal = Theme.space.md, vertical = Theme.space.sm },
        background = Theme.surface_container_low,
        gradient = if Theme.surface_style == "matte_velvet" then nil else Theme.gradient("soft"),
        border_width = 1,
        border_color = Theme.hairline,
        border_radius = Theme.radius.lg,
        inner_highlight = if Theme.surface_style == "matte_velvet" then nil else Theme.specular,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = Theme.space.sm,
                width = "100%",
                children = {
                    Icons.emblem(28, Theme.text, Theme.primary, Theme.surface_container_low, "home_sextant_emblem"),
                    Zenith.Box({
                        direction = "column",
                        gap = Theme.space.xxs,
                        flex_grow = 1,
                        min_width = 0,
                        children = {
                            Zenith.Text({
                                text = string.format("%s  •  %s", distro_text, comp_name),
                                font_size = Theme.font.label,
                                font_weight = "bold",
                                color = Theme.text,
                                truncate = true,
                            }),
                            Zenith.Text({
                                text = outputs_text,
                                font_size = Theme.font.caption,
                                font_family = Theme.mono,
                                color = Theme.text_muted,
                                truncate = true,
                            }),
                        },
                    }),
                },
            }),
        },
    })

    return C.page("settings_page_home", "Início", "Resumo do ambiente, energia e atalhos rápidos.", {
        env_card,
        C.section("Ambiente & Energia", "", {
            C.row({
                C.text_field("field_home_terminal", "services.terminal", "foot", "󰞷", "Terminal padrão", "foot"),
            }),
            C.row({
                C.toggle("toggle_home_low_power", "appearance.low_power", false, "󰂏", "Modo Baixo Consumo", "Desativa transparência de vidro, animações e blur", function(nxt: boolean)
                    Store.set("appearance.low_power", nxt)
                    HyprApply.apply_low_power(nxt)
                end),
            }),
        }),
        C.section(string.format("Modificados (%d)", total_modified), "Resumo dos ajustes em runtime.", mod_children),
        C.section("Perfis Rápidos", "Aplique conjuntos salvos com um clique.", profile_children),
    })
end

return HomePage
