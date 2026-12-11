--!strict
-- Zenith Desktop Shell — Sincronização e aplicação de opções do Hyprland
-- Mapeamento declarativo entre chaves do Store (hyprland.*) e keywords do compositor,
-- live preview via Zenith.Services.HyprKeyword e persistência via Zenith.Services.HyprSaveOverrides.

local Store = Zenith.import("core/store")

export type CatalogKind = "int" | "float" | "bool" | "string"

export type CatalogEntry = {
    store_key: string,
    hypr_key: string,
    label: string,
    kind: CatalogKind,
    default: any,
}

export type Preset = {
    id: string,
    name: string,
    icon: string,
    desc: string,
    values: { [string]: any },
}

export type PendingEntry = {
    id: string?,
    store_key: string,
    hypr_key: string,
    label: string,
    value: string,
}

export type WindowRule = {
    class: string,
    rule: string,
}

export type BezierPreset = {
    id: string,
    name: string,
    curve: string,
    value: string,
}

local HyprApply = {}

HyprApply.DOFILE_SNIPPET = 'pcall(dofile, os.getenv("HOME") .. "/.config/hypr/zenith-overrides.lua")'

HyprApply.BEZIER_PRESETS = {
    { id = "smooth", name = "Suave", curve = "0.25, 0.1, 0.25, 1.0", value = "0.25, 0.1, 0.25, 1.0" },
    { id = "snappy", name = "Ágil", curve = "0.05, 0.9, 0.1, 1.05", value = "0.05, 0.9, 0.1, 1.05" },
    { id = "overshoot", name = "Elástica", curve = "0.13, 0.99, 0.29, 1.1", value = "0.13, 0.99, 0.29, 1.1" },
    { id = "quint", name = "Quint", curve = "0.23, 1.0, 0.32, 1.0", value = "0.23, 1.0, 0.32, 1.0" },
    { id = "linear", name = "Linear", curve = "0.0, 0.0, 1.0, 1.0", value = "0.0, 0.0, 1.0, 1.0" },
} :: { BezierPreset }

