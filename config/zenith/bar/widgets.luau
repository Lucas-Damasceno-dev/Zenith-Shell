--!strict
-- Zenith Desktop Shell — Registro de Widgets da Barra
-- Fonte única de verdade: id, rótulo, ícone, alocação padrão (seção × vaga) e módulo de cada widget.
-- Consumido por bar/init (montagem nos clusters) e settings/pages/bar (cards de alocação).
-- Contrato de chaves no Store: bar.<id>.enabled | bar.<id>.position | bar.<id>.slot | bar.<id>.order
-- (ordem dentro da vaga; empate = ordem do registro). Página de opções: `page` ou settings/pages/<id>;
-- widget sem página própria ganha a página genérica (settings/components C.auto_page).
-- Widgets personalizados (comando externo) são instâncias dinâmicas: bar.custom_widgets = { "custom_1", ... }
-- e cada uma usa bar/custom com as chaves bar.custom_<n>.{label,icon,command,interval_s,...}.

local Store = Zenith.import("core/store")

export type WidgetDef = {
    id: string,
    label: string,
    icon: string,
    default_position: string,
    default_slot: number,
    module: string,
    -- Serviços de que o render depende: com deps, o widget só é reavaliado quando o resultado
    -- deles, o Store (versão) ou a saída mudam. Sem deps: sempre reavaliado.
    deps: { string }?,
    -- Módulo da página de opções (padrão: settings/pages/<id>; inexistente = página genérica)
    page: string?,
    -- Palavras extras para a busca das Configurações
    keywords: string?,
    -- Instância de widget personalizado (criada pelo menu; pode ser removida)
    custom: boolean?,
}

local Registry = {}

-- Ordem = ordem de montagem quando dois widgets dividem a mesma vaga
Registry.list = {
    { id = "workspaces", label = "Workspaces", icon = "󰕰", default_position = "left", default_slot = 1, module = "bar/workspaces", deps = { "Workspaces" }, keywords = "área de trabalho desktop espaços hyprland" },
    { id = "window", label = "Janela Ativa", icon = "󰖯", default_position = "left", default_slot = 2, module = "bar/window", deps = { "ActiveWindow" }, keywords = "janela título app ativo foco" },
    { id = "clock", label = "Hora e Data", icon = "󰅐", default_position = "center", default_slot = 1, module = "bar/clock", deps = { "time", "date" }, keywords = "hora data relógio calendário tempo" },
    { id = "telemetry", label = "Telemetria", icon = "󰍛", default_position = "right", default_slot = 1, module = "bar/telemetry", deps = { "cpu", "memory" }, keywords = "cpu memória ram uso hardware btop carga" },
    { id = "volume", label = "Volume", icon = "󰕾", default_position = "right", default_slot = 2, module = "bar/volume", deps = { "Audio" }, keywords = "som áudio pipewire fone alto-falante mixer" },
    { id = "network", label = "Rede", icon = "󰤨", default_position = "right", default_slot = 3, module = "bar/network", deps = { "Network" }, keywords = "wifi rede ethernet internet ip conexão" },
    { id = "battery", label = "Bateria", icon = "󰁹", default_position = "right", default_slot = 3, module = "bar/battery", deps = { "Battery" }, keywords = "bateria notebook carga energia carregador" },
    { id = "media", label = "Mídia", icon = "󰝚", default_position = "center", default_slot = 3, module = "bar/media", deps = { "Media" }, keywords = "música player spotify tocar pausar faixa artista" },
    { id = "tray", label = "Bandeja", icon = "󱊔", default_position = "right", default_slot = 1, module = "bar/tray", deps = { "Tray" }, keywords = "bandeja ícones status dock snixembed" },
    { id = "bluetooth", label = "Bluetooth", icon = "󰂯", default_position = "right", default_slot = 2, module = "bar/bluetooth", deps = { "Bluetooth" }, keywords = "bluetooth fone parear conectar sem fio" },
    { id = "brightness", label = "Brilho", icon = "󰃠", default_position = "right", default_slot = 2, module = "bar/brightness", deps = { "Brightness" }, keywords = "brilho tela luz backlight monitor" },
    { id = "keyboard", label = "Teclado", icon = "󰌌", default_position = "right", default_slot = 3, module = "bar/keyboard", deps = { "KeyboardLayout" }, keywords = "teclado layout abnt2 us xkb idioma" },
    { id = "notifications", label = "Notificações", icon = "󰂚", default_position = "right", default_slot = 3, module = "bar/notifications", deps = { "NotificationHistory", "IsDND" }, keywords = "notificações avisos mensagens alertas dnd" },
    { id = "power", label = "Energia", icon = "󰐥", default_position = "right", default_slot = 3, module = "bar/power", deps = { "PowerProfile" }, keywords = "energia desligar reiniciar suspender bloquear perfil" },
    { id = "weather", label = "Clima", icon = "󰖐", default_position = "center", default_slot = 3, module = "bar/weather", deps = { "Weather" }, keywords = "clima tempo temperatura previsão wttr chuva" },
    { id = "clipboard", label = "Clipboard", icon = "󰅌", default_position = "right", default_slot = 1, module = "bar/clipboard", deps = { "ClipboardHistory" }, keywords = "área de transferência clipboard histórico cópia colar" },
    { id = "recorder", label = "Gravação", icon = "󰑊", default_position = "right", default_slot = 1, module = "bar/recorder", deps = { "IsRecording" }, keywords = "gravação gravar tela vídeo captura wf-recorder" },
    { id = "caffeine", label = "Cafeína", icon = "󰅶", default_position = "right", default_slot = 1, module = "bar/caffeine", deps = {}, keywords = "cafeína ociosidade suspensão tela ligada swayidle" },
    { id = "disk", label = "Disco", icon = "󰋊", default_position = "right", default_slot = 1, module = "bar/disk", deps = { "Disk" }, keywords = "disco armazenamento hd ssd espaço partição" },
    { id = "control_center", label = "Central de Controle", icon = "󰕮", default_position = "right", default_slot = 3, module = "bar/control_center", deps = {}, keywords = "central controle atalhos painel quick toggles switches" },
    { id = "usb", label = "Dispositivos USB", icon = "󱊞", default_position = "right", default_slot = 1, module = "bar/usb", deps = { "Usb" }, keywords = "usb pendrive armazenamento disco removível mídias udisks" },
} :: { WidgetDef }

