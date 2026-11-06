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
}

local Registry = {}

-- Ordem = ordem de montagem quando dois widgets dividem a mesma vaga
Registry.list = {
    { id = "workspaces", label = "Workspaces", icon = "󰕰", default_position = "left", default_slot = 1, module = "bar/workspaces" },
    { id = "window", label = "Janela Ativa", icon = "󰖯", default_position = "left", default_slot = 2, module = "bar/window" },
    { id = "clock", label = "Hora e Data", icon = "󰅐", default_position = "center", default_slot = 1, module = "bar/clock" },
    { id = "telemetry", label = "Telemetria", icon = "󰍛", default_position = "right", default_slot = 1, module = "bar/telemetry" },
    { id = "volume", label = "Volume", icon = "󰕾", default_position = "right", default_slot = 2, module = "bar/volume" },
    { id = "network", label = "Rede", icon = "󰤨", default_position = "right", default_slot = 3, module = "bar/network" },
    { id = "battery", label = "Bateria", icon = "󰁹", default_position = "right", default_slot = 3, module = "bar/battery" },
    { id = "media", label = "Mídia", icon = "󰝚", default_position = "center", default_slot = 3, module = "bar/media" },
    { id = "tray", label = "Bandeja", icon = "󱊔", default_position = "right", default_slot = 1, module = "bar/tray" },
    { id = "bluetooth", label = "Bluetooth", icon = "󰂯", default_position = "right", default_slot = 2, module = "bar/bluetooth" },
    { id = "brightness", label = "Brilho", icon = "󰃠", default_position = "right", default_slot = 2, module = "bar/brightness" },
    { id = "keyboard", label = "Teclado", icon = "󰌌", default_position = "right", default_slot = 3, module = "bar/keyboard" },
    { id = "notifications", label = "Notificações", icon = "󰂚", default_position = "right", default_slot = 3, module = "bar/notifications" },
    { id = "power", label = "Energia", icon = "󰐥", default_position = "right", default_slot = 3, module = "bar/power" },
    { id = "weather", label = "Clima", icon = "󰖐", default_position = "center", default_slot = 3, module = "bar/weather" },
    { id = "clipboard", label = "Clipboard", icon = "󰅌", default_position = "right", default_slot = 1, module = "bar/clipboard" },
    { id = "recorder", label = "Gravação", icon = "󰑊", default_position = "right", default_slot = 1, module = "bar/recorder" },
    { id = "caffeine", label = "Cafeína", icon = "󰅶", default_position = "right", default_slot = 1, module = "bar/caffeine" },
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

-- Widgets habilitados alocados em (seção, vaga), já renderizados
function Registry.render_at(position: string, slot: number, props: any?): { any }
    local out = {}
    for _, def in ipairs(Registry.list) do
        local enabled, pos, s = Registry.placement(def)
        if enabled and pos == position and s == slot then
            local render = component(def)
            if render then
                -- Um widget com erro some sozinho; nunca derruba a barra inteira
                local ok, node = pcall(render, props)
                if ok and node ~= nil then
                    table.insert(out, node)
                end
            end
        end
    end
    return out
end

return Registry
