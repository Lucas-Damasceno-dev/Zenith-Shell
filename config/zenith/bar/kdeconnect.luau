--!strict
-- Zenith Desktop Shell — Widget KDE Connect / Integração Mobile
-- Pílula de conectividade com smartphone, status de bateria e notificações (paridade Quickshell BarKdeConnect).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")

local function poll_interval_s(fail_count: number): number
    if fail_count <= 0 then
        return 20
    elseif fail_count == 1 then
        return 60
    elseif fail_count == 2 then
        return 180
    end
    return math.min(300, 60 * (3 ^ (fail_count - 1)))
end

local function bump_fail_count()
    local prev = math.max(0, math.floor(tonumber(Store.get("ephemeral:kdeconnect.fail_count", 0)) or 0))
    Store.set("ephemeral:kdeconnect.fail_count", math.min(5, prev + 1))
end

local function clear_device_state()
    Store.set("ephemeral:kdeconnect.connected", false)
    Store.set("ephemeral:kdeconnect.paired", false)
    Store.set("ephemeral:kdeconnect.battery", -1)
    Store.set("ephemeral:kdeconnect.charging", false)
end

local function maybe_sync_state()
    local now = os.time()
    local fail_count = math.max(0, math.floor(tonumber(Store.get("ephemeral:kdeconnect.fail_count", 0)) or 0))
    local min_interval = poll_interval_s(fail_count)
    local last_sync = tonumber(Store.get("ephemeral:kdeconnect.last_sync", 0)) or 0
    if now - last_sync < min_interval or Store.get("ephemeral:kdeconnect.syncing", false) == true then
        return
    end

    local spawn = (Zenith :: any).spawn
    if type(spawn) ~= "function" then
        return
    end

    Store.set("ephemeral:kdeconnect.syncing", true)
    Store.set("ephemeral:kdeconnect.last_sync", now)
    local ok, promise = pcall(spawn, "kdeconnect-cli", { "--list-devices" }, 3000)
    if not ok or type(promise) ~= "table" then
        bump_fail_count()
        clear_device_state()
        Store.set("ephemeral:kdeconnect.last_sync", os.time())
        Store.set("ephemeral:kdeconnect.syncing", false)
        return
    end

    promise:andThen(function(res: any): any
        Store.set("ephemeral:kdeconnect.last_sync", os.time())
        local exit_code = if type(res) == "table" then tonumber(res.code) else nil
        if type(res) == "table" and exit_code ~= nil and exit_code ~= 0 then
            bump_fail_count()
            clear_device_state()
            Store.set("ephemeral:kdeconnect.syncing", false)
            return nil
        end

        if exit_code == 0 or (exit_code == nil and type(res) == "table" and type(res.stdout) == "string") then
            Store.set("ephemeral:kdeconnect.fail_count", 0)
        end

        local out = tostring(res and res.stdout or "")
        local found_name: string? = nil
        local found_id: string? = nil
        local is_reach = false
        local is_paired = false

        for line in string.gmatch(out, "[^\r\n]+") do
            local name, id, flags = string.match(line, "^%-%s*(.-):%s*([%w%-_]+)%s*%((.-)%)")
            if name and id then
                found_name = name
                found_id = id
                local lflags = string.lower(flags or "")
                is_reach = string.find(lflags, "reach") ~= nil
                    or string.find(lflags, "acess") ~= nil
                    or string.find(lflags, "alcan") ~= nil
                is_paired = string.find(lflags, "pair") ~= nil
                    or string.find(lflags, "emparelh") ~= nil
                break
            end
        end

        if found_name and found_id then
            Store.set("ephemeral:kdeconnect.device_name", found_name)
            Store.set("ephemeral:kdeconnect.device_id", found_id)
            Store.set("ephemeral:kdeconnect.connected", is_reach)
            Store.set("ephemeral:kdeconnect.paired", is_paired)

            if is_reach then
                local b_ok, b_promise = pcall(spawn, "busctl", {
                    "--user",
                    "get-property",
                    "org.kde.kdeconnect",
                    "/modules/kdeconnect/devices/" .. found_id,
                    "org.kde.kdeconnect.device.battery",
                    "charge",
                    "isCharging",
                }, 3000)
                if b_ok and type(b_promise) == "table" then
                    b_promise:andThen(function(b_res: any): any
                        local b_out = tostring(b_res and b_res.stdout or "")
                        local charge = tonumber(string.match(b_out, "u%s+(%d+)")) or -1
                        local charging = string.find(string.lower(b_out), "true") ~= nil
                        Store.set("ephemeral:kdeconnect.battery", charge)
                        Store.set("ephemeral:kdeconnect.charging", charging)
                        Store.set("ephemeral:kdeconnect.syncing", false)
                        return nil
                    end, function(_): any
                        Store.set("ephemeral:kdeconnect.syncing", false)
                        return nil
                    end)
                    return nil
                end
            else
                Store.set("ephemeral:kdeconnect.battery", -1)
                Store.set("ephemeral:kdeconnect.charging", false)
            end
        else
            clear_device_state()
        end
        Store.set("ephemeral:kdeconnect.syncing", false)
        return nil
    end, function(_): any
        bump_fail_count()
        Store.set("ephemeral:kdeconnect.last_sync", os.time())
        Store.set("ephemeral:kdeconnect.syncing", false)
        return nil
    end)