HyprApply.CATALOG = {
    -- Geral & Layout
    { store_key = "hyprland.general.gaps_in", hypr_key = "general:gaps_in", label = "Gaps internos", kind = "int", default = 4 },
    { store_key = "hyprland.general.gaps_out", hypr_key = "general:gaps_out", label = "Gaps externos", kind = "int", default = 8 },
    { store_key = "hyprland.general.border_size", hypr_key = "general:border_size", label = "Tamanho da borda", kind = "int", default = 2 },
    { store_key = "hyprland.general.layout", hypr_key = "general:layout", label = "Layout de janelas", kind = "string", default = "dwindle" },
    { store_key = "hyprland.general.resize_on_border", hypr_key = "general:resize_on_border", label = "Redimensionar na borda", kind = "bool", default = true },
    { store_key = "hyprland.general.allow_tearing", hypr_key = "general:allow_tearing", label = "Permitir tearing", kind = "bool", default = false },
    { store_key = "hyprland.dwindle.pseudotile", hypr_key = "dwindle:pseudotile", label = "Pseudotile (Dwindle)", kind = "bool", default = true },
    { store_key = "hyprland.dwindle.preserve_split", hypr_key = "dwindle:preserve_split", label = "Preservar split (Dwindle)", kind = "bool", default = true },
    { store_key = "hyprland.master.mfact", hypr_key = "master:mfact", label = "Proporção master (mfact)", kind = "float", default = 0.55 },
    { store_key = "hyprland.master.orientation", hypr_key = "master:orientation", label = "Orientação master", kind = "string", default = "left" },

    -- Decoração
    { store_key = "hyprland.decoration.rounding", hypr_key = "decoration:rounding", label = "Arredondamento de cantos", kind = "int", default = 10 },
    { store_key = "hyprland.decoration.active_opacity", hypr_key = "decoration:active_opacity", label = "Opacidade da janela ativa", kind = "float", default = 1.0 },
    { store_key = "hyprland.decoration.inactive_opacity", hypr_key = "decoration:inactive_opacity", label = "Opacidade da janela inativa", kind = "float", default = 0.95 },
    { store_key = "hyprland.decoration.dim_inactive", hypr_key = "decoration:dim_inactive", label = "Escurecer janelas inativas", kind = "bool", default = false },
    { store_key = "hyprland.decoration.dim_strength", hypr_key = "decoration:dim_strength", label = "Intensidade do escurecimento", kind = "float", default = 0.15 },
    { store_key = "hyprland.decoration.blur.enabled", hypr_key = "decoration:blur:enabled", label = "Desfoque (Blur)", kind = "bool", default = true },
    { store_key = "hyprland.decoration.blur.size", hypr_key = "decoration:blur:size", label = "Tamanho do blur", kind = "int", default = 6 },
    { store_key = "hyprland.decoration.blur.passes", hypr_key = "decoration:blur:passes", label = "Passes de blur", kind = "int", default = 2 },
    { store_key = "hyprland.decoration.blur.vibrancy", hypr_key = "decoration:blur:vibrancy", label = "Vivacidade do blur", kind = "float", default = 0.17 },
    { store_key = "hyprland.decoration.blur.xray", hypr_key = "decoration:blur:xray", label = "Blur modo raio-x (xray)", kind = "bool", default = false },
    { store_key = "hyprland.decoration.blur.new_optimizations", hypr_key = "decoration:blur:new_optimizations", label = "Novas otimizações de blur", kind = "bool", default = true },
    { store_key = "hyprland.decoration.shadow.enabled", hypr_key = "decoration:shadow:enabled", label = "Sombras", kind = "bool", default = true },
    { store_key = "hyprland.decoration.shadow.range", hypr_key = "decoration:shadow:range", label = "Alcance da sombra", kind = "int", default = 12 },
    { store_key = "hyprland.decoration.shadow.render_power", hypr_key = "decoration:shadow:render_power", label = "Potência da sombra", kind = "int", default = 3 },

    -- Animações & Vídeo & Misc
    { store_key = "hyprland.animations.enabled", hypr_key = "animations:enabled", label = "Animações", kind = "bool", default = true },
    { store_key = "hyprland.animations.speed", hypr_key = "animations:speed", label = "Velocidade da animação", kind = "float", default = 1.0 },
    { store_key = "hyprland.misc.vfr", hypr_key = "misc:vfr", label = "Taxa de quadros variável (VFR)", kind = "bool", default = true },
    { store_key = "hyprland.misc.vrr", hypr_key = "misc:vrr", label = "Taxa de atualização variável (VRR)", kind = "int", default = 0 },
    { store_key = "hyprland.misc.disable_hyprland_logo", hypr_key = "misc:disable_hyprland_logo", label = "Desativar logo do Hyprland", kind = "bool", default = true },
    { store_key = "hyprland.misc.disable_splash_rendering", hypr_key = "misc:disable_splash_rendering", label = "Desativar tela de splash", kind = "bool", default = true },
    { store_key = "hyprland.misc.mouse_move_enables_dpms", hypr_key = "misc:mouse_move_enables_dpms", label = "Mover mouse acorda monitor (DPMS)", kind = "bool", default = true },
    { store_key = "hyprland.misc.key_press_enables_dpms", hypr_key = "misc:key_press_enables_dpms", label = "Pressionar tecla acorda monitor (DPMS)", kind = "bool", default = true },
    { store_key = "hyprland.misc.focus_on_activate", hypr_key = "misc:focus_on_activate", label = "Focar ao ativar", kind = "bool", default = false },

    -- Entrada (Teclado, Mouse, Touchpad)
    { store_key = "hyprland.input.kb_layout", hypr_key = "input:kb_layout", label = "Layout do teclado", kind = "string", default = "br" },
    { store_key = "hyprland.input.kb_variant", hypr_key = "input:kb_variant", label = "Variante do teclado", kind = "string", default = "" },
    { store_key = "hyprland.input.repeat_rate", hypr_key = "input:repeat_rate", label = "Taxa de repetição", kind = "int", default = 35 },
    { store_key = "hyprland.input.repeat_delay", hypr_key = "input:repeat_delay", label = "Atraso de repetição", kind = "int", default = 300 },
    { store_key = "hyprland.input.follow_mouse", hypr_key = "input:follow_mouse", label = "Foco segue o mouse", kind = "int", default = 1 },
    { store_key = "hyprland.input.sensitivity", hypr_key = "input:sensitivity", label = "Sensibilidade do mouse", kind = "float", default = 0.0 },
    { store_key = "hyprland.input.accel_profile", hypr_key = "input:accel_profile", label = "Perfil de aceleração", kind = "string", default = "flat" },
    { store_key = "hyprland.input.numlock_by_default", hypr_key = "input:numlock_by_default", label = "NumLock ativo por padrão", kind = "bool", default = false },
    { store_key = "hyprland.input.touchpad.natural_scroll", hypr_key = "input:touchpad:natural_scroll", label = "Rolagem natural", kind = "bool", default = true },
    { store_key = "hyprland.input.touchpad.tap_to_click", hypr_key = "input:touchpad:tap-to-click", label = "Toque para clicar", kind = "bool", default = true },
    { store_key = "hyprland.input.touchpad.disable_while_typing", hypr_key = "input:touchpad:disable_while_typing", label = "Desativar touchpad ao digitar", kind = "bool", default = true },
    { store_key = "hyprland.input.touchpad.scroll_factor", hypr_key = "input:touchpad:scroll_factor", label = "Fator de velocidade de rolagem", kind = "float", default = 1.0 },

    -- Gestos de Touchpad
    { store_key = "hyprland.gestures.workspace_swipe", hypr_key = "gestures:workspace_swipe", label = "Swipe de workspace", kind = "bool", default = true },
    { store_key = "hyprland.gestures.workspace_swipe_fingers", hypr_key = "gestures:workspace_swipe_fingers", label = "Dedos para swipe", kind = "int", default = 3 },
    { store_key = "hyprland.gestures.workspace_swipe_distance", hypr_key = "gestures:workspace_swipe_distance", label = "Distância do swipe", kind = "int", default = 300 },

    -- Cursor
    { store_key = "hyprland.cursor.inactive_timeout", hypr_key = "cursor:inactive_timeout", label = "Ocultar cursor inativo (s)", kind = "int", default = 5 },
    { store_key = "hyprland.cursor.no_hardware_cursors", hypr_key = "cursor:no_hardware_cursors", label = "Desativar cursor por hardware", kind = "bool", default = false },

    -- Debug & XWayland
    { store_key = "hyprland.debug.disable_logs", hypr_key = "debug:disable_logs", label = "Desativar logs de debug", kind = "bool", default = true },
    { store_key = "hyprland.xwayland.force_zero_scaling", hypr_key = "xwayland:force_zero_scaling", label = "Forçar escala zero no XWayland", kind = "bool", default = true },
} :: { CatalogEntry }

