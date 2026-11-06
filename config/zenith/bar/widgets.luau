--!strict
-- Zenith Desktop Shell — Registro de Widgets da Barra
-- Fonte única de verdade: id, rótulo, ícone, alocação padrão (seção × vaga) e módulo de cada widget.
-- Consumido por bar/init (montagem nos clusters) e settings/pages/bar (cards de alocação).
-- Contrato de chaves no Store: bar.<id>.enabled | bar.<id>.position | bar.<id>.slot

local Store = Zenith.import("core/store")

export type WidgetDef = {
    id: string,
    label: string,
    icon: string,
    default_position: string,
    default_slot: number,
    module: string,
    -- Serviços de que o render depende: com deps, o widget só é reavaliado quando o resultado
    -- deles, o Store (versão) ou a saída mudam. Sem deps (disk): sempre reavaliado.
    deps: { string }?,
}

local Registry = {}

-- Ordem = ordem de montagem quando dois widgets dividem a mesma vaga
Registry.list = {
    { id = "workspaces", label = "Workspaces", icon = "󰕰", default_position = "left", default_slot = 1, module = "bar/workspaces", deps = { "Workspaces" } },
    { id = "window", label = "Janela Ativa", icon = "󰖯", default_position = "left", default_slot = 2, module = "bar/window", deps = { "ActiveWindow" } },
    { id = "clock", label = "Hora e Data", icon = "󰅐", default_position = "center", default_slot = 1, module = "bar/clock", deps = { "time", "date" } },
    { id = "telemetry", label = "Telemetria", icon = "󰍛", default_position = "right", default_slot = 1, module = "bar/telemetry", deps = { "cpu", "memory" } },
    { id = "volume", label = "Volume", icon = "󰕾", default_position = "right", default_slot = 2, module = "bar/volume", deps = { "Audio" } },
    { id = "network", label = "Rede", icon = "󰤨", default_position = "right", default_slot = 3, module = "bar/network", deps = { "Network" } },
    { id = "battery", label = "Bateria", icon = "󰁹", default_position = "right", default_slot = 3, module = "bar/battery", deps = { "Battery" } },
    { id = "media", label = "Mídia", icon = "󰝚", default_position = "center", default_slot = 3, module = "bar/media", deps = { "Media" } },
    { id = "tray", label = "Bandeja", icon = "󱊔", default_position = "right", default_slot = 1, module = "bar/tray", deps = { "Tray" } },
    { id = "bluetooth", label = "Bluetooth", icon = "󰂯", default_position = "right", default_slot = 2, module = "bar/bluetooth", deps = { "Bluetooth" } },
    { id = "brightness", label = "Brilho", icon = "󰃠", default_position = "right", default_slot = 2, module = "bar/brightness", deps = { "Brightness" } },
    { id = "keyboard", label = "Teclado", icon = "󰌌", default_position = "right", default_slot = 3, module = "bar/keyboard", deps = { "KeyboardLayout" } },
    { id = "notifications", label = "Notificações", icon = "󰂚", default_position = "right", default_slot = 3, module = "bar/notifications", deps = { "NotificationHistory", "IsDND" } },
    { id = "power", label = "Energia", icon = "󰐥", default_position = "right", default_slot = 3, module = "bar/power", deps = { "PowerProfile" } },
    { id = "weather", label = "Clima", icon = "󰖐", default_position = "center", default_slot = 3, module = "bar/weather", deps = { "Weather" } },
    { id = "clipboard", label = "Clipboard", icon = "󰅌", default_position = "right", default_slot = 1, module = "bar/clipboard", deps = { "ClipboardHistory" } },
    { id = "recorder", label = "Gravação", icon = "󰑊", default_position = "right", default_slot = 1, module = "bar/recorder", deps = { "IsRecording" } },
    { id = "caffeine", label = "Cafeína", icon = "󰅶", default_position = "right", default_slot = 1, module = "bar/caffeine", deps = {} },
    { id = "disk", label = "Disco", icon = "󰋊", default_position = "right", default_slot = 1, module = "bar/disk" },
} :: { WidgetDef }

local components: { [string]: any } = {}

function Registry.get(id: string): WidgetDef?
    for _, def in ipairs(Registry.list) do
        if def.id == id then
            return def
        end
    end
    return nil
end

-- (enabled, position, slot) com clamp e fallback para os padrões do registro
function Registry.placement(def: WidgetDef): (boolean, string, number)
    local prefix = "bar." .. def.id
    local enabled = Store.get(prefix .. ".enabled", true) ~= false
    local position = Store.get(prefix .. ".position", def.default_position)
    if position ~= "left" and position ~= "center" and position ~= "right" then
        position = def.default_position
    end
    local slot = tonumber(Store.get(prefix .. ".slot", def.default_slot)) or def.default_slot
    return enabled, position, math.max(1, math.min(3, math.floor(slot)))
end

local function component(def: WidgetDef): any
    if components[def.id] == nil then
        local ok, mod = pcall(Zenith.import, def.module)
        components[def.id] = if ok and type(mod) == "function" then mod else false
    end
    return components[def.id]
end

-- Serialização estável (chaves ordenadas) de resultados de serviço, para comparar entre renders
local function stamp(v: any, depth: number?): string
    local t = type(v)
    if t ~= "table" then
        return tostring(v)
    end
    if (depth or 0) > 4 then
        return "…"
    end
    local keys = {}
    for k in pairs(v) do
        table.insert(keys, k)
    end
    table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
    local parts = table.create(#keys)
    for _, k in ipairs(keys) do
        table.insert(parts, tostring(k) .. "=" .. stamp(v[k], (depth or 0) + 1))
    end
    return "{" .. table.concat(parts, ",") .. "}"
end

local function call_service(name: string): any
    local services = (Zenith :: any).Services
    local fn = services and services[name]
    if type(fn) ~= "function" then
        return nil
    end
    local ok, res = pcall(fn)
    return if ok then res else nil
end

-- Assinatura do que o widget enxerga: versão do Store, saída da árvore (barra por monitor), props e
-- os serviços declarados em `deps`. nil = sem deps (sempre reavaliar).
function Registry.signature(def: WidgetDef, props: any?): string?
    if def.deps == nil then
        return nil
    end
    local output = if type((Zenith :: any).current_output) == "function" then (Zenith :: any).current_output() else ""
    local parts = { tostring(Store.version()), tostring(output), stamp(props) }
    for _, dep in ipairs(def.deps) do
        table.insert(parts, stamp(call_service(dep)))
    end
    return table.concat(parts, "|")
end

-- Último render por widget: { sig, node }. Zerado no hot-reload (cache de módulos limpo)
local rendered: { [string]: { sig: string, node: any }? } = {}

-- Widgets habilitados alocados em (seção, vaga), já renderizados. Widget cujas dependências não
-- mudaram devolve o mesmo nó (sem reconstruir a árvore Luau dele)
function Registry.render_at(position: string, slot: number, props: any?): { any }
    local out = {}
    for _, def in ipairs(Registry.list) do
        local enabled, pos, s = Registry.placement(def)
        if enabled and pos == position and s == slot then
            local render = component(def)
            if render then
                local sig = Registry.signature(def, props)
                local cached = rendered[def.id]
                if sig and cached and cached.sig == sig then
                    table.insert(out, cached.node)
                else
                    -- Um widget com erro some sozinho; nunca derruba a barra inteira
                    local ok, node = pcall(render, props)
                    if ok and node ~= nil then
                        table.insert(out, node)
                        rendered[def.id] = if sig then { sig = sig, node = node } else nil
                    end
                end
            end
        end
    end
    return out
end

return Registry
