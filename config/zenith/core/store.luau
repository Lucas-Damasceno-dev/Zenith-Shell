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

function Store.default_of(key: string): any
    local s = storage()
    if s and type(s.get_default) == "function" then
        local ok, res = pcall(s.get_default, key)
        if ok then
            return res
        end
    end
    return nil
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

-- ── Histórico (desfazer/refazer) ──────────────────────────────────────────────────────────────
-- Toda mudança de configuração (não ui.*, ephemeral:*, temp:* nem busca) vira uma entrada com o
-- valor anterior. Mudanças da mesma chave em ≤ 1 s se fundem (arrastar um slider = 1 passo).
-- Store.batch agrupa várias chaves num passo só (aplicar formato, restaurar página, perfil).
type Change = { key: string, prev: any }
type Entry = { label: string?, changes: { Change }, t: number }

local MAX_HISTORY = 50
local undo_stack: { Entry } = {}
local redo_stack: { Entry } = {}
local batch_entry: Entry? = nil
local replaying = false

local POMODORO_RUNTIME_KEYS: { [string]: boolean } = {
    ["services.pomodoro.running"] = true,
    ["services.pomodoro.is_break"] = true,
    ["services.pomodoro.remaining"] = true,
    ["services.pomodoro.duration"] = true,
    ["services.pomodoro.session"] = true,
    ["services.pomodoro.started_at"] = true,
    ["services.pomodoro.target_end_at"] = true,
}

local function recordable(key: string): boolean
    return not (string.sub(key, 1, 3) == "ui." or string.sub(key, 1, 10) == "ephemeral:" or string.sub(key, 1, 5) == "temp:"
        or key == "search_query" or key == "selected_index" or POMODORO_RUNTIME_KEYS[key] == true)
end

local function same(a: any, b: any): boolean
    if type(a) ~= "table" or type(b) ~= "table" then
        return a == b
    end
    for k, v in pairs(a) do
        if not same(v, b[k]) then
            return false
        end
    end
    for k in pairs(b) do
        if a[k] == nil then
            return false
        end
    end
    return true
end