local components: { [string]: any } = {}

local CUSTOM_MODULE = "bar/custom"

-- Ids das instâncias personalizadas (só ids válidos "custom_<n>")
function Registry.custom_ids(): { string }
    local raw = Store.get("bar.custom_widgets", nil)
    local out = {}
    if type(raw) == "table" then
        for _, id in ipairs(raw) do
            if type(id) == "string" and string.match(id, "^custom_%d+$") then
                table.insert(out, id)
            end
        end
    end
    return out
end

-- Registro completo: fixos + personalizados (rótulo/ícone vêm do Store)
function Registry.all(): { WidgetDef }
    local ids = Registry.custom_ids()
    if #ids == 0 then
        return Registry.list
    end
    local out = table.clone(Registry.list)
    for _, id in ipairs(ids) do
        table.insert(out, {
            id = id,
            label = tostring(Store.get("bar." .. id .. ".label", "Personalizado")),
            icon = tostring(Store.get("bar." .. id .. ".icon", "󰘦")),
            default_position = "right",
            default_slot = 1,
            module = CUSTOM_MODULE,
            page = "settings/pages/custom",
            keywords = "personalizado comando script " .. tostring(Store.get("bar." .. id .. ".command", "")),
            custom = true,
        } :: WidgetDef)
    end
    return out
end

-- Cria uma instância personalizada habilitada (vaga direita 1) e devolve o id
function Registry.add_custom(): string
    local ids = Registry.custom_ids()
    local n = 0
    for _, id in ipairs(ids) do
        n = math.max(n, tonumber(string.match(id, "%d+")) or 0)
    end
    local id = "custom_" .. tostring(n + 1)
    local list = table.clone(ids)
    table.insert(list, id)
    Store.batch("Novo widget personalizado", function()
        Store.set("bar." .. id, {
            enabled = true,
            position = "right",
            slot = 1,
            label = "Personalizado " .. tostring(n + 1),
            icon = "󰘦",
            command = "date +%H:%M",
            interval_s = 30,
            max_chars = 24,
            show_label = false,
        })
        Store.set("bar.custom_widgets", list)
    end)
    return id
