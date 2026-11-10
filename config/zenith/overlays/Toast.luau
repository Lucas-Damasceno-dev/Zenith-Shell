--!strict
-- Zenith Desktop Shell — Toast de notificação
-- Aberto pelo daemon quando chega uma notificação (notifications.daemon) e nada mais está aberto.
-- Não pega teclado nem fecha por troca de foco; some sozinho (auto_close_ms). Nova notificação
-- reabre o mesmo toast: conteúdo atualizado e prazo renovado.
-- Clique: invocar app da notificação • clique direito: dispensar.
-- Prazo, lado da tela e corpo da mensagem: notifications.toast_* (Configurações › Overlays).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Common = Zenith.import("bar/common")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14)
local PAD_Y = 28 -- padding vertical do Overlay.window (14 topo + 14 base)
local ICON_BOX_H = 34 -- altura do badge de ícone
local APP_NAME_H = 14 -- altura do rótulo do app (Theme.font.caption)
local SUMMARY_H = 16 -- altura do sumário (Theme.font.body)
local BODY_TEXT_H = 14 -- altura do corpo de texto (Theme.font.caption)
local TEXT_GAP = 2 -- gap entre linhas na coluna de texto
local EMPTY_H = 46 -- altura de Overlay.empty

-- Prévia nas Configurações: notificação de amostra (o histórico real pode estar vazio)
local SAMPLE = {
    { id = 0, app_name = "Zenith", summary = "Prévia da notificação", body = "Assim as notificações aparecem na tela.", urgency = 1 },
}

local function Toast()
    local active = if Overlay.is_preview() then SAMPLE else Common.service("Notifications")
    local n = if type(active) == "table" then active[1] else nil
    local urgent = n ~= nil and (tonumber(n.urgency) or 1) >= 2
    local extra = if type(active) == "table" and #active > 1 then string.format(" • +%d", #active - 1) else ""

    local body: { any } = {}
    local win_height = 0
    if n then
        local id = tonumber(n.id)
        local text = if Store.get("notifications.toast_show_body", true) ~= false then tostring(n.body or "") else ""
        local has_body = text ~= ""
        local text_col_h = APP_NAME_H + SUMMARY_H + (if has_body then (BODY_TEXT_H + TEXT_GAP) else 0) + TEXT_GAP
        local card_content_h = math.max(ICON_BOX_H, text_col_h)
        win_height = PAD_Y + card_content_h + 4
        table.insert(body, Zenith.Box({
            id = "toast_card",
            direction = "row",
            align_items = "center",
            gap = 12,
            width = "100%",
            flex_grow = 1,
            cursor = "pointer",
            on_click = if Overlay.is_preview() or not id then nil else "notification:invoke:" .. tostring(id),
            on_right_click = if Overlay.is_preview() then nil else "popup:close",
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
                        Zenith.Text({ text = if urgent then "󰀦" else "󰂚", font_size = Theme.font.headline, color = if urgent then Theme.error else Theme.primary }),
                    },
                }),
                Zenith.Box({
                    direction = "column",
                    gap = 2,
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    children = {
                        Zenith.Text({
                            text = tostring(n.app_name or "App") .. extra,
                            font_size = Theme.font.caption,
                            font_weight = "bold",
                            color = if urgent then Theme.error else Theme.primary,
                            truncate = true,
                        }),
                        Zenith.Text({ id = "toast_summary", text = tostring(n.summary or ""), font_size = Theme.font.body, font_weight = "bold", color = Theme.text, truncate = true }),
                        if text ~= "" then Zenith.Text({ text = (string.gsub(text, "%s+", " ")), font_size = Theme.font.caption, color = Theme.text_muted, truncate = true })
                        else Zenith.Box({ width = 0, height = 0 }),
                    },
                }),
            },
        }))
    else
        table.insert(body, Overlay.empty("󰂜", "Nenhuma notificação ativa"))
        win_height = PAD_Y + EMPTY_H
    end

    local side = Store.get("notifications.toast_side", "right")
    local normal_ms = math.max(1000, tonumber(Store.get("notifications.toast_timeout_ms", 6000)) or 6000)
    local urgent_ms = math.max(normal_ms, tonumber(Store.get("notifications.toast_urgent_timeout_ms", 10000)) or 10000)
    return Overlay.window({
        side = if side == "left" or side == "right" then side else nil,
        width = 360,
        height = win_height,
        keyboard = "none",
        auto_close_ms = if urgent then urgent_ms else normal_ms,
    }, body)
end

Overlay.register("Toast", Toast)
return Toast()
