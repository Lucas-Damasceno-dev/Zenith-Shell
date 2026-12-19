--!strict
-- Zenith Desktop Shell — Widget de Disco (statvfs)
-- Uso do ponto de montagem configurado; alerta acima do limiar.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")

local function round(val: number): number
    return math.floor(val + 0.5)
end

local function Disk(props: any?)
    if Store.get("bar.disk.enabled", true) == false then
        return Common.hidden("zenith_disk_widget")
    end
    local compact = Common.style(props)
    local mount = tostring(Store.get("bar.disk.mount", "/"))
    local threshold = math.max(50, math.min(99, tonumber(Store.get("bar.disk.alert_threshold", 90)) or 90))
    local display = Store.get("bar.disk.display", "percent")
    local snap = Common.service("Disk", mount) or {}
    local percent = math.floor(tonumber(snap.percent) or 0)
    local alert = percent >= threshold
    local total_gb = tonumber(snap.total_gb) or 0
    local free_gb = tonumber(snap.free_gb) or 0
    local used_gb = if snap.used_gb ~= nil then (tonumber(snap.used_gb) or 0) else math.max(0, total_gb - free_gb)

    local text: string
    if display == "free" then
        text = string.format("%d G livres", round(free_gb))
    elseif display == "used" then
        text = string.format("%d G", round(used_gb))
    else
        text = string.format("%d%%", percent)
    end

    local home = if type(Zenith.env) == "function" then Zenith.env("HOME") else nil
    local on_click = "cmd:xdg-open ~"
    if home and home ~= "" then
        on_click = "open:" .. home
    end

    return Common.frame("zenith_disk_widget", props, {
        tooltip = string.format("Disco %s: %d%% usado\n%.1f GB usados • %.1f GB livres (total: %.1f GB)\nClique: Abrir gerenciador de arquivos", mount, percent, used_gb, free_gb, total_gb),
        on_click = on_click,
        children = {
            Icons.node("disk", Common.svg_icon_size(compact), if alert then Theme.error else Common.icon_color(), "disk_widget_icon"),
            Zenith.Text({ id = "disk_widget_text", text = text, width_template = if display == "free" then "000 G livres" elseif display == "used" then "000 G" else "100%", font_family = Theme.mono, font_size = Common.text_size(compact), font_weight = "bold", color = if alert then Theme.error else Theme.text }),
        },
    })
end

return Disk