end

local function KdeConnect(props: any?)
    if Store.get("bar.kdeconnect.enabled", true) == false then
        return Common.hidden("zenith_kdeconnect_widget")
    end

    maybe_sync_state()

    local compact = Common.style(props)
    local hide_when_disconnected = Store.get("bar.kdeconnect.hide_when_disconnected", true) ~= false

    local d_name = tostring(Store.get("ephemeral:kdeconnect.device_name", "") or "")
    -- ID vem da saída do kdeconnect-cli e entra numa ação cmd: (shell): só [A-Za-z0-9_]
    local dev_id = (string.gsub(tostring(Store.get("ephemeral:kdeconnect.device_id", "") or ""), "[^%w_]", ""))
    local is_connected = Store.get("ephemeral:kdeconnect.connected", false) == true
    local is_paired = Store.get("ephemeral:kdeconnect.paired", false) == true
    local battery = tonumber(Store.get("ephemeral:kdeconnect.battery", -1)) or -1
    local charging = Store.get("ephemeral:kdeconnect.charging", false) == true

    if not is_connected and hide_when_disconnected then
        return Common.hidden("zenith_kdeconnect_widget")
    end

    local name = if d_name ~= "" then d_name else "Smartphone"

    local children: { any } = {
        Icons.node("phone", Common.svg_icon_size(compact), if is_connected then Common.icon_color() else Theme.text_muted, "kdeconnect_widget_icon"),
    }

    if is_connected and battery >= 0 then
        table.insert(children, Zenith.Text({
            id = "kdeconnect_widget_battery",
            text = string.format("%d%%", battery),
            width_template = "100%",
            font_family = Theme.mono,
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = Theme.text,
            truncate = true,
        }))
    end

    local status_str = if is_connected then "Conectado" elseif is_paired then "Standby" else "Não pareado"
    local battery_str = if is_connected and battery >= 0
        then string.format(" (%d%%%s)", battery, if charging then " ⚡" else "")
        else ""

    local tooltip = string.format(
        "%s [%s]%s\n• Clique: Abrir controles\n• Botão Direito: Tocar celular (Ring)\n• Botão Meio: Enviar Ping",
        name,
        status_str,
        battery_str
    )

    local on_ring = function()
        local args = { "--ring" }
        if dev_id ~= "" then
            table.insert(args, "-d")
            table.insert(args, dev_id)
        end
        pcall((Zenith :: any).spawn, "kdeconnect-cli", args, 3000)
    end

    local ping_cmd = if dev_id ~= ""
        then "cmd:kdeconnect-cli --ping -d " .. dev_id
        else "cmd:kdeconnect-cli --ping"

    return Common.frame("zenith_kdeconnect_widget", props, {
        children = children,
        tooltip = tooltip,
        on_click = "popup:toggle:Phone",
        on_right_click = on_ring,
        on_middle_click = ping_cmd,
    })
end

return KdeConnect
