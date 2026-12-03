--!strict
-- Zenith Desktop Shell — Indicador de Estado do Sistema (Degraded / Diagnóstico)
-- Alerta visual quando há serviços degradados ou erros no ambiente (paridade Quickshell BarDegradedStatus).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local function maybe_check_failed_services()
    local now = os.time()
    local last_check = tonumber(Store.get("ephemeral:system.last_failed_check", 0)) or 0
    if now - last_check < 30 or Store.get("ephemeral:system.checking_failed", false) == true then
        return
    end

    local spawn = (Zenith :: any).spawn
    if type(spawn) ~= "function" then
        return
    end

    Store.set("ephemeral:system.checking_failed", true)
    local ok, promise = pcall(spawn, "systemctl", { "--user", "--failed", "--no-legend", "--no-pager" }, 3000)
    if not ok or type(promise) ~= "table" then
        Store.set("ephemeral:system.checking_failed", false)
        return
    end

    promise:andThen(function(res: any): any
        Store.set("ephemeral:system.last_failed_check", os.time())
        local out = tostring(res and res.stdout or "")
        local count = 0
        for line in string.gmatch(out, "[^\r\n]+") do
            if string.match(line, "%S") then
                count += 1
            end
        end
        Store.set("ephemeral:system.failed_units_count", count)
        Store.set("ephemeral:system.checking_failed", false)
        return nil
    end, function(_): any
        Store.set("ephemeral:system.checking_failed", false)
        return nil
    end)
end

local function Degraded(props: any?)
    if Store.get("bar.degraded.enabled", true) == false then
        return Common.hidden("zenith_degraded_widget")
    end

    maybe_check_failed_services()

    local compact = Common.style(props)
    local failed_count = tonumber(Store.get("ephemeral:system.failed_units_count", 0)) or 0
    local log_issues = tonumber(Store.get("ephemeral:errorlog.issue_count", 0)) or 0
    local total_issues = math.max(failed_count, log_issues)

    local is_degraded = total_issues > 0 or Store.get("system.degraded", false) == true
    local always_show = Store.get("bar.degraded.always_show", false) == true

    if not is_degraded and not always_show then
        return Common.hidden("zenith_degraded_widget")
    end

    local children: { any } = {
        Zenith.Text({
            id = "degraded_widget_icon",
            text = "󰀦",
            font_size = Common.icon_size(compact),
            color = if is_degraded then Theme.warning else Theme.text_muted,
        }),
    }

    if is_degraded and total_issues > 0 then
        table.insert(children, Zenith.Text({
            id = "degraded_widget_count",
            text = tostring(total_issues),
            width_template = "00",
            font_family = Theme.mono,
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = Theme.warning,
            truncate = true,
        }))
    end

    local tooltip = if is_degraded
        then string.format("Aviso: %d ocorrências ou serviços degradados no sistema\n• Clique: Log de Erros\n• Botão Direito: Monitor do Sistema", total_issues)
        else "Sistema íntegro\n• Clique: Log de Erros\n• Botão Direito: Monitor do Sistema"

    return Common.frame("zenith_degraded_widget", props, {
        children = children,
        tooltip = tooltip,
        on_click = "popup:toggle:ErrorLog",
        on_right_click = "popup:toggle:SystemMonitor",
    })
end

return Degraded
