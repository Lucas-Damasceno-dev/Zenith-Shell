--!strict
-- Zenith Desktop Shell — Configurações: Bolhas & OSD
-- OSD de volume/brilho, Toasts de notificação, HUD de gravação e Tela de Bloqueio.

local C = Zenith.import("settings/components")

local function secs(ms: number): string
    local v = ms / 1000
    return if v == math.floor(v) then string.format("%d s", v) else string.format("%.1f s", v)
end

local SIDES = {
    { value = "left", label = "Esquerda" },
    { value = "center", label = "Centro" },
    { value = "right", label = "Direita" },
}

local function BubblesPage()
    return C.page("settings_page_bubbles", "Bolhas & OSD", "OSD, toasts, gravação e tela de bloqueio.", {
        C.section("OSD", "", {
            C.overlay_preview("preview_overlay_osd", "OSD"),
            C.row({ C.slider("slider_osd_timeout", "overlays.osd.timeout_ms", 1500, 500, 5000, 250, "󱎫", "Duração", secs) }),
            C.chips("chip_osd_side_", "overlays.osd.side", "center", SIDES),
            C.row({
                C.toggle("toggle_osd_brightness", "overlays.osd.show_brightness", true, "󰃠", "Mostrar brilho", nil),
            }),
        }),
        C.section("Toasts", "", {
            C.row({
                C.toggle("toggle_toasts_enabled", "notifications.toasts", true, "󰂚", "Mostrar toasts", nil),
                C.toggle("toggle_toast_body", "notifications.toast_show_body", true, "󰦨", "Corpo da mensagem", nil),
            }),
            C.overlay_preview("preview_overlay_toast", "Toast"),
            C.row({
                C.slider("slider_toast_timeout", "notifications.toast_timeout_ms", 6000, 2000, 30000, 500, "󱎫", "Normal", secs),
                C.slider("slider_toast_urgent_timeout", "notifications.toast_urgent_timeout_ms", 10000, 5000, 60000, 1000, "󰀦", "Urgente", secs),
            }),
            C.chips("chip_toast_side_", "notifications.toast_side", "right", SIDES),
        }),
        C.section("Gravador de Tela (RecordingHud)", "", {
            C.overlay_preview("preview_overlay_recording_hud", "RecordingHud"),
            C.row({
                C.button("btn_open_recording_hud_ovl", "󰑋", "Abrir Gravador", function()
                    Zenith.action("popup:toggle:RecordingHud")
                end),
            }),
        }),
        C.section("Tela de Bloqueio (LockScreen)", "", {
            C.overlay_preview("preview_lockscreen", "LockScreen"),
            C.row({
                C.text_field("input_lock_user_label", "overlays.lock.user_label", "Sessão bloqueada", "", "Rótulo do usuário", "Sessão bloqueada"),
            }),
            C.row({
                C.toggle("toggle_lock_show_date", "overlays.lock.show_date", true, "󰃭", "Data na tela de bloqueio", nil),
                C.toggle("toggle_lock_show_hint", "overlays.lock.show_hint", true, "󰌌", "Dica de teclas", "Enter desbloqueia · Esc limpa"),
            }),
        }),
    })
end

return BubblesPage