local function record(key: string, prev: any)
    if replaying or not recordable(key) then
        return
    end
    local entry = batch_entry
    if entry then
        for _, c in ipairs(entry.changes) do
            if c.key == key then
                return -- a 1ª mudança da chave no lote guarda o valor original
            end
        end
        table.insert(entry.changes, { key = key, prev = prev })
        return
    end
    local now = os.time()
    local last = undo_stack[#undo_stack]
    if last and last.label == nil and #last.changes == 1 and last.changes[1].key == key and now - last.t <= 1 then
        last.t = now
    else
        table.insert(undo_stack, { changes = { { key = key, prev = prev } }, t = now })
        if #undo_stack > MAX_HISTORY then
            table.remove(undo_stack, 1)
        end
    end
    table.clear(redo_stack)
end

function Store.set(key: string, val: any)
    if recordable(key) and not replaying then
        local prev = Store.get(key, nil)
        if same(prev, val) then
            return
        end
        record(key, prev)
    end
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

-- Desfaz os overrides de runtime de `key` (folha ou prefixo: "bar.battery"): volta ao config.json
function Store.reset(key: string)
    if recordable(key) and not replaying then
        -- Guarda cada folha alterada sob o prefixo (desfazer devolve os valores)
        local leaves: { Change } = {}
        for path, v in pairs(Store.overrides()) do
            if path == key or string.sub(path, 1, #key + 1) == key .. "." then
                table.insert(leaves, { key = path, prev = v })
            end
        end
        if #leaves > 0 then
            if batch_entry then
                for _, c in ipairs(leaves) do
                    record(c.key, c.prev)
                end
            else
                Store.batch("Restaurar " .. key, function()
                    for _, c in ipairs(leaves) do
                        record(c.key, c.prev)
                    end
                end)
            end
        end
    end
    local s = storage()
    if s and type(s.remove) == "function" then
        pcall(s.remove, key)
    else
        for k in pairs(table.clone(fallback)) do
            if k == key or string.sub(k, 1, #key + 1) == key .. "." then
                fallback[k] = nil
            end
        end
    end
    notify(key)
end

-- Overrides de runtime achatados em caminhos pontuados ("bar.battery.low_threshold" = 30), sem `ui`
function Store.overrides(): { [string]: any }
    local s = storage()
    local tree: any = nil
    if s and type(s.overrides) == "function" then
        local ok, res = pcall(s.overrides)
        tree = if ok then res else nil
    end
    local flat: { [string]: any } = {}
    local function walk(node: any, prefix: string)
        for k, v in pairs(node) do
            local path = if prefix == "" then tostring(k) else prefix .. "." .. tostring(k)
            -- Tabela com chaves string = objeto aninhado; arrays (dock.pinned) contam como folha
            if type(v) == "table" and next(v) ~= nil and v[1] == nil then
                walk(v, path)
            else
                flat[path] = v
            end
        end
    end
    if type(tree) == "table" then
        walk(tree, "")
    end
    return flat
end

-- Promove os overrides para o config.json (zenith settings sync) e avisa os ouvintes das seções
-- Retorna (true) ou (false, erro) quando o engine falha ao gravar o config.json
function Store.sync_to_config(): (boolean, string?)
    local sections: { [string]: boolean } = {}
    for path in pairs(Store.overrides()) do
        sections[string.match(path, "^[^%.]+") or path] = true
    end
    local s = storage()
    if s and type(s.sync_to_config) == "function" then
        local ok, err = pcall(s.sync_to_config)
        if not ok then
            return false, tostring(err)
        end
    end
    for section in pairs(sections) do
        notify(section)
    end
    return true, nil
end

-- Agrupa as mudanças feitas por `fn` num único passo de desfazer, com rótulo
function Store.batch(label: string, fn: () -> ())
    if batch_entry then
        fn()
        return
    end
    local entry: Entry = { label = label, changes = {}, t = os.time() }
    batch_entry = entry
    local ok, err = pcall(fn :: any)
    batch_entry = nil
    if #entry.changes > 0 then
        table.insert(undo_stack, entry)
        if #undo_stack > MAX_HISTORY then
            table.remove(undo_stack, 1)
        end
        table.clear(redo_stack)
    end
    if not ok then
        error(err)
    end
end

-- Reaplica os valores de `entry` e devolve a entrada inversa (para a outra pilha)
local function replay(entry: Entry): Entry
    local inverse: Entry = { label = entry.label, changes = {}, t = os.time() }
    replaying = true
    for i = #entry.changes, 1, -1 do
        local c = entry.changes[i]
        table.insert(inverse.changes, 1, { key = c.key, prev = Store.get(c.key, nil) })
        if c.prev == nil then
            Store.reset(c.key)
        else
            Store.set(c.key, c.prev)
        end
    end
    replaying = false
    return inverse
end

function Store.undo(): boolean
    local entry = table.remove(undo_stack)
    if not entry then
        return false
    end
    table.insert(redo_stack, replay(entry))
    return true
end

function Store.redo(): boolean
    local entry = table.remove(redo_stack)
    if not entry then
        return false
    end
    table.insert(undo_stack, replay(entry))
    return true
end

-- Último passo desfazível: { label = rótulo do lote (ou nil), keys = chaves alteradas } ou nil
function Store.last_change(): { label: string?, keys: { string } }?
    local entry = undo_stack[#undo_stack]
    if not entry then
        return nil
    end
    local keys = {}
    for _, c in ipairs(entry.changes) do
        table.insert(keys, c.key)
    end
    return { label = entry.label, keys = keys }
end

function Store.can_redo(): boolean
    return #redo_stack > 0
end

-- ── Perfis (conjuntos nomeados de overrides em $XDG_STATE_HOME/zenith/profiles) ─────────────
function Store.profiles(): { string }
    local s = storage()
    if s and type(s.list_profiles) == "function" then
        local ok, list = pcall(s.list_profiles)
        if ok and type(list) == "table" then
            return list
        end
    end
    return {}
end

function Store.list_profiles(): { string }
    return Store.profiles()
end

function Store.save_profile(name: string): (boolean, string?)
    local s = storage()
    if not (s and type(s.save_profile) == "function") then
        return false, "engine sem perfis"
    end
    local ok, saved, err = pcall(s.save_profile, name)
    return ok and saved == true, if ok then err else tostring(saved)
end

-- Aplica um perfil como um passo desfazível e avisa todas as seções afetadas
function Store.load_profile(name: string): (boolean, string?)
    local s = storage()
    if not (s and type(s.load_profile) == "function") then
        return false, "engine sem perfis"
    end
    local before = Store.overrides()
    local ok, loaded, err = pcall(s.load_profile, name)
    if not (ok and loaded == true) then
        return false, if ok then err else tostring(loaded)
    end
    local after = Store.overrides()
    local sections: { [string]: boolean } = {}
    local entry: Entry = { label = "Perfil " .. name, changes = {}, t = os.time() }
    local seen: { [string]: boolean } = {}
    for path, v in pairs(before) do
        seen[path] = true
        if not same(v, after[path]) then
            table.insert(entry.changes, { key = path, prev = v })
        end
        sections[string.match(path, "^[^%.]+") or path] = true
    end
    for path in pairs(after) do
        if not seen[path] then
            table.insert(entry.changes, { key = path, prev = nil })
        end
        sections[string.match(path, "^[^%.]+") or path] = true
    end
    if #entry.changes > 0 then
        table.insert(undo_stack, entry)
        table.clear(redo_stack)
    end
    for section in pairs(sections) do
        notify(section)
    end
    return true, nil
end

function Store.delete_profile(name: string): boolean
    local s = storage()
    if s and type(s.delete_profile) == "function" then
        local ok, found = pcall(s.delete_profile, name)
        return ok and found == true
    end
    return false
end

-- Quantos overrides existem sob algum dos prefixos (0 = página igual ao config.json)
function Store.modified_count(prefixes: { string }, flat: { [string]: any }?): number
    local o = flat or Store.overrides()
    local n = 0
    for path in pairs(o) do
        for _, p in ipairs(prefixes) do
            if path == p or string.sub(path, 1, #p + 1) == p .. "." then
                n += 1
                break
            end
        end
    end
    return n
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
