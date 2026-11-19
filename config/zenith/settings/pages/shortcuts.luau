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
    { key = "SUPER", name = "Super / Mod4", desc = "Ações globais, alternador de janelas e abertura do Launcher" },
    { key = "ALT", name = "Alt", desc = "Alternância rápida de categorias (Alt+1..6) e modos do Launcher" },
    { key = "CTRL", name = "Control", desc = "Busca interna (Ctrl+F), desfazer (Ctrl+Z) e refazer (Ctrl+Shift+Z)" },
    { key = "SHIFT", name = "Shift", desc = "Inversão de direção na navegação e variantes de atalhos" },
    { key = "ESC", name = "Escape", desc = "Cancela ação pendente, limpa busca ou fecha o overlay ativo" },
    { key = "ENTER", name = "Enter", desc = "Confirma seleção, executa aplicativo ou copia item ativo" },
}

local GROUPS: { ShortcutGroup } = {
    {
        title = "Geral dos overlays",
        desc = "Navegação e controle comuns em todas as janelas e overlays.",
        items = {
            { key = "Tab / Shift+Tab", desc = "Percorre controles e campos na ordem do documento" },
            { key = "Enter / Espaço", desc = "Ativa o controle ou botão em foco" },
            { key = "Setas (↑ / ↓ / ← / →)", desc = "Navega em listas ou ajusta sliders" },
            { key = "Esc", desc = "Remove o foco do elemento ativo ou fecha o overlay" },
        },
    },
    {
        title = "Configurações",
        desc = "Navegação por abas, busca e histórico de alterações.",
        items = {
            { key = "Ctrl+F", desc = "Foca o campo de busca de configurações" },
            { key = "Ctrl+Z", desc = "Desfaz a última alteração de configuração" },
            { key = "Ctrl+Shift+Z / Ctrl+Y", desc = "Refaz a última alteração desfeita" },
            { key = "Ctrl+Up / PageUp", desc = "Navega para a categoria anterior na barra lateral" },
            { key = "Ctrl+Down / PageDown", desc = "Navega para a próxima categoria na barra lateral" },
            { key = "Esc", desc = "Fecha a janela de configurações" },
        },
    },
    {
        title = "Launcher",
        desc = "Busca de aplicativos, alternância de categorias e execução.",
        items = {
            { key = "Alt+1..6", desc = "Alterna diretamente para a categoria correspondente" },
            { key = "Tab / Shift+Tab", desc = "Navegação circular entre as categorias" },
            { key = "Up / Down", desc = "Navega entre os itens da lista de resultados" },
            { key = "Enter", desc = "Executa o aplicativo ou comando selecionado" },
            { key = "Esc", desc = "Limpa a busca ativa (1º toque) ou fecha o Launcher (2º toque)" },
        },
    },
    {
        title = "Áudio",
        desc = "Controle de volume e alternância de mudo.",
        items = {
            { key = "m", desc = "Alterna mudo da saída de áudio" },
            { key = "+ / =", desc = "Aumenta o volume em 5%" },
            { key = "-", desc = "Diminui o volume em 5%" },
            { key = "Esc", desc = "Fecha o controle de volume" },
        },
    },
    {
        title = "Calendário",
        desc = "Navegação entre meses e retorno à data atual.",
        items = {
            { key = "Left / PageUp", desc = "Navega para o mês anterior" },
            { key = "Right / PageDown", desc = "Navega para o próximo mês" },
            { key = "t", desc = "Retorna para o mês e dia de hoje" },
            { key = "Esc", desc = "Fecha o calendário" },
        },
    },
    {
        title = "Mídia",
        desc = "Controle de reprodução e faixas de música.",
        items = {
            { key = "Espaço / p", desc = "Alterna entre reprodução e pausa" },
            { key = "Left", desc = "Volta para a faixa anterior" },
            { key = "Right", desc = "Avança para a próxima faixa" },
            { key = "Esc", desc = "Fecha o reprodutor de mídia" },
        },
    },
    {
        title = "Clipboard",
        desc = "Busca e seleção no histórico da área de transferência.",
        items = {
            { key = "Ctrl+F", desc = "Foca o campo de busca no histórico" },
            { key = "Enter", desc = "Copia o item selecionado para a área de transferência" },
            { key = "Esc", desc = "Limpa a busca ativa ou fecha o histórico" },
        },
    },
    {
        title = "Rede",
        desc = "Varredura de redes Wi-Fi e cancelamento de senha.",
        items = {
            { key = "r", desc = "Re-escaneia redes Wi-Fi disponíveis" },
            { key = "Esc", desc = "Cancela inserção de senha ou fecha o menu de rede" },
        },
    },
    {
        title = "Bluetooth",
        desc = "Varredura e gerenciamento de dispositivos pareados.",
        items = {
            { key = "r", desc = "Inicia busca por dispositivos Bluetooth por perto" },
            { key = "Esc", desc = "Fecha o menu de Bluetooth" },
        },
    },
    {
        title = "Energia",
        desc = "Cancelamento de confirmação e fechamento do menu.",
        items = {
            { key = "Esc", desc = "Cancela ação de confirmação pendente ou fecha o menu" },
        },
    },
    {
        title = "Notificações",
        desc = "Cancelamento de limpeza e fechamento da central.",
        items = {
            { key = "Esc", desc = "Cancela confirmação de limpeza ou fecha o painel" },
        },
    },
    {
        title = "Exposé (Janelas)",
        desc = "Visão geral e alternância entre janelas abertas.",
        items = {
            { key = "Ctrl+F", desc = "Foca o campo de busca de janelas" },
            { key = "Esc", desc = "Limpa a busca ativa ou fecha o visualizador" },
        },
    },
    {
        title = "Scratchpad",
        desc = "Gerenciamento de janelas na área especial minimizada.",
        items = {
            { key = "Esc", desc = "Fecha a gaveta de scratchpad" },
        },
    },
    {
        title = "Central de Controle",
        desc = "Ajustes rápidos de conectividade, tema e sliders.",
        items = {
            { key = "Esc", desc = "Fecha a central de controle" },
        },
    },
    {
        title = "Dispositivos USB",
        desc = "Montagem, desmontagem e ejeção de mídias removíveis.",
        items = {
            { key = "Esc", desc = "Fecha o menu de dispositivos USB" },
        },
    },
    {
        title = "Monitor do Sistema",
        desc = "Visualização de telemetria de hardware e recursos.",
        items = {
            { key = "Esc", desc = "Fecha o monitor de recursos" },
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
    table.insert(sections, C.section("Mapa Geral de Atalhos (CheatSheet)", "Visualização interativa de todos os atalhos configurados no Hyprland e na shell.", {
        C.row({
            C.button("btn_shortcuts_open_cheatsheet", "󰌌", "Abrir Mapa de Atalhos (CheatSheet)", function()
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

    table.insert(sections, C.section("Teclas Modificadoras & Convenções", "Padrão de teclas de controle utilizadas na interface e navegação.", {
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
        "Referência de atalhos de teclado para navegação e controle dos overlays.",
        sections
    )
end

return ShortcutsPage