end

-- Remove a instância (e as opções dela)
function Registry.remove_custom(id: string)
    local list = {}
    for _, other in ipairs(Registry.custom_ids()) do
        if other ~= id then
            table.insert(list, other)
        end
    end
    Store.batch("Remover widget personalizado", function()
        Store.set("bar.custom_widgets", list)
        Store.reset("bar." .. id)
    end)
end

-- Registro ordenado por bar.<id>.order (padrão 0) e, no empate, pela ordem de declaração.
-- Memoizado pela versão do Store: a barra chama render_at 9× por avaliação
local ordered_cache: { version: number, list: { WidgetDef } }? = nil

function Registry.ordered(): { WidgetDef }
    local v = Store.version()
    if ordered_cache and ordered_cache.version == v then
        return ordered_cache.list
    end
    local list = table.clone(Registry.all())
    local keys: { [string]: number } = {}
    for i, def in ipairs(list) do
        keys[def.id] = (tonumber(Store.get("bar." .. def.id .. ".order", 0)) or 0) * 1000 + i
    end
    table.sort(list, function(a, b) return keys[a.id] < keys[b.id] end)
    ordered_cache = { version = v, list = list }
    return list
end

function Registry.get(id: string): WidgetDef?
    for _, def in ipairs(Registry.all()) do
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

-- Widgets alocados em (seção, vaga), na ordem de montagem (habilitados ou não)
function Registry.slot_members(position: string, slot: number): { WidgetDef }
    local out = {}
    for _, def in ipairs(Registry.ordered()) do
        local _, pos, s = Registry.placement(def)
        if pos == position and s == slot then
            table.insert(out, def)
        end
    end
    return out
end

-- Move o widget `delta` posições dentro da vaga dele e renumera a vaga (1..n) para não acumular deriva
function Registry.move(id: string, delta: number)
    local def = Registry.get(id)
    if not def then
        return
    end
    local _, pos, slot = Registry.placement(def)
    local members = Registry.slot_members(pos, slot)
    local from = 0
    for i, m in ipairs(members) do
        if m.id == id then
            from = i
        end
    end
    local to = math.max(1, math.min(#members, from + delta))
    if from == 0 or to == from then
        return
    end
    local moved = table.remove(members, from) :: WidgetDef
    table.insert(members, to, moved)
    Store.batch("Reordenar widgets", function()
        for i, m in ipairs(members) do
            Store.set("bar." .. m.id .. ".order", i)
        end
    end)
end

-- Soltura no quadro da aba Clusters: leva `id` para (seção, vaga), antes de `before` (ou no fim),
-- habilitando-o; renumera a vaga de destino. Um único passo de desfazer.
function Registry.place(id: string, position: string, slot: number, before: string?)
    if not Registry.get(id) or (position ~= "left" and position ~= "center" and position ~= "right") then
        return
    end
    slot = math.max(1, math.min(3, math.floor(slot)))
    Store.batch("Mover widget", function()
        Store.set("bar." .. id .. ".enabled", true)
        Store.set("bar." .. id .. ".position", position)
        Store.set("bar." .. id .. ".slot", slot)
        local members = {}
        for _, m in ipairs(Registry.slot_members(position, slot)) do
            if m.id ~= id then
                table.insert(members, m.id)
            end
        end
        local at = #members + 1
        for i, m in ipairs(members) do
            if m == before then
                at = i
            end
        end
        table.insert(members, at, id)
        for i, m in ipairs(members) do
            Store.set("bar." .. m .. ".order", i)
        end
    end)
end

local function component(def: WidgetDef): any
    if components[def.module] == nil then
        local ok, mod = pcall(Zenith.import, def.module)
        components[def.module] = if ok and type(mod) == "function" then mod else false
    end
    return components[def.module]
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
    for _, def in ipairs(Registry.ordered()) do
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
                    -- 2º argumento: id da instância (bar/custom serve várias)
                    local ok, node = pcall(render, props, def.id)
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