local entry_by_store_key: { [string]: CatalogEntry } = {}
for _, entry in ipairs(HyprApply.CATALOG) do
    entry_by_store_key[entry.store_key] = entry
end

local function find_entry(store_key: string): CatalogEntry?
    return entry_by_store_key[store_key]
end

function HyprApply.format_value(kind: string, val: any): string
    if kind == "bool" then
        return if val then "true" else "false"
    elseif kind == "float" then
        local n = tonumber(val) or 0
        return string.format("%.2f", n)
    elseif kind == "int" then
        local n = tonumber(val) or 0
        return tostring(math.floor(n + 0.5))
    else
        return tostring(val or "")
    end
end

local function call_hypr_keyword(key: string, val: string): boolean
    local direct = (Zenith :: any).HyprKeyword
    if type(direct) == "function" then
        local ok, res = pcall(direct, key, val)
        if ok and res ~= nil then
            return res == true
        end
        return ok
    end
    local services = (Zenith :: any).Services
    local fn = if services then services.HyprKeyword or services.hypr_keyword else nil
    if type(fn) == "function" then
        local ok, res = pcall(fn, key, val)
        if ok and res ~= nil then
            return res == true
        end
        return ok
    end
    return false
end

local function trim_str(s: any): string
    return (string.match(tostring(s or ""), "^%s*(.-)%s*$") or "")
end

function HyprApply.apply_low_power(enabled: boolean): boolean
    local v = if enabled then "false" else "true"
    local ok1 = call_hypr_keyword("animations:enabled", v)
    local ok2 = call_hypr_keyword("decoration:blur:enabled", v)
    return ok1 and ok2
end

