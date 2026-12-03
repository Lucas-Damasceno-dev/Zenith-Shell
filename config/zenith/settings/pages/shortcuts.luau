--!strict
-- Zenith Desktop Shell — Configurações: Atalhos de Teclado
-- Referência somente leitura dos atalhos da shell e de cada overlay.

local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")

type Shortcut = {
    key: string,
    desc: string,
}

type ShortcutGroup = {
    title: string,
    desc: string,
    items: { Shortcut },
}

local MODIFIERS: { { key: string, name: string, desc: string } } = {
    { key = "SUPER", name = "Super / Mod4", desc = "Janelas e Launcher" },
    { key = "ALT", name = "Alt", desc = "Categorias e modos (Alt+1..6)" },
    { key = "CTRL", name = "Control", desc = "Busca e desfazer" },
    { key = "SHIFT", name = "Shift", desc = "Direção inversa" },
    { key = "ESC", name = "Escape", desc = "Cancelar ou fechar" },
    { key = "ENTER", name = "Enter", desc = "Confirmar ou executar" },
}

local GROUPS: { ShortcutGroup } = {
    {
        title = "Geral dos overlays",
        desc = "",
        items = {
            { key = "Tab / Shift+Tab", desc = "Percorre controles" },
            { key = "Enter / Espaço", desc = "Ativa foco" },
            { key = "Setas (↑ / ↓ / ← / →)", desc = "Navega ou ajusta" },
            { key = "Esc", desc = "Fecha overlay" },
        },
    },
    {
        title = "Configurações",
        desc = "",
        items = {
            { key = "Ctrl+F", desc = "Buscar" },
            { key = "Ctrl+Z", desc = "Desfazer" },
            { key = "Ctrl+Shift+Z / Ctrl+Y", desc = "Refazer" },
            { key = "Ctrl+Up / PageUp", desc = "Categoria anterior" },
            { key = "Ctrl+Down / PageDown", desc = "Próxima categoria" },
            { key = "Esc", desc = "Fechar" },
        },
    },
    {
        title = "Launcher",
        desc = "",
        items = {
            { key = "Alt+1..6", desc = "Ir para categoria" },
            { key = "Tab / Shift+Tab", desc = "Alternar categorias" },
            { key = "Up / Down", desc = "Navegar lista" },
            { key = "Enter", desc = "Executar" },
            { key = "Esc", desc = "Limpa busca ou fecha" },
        },
    },
    {
        title = "Áudio",
        desc = "",
        items = {
            { key = "m", desc = "Alterna mudo" },
            { key = "+ / =", desc = "Volume +5%" },
            { key = "-", desc = "Volume -5%" },
            { key = "Esc", desc = "Fechar" },
        },
    },
    {
        title = "Calendário",
        desc = "",
        items = {
            { key = "Left / PageUp", desc = "Mês anterior" },
            { key = "Right / PageDown", desc = "Próximo mês" },
            { key = "t", desc = "Hoje" },
            { key = "Esc", desc = "Fechar" },
        },
    },
    {
        title = "Mídia",
        desc = "",
        items = {
            { key = "Espaço / p", desc = "Tocar / pausar" },
            { key = "Left", desc = "Faixa anterior" },
            { key = "Right", desc = "Próxima faixa" },
            { key = "Esc", desc = "Fechar" },
        },
    },
    {
        title = "Clipboard",
        desc = "",
        items = {
            { key = "Ctrl+F", desc = "Buscar" },
            { key = "Enter", desc = "Copiar selecionado" },
            { key = "Esc", desc = "Limpa busca ou fecha" },
        },
    },
    {
        title = "Rede",
        desc = "",
        items = {
            { key = "r", desc = "Buscar redes Wi-Fi" },
            { key = "Esc", desc = "Cancelar ou fechar" },
        },
    },
    {
        title = "Bluetooth",
        desc = "",
        items = {
            { key = "r", desc = "Buscar dispositivos" },
            { key = "Esc", desc = "Fechar" },
        },
    },
    {
        title = "Energia",
        desc = "",
        items = {
            { key = "Esc", desc = "Cancelar ou fechar" },
        },
    },
    {
        title = "Notificações",
        desc = "",
        items = {
            { key = "Esc", desc = "Cancelar ou fechar" },
        },
    },
    {
        title = "Exposé (Janelas)",
        desc = "",
        items = {
            { key = "Ctrl+F", desc = "Buscar janelas" },
            { key = "Esc", desc = "Limpa busca ou fecha" },
        },
    },
    {
        title = "Scratchpad",
        desc = "",
        items = {
            { key = "Esc", desc = "Fechar" },
        },
    },
    {
        title = "Central de Controle",
        desc = "",
        items = {
            { key = "Esc", desc = "Fechar" },
        },
    },
    {
        title = "Dispositivos USB",
        desc = "",
        items = {
            { key = "Esc", desc = "Fechar" },
        },
    },
    {
        title = "Monitor do Sistema",
        desc = "",
        items = {
            { key = "Esc", desc = "Fechar" },
        },
    },
    {
        title = "Anotações na Tela (Screen Draw)",
        desc = "Marcações e desenho livre com gromit-mpx.",
        items = {
            { key = "Esc", desc = "Fecha a barra de ferramentas de anotação" },
        },
    },
}

