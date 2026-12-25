--!strict
-- Zenith Desktop Shell — Inibidor de Ociosidade ("cafeína", zwp_idle_inhibit_manager_v1)
-- Clique liga/desliga a inibição manual: a tela não apaga nem bloqueia por inatividade.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")

local REASON = "caffeine"

local function resolve_icon(active: boolean, style: string): string
    if style == "eye" then
        return if active then "󰈈" else "󰈉"
    elseif style == "moon" then
        return if active then "󰖨" else "󰖔"
    end
    return if active then "󰅶" else "󰾪"
end

local function turn_off_caffeine()
    -- Drenado diretamente pelo event loop após timers/promessas (poll_async_tasks) sem auto-fork IPC
    if type((Zenith :: any).action) == "function" then
        pcall((Zenith :: any).action, "idle:uninhibit:" .. REASON)
    else
        pcall(Zenith.spawn, "zenith", { "action", "idle:uninhibit:" .. REASON }, 3000)
    end
end

local function notify_expired()
    if Store.get("bar.caffeine.notify", false) ~= true then
        return
    end
    pcall(Zenith.spawn, "notify-send", { "Cafeína", "Tempo limite atingido: a tela volta a apagar/bloquear por inatividade." }, 3000)
end

local function Caffeine(props: any?)
    if Store.get("bar.caffeine.enabled", true) == false then
        return Common.hidden("zenith_caffeine_widget")
    end
    local compact = Common.style(props)
    local show_label = Store.get("bar.caffeine.show_label", false) == true
    local icon_style = Store.get("bar.caffeine.icon_style", "cup")
    local duration_min = tonumber(Store.get("bar.caffeine.duration_min", 0)) or 0
    local reasons = Store.get("ephemeral:idle_inhibitors", {})
    local active = false
    if type(reasons) == "table" then
        active = table.find(reasons, REASON) ~= nil
    end

    local until_time = tonumber(Store.get("ephemeral:caffeine.until", 0)) or 0
    local last_duration = tonumber(Store.get("ephemeral:caffeine.last_duration_min", 0)) or 0

    if active then
        local duration_changed = duration_min ~= last_duration
        if duration_min > 0 then
            if until_time <= 0 or duration_changed then
                local deadline = os.time() + math.floor(duration_min * 60)
                Store.set("ephemeral:caffeine.until", deadline)
                Store.set("ephemeral:caffeine.last_duration_min", duration_min)
                until_time = deadline

                local ms = math.floor(duration_min * 60 * 1000)
                if type((Zenith :: any).delay) == "function" then
                    local d = (Zenith :: any).delay(ms)
                    if d and type(d.andThen) == "function" then
                        d:andThen(function()
                            local cur_until = tonumber(Store.get("ephemeral:caffeine.until", 0)) or 0
                            if cur_until == deadline then
                                Store.set("ephemeral:caffeine.until", nil)
                                Store.set("ephemeral:caffeine.last_duration_min", nil)
                                turn_off_caffeine()
                                notify_expired()
                            end
                        end)
                    end
                end
            end
        elseif until_time > 0 then
            Store.set("ephemeral:caffeine.until", nil)
            Store.set("ephemeral:caffeine.last_duration_min", nil)
            until_time = 0
        end
    else
        if until_time > 0 or last_duration > 0 then
            Store.set("ephemeral:caffeine.until", nil)
            Store.set("ephemeral:caffeine.last_duration_min", nil)
            until_time = 0
        end
    end

    local tooltip: string
    if active then
        local remaining_msg = ""
        if until_time > 0 then
            local now = os.time()
            if until_time > now then
                local rem_min = math.max(1, math.ceil((until_time - now) / 60))
                remaining_msg = " (desliga em " .. tostring(rem_min) .. " min)"
            end
        end
        tooltip = "Inibição de ociosidade ativa" .. remaining_msg .. " • clique para desligar"
    else
        tooltip = "Clique para impedir a tela de apagar/bloquear"
    end

    local icon_glyph = resolve_icon(active, icon_style)
    local children: { any } = {
        Icons.resolve(icon_glyph, Common.svg_icon_size(compact), if active then Theme.primary else Theme.text_muted, "caffeine_widget_icon"),
    }
    if show_label then
        table.insert(children, Zenith.Text({
            id = "caffeine_widget_text",
            text = if active then "Ativo" else "Off",
            font_size = Common.text_size(compact),
            color = if active then Theme.text else Theme.text_muted,
        }))
    end

    return Common.frame("zenith_caffeine_widget", props, {
        active = active,
        tooltip = tooltip,
        on_click = "idle:toggle_inhibit:" .. REASON,
        children = children,
    })
end

return Caffeine
