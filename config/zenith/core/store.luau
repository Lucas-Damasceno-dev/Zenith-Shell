--!strict
-- Zenith Desktop Shell — Store reativo sobre Zenith.Storage (caminhos pontuados: "bar.geometry.height")
-- O StorageEngine (Rust) é a fonte única: mantém objetos ancestrais e folhas coerentes, então o Store
-- não mantém cache próprio (cache duplicado era fonte de valores velhos após set de objetos/reset).

local Store = {}

type Listener = (any) -> ()

local listeners: { [string]: { Listener } } = {}
-- Contador de mudanças (qualquer chave): invalida caches de render (bar/widgets) sem comparar valores
local version = 0
-- Fallback só quando o engine não expõe Zenith.Storage (ex.: scripts avaliados fora do daemon)
local fallback: { [string]: any } = {}

local function storage(): any
    local s = (Zenith :: any).Storage
    if s and type(s.get) == "function" then
        return s
    end
    return nil
end

function Store.get(key: string, default_val: any): any
    if key == "search_query" and type((Zenith :: any).get_search_query) == "function" then
        return (Zenith :: any).get_search_query()
    end
    if key == "selected_index" and type((Zenith :: any).get_selected_index) == "function" then
        return (Zenith :: any).get_selected_index()
    end

    local s = storage()
    local val = nil
    if s then
        local ok, res = pcall(s.get, key, nil)
        if ok then
            val = res
        end
    else
        val = fallback[key]
    end
    if val == nil then
        return default_val
    end
    return val
end

local function is_related(listener_key: string, changed_key: string): boolean
    if listener_key == changed_key then
        return true
    end
    -- Ancestral ouvindo ("bar" para "bar.clock.slot") ou descendente ouvindo ("bar.clock.slot" para "bar.clock")
    return string.sub(changed_key, 1, #listener_key + 1) == listener_key .. "."
        or string.sub(listener_key, 1, #changed_key + 1) == changed_key .. "."
end

-- Versão do Store: muda a cada set (Luau ou engine). Caches de render a usam como parte da chave.
function Store.version(): number
    return version
end

local function notify(changed_key: string)
    version += 1
    for listener_key, cbs in pairs(listeners) do
        if is_related(listener_key, changed_key) then
            local current = Store.get(listener_key, nil)
            -- Cópia: um callback pode cancelar a própria inscrição durante a iteração
            for _, cb in ipairs(table.clone(cbs)) do
                pcall(cb, current)
            end
        end
    end
end

function Store.set(key: string, val: any)
    if key == "search_query" and type((Zenith :: any).set_search_query) == "function" then
        pcall((Zenith :: any).set_search_query, val)
    end
    if key == "selected_index" and type((Zenith :: any).set_selected_index) == "function" then
        pcall((Zenith :: any).set_selected_index, val)
    end

    local s = storage()
    if s and type(s.set) == "function" then
        pcall(s.set, key, val)
    else
        fallback[key] = val
    end
    notify(key)
end

-- Inscreve `callback(valor_atual)` em mudanças da chave, de seus ancestrais ou descendentes.
-- Retorna a função de cancelamento (widgets re-renderizados devem cancelar a inscrição anterior).
function Store.subscribe(key: string, callback: Listener): () -> ()
    local cbs = listeners[key]
    if not cbs then
        cbs = {}
        listeners[key] = cbs
    end
    table.insert(cbs, callback)
    return function()
        local current = listeners[key]
        if not current then
            return
        end
        local idx = table.find(current, callback)
        if idx then
            table.remove(current, idx)
        end
        if #current == 0 then
            listeners[key] = nil
        end
    end
end

-- Hook chamado pelo Rust (LuauRuntime::notify_storage_change) após mudanças vindas de IPC/actions
_G.__zenith_on_storage_change = function(key: string, _val: any)
    notify(key)
end

return Store
