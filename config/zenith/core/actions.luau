--!strict
-- Zenith Desktop Shell — Catálogo de ações de clique
-- Strings de ação do engine (popup:toggle:X, media:, audio:, cmd:...) com rótulo e ícone, para que
-- qualquer widget da barra tenha clique / clique direito / clique do meio configuráveis pelo menu.
-- Contrato no Store: bar.<id>.actions.{click,right_click,middle_click} = "default" | "none" | ação
-- | "custom" (usa bar.<id>.actions.<gatilho>_command como "cmd:<comando>").

local Store = Zenith.import("core/store")

export type ActionDef = { value: string, label: string, icon: string }

local Actions = {}

Actions.TRIGGERS = {
    { id = "click", label = "Clique", icon = "󰳽" },
    { id = "right_click", label = "Clique direito", icon = "󰳾" },
    { id = "middle_click", label = "Clique do meio", icon = "󰍽" },
}

-- "default" = comportamento do próprio widget; "none" = sem ação; "custom" = comando livre
Actions.list = {
    { value = "default", label = "Padrão", icon = "󰁯" },
    { value = "none", label = "Nada", icon = "󰜺" },
    { value = "popup:toggle:Settings", label = "Configurações", icon = "󰒓" },
    { value = "popup:toggle:Launcher", label = "Launcher", icon = "󰍉" },
    { value = "popup:toggle:Calendar", label = "Calendário", icon = "󰃭" },
    { value = "popup:toggle:Audio", label = "Mixer", icon = "󰕾" },
    { value = "popup:toggle:Media", label = "Mídia", icon = "󰝚" },
    { value = "popup:toggle:Notifications", label = "Notificações", icon = "󰂚" },
    { value = "popup:toggle:Power", label = "Energia", icon = "󰐥" },
    { value = "popup:toggle:Battery", label = "Bateria", icon = "󰁹" },
    { value = "popup:toggle:Clipboard", label = "Clipboard", icon = "󰅌" },
    { value = "popup:toggle:Network", label = "Rede", icon = "󰤨" },
    { value = "popup:toggle:Bluetooth", label = "Bluetooth", icon = "󰂯" },
    { value = "popup:toggle:ControlCenter", label = "Central de Controle", icon = "󱗼" },
    { value = "popup:toggle:SystemMonitor", label = "Monitor do Sistema", icon = "󰍛" },
    { value = "popup:toggle:USB", label = "Dispositivos USB", icon = "󱊞" },
    { value = "popup:toggle:Expose", label = "Exposé (Janelas)", icon = "󱂬" },
    { value = "popup:toggle:WorkspaceSwitcher", label = "Alternador de Workspaces", icon = "󰖲" },
    { value = "popup:toggle:Scratchpad", label = "Scratchpad", icon = "󰖯" },
    { value = "popup:toggle:DesktopCanvas", label = "Área de Trabalho", icon = "󰹑" },
    { value = "popup:toggle:ScreenDraw", label = "Anotações / Desenho", icon = "󰏤" },
    { value = "media:play_pause", label = "Play/Pausa", icon = "󰐎" },
    { value = "audio:toggle_mute", label = "Mudo", icon = "󰝟" },
    { value = "notification:toggle_dnd", label = "Não perturbe", icon = "󰂛" },
    { value = "weather:refresh", label = "Atualizar clima", icon = "󰖐" },
    { value = "screenshot:area", label = "Captura", icon = "󰹑" },
    { value = "idle:toggle", label = "Cafeína", icon = "󰅶" },
    { value = "cmd:xdg-open ~", label = "Arquivos", icon = "󰉋" },
    { value = "custom", label = "Comando", icon = "󰆍" },
} :: { ActionDef }

function Actions.get(value: string): ActionDef?
    for _, a in ipairs(Actions.list) do
        if a.value == value then
            return a
        end
    end
    return nil
end

-- Ação efetiva de um gatilho: nil = manter o padrão do widget; false = desligar o gatilho
function Actions.resolve(widget_id: string, trigger: string): any
    local prefix = "bar." .. widget_id .. ".actions." .. trigger
    local choice = Store.get(prefix, "default")
    if type(choice) ~= "string" or choice == "" or choice == "default" then
        return nil
    end
    if choice == "none" then
        return false
    end
    if choice == "custom" then
        local cmd = tostring(Store.get(prefix .. "_command", ""))
        return if cmd ~= "" then "cmd:" .. cmd else nil
    end
    return choice
end

return Actions