function HyprApply.format_window_rule(class_pattern: string, rule_action: string): string
    local cls = trim_str(class_pattern)
    local act = trim_str(rule_action)
    if string.sub(cls, 1, 6) == "class:" then
        return act .. "," .. cls
    end
    if string.find(cls, "^", 1, true) or string.find(cls, "$", 1, true) then
        return act .. ",class:" .. cls
    end
    return act .. ",class:^(" .. cls .. ")$"
end

function HyprApply.get_monitors(): { [string]: string }
    local raw = Store.get("hyprland.monitors", nil)
    local out: { [string]: string } = {}
    if type(raw) == "table" then
        for k, v in pairs(raw) do
            if type(k) == "string" and k ~= "" and type(v) == "string" and v ~= "" then
                out[k] = v
            end
        end
    end
    return out
end

function HyprApply.apply_monitor(name: string, spec: string): boolean
    local mon = trim_str(name)
    local s = trim_str(spec)
    if mon == "" or s == "" then
        return false
    end
    Store.set("hyprland.monitors." .. mon, s)
    local ok = call_hypr_keyword("monitor", mon .. "," .. s)
    if Store.get("hyprland.auto_save", true) == true then
        HyprApply.save_overrides()
    end
    return ok
end

function HyprApply.reset_monitor(name: string)
    local mon = trim_str(name)
    if mon == "" then
        return
    end
    Store.reset("hyprland.monitors." .. mon)
    call_hypr_keyword("monitor", mon .. ",preferred,auto,1")
    if Store.get("hyprland.auto_save", true) == true then
        HyprApply.save_overrides()
    end
end

function HyprApply.get_window_rules(): { WindowRule }
    local raw = Store.get("hyprland.window_rules", nil)
    local out: { WindowRule } = {}
    if type(raw) == "table" then
        for _, item in ipairs(raw) do
            if type(item) == "table" then
                local cls = trim_str(item.class)
                local rule = trim_str(item.rule)
                if cls ~= "" and rule ~= "" then
                    table.insert(out, { class = cls, rule = rule })
                end
            end
        end
    end
    return out
end

function HyprApply.add_window_rule(class_pattern: string, rule_action: string): boolean
    local cls = trim_str(class_pattern)
    local act = trim_str(rule_action)
    if cls == "" or act == "" then
        return false
    end
    local rules = HyprApply.get_window_rules()
    table.insert(rules, { class = cls, rule = act })
    Store.set("hyprland.window_rules", rules)
    call_hypr_keyword("windowrulev2", HyprApply.format_window_rule(cls, act))
    if Store.get("hyprland.auto_save", true) == true then
        HyprApply.save_overrides()
    end
    return true
end

function HyprApply.remove_window_rule(index: number): boolean
    local rules = HyprApply.get_window_rules()
    if index < 1 or index > #rules then
        return false
    end
    table.remove(rules, index)
    Store.set("hyprland.window_rules", rules)
    if Store.get("hyprland.auto_save", true) == true then
        HyprApply.save_overrides()
    end
    return true
end

function HyprApply.apply_option(store_key: string, val: any): boolean
    local entry = find_entry(store_key)
    if not entry then
        return false
    end
    local formatted = HyprApply.format_value(entry.kind, val)
    return call_hypr_keyword(entry.hypr_key, formatted)
end

function HyprApply.set_and_apply(store_key: string, val: any)
    Store.set(store_key, val)
    HyprApply.apply_option(store_key, val)
    if Store.get("hyprland.auto_save", true) == true then
        HyprApply.save_overrides()
    end
end

