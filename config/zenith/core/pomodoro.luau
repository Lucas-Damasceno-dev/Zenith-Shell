--!strict
-- Zenith Desktop Shell — Motor de Tempo Pomodoro (Epoch / os.time)
-- Mantém contagem regressiva real baseada em timestamp epoch salvo no Store
-- (`services.pomodoro.target_end_at` / `services.pomodoro.started_at`), sem loops extras.

local Store = Zenith.import("core/store")

local Pomodoro = {}

export type PomodoroState = {
    running: boolean,
    is_break: boolean,
    remaining: number,
    duration: number,
    session: number,
}

function Pomodoro.default_duration(is_break: boolean): number
    if is_break then
        local brk = tonumber(Store.get("services.pomodoro.break_duration_min", 5)) or 5
        return math.max(60, math.floor(brk) * 60)
    end
    local wrk = tonumber(Store.get("services.pomodoro.work_duration_min", 25)) or 25
    return math.max(60, math.floor(wrk) * 60)
end

local function notify_completed(was_break: boolean)
    local spawn = (Zenith :: any).spawn
    if type(spawn) ~= "function" then
        return
    end
    local title = if was_break then "Pomodoro: Pausa concluída" else "Pomodoro: Foco concluído"
    local body = if was_break
        then "Intervalo encerrado. Hora de retomar o foco!"
        else "Sessão de foco concluída. Hora de descansar!"
    pcall(spawn, "notify-send", { "-a", "Zenith Pomodoro", title, body }, 3000)
end

function Pomodoro.tick(is_preview: boolean?): PomodoroState
    local running = Store.get("services.pomodoro.running", false) == true
    local is_break = Store.get("services.pomodoro.is_break", false) == true
    local def_dur = Pomodoro.default_duration(is_break)
    local duration = tonumber(Store.get("services.pomodoro.duration", def_dur)) or def_dur
    if duration <= 0 then
        duration = def_dur
    end
    local remaining = tonumber(Store.get("services.pomodoro.remaining", def_dur)) or def_dur
    local session = tonumber(Store.get("services.pomodoro.session", 1)) or 1

    if is_preview == true then
        return {
            running = running,
            is_break = is_break,
            remaining = remaining,
            duration = duration,
            session = session,
        }
    end

    local now = os.time()
    local target_end_at = tonumber(Store.get("services.pomodoro.target_end_at", 0)) or 0

    if running then
        if target_end_at <= 0 then
            if remaining <= 0 then
                remaining = def_dur
                duration = def_dur
                Store.set("services.pomodoro.duration", duration)
            end
            target_end_at = now + remaining
            Store.set("services.pomodoro.started_at", now)
            Store.set("services.pomodoro.target_end_at", target_end_at)
        end

        local new_rem = math.max(0, target_end_at - now)
        if new_rem ~= remaining then
            remaining = new_rem
            Store.set("services.pomodoro.remaining", remaining)
        end

        if remaining <= 0 then
            running = false
            Store.set("services.pomodoro.running", false)
            Store.set("services.pomodoro.target_end_at", 0)
            Store.set("services.pomodoro.started_at", 0)
            Store.set("services.pomodoro.remaining", 0)
            notify_completed(is_break)
        end
    else
        if target_end_at > 0 then
            Store.set("services.pomodoro.target_end_at", 0)
            Store.set("services.pomodoro.started_at", 0)
        end
    end

    return {
        running = running,
        is_break = is_break,
        remaining = remaining,
        duration = duration,
        session = session,
    }
end

function Pomodoro.toggle()
    local now = os.time()
    local running = Store.get("services.pomodoro.running", false) == true
    local is_break = Store.get("services.pomodoro.is_break", false) == true
    local def_dur = Pomodoro.default_duration(is_break)

    if running then
        local target_end_at = tonumber(Store.get("services.pomodoro.target_end_at", 0)) or 0
        local rem = if target_end_at > 0
            then math.max(0, target_end_at - now)
            else (tonumber(Store.get("services.pomodoro.remaining", def_dur)) or def_dur)
        Store.set("services.pomodoro.running", false)
        Store.set("services.pomodoro.target_end_at", 0)
        Store.set("services.pomodoro.started_at", 0)
        Store.set("services.pomodoro.remaining", rem)
    else
        local rem = tonumber(Store.get("services.pomodoro.remaining", 0)) or 0
        if rem <= 0 then
            rem = def_dur
            Store.set("services.pomodoro.duration", def_dur)
        end
        Store.set("services.pomodoro.remaining", rem)
        Store.set("services.pomodoro.started_at", now)
        Store.set("services.pomodoro.target_end_at", now + rem)
        Store.set("services.pomodoro.running", true)
    end
end

function Pomodoro.set_mode(is_break: boolean, secs: number)
    local clean_secs = math.max(1, math.floor(secs))
    Store.set("services.pomodoro.running", false)
    Store.set("services.pomodoro.target_end_at", 0)
    Store.set("services.pomodoro.started_at", 0)
    Store.set("services.pomodoro.is_break", is_break)
    Store.set("services.pomodoro.duration", clean_secs)
    Store.set("services.pomodoro.remaining", clean_secs)
end

function Pomodoro.reset(keep_mode: boolean?)
    local is_break = if keep_mode then (Store.get("services.pomodoro.is_break", false) == true) else false
    Pomodoro.set_mode(is_break, Pomodoro.default_duration(is_break))
end

return Pomodoro
