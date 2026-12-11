--!strict
-- Zenith Desktop Shell — Configurações: Janelas & Ferramentas
-- Exposé, Scratchpad, Layout de Janelas, Workspaces, Identificador de Monitores, Utilidades, ScreenDraw e CheatSheet.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function ToolsPage()
    return C.page("settings_page_tools", "Janelas & Ferramentas", "Exposé, scratchpad, capturas e utilitários.", {
        C.section("Exposé (Alternador de Janelas)", "", {
            C.overlay_preview("preview_overlay_expose", "Expose"),
            C.row({
                C.button("btn_open_expose", "󱂬", "Abrir Exposé", function()
                    Zenith.action("popup:toggle:Expose")
                end),
            }),
            C.chips("chip_expose_filter_", "overlays.expose.default_filter", "all", {
                { value = "all", label = "Todas as Janelas" },
                { value = "current", label = "Workspace Atual" },
            }),
        }),
        C.section("Área Especial (Scratchpad)", "", {
            C.overlay_preview("preview_overlay_scratchpad", "Scratchpad"),
            C.row({
                C.button("btn_open_scratchpad", "󰖯", "Abrir Scratchpad", function()
                    Zenith.action("popup:toggle:Scratchpad")
                end),
            }),
            C.row({
                C.stepper(
                    "stepper_scratchpad_max_items",
                    "Itens visíveis",
                    "󰖯",
                    tonumber(Store.get("overlays.scratchpad.max_items", 8)) or 8,
                    3,
                    15,
                    1,
                    { 5, 8, 12 },
                    function(v: number)
                        Store.set("overlays.scratchpad.max_items", v)
                    end
                ),
            }),
        }),
        C.section("Layout de Janelas", "", {
            C.overlay_preview("preview_overlay_window_layout", "WindowLayout"),
            C.row({
                C.button("btn_open_window_layout", "󰖯", "Abrir Layouts", function()
                    Zenith.action("popup:toggle:WindowLayout")
                end),
            }),
        }),
        C.section("Workspaces", "", {
            C.overlay_preview("preview_overlay_workspace_switcher", "WorkspaceSwitcher"),
            C.row({
                C.button("btn_open_workspace_switcher", "󰕰", "Abrir Workspaces", function()
                    Zenith.action("popup:toggle:WorkspaceSwitcher")
                end),
            }),
        }),
        C.section("Identificador de Monitores", "", {
            C.row({
                C.button("btn_open_display_identifier", "󰹑", "Identificar telas", function()
                    Zenith.action("popup:toggle:DisplayIdentifier")
                end),
            }),
        }),
        C.section("Hub de Utilidades", "", {
            C.overlay_preview("preview_overlay_utility", "Utility"),
            C.row({
                C.button("btn_open_utility", "󰚩", "Abrir Utilidades", function()
                    Zenith.action("popup:toggle:Utility")
                end),
            }),
            C.row({
                C.text_field("field_ovl_screenshots_dir", "overlays.utility.screenshots_dir", "$HOME/Pictures/Screenshots", "󰄀", "Pasta de capturas", "$HOME/Pictures/Screenshots"),
            }),
            C.chips("chip_ovl_util_format_", "overlays.utility.format", "png", {
                { value = "png", label = "PNG" },
                { value = "jpg", label = "JPEG" },
                { value = "webp", label = "WebP" },
            }),
            C.chips("chip_ovl_util_delay_", "overlays.utility.delay_s", 0, {
                { value = 0, label = "0 s" },
                { value = 2, label = "2 s" },
                { value = 5, label = "5 s" },
            }),
            C.row({
                C.toggle("toggle_ovl_util_copy_only", "overlays.utility.copy_only", false, "󰆏", "Só copiar imagem", "Não salva no disco"),
            }),
            C.chips("chip_ovl_util_ocr_lang_", "overlays.utility.ocr_lang", "eng+por", {
                { value = "eng+por", label = "PT + EN" },
                { value = "por", label = "PT" },
                { value = "eng", label = "EN" },
                { value = "spa", label = "ES" },
            }),
            C.chips("chip_ovl_util_lens_", "overlays.utility.lens_provider", "google", {
                { value = "google", label = "Google Lens" },
                { value = "bing", label = "Bing" },
                { value = "yandex", label = "Yandex" },
            }),
        }),
        C.section("Anotações na Tela (Screen Draw)", "", {
            C.overlay_preview("preview_overlay_screen_draw", "ScreenDraw"),
            C.row({
                C.button("btn_open_screen_draw", "󰏤", "Abrir Anotações na Tela", function()
                    Zenith.action("popup:toggle:ScreenDraw")
                end),
            }),
            C.row({
                C.text_field("field_screendraw_cmd", "overlays.screen_draw.command", "gromit-mpx", "󰏤", "Comando", "gromit-mpx"),
            }),
        }),
        C.section("Atalhos (CheatSheet)", "", {
            C.overlay_preview("preview_overlay_cheatsheet", "CheatSheet"),
            C.row({
                C.button("btn_open_cheatsheet", "󰌌", "Abrir CheatSheet", function()
                    Zenith.action("popup:toggle:CheatSheet")
                end),
            }),
        }),
    })
end

return ToolsPage