local function render_shortcut_row(item: Shortcut, group_idx: number, item_idx: number): any
    return Zenith.Box({
        id = "shortcut_row_" .. tostring(group_idx) .. "_" .. tostring(item_idx),
        direction = "row",
        align_items = "center",
        gap = Theme.space.md,
        width = "100%",
        padding = { vertical = Theme.space.xxs },
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "center",
                background = Theme.surface_container_high,
                border_radius = Theme.radius.sm,
                border_width = 1,
                border_color = Theme.border,
                padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
                children = {
                    Zenith.Text({
                        text = item.key,
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        color = Theme.text,
                        truncate = true,
                    }),
                },
            }),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                flex_grow = 1,
                flex_basis = 0,
                children = {
                    Zenith.Text({
                        text = item.desc,
                        font_size = Theme.font.body,
                        color = Theme.text,
                        wrap = true,
                    }),
                },
            }),
        },
    })
end

local function ShortcutsPage(): any
    local sections: { any } = {}

    -- Seção de Mapa Geral & Ação Rápida
    table.insert(sections, C.section("Mapa de Atalhos", "", {
        C.row({
            C.button("btn_shortcuts_open_cheatsheet", "󰌌", "Abrir CheatSheet", function()
                Zenith.action("popup:toggle:CheatSheet")
            end),
        }),
    }))

    -- Legenda Visual de Modificadores
    local modifier_boxes: { any } = {}
    for _, mod in ipairs(MODIFIERS) do
        table.insert(modifier_boxes, Zenith.Box({
            direction = "row",
            align_items = "center",
            gap = Theme.space.sm,
            flex_grow = 1,
            flex_basis = 0,
            min_width = 0,
            padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
            background = Theme.surface_container_low,
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.md,
            children = {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    padding = { horizontal = Theme.space.xs, vertical = Theme.space.xxs },
                    background = Theme.surface_container_high,
                    border_width = 1,
                    border_color = Theme.border,
                    border_radius = Theme.radius.sm,
                    children = {
                        Zenith.Text({ text = mod.key, font_size = Theme.font.caption, font_weight = "bold", color = Theme.primary, truncate = true }),
                    },
                }),
                Zenith.Box({
                    direction = "column",
                    flex_grow = 1,
                    flex_basis = 0,
                    min_width = 0,
                    children = {
                        Zenith.Text({ text = mod.name, font_size = Theme.font.caption, font_weight = "bold", color = Theme.text, truncate = true }),
                        Zenith.Text({ text = mod.desc, font_size = Theme.font.caption, color = Theme.text_muted, truncate = true }),
                    },
                }),
            },
        }))
    end

    table.insert(sections, C.section("Modificadores", "", {
        Zenith.Box({
            direction = "column",
            gap = Theme.space.xs,
            width = "100%",
            children = {
                Zenith.Box({ direction = "row", gap = Theme.space.xs, width = "100%", children = { modifier_boxes[1], modifier_boxes[2] } }),
                Zenith.Box({ direction = "row", gap = Theme.space.xs, width = "100%", children = { modifier_boxes[3], modifier_boxes[4] } }),
                Zenith.Box({ direction = "row", gap = Theme.space.xs, width = "100%", children = { modifier_boxes[5], modifier_boxes[6] } }),
            },
        }),
    }))

    for g_idx, group in ipairs(GROUPS) do
        local rows: { any } = {}
        for i_idx, item in ipairs(group.items) do
            table.insert(rows, render_shortcut_row(item, g_idx, i_idx))
        end
        table.insert(sections, C.section(group.title, group.desc, rows))
    end

    return C.page(
        "settings_page_shortcuts",
        "Atalhos",
        "",
        sections
    )
end

return ShortcutsPage
