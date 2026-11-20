--!strict
-- Zenith Desktop Shell — Configurações: Launcher
-- Tamanho da janela, densidade da lista, ordenação, modos de busca e recursos do overlays/Launcher.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")

local HISTORY_STATUS_KEY = "ephemeral:launcher.history_feedback"

local function clear_history()
    Store.set("ui.launcher.counts", {})
    Store.reset("ui.launcher.counts")
    Store.set("ui.launcher.last", {})
    Store.reset("ui.launcher.last")
    Store.set(HISTORY_STATUS_KEY, "Contadores de abertura zerados com sucesso.")
    local d = (Zenith :: any).delay and (Zenith :: any).delay(4000)
    if d and type((d :: any).finally) == "function" then
        (d :: any):finally(function()
            Store.set(HISTORY_STATUS_KEY, "")
        end)
    end
end

local function LauncherPage()
    local function num(key: string, default: number): number
        return tonumber(Store.get(key, default)) or default
    end

    local calc_on = Store.get("launcher.enable_calc_mode", true) ~= false
    local win_on = Store.get("launcher.enable_windows_search", true) ~= false
    local cmd_on = Store.get("launcher.enable_cmd_mode", true) ~= false
    local web_on = Store.get("launcher.web_search_fallback", true) ~= false

    local history_feedback = tostring(Store.get(HISTORY_STATUS_KEY, "") or "")
    local history_children: { any } = {
        C.row({
            C.toggle(
                "toggle_launcher_frequency_boost",
                "launcher.score_frequency_boost",
                true,
                "󰑕",
                "Priorizar mais usados na busca",
                "Reordena por frequência e recência de abertura"
            ),
        }),
        C.row({
            C.confirm_button("btn_launcher_clear_counts", "󰆴", "Zerar contadores de abertura", clear_history),
        }),
    }
    if history_feedback ~= "" then
        table.insert(history_children, Zenith.Text({
            id = "launcher_history_feedback",
            text = history_feedback,
            font_size = Theme.font.caption,
            color = Theme.primary,
            truncate = true,
        }))
    end

    local current_engine = tostring(Store.get("launcher.web_search_engine", "https://duckduckgo.com/?q=") or "")
    local is_custom_engine = current_engine ~= "https://duckduckgo.com/?q="
        and current_engine ~= "https://www.google.com/search?q="
        and current_engine ~= "https://search.brave.com/search?q="
        and current_engine ~= "https://kagi.com/search?q="

    local web_search_children = {
        C.row({
            C.toggle("toggle_launcher_web_fallback", "launcher.web_search_fallback", true, "󰖟", "Busca na Web", "Pesquisa na web se não houver app correspondente"),
        }),
        C.chips("chip_launcher_engine_", "launcher.web_search_engine", "https://duckduckgo.com/?q=", {
            { id = "chip_launcher_engine_ddg", value = "https://duckduckgo.com/?q=", label = "DuckDuckGo" },
            { id = "chip_launcher_engine_google", value = "https://www.google.com/search?q=", label = "Google" },
            { id = "chip_launcher_engine_brave", value = "https://search.brave.com/search?q=", label = "Brave" },
            { id = "chip_launcher_engine_kagi", value = "https://kagi.com/search?q=", label = "Kagi" },
            { id = "chip_launcher_engine_custom", value = if is_custom_engine then current_engine else "custom", label = "Personalizado" },
        }),
    }
    if is_custom_engine then
        table.insert(web_search_children, C.text_field("input_launcher_web_engine", "launcher.web_search_engine", "https://duckduckgo.com/?q=", "󰖟", "URL de busca", "https://duckduckgo.com/?q="))
    end

    return C.page("settings_page_launcher", "Launcher", "Busca de aplicativos (Super) com categorias, modos e painel de prévia.", {
        C.section("Janela", "Dimensões da janela ao abrir e painel de prévia.", {
            C.overlay_preview("preview_launcher", "Launcher"),
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                gap = Theme.space.sm,
                width = "100%",
                padding = { horizontal = Theme.space.sm, vertical = Theme.space.xs },
                background = Theme.surface_container_low,
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.md,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = Theme.space.xs,
                        flex_wrap = "wrap",
                        flex_grow = 1,
                        flex_basis = 0,
                        min_width = 0,
                        children = {
                            Zenith.Text({ text = "Modos ativos:", font_size = Theme.font.caption, font_weight = "bold", color = Theme.text_muted }),
                            Zenith.Text({ text = "󰀻 Apps", font_size = Theme.font.caption, color = Theme.primary }),
                            if win_on then Zenith.Text({ text = "• 🪟 Janelas (@)", font_size = Theme.font.caption, color = Theme.text }) else nil,
                            if calc_on then Zenith.Text({ text = "• 󰪚 Calc (=)", font_size = Theme.font.caption, color = Theme.text }) else nil,
                            if cmd_on then Zenith.Text({ text = "• 󰞷 Cmd (:)", font_size = Theme.font.caption, color = Theme.text }) else nil,
                            if web_on then Zenith.Text({ text = "• 󰖟 Web", font_size = Theme.font.caption, color = Theme.text }) else nil,
                        },
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = Theme.space.xs,
                        children = {
                            C.button("btn_launcher_open", "󰍉", "Abrir Launcher", function()
                                Zenith.action("popup:toggle:Launcher")
                            end),
                        },
                    }),
                },
            }),
            C.grid({
                C.stepper("stepper_launcher_width", "Largura (px)", "󰹑", num("launcher.width", 640), 500, 840, 20, { 560, 640, 720, 800 }, function(v: number)
                    Store.set("launcher.width", v)
                end),
                C.stepper("stepper_launcher_height", "Altura (px)", "󰹑", num("launcher.height", 580), 440, 760, 20, { 500, 580, 660, 720 }, function(v: number)
                    Store.set("launcher.height", v)
                end),
            }, 2),
            C.row({
                C.toggle("toggle_launcher_show_preview", "launcher.show_preview", true, "󰹑", "Painel de prévia", "Detalhes, janelas e ações à direita (Alt+P)"),
                C.toggle("toggle_launcher_show_mode_bar", "launcher.show_mode_bar", true, "󰀻", "Barra de modos", "Atalhos de calculadora, web e emojis (Alt+M)"),
            }),
        }),
        C.section("Lista", "Quantidade, altura e estilo dos resultados.", {
            C.grid({
                C.stepper("stepper_launcher_max_results", "Limite de resultados (itens)", "󰍉", num("launcher.max_results", 30), 10, 80, 5, { 15, 30, 45, 60 }, function(v: number)
                    Store.set("launcher.max_results", v)
                end),
                C.stepper("stepper_launcher_item_height", "Altura dos itens (px)", "󰆤", num("launcher.item_height", 52), 40, 64, 4, { 44, 48, 52, 60 }, function(v: number)
                    Store.set("launcher.item_height", v)
                end),
            }, 2),
            C.chips("chip_launcher_view_", "launcher.view_mode", "list", {
                { value = "list", label = "Detalhado", hint = "nome + descrição" },
                { value = "compact", label = "Compacto", hint = "só o nome" },
            }),
            C.chips("chip_launcher_sort_", "launcher.sort_mode", "frequent", {
                { value = "frequent", label = "Mais usados", hint = "contagem de aberturas" },
                { value = "alphabetical", label = "A-Z", hint = "ordem alfabética" },
            }),
        }),
        C.section("Navegação", "Comportamento da tecla Tab ao navegar na busca.", {
            C.chips("chip_launcher_tab_", "launcher.tab_behavior", "categories", {
                { id = "chip_launcher_tab_categories", value = "categories", label = "Categorias", hint = "Alterna abas" },
                { id = "chip_launcher_tab_items", value = "items", label = "Itens da lista", hint = "Navega resultados" },
            }),
        }),
        C.section("Recursos", "Categorias, calculadora, comandos e busca ao fechar.", {
            C.row({
                C.toggle("toggle_launcher_show_categories", "launcher.show_categories", true, "󰀻", "Categorias", "Pílulas acima da lista"),
                C.toggle("toggle_launcher_cmd_mode", "launcher.enable_cmd_mode", true, "󰞷", "Modo de comandos", "\":\" roda um comando"),
            }),
            C.row({
                C.toggle("toggle_launcher_calc_mode", "launcher.enable_calc_mode", true, "󰪚", "Modo calculadora", "Avalia expressões matemáticas"),
                C.toggle("toggle_launcher_windows_search", "launcher.enable_windows_search", true, "🪟", "Janelas abertas", "\"@\" busca e foca janelas"),
            }),
            C.row({
                C.toggle("toggle_launcher_clear_close", "launcher.clear_on_close", false, "󰦨", "Limpar busca ao fechar", "Desligado: guarda a última busca"),
                C.toggle("toggle_launcher_show_actions", "launcher.show_actions", true, "󰘍", "Ações do aplicativo", "Ex.: nova janela anônima no 1º resultado"),
            }),
            C.row({
                C.toggle("toggle_launcher_enable_emojis", "launcher.enable_emojis", true, "󰞅", "Modo emojis", "\"em?\" busca e copia emojis"),
                C.toggle("toggle_launcher_enable_snippets", "launcher.enable_snippets", true, "󰈮", "Snippets do sistema", "\"sn?\" atalhos rápidos de manutenção do sistema"),
            }),
            C.row({
                C.toggle("toggle_launcher_enable_clipboard", "launcher.enable_clipboard", true, "󰅌", "Área de transferência", "\"cb?\" histórico da área de transferência"),
                C.toggle("toggle_launcher_enable_recent_files", "launcher.enable_recent_files", true, "󰈙", "Arquivos recentes", "\"rf?\" arquivos acessados recentemente"),
            }),
            C.row({
                C.toggle("toggle_launcher_enable_unicode", "launcher.enable_unicode", true, "󰬚", "Símbolos Unicode", "\"uc?\" caracteres matemáticos e setas"),
                C.toggle("toggle_launcher_enable_system_entries", "launcher.enable_system_entries", true, "󰒓", "Atalhos de Sistema", "Sugere áudio, rede, bluetooth e energia na busca"),
            }),
            C.row({
                C.toggle("toggle_launcher_enable_hardware_controls", "launcher.enable_hardware_controls", true, "󰕾", "Controles de Hardware", "Atalhos diretos \"vol \" e \"bri \" no Launcher"),
            }),
        }),
        C.section("Busca na Web", "Mecanismo e fallback de pesquisa quando não há aplicativo correspondente.", web_search_children),
        C.section("Histórico de uso", "Frequência de abertura utilizada na ordenação por mais usados.", history_children),
    })
end

return LauncherPage
