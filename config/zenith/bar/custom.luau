--!strict
-- Zenith Desktop Shell — Widget personalizado (saída de comando)
-- Uma instância por id em bar.custom_widgets ("custom_<n>"); opções em bar.custom_<n>.*:
--   command (sh -c), interval_s (≥ 1), icon, label, show_label, max_chars, show_icon
-- O comando roda em segundo plano (Zenith.spawn, sem bloquear a barra); a 1ª linha da saída fica em
-- ephemeral:custom.<id>.output. Clique (padrão): roda de novo agora. Ações via Common.frame.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local TIMEOUT_MS = 5000

local function state_key(id: string, field: string): string
    return "ephemeral:custom." .. id .. "." .. field
end

-- Dispara o comando se o intervalo venceu e nenhuma execução está em curso
local function maybe_run(id: string, command: string, interval: number)
    local now = os.time()
    local next_run = tonumber(Store.get(state_key(id, "next_run"), 0)) or 0
    if command == "" or now < next_run or Store.get(state_key(id, "running"), false) == true then
        return
    end
    local spawn = (Zenith :: any).spawn
    if type(spawn) ~= "function" then
        return
    end
    Store.set(state_key(id, "running"), true)
    Store.set(state_key(id, "next_run"), now + interval)
    local ok, promise = pcall(spawn, "sh", { "-c", command }, TIMEOUT_MS)
    if not ok or type(promise) ~= "table" then
        Store.set(state_key(id, "running"), false)
        Store.set(state_key(id, "output"), "erro")
        return
    end
    promise:andThen(function(res: any)
        local out = tostring(res and res.stdout or "")
        local line = string.match(out, "^[^\n]*") or ""
        line = string.gsub(line, "^%s+", "")
        line = string.gsub(line, "%s+$", "")
        if line == "" and res and tonumber(res.code) ~= 0 then
            line = "erro " .. tostring(res.code)
        end
        Store.set(state_key(id, "output"), line)
        Store.set(state_key(id, "updated"), os.date("%H:%M:%S"))
        Store.set(state_key(id, "running"), false)
    end, function(err: any)
        Store.set(state_key(id, "output"), "erro")
        Store.set(state_key(id, "error"), tostring(err))
        Store.set(state_key(id, "running"), false)
    end)
end

local function Custom(props: any?, id: string?)
    local wid = id or "custom_1"
    local prefix = "bar." .. wid
    if Store.get(prefix .. ".enabled", true) == false then
        return Common.hidden("zenith_" .. wid .. "_widget")
    end
    local compact = Common.style(props)
    local command = tostring(Store.get(prefix .. ".command", ""))
    local interval = math.max(1, math.floor(tonumber(Store.get(prefix .. ".interval_s", 30)) or 30))
    maybe_run(wid, command, interval)

    local output = tostring(Store.get(state_key(wid, "output"), if command == "" then "sem comando" else "…"))
    local max_chars = math.max(4, math.floor(tonumber(Store.get(prefix .. ".max_chars", 24)) or 24))
    local text = Strings.truncate(output, max_chars)
    if Store.get(prefix .. ".show_label", false) == true then
        text = tostring(Store.get(prefix .. ".label", "")) .. " " .. text
    end

    local children: { any } = {}
    if Store.get(prefix .. ".show_icon", true) ~= false then
        table.insert(children, Icons.resolve(tostring(Store.get(prefix .. ".icon", "󰘦")), Common.svg_icon_size(compact), Common.icon_color()))
    end
    table.insert(children, Zenith.Text({
        text = text,
        font_size = Common.text_size(compact),
        font_weight = "medium",
        color = Theme.text,
        truncate = true,
    }))

    local updated = Store.get(state_key(wid, "updated"), nil)
    return Common.frame("zenith_" .. wid .. "_widget", props, {
        tooltip = string.format("%s\n$ %s\nA cada %ds%s • clique: atualizar", tostring(Store.get(prefix .. ".label", "Personalizado")), command, interval,
            if updated then " • " .. tostring(updated) else ""),
        on_click = function()
            Store.set(state_key(wid, "next_run"), 0)
        end,
        children = children,
    })
end

return Custom
