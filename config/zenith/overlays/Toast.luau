--!strict
-- Zenith Desktop Shell — Toast de notificação
-- Aberto pelo daemon quando chega uma notificação (notifications.daemon) e nada mais está aberto.
-- Não pega teclado nem fecha por troca de foco; some sozinho (auto_close_ms). Nova notificação
-- reabre o mesmo toast: conteúdo atualizado e prazo renovado.
-- Clique: central de notificações • clique direito: dispensar.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local function Toast()
    local active = Common.service("Notifications")
    local n = if type(active) == "table" then active[1] else nil
    local urgent = n ~= nil and (tonumber(n.urgency) or 1) >= 2
    local extra = if type(active) == "table" and #active > 1 then string.format(" • +%d", #active - 1) else ""

    local body: { any } = {}
    if n then
        local text = tostring(n.body or "")
        table.insert(body, Zenith.Box({
            id = "toast_card",
            direction = "row",
            align_items = "center",
            gap = 12,
            width = "100%",
            flex_grow = 1,
            cursor = "pointer",
            on_click = "popup:toggle:Notifications",
            on_right_click = "popup:close",
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    width = 34,
                    height = 34,
                    flex_shrink = 0,
                    background = if urgent then Theme.alpha(Theme.error, 0.18) else Theme.primary_container,
                    border_radius = Theme.radius.md,
                    children = {
                        Zenith.Text({ text = if urgent then "󰀦" else "󰂚", font_size = 17, color = if urgent then Theme.error else Theme.primary }),
                    },
                }),
                Zenith.Box({
                    direction = "column",
                    gap = 2,
                    flex_grow = 1,
                    children = {
                        Zenith.Text({
                            text = Strings.truncate(tostring(n.app_name or "App"), 30) .. extra,
                            font_size = Theme.font.caption,
                            font_weight = "bold",
                            color = if urgent then Theme.error else Theme.primary,
                        }),
                        Zenith.Text({ id = "toast_summary", text = Strings.truncate(tostring(n.summary or ""), 38), font_size = Theme.font.body, font_weight = "bold", color = Theme.text }),
                        if text ~= "" then Zenith.Text({ text = Strings.truncate((string.gsub(text, "%s+", " ")), 48), font_size = Theme.font.caption, color = Theme.text_muted })
                        else Zenith.Box({ width = 0, height = 0 }),
                    },
                }),
            },
        }))
    else
        table.insert(body, Overlay.empty("󰂜", "Nenhuma notificação ativa"))
    end

    return Overlay.window({
        side = "right",
        width = 360,
        height = 82,
        keyboard = "none",
        auto_close_ms = if urgent then 10000 else 6000,
    }, body)
end

return Toast()
