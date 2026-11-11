--!strict
-- Zenith Desktop Shell — Overlay ScreenDraw (Anotações na Tela)
-- Barra de ferramentas de anotação e marcação livre na tela sobre Wayland via gromit-mpx.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")

-- Constantes de layout derivadas de core/overlay.luau (padding = 14, gap = 10)
local PAD_Y = 28   -- padding vertical do Overlay.window (14 topo + 14 base)
local GAP = 10     -- gap entre filhos diretos do cartão de Overlay.window
local TITLE_H = 30 -- altura do cabeçalho Overlay.title
local BTN_H = 34   -- altura da linha de botões da barra de ferramentas (Overlay.button)
local HINT_H = 28  -- altura do rodapé informativo com atalhos

Keys.on("screendraw", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

local function ScreenDrawOverlay()
    local is_preview = Overlay.is_preview()
    local draw_cmd = tostring(Store.get("overlays.screen_draw.command", "gromit-mpx"))

    local toolbar = Zenith.Box({
        direction = "row",
        gap = 8,
        width = "100%",
        children = {
            Overlay.button(
                "draw_toggle",
                "",
                "Pincel",
                if is_preview then nil else "cmd:" .. draw_cmd .. " --toggle",
                { grow = true }
            ),
            Overlay.button(
                "draw_clear",
                "",
                "Limpar",
                if is_preview then nil else "cmd:" .. draw_cmd .. " --clear",
                { grow = true }
            ),
            Overlay.button(
                "draw_undo",
                "",
                "Desfazer",
                if is_preview then nil else "cmd:" .. draw_cmd .. " --undo",
                { grow = true }
            ),
            Overlay.button(
                "draw_vis",
                "",
                "Visibilidade",
                if is_preview then nil else "cmd:" .. draw_cmd .. " --visibility",
                { grow = true }
            ),
        },
    })

    local hint_box = Zenith.Box({
        direction = "row",
        align_items = "center",
        justify_content = "space_between",
        width = "100%",
        height = HINT_H,
        padding = { horizontal = 12, vertical = 4 },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = Theme.border,
        border_radius = Theme.radius.md,
        children = {
            Zenith.Text({
                text = draw_cmd,
                font_size = Theme.font.caption,
                font_weight = "bold",
                color = Theme.text,
            }),
            Zenith.Text({
                text = "Esc fecha barra",
                font_size = Theme.font.caption,
                color = Theme.text_muted,
            }),
        },
    })

    local body: { any } = {
        Overlay.title("", "Anotações na Tela", "Ferramentas de desenho"),
        toolbar,
        hint_box,
    }

    local win_height = PAD_Y + TITLE_H + BTN_H + HINT_H + 2 * GAP

    return Overlay.window({
        side = "center",
        width = 440,
        height = win_height,
    }, body)
end

Overlay.register("ScreenDraw", ScreenDrawOverlay)
return ScreenDrawOverlay()
