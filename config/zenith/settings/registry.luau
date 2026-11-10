--!strict
-- Zenith Desktop Shell — Registro de categorias das Configurações
-- Fonte única da navegação: sidebar, breadcrumb, busca, selo "modificado" e restauração por página
-- saem daqui. Widgets da barra entram sozinhos a partir de bar/widgets (página settings/pages/<id>
-- ou, se não existir, a página genérica C.auto_page). Nova página = uma entrada em Registry.general.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Strings = Zenith.import("core/strings")
local Widgets = Zenith.import("bar/widgets")
local Formats = Zenith.import("bar/formats")

export type Category = {
    id: string, -- ui.settings.category; nav id = nav_item_<id>
    icon: string,
    label: string,
    breadcrumb: string,
    module: string?, -- página (função sem argumentos); nil = página genérica do widget
    widget: string?, -- id do widget da barra (página ganha o cartão de estilo/ações por widget)
    prefixes: { string }, -- chaves restauradas por "Restaurar página" e contadas como modificadas
    keywords: string?, -- termos extras da busca
    badge: (() -> (string, boolean))?, -- selo da sidebar (texto, destacado)
}

local Registry = {}

local function enabled_badge(key: string, default_on: boolean): () -> (string, boolean)
    return function()
        local v = Store.get(key, default_on)
        local on = if default_on then v ~= false else v == true
        return (if on then "Ativo" else "Oculto"), on
    end
end

-- Categorias gerais (ordem da sidebar). Hora e Data / Telemetria são widgets com destaque próprio.
Registry.general = {
    { id = "appearance", icon = "󰏘", label = "Aparência", breadcrumb = "Aparência", module = "settings/pages/appearance",
        prefixes = { "appearance" }, keywords = "tema cor paleta matugen catppuccin destaque fonte escuro claro",
        badge = function() return (if Theme.is_dark then "Escuro" else "Claro"), true end },
    { id = "bar", icon = "󰘵", label = "Barra", breadcrumb = "Barra de Status", module = "settings/pages/bar",
        prefixes = { "bar.format_preset", "bar.position", "bar.layer", "bar.geometry", "bar.styling_scope", "bar.autoHide",
            "bar.autoHideDelayMs", "bar.autohide_mode", "bar.autohide_block_fullscreen", "bar.trigger_height", "bar.opacity",
            "bar.exclusive_zone", "bar.monitor_mode", "bar.cluster_left_visible", "bar.cluster_right_visible",
            "bar.border_color_type", "bar.border_color_custom" },
        keywords = "formato preset geometria altura margem raio clusters vagas ocultar camada monitor",
        badge = function() return Strings.truncate(Formats.get(Store.get("bar.format_preset", "split_islands")).name, 11), true end },
    { id = "clock", icon = "󰅐", label = "Hora e Data", breadcrumb = "Hora e Data", module = "settings/pages/clock", widget = "clock",
        prefixes = { "bar.clock" }, keywords = "relógio 24h segundos data", badge = enabled_badge("bar.clock.enabled", true) },
    { id = "telemetry", icon = "󰍛", label = "Telemetria", breadcrumb = "Telemetria & Recursos", module = "settings/pages/telemetry", widget = "telemetry",
        prefixes = { "bar.telemetry" }, keywords = "cpu memória ram recursos", badge = enabled_badge("bar.telemetry.enabled", true) },
    { id = "dock", icon = "󱂬", label = "Dock", breadcrumb = "Dock", module = "settings/pages/dock",
        prefixes = { "dock" }, keywords = "fixados ampliação apps", badge = enabled_badge("dock.enabled", false) },
    { id = "launcher", icon = "󰍉", label = "Launcher", breadcrumb = "Launcher de Aplicativos", module = "settings/pages/launcher",
        prefixes = { "launcher" }, keywords = "aplicativos busca comandos",
        badge = function() return "Lista", false end },
    { id = "overlays", icon = "󰕮", label = "Overlays", breadcrumb = "Overlays & Notificações", module = "settings/pages/overlays",
        prefixes = { "overlays", "notifications" }, keywords = "osd toast notificação calendário energia popup" },
    { id = "shortcuts", icon = "󰌌", label = "Atalhos", breadcrumb = "Atalhos de Teclado", module = "settings/pages/shortcuts",
        prefixes = {}, keywords = "teclado atalho tecla hotkey keybind" },
    { id = "system", icon = "󰒓", label = "Sistema", breadcrumb = "Sistema & Backup", module = "settings/pages/system",
        prefixes = { "services" }, keywords = "salvar sincronizar restaurar padrões backup overrides comandos" },
} :: { Category }