function HyprApply.pending_entries(): { PendingEntry }
    local ov = Store.overrides()
    local list: { PendingEntry } = {}
    for _, entry in ipairs(HyprApply.CATALOG) do
        local val = ov[entry.store_key]
        if val ~= nil and entry.store_key ~= "hyprland.auto_save" then
            table.insert(list, {
                id = entry.hypr_key,
                store_key = entry.store_key,
                hypr_key = entry.hypr_key,
                label = entry.label,
                value = HyprApply.format_value(entry.kind, val),
            })
        end
    end
    local mon_keys: { string } = {}
    local mon_prefix = "hyprland.monitors."
    for k in pairs(ov) do
        if string.sub(k, 1, #mon_prefix) == mon_prefix then
            table.insert(mon_keys, k)
        end
    end
    table.sort(mon_keys)
    for _, k in ipairs(mon_keys) do
        local mon_name = string.sub(k, #mon_prefix + 1)
        local spec = tostring(ov[k] or "")
        if mon_name ~= "" and spec ~= "" then
            table.insert(list, {
                id = "monitor_" .. mon_name,
                store_key = k,
                hypr_key = "monitor",
                label = "Monitor " .. mon_name,
                value = mon_name .. "," .. spec,
            })
        end
    end
    local rules_ov = ov["hyprland.window_rules"]
    if type(rules_ov) == "table" then
        for i, item in ipairs(rules_ov) do
            if type(item) == "table" then
                local cls = trim_str(item.class)
                local act = trim_str(item.rule)
                if cls ~= "" and act ~= "" then
                    table.insert(list, {
                        id = "windowrulev2_" .. tostring(i),
                        store_key = "hyprland.window_rules",
                        hypr_key = "windowrulev2",
                        label = "Regra: " .. cls,
                        value = HyprApply.format_window_rule(cls, act),
                    })
                end
            end
        end
    end
    return list
end

function HyprApply.save_overrides(): (boolean, string?)
    local pending = HyprApply.pending_entries()
    local map: { [string]: string } = {}
    for _, item in ipairs(pending) do
        map[item.hypr_key] = item.value
    end
    local services = (Zenith :: any).Services
    local fn = if services then services.HyprSaveOverrides or services.hypr_save_overrides else nil
    if type(fn) == "function" then
        local ok, res, err = pcall(fn, map)
        if ok then
            return (res == true), (if type(err) == "string" then err else nil)
        end
        return false, tostring(res)
    end
    return false, "HyprSaveOverrides indisponível"
end

function HyprApply.apply_all(): number
    local count = 0
    for _, entry in ipairs(HyprApply.CATALOG) do
        local val = Store.get(entry.store_key, entry.default)
        if HyprApply.apply_option(entry.store_key, val) then
            count += 1
        end
    end
    for mon_name, spec in pairs(HyprApply.get_monitors()) do
        if call_hypr_keyword("monitor", mon_name .. "," .. spec) then
            count += 1
        end
    end
    for _, r in ipairs(HyprApply.get_window_rules()) do
        if call_hypr_keyword("windowrulev2", HyprApply.format_window_rule(r.class, r.rule)) then
            count += 1
        end
    end
    return count
end

function HyprApply.sync_from_hyprland(): number
    local services = (Zenith :: any).Services
    local fn = if services then services.HyprGetOption or services.hypr_get_option else nil
    if type(fn) ~= "function" then
        return 0
    end
    local count = 0
    local updates: { { key: string, val: any } } = {}
    for _, entry in ipairs(HyprApply.CATALOG) do
        local ok, raw = pcall(fn, entry.hypr_key)
        if ok and raw ~= nil then
            local parsed: any = nil
            if entry.kind == "bool" then
                if type(raw) == "boolean" then
                    parsed = raw
                elseif type(raw) == "number" then
                    parsed = (raw ~= 0)
                elseif type(raw) == "string" then
                    parsed = (raw == "true" or raw == "1" or raw == "yes")
                end
            elseif entry.kind == "int" then
                if type(raw) == "number" then
                    parsed = math.floor(raw + 0.5)
                elseif type(raw) == "string" then
                    local n = tonumber(raw)
                    if n then parsed = math.floor(n + 0.5) end
                end
            elseif entry.kind == "float" then
                if type(raw) == "number" then
                    parsed = raw
                elseif type(raw) == "string" then
                    parsed = tonumber(raw)
                end
            elseif entry.kind == "string" then
                parsed = tostring(raw)
            end

            if parsed ~= nil then
                table.insert(updates, { key = entry.store_key, val = parsed })
                count += 1
            end
        end
    end

    if #updates > 0 then
        Store.batch("Sincronizar do Hyprland", function()
            for _, u in ipairs(updates) do
                Store.set(u.key, u.val)
            end
        end)
    end
    return count
end

HyprApply.PRESETS = {
    {
        id = "equilibrado",
        name = "Equilibrado",
        icon = "󰾲",
        desc = "Balanço ideal entre estética fluida e consumo moderado",
        values = {
            ["hyprland.general.gaps_in"] = 4,
            ["hyprland.general.gaps_out"] = 8,
            ["hyprland.general.border_size"] = 2,
            ["hyprland.decoration.rounding"] = 10,
            ["hyprland.decoration.blur.enabled"] = true,
            ["hyprland.decoration.blur.size"] = 6,
            ["hyprland.decoration.blur.passes"] = 2,
            ["hyprland.decoration.shadow.enabled"] = true,
            ["hyprland.animations.enabled"] = true,
            ["hyprland.misc.vfr"] = true,
        },
    },
    {
        id = "performance",
        name = "Performance / Jogo",
        icon = "󰓅",
        desc = "Máxima taxa de quadros e latência mínima sem efeitos gráficos",
        values = {
            ["hyprland.general.gaps_in"] = 0,
            ["hyprland.general.gaps_out"] = 0,
            ["hyprland.general.border_size"] = 1,
            ["hyprland.general.allow_tearing"] = true,
            ["hyprland.decoration.rounding"] = 0,
            ["hyprland.decoration.blur.enabled"] = false,
            ["hyprland.decoration.shadow.enabled"] = false,
            ["hyprland.animations.enabled"] = false,
            ["hyprland.misc.vfr"] = true,
        },
    },
    {
        id = "suave",
        name = "Visual Suave",
        icon = "󰔎",
        desc = "Cantos amplos, sombras difusas e blur enriquecido",
        values = {
            ["hyprland.general.gaps_in"] = 6,
            ["hyprland.general.gaps_out"] = 12,
            ["hyprland.decoration.rounding"] = 14,
            ["hyprland.decoration.blur.enabled"] = true,
            ["hyprland.decoration.blur.size"] = 8,
            ["hyprland.decoration.blur.passes"] = 3,
            ["hyprland.decoration.shadow.enabled"] = true,
            ["hyprland.decoration.shadow.range"] = 16,
            ["hyprland.decoration.inactive_opacity"] = 0.92,
            ["hyprland.animations.enabled"] = true,
        },
    },
    {
        id = "minimal",
        name = "Minimalista",
        icon = "󰒃",
        desc = "Bordas finas, gaps compactos e foco na janela ativa sem desfoque",
        values = {
            ["hyprland.general.gaps_in"] = 2,
            ["hyprland.general.gaps_out"] = 4,
            ["hyprland.general.border_size"] = 1,
            ["hyprland.decoration.rounding"] = 6,
            ["hyprland.decoration.blur.enabled"] = false,
            ["hyprland.decoration.shadow.enabled"] = false,
            ["hyprland.decoration.dim_inactive"] = true,
            ["hyprland.animations.enabled"] = true,
        },
    },
} :: { Preset }

function HyprApply.apply_preset(preset_id: string)
    local p: Preset? = nil
    for _, item in ipairs(HyprApply.PRESETS) do
        if item.id == preset_id then
            p = item
            break
        end
    end
    if not p then return end
    local preset = p :: Preset

    Store.batch("Perfil Hyprland: " .. preset.name, function()
        for key, val in pairs(preset.values) do
            Store.set(key, val)
        end
    end)

    for key, val in pairs(preset.values) do
        HyprApply.apply_option(key, val)
    end

    if Store.get("hyprland.auto_save", true) == true then
        HyprApply.save_overrides()
    end
end

function HyprApply.reload(): boolean
    local services = (Zenith :: any).Services
    local fn = if services then services.HyprReload or services.hypr_reload else nil
    if type(fn) == "function" then
        local ok, res = pcall(fn)
        return ok and res == true
    end
    return false
end

function HyprApply.is_wired(): boolean
    local services = (Zenith :: any).Services
    local fn = if services then services.HyprOverridesWired or services.hypr_overrides_wired else nil
    if type(fn) == "function" then
        local ok, res = pcall(fn)
        return ok and res == true
    end
    return false
end

function HyprApply.apply_bezier(id: string): boolean
    for _, p in ipairs(HyprApply.BEZIER_PRESETS) do
        if p.id == id then
            Store.set("hyprland.animations.bezier_preset", id)
            local services = (Zenith :: any).Services
            local fn = if services then services.HyprKeyword or services.hypr_keyword else nil
            if type(fn) == "function" then
                pcall(fn, "bezier", "zenith_curve," .. p.value)
            end
            if Store.get("hyprland.auto_save", true) == true then
                HyprApply.save_overrides()
            end
            return true
        end
    end
    return false
end

return HyprApply
