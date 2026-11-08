--!strict
-- Zenith Desktop Shell — Widget de Disco (statvfs)
-- Uso do ponto de montagem configurado; alerta acima do limiar.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local function Disk(props: any?)
    if Store.get("bar.disk.enabled", true) == false then
        return Common.hidden("zenith_disk_widget")
    end
    local compact = Common.style(props)
    local mount = tostring(Store.get("bar.disk.mount", "/"))
    local threshold = math.max(50, math.min(99, tonumber(Store.get("bar.disk.alert_threshold", 90)) or 90))
    local snap = Common.service("Disk", mount) or {}
    local percent = math.floor(tonumber(snap.percent) or 0)
    local alert = percent >= threshold
    return Common.frame("zenith_disk_widget", props, {
        tooltip = string.format("Disco %s: %d%% usado\n%.1f GB livres de %.1f GB\nClique: Abrir gerenciador de arquivos", mount, percent, tonumber(snap.free_gb) or 0, tonumber(snap.total_gb) or 0),
        on_click = "cmd:xdg-open ~",
        children = {
            Zenith.Text({ id = "disk_widget_icon", text = "󰋊", font_size = Common.icon_size(compact), color = if alert then Theme.error else Theme.primary }),
            Zenith.Text({ id = "disk_widget_text", text = string.format("%d%%", percent), font_size = Common.text_size(compact), font_weight = "bold", color = if alert then Theme.error else Theme.text }),
        },
    })
end

return Disk
