--!strict
-- Zenith Desktop Shell — Inibidor de Ociosidade ("cafeína", zwp_idle_inhibit_manager_v1)
-- Clique liga/desliga a inibição manual: a tela não apaga nem bloqueia por inatividade.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local REASON = "caffeine"

local function Caffeine(props: any?)
    if Store.get("bar.caffeine.enabled", true) == false then
        return Common.hidden("zenith_caffeine_widget")
    end
    local compact = Common.style(props)
    local show_label = Store.get("bar.caffeine.show_label", false) == true
    local reasons = Store.get("ephemeral:idle_inhibitors", {})
    local active = false
    if type(reasons) == "table" then
        active = table.find(reasons, REASON) ~= nil
    end

    local children: { any } = {
        Zenith.Text({ id = "caffeine_widget_icon", text = if active then "󰅶" else "󰾪", font_size = Common.icon_size(compact), color = if active then Theme.primary else Theme.text_muted }),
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
        tooltip = if active then "Inibição de ociosidade ativa • clique para desligar" else "Clique para impedir a tela de apagar/bloquear",
        on_click = "idle:toggle_inhibit:" .. REASON,
        children = children,
    })
end

return Caffeine
