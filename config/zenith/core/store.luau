--!strict
-- Zenith Desktop Shell — Lightweight Reactive Store with Nested Dot-Path Support

local Store = {}
local memory_cache: { [string]: any } = {}
local listeners: { [string]: { (any) -> () } } = {}

local function traverse_get(tbl: any, path: string): any
    if type(tbl) ~= "table" then
        return nil
    end
    local current = tbl
    for part in string.gmatch(path, "[^%.]+") do
        if type(current) == "table" and current[part] ~= nil then
            current = current[part]
        else
            return nil
        end
    end
    return current
end

local function set_nested(tbl: any, path: string, val: any)
    if type(tbl) ~= "table" then
        return
    end
    local parts = {}
    for part in string.gmatch(path, "[^%.]+") do
        table.insert(parts, part)
    end
    if #parts == 0 then
        return
    end

    local current = tbl
    for i = 1, #parts - 1 do
        local p = parts[i]
        if type(current[p]) ~= "table" then
            current[p] = {}
        end
        current = current[p]
    end
    current[parts[#parts]] = val
end

function Store.get(key: string, default_val: any): any
    if key == "search_query" and type((Zenith :: any).get_search_query) == "function" then
        return (Zenith :: any).get_search_query()
    end
    if key == "selected_index" and type((Zenith :: any).get_selected_index) == "function" then
        return (Zenith :: any).get_selected_index()
    end

    if memory_cache[key] ~= nil then
        return memory_cache[key]
    end

    -- Check parent prefixes in memory_cache first (if a parent table was updated in memory)
    if string.find(key, "%.") then
        local parts = {}
        for part in string.gmatch(key, "[^%.]+") do
            table.insert(parts, part)
        end
        local prefix = ""
        for i = 1, #parts - 1 do
            prefix = if i == 1 then parts[1] else prefix .. "." .. parts[i]
            if memory_cache[prefix] ~= nil then
                local remaining_path = table.concat(parts, ".", i + 1)
                local nested_val = traverse_get(memory_cache[prefix], remaining_path)
                if nested_val ~= nil then
                    memory_cache[key] = nested_val
                    return nested_val
                end
            end
        end
    end

    -- Direct storage query
    local ok, res = pcall(function()
        local storage = (Zenith :: any).Storage
        if storage and type(storage.get) == "function" then
            return storage.get(key, nil)
        end
        return nil
    end)

    if ok and res ~= nil then
        memory_cache[key] = res
        return res
    end

    -- Nested dotted traversal fallback
    if string.find(key, "%.") then
        local root_key = string.match(key, "^([^%.]+)")
        if root_key then
            local root_val = Store.get(root_key, nil)
            if root_val ~= nil then
                local nested_path = string.sub(key, #root_key + 2)
                local nested_val = traverse_get(root_val, nested_path)
                if nested_val ~= nil then
                    memory_cache[key] = nested_val
                    return nested_val
                end
            end
        end
    end

    return default_val
end

function Store.set(key: string, val: any)
    if key == "search_query" and type((Zenith :: any).set_search_query) == "function" then
        pcall(function() (Zenith :: any).set_search_query(val) end)
    end
    if key == "selected_index" and type((Zenith :: any).set_selected_index) == "function" then
        pcall(function() (Zenith :: any).set_selected_index(val) end)
    end

    memory_cache[key] = val

    -- Invalidate child cached keys if setting a parent table
    if type(val) == "table" then
        local prefix = key .. "."
        for k in pairs(memory_cache) do
            if string.sub(k, 1, #prefix) == prefix then
                memory_cache[k] = nil
            end
        end
    end

    -- Keep nested root object in sync
    if string.find(key, "%.") then
        local root_key = string.match(key, "^([^%.]+)")
        if root_key then
            local root_val = memory_cache[root_key]
            if type(root_val) == "table" then
                local sub_path = string.sub(key, #root_key + 2)
                set_nested(root_val, sub_path, val)
            end
        end
    end

    pcall(function()
        local storage = (Zenith :: any).Storage
        if storage and type(storage.set) == "function" then
            storage.set(key, val)
        end
    end)

    local cbs = listeners[key]
    if cbs then
        for _, cb in ipairs(cbs) do
            pcall(cb, val)
        end
    end

    -- Notify root listeners if a child key changed
    if string.find(key, "%.") then
        local root_key = string.match(key, "^([^%.]+)")
        if root_key and listeners[root_key] then
            for _, cb in ipairs(listeners[root_key]) do
                pcall(cb, memory_cache[root_key])
            end
        end
    end
end

function Store.subscribe(key: string, callback: (any) -> ())
    if not listeners[key] then
        listeners[key] = {}
    end
    table.insert(listeners[key], callback)
end

-- Global hook invoked by Rust LuauRuntime::notify_storage_change
_G.__zenith_on_storage_change = function(key: string, val: any)
    memory_cache[key] = val
    if type(val) == "table" then
        local prefix = key .. "."
        for k in pairs(memory_cache) do
            if string.sub(k, 1, #prefix) == prefix then
                memory_cache[k] = nil
            end
        end
    end
    local cbs = listeners[key]
    if cbs then
        for _, cb in ipairs(cbs) do
            pcall(cb, val)
        end
    end
    if string.find(key, "%.") then
        local root_key = string.match(key, "^([^%.]+)")
        if root_key and listeners[root_key] then
            for _, cb in ipairs(listeners[root_key]) do
                pcall(cb, memory_cache[root_key])
            end
        end
    end
end

return Store