-- Ids que já têm item geral: não se repetem na lista de widgets
local PRIMARY_WIDGETS = { clock = true, telemetry = true }

-- Chaves fora de bar.<id> editadas na página do widget (Restaurar página e selo "modificado")
local EXTRA_PREFIXES: { [string]: { string } } = {
    notifications = { "notifications.daemon" },
    weather = { "services.weatherCity", "services.weatherUnits" },
}

-- Uma categoria por widget do registro da barra (página dedicada ou genérica)
function Registry.widgets(): { Category }
    local out: { Category } = {}
    for _, def in ipairs(Widgets.all()) do
        if not PRIMARY_WIDGETS[def.id] then
            table.insert(out, {
                id = def.id,
                icon = def.icon,
                label = def.label,
                breadcrumb = def.label,
                module = def.page or ("settings/pages/" .. def.id),
                widget = def.id,
                -- Personalizado: as opções só existem em overrides (restaurar apagaria o comando)
                prefixes = if def.custom then {} else { "bar." .. def.id, table.unpack(EXTRA_PREFIXES[def.id] or {}) },
                keywords = def.keywords,
                badge = enabled_badge("bar." .. def.id .. ".enabled", true),
            })
        end
    end
    return out
end

function Registry.all(): { Category }
    local out = table.clone(Registry.general)
    for _, c in ipairs(Registry.widgets()) do
        table.insert(out, c)
    end
    return out
end

function Registry.get(id: string): Category?
    for _, c in ipairs(Registry.all()) do
        if c.id == id then
            return c
        end
    end
    return nil
end

-- Busca sem acento/caixa sobre rótulo, id e palavras-chave
local ACCENTS = { ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["é"] = "e", ["ê"] = "e", ["í"] = "i",
    ["ó"] = "o", ["ô"] = "o", ["õ"] = "o", ["ú"] = "u", ["ç"] = "c" }

function Registry.normalize(s: string): string
    local lower = string.lower(s)
    for from, to in pairs(ACCENTS) do
        lower = string.gsub(lower, from, to)
    end
    -- Maiúsculas acentuadas (string.lower não as converte em UTF-8)
    for from, to in pairs({ ["Á"] = "a", ["É"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ú"] = "u", ["Ç"] = "c", ["Ã"] = "a", ["Õ"] = "o", ["Â"] = "a", ["Ê"] = "e", ["Ô"] = "o" }) do
        lower = string.gsub(lower, from, to)
    end
    return lower
end

function Registry.matches(c: Category, query: string): boolean
    local q = Registry.normalize(query)
    if q == "" then
        return true
    end
    local hay = Registry.normalize(c.label .. " " .. c.id .. " " .. c.breadcrumb .. " " .. (c.keywords or ""))
    for word in string.gmatch(q, "%S+") do
        if not string.find(hay, word, 1, true) then
            return false
        end
    end
    return true
end

function Registry.search(query: string): { Category }
    local out: { Category } = {}
    for _, c in ipairs(Registry.all()) do
        if Registry.matches(c, query) then
            table.insert(out, c)
        end
    end
    return out
end

-- Restaura a página: desfaz os overrides de todos os prefixos (volta ao config.json)
function Registry.reset(c: Category)
    for _, p in ipairs(c.prefixes) do
        Store.reset(p)
    end
end

return Registry
