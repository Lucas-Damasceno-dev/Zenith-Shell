--!strict
-- Zenith Desktop Shell — Configurações: Overlays & Notificações
-- Comportamento dos overlays transitórios e menus: OSD, Toast, Calendário, Mídia e Energia.
-- Chaves: overlays.geometry.*, overlays.osd.*, notifications.toast_*, overlays.calendar.*, overlays.power.*, overlays.media.*

local C = Zenith.import("settings/components")
local Store = Zenith.import("core/store")

local function secs(ms: number): string
    local v = ms / 1000
    return if v == math.floor(v) then string.format("%d s", v) else string.format("%.1f s", v)
end

local SIDES = {
    { value = "left", label = "Esquerda" },
    { value = "center", label = "Centro" },
    { value = "right", label = "Direita" },
}

local function OverlaysPage()
    return C.page("settings_page_overlays", "Overlays & Notificações", "Janelas flutuantes, avisos e controles rápidos da shell.", {
        C.section("Geometria", "Espaçamento em relação à barra, bordas da tela e posição dos menus.", {
            C.grid({
                C.stepper("stepper_overlays_gap", "Distância da barra (px)", "󰕰", tonumber(Store.get("overlays.geometry.gap", 6)) or 6, 0, 24, 1, { 0, 4, 6, 8, 12, 16 }, function(v: number)
                    Store.set("overlays.geometry.gap", v)
                end),
                C.stepper("stepper_overlays_margin_side", "Margem lateral (px)", "󰖰", tonumber(Store.get("overlays.geometry.margin_side", 12)) or 12, 4, 32, 2, { 8, 12, 16, 20, 24 }, function(v: number)
                    Store.set("overlays.geometry.margin_side", v)
                end),
            }, 2),
            -- Posição dos menus: Fixo ou Seguir o widget
            C.chips("chip_overlays_position_mode_", "overlays.position_mode", "fixed", {
                { value = "fixed", label = "Fixo", hint = "Posição padrão dos menus" },
                { value = "auto", label = "Seguir o widget", hint = "Alinhar ao widget de origem" },
            }),
        }),
        C.section("OSD de Volume e Brilho", "Aparece nas teclas de mídia e some sozinho; cada tecla renova o prazo.", {
            C.overlay_preview("preview_overlay_osd", "OSD"),
            C.row({ C.slider("slider_osd_timeout", "overlays.osd.timeout_ms", 1500, 500, 5000, 250, "󱎫", "Some após", secs) }),
            C.chips("chip_osd_side_", "overlays.osd.side", "center", SIDES),
            C.row({
                C.toggle("toggle_osd_brightness", "overlays.osd.show_brightness", true, "󰃠", "Mostrar brilho", "Linha de brilho quando houver backlight"),
            }),
        }),
        C.section("Notificações na Tela (Toast)", "Avisos flutuantes ao receber notificações no sistema.", {
            C.row({
                C.toggle("toggle_toasts_enabled", "notifications.toasts", true, "󰂚", "Mostrar toasts", "Ao chegar uma notificação"),
                C.toggle("toggle_toast_body", "notifications.toast_show_body", true, "󰦨", "Corpo da mensagem", "Além do título"),
            }),
            C.overlay_preview("preview_overlay_toast", "Toast"),
            C.row({
                C.slider("slider_toast_timeout", "notifications.toast_timeout_ms", 6000, 2000, 30000, 500, "󱎫", "Normal some após", secs),
                C.slider("slider_toast_urgent_timeout", "notifications.toast_urgent_timeout_ms", 10000, 5000, 60000, 1000, "󰀦", "Urgente some após", secs),
            }),
            C.chips("chip_toast_side_", "notifications.toast_side", "right", SIDES),
        }),
        C.section("Calendário", "Overlay aberto pelo relógio (Hora e Data › Clique).", {
            C.overlay_preview("preview_overlay_calendar", "Calendar"),
            C.chips("chip_calendar_week_", "overlays.calendar.week_start", "sunday", {
                { value = "sunday", label = "Domingo", hint = "semana começa" },
                { value = "monday", label = "Segunda", hint = "ISO 8601" },
            }),
            C.row({
                C.toggle("toggle_calendar_weekends", "overlays.calendar.dim_weekends", true, "󰃶", "Esmaecer fins de semana", "Reduz o brilho do sábado e domingo"),
            }),
        }),
        C.section("Mídia", "Overlay de controle MPRIS e reprodutor de mídia.", {
            C.row({
                C.text_field("field_media_player_command", "overlays.media.player_command", "spotify", "󰝚", "Comando do player", "spotify"),
            }),
            C.chips("chip_media_player_", "overlays.media.player_command", "spotify", {
                { value = "spotify", label = "Spotify" },
                { value = "mpv", label = "MPV" },
                { value = "vlc", label = "VLC" },
                { value = "rhythmbox", label = "Rhythmbox" },
            }),
        }),
        C.section("Menu de Energia", "Bloquear, suspender, reiniciar e desligar.", {
            C.overlay_preview("preview_overlay_power", "Power"),
            C.row({
                C.toggle("toggle_power_confirm", "overlays.power.confirm", true, "󰀦", "Confirmar ações", "Suspender/reiniciar/desligar pedem 2º clique"),
                C.toggle("toggle_power_profiles", "overlays.power.show_profiles", true, "󰾅", "Perfis de energia", "Alterne entre economia, equilibrado e desempenho"),
            }),
            C.chips("chip_power_lock_mode_", "overlays.power.lock_mode", "command", {
                { value = "command", label = "󰌾  Comando externo" },
                { value = "zenith", label = "󰍁  Tela da Zenith" },
            }),
            if Store.get("overlays.power.lock_mode", "command") == "zenith" then C.row({
                C.toggle("toggle_lock_show_date", "overlays.lock.show_date", true, "󰃭", "Data na tela de bloqueio", "Exibe o dia e mês na tela de bloqueio"),
                C.toggle("toggle_lock_show_hint", "overlays.lock.show_hint", true, "󰌌", "Dica de teclas", "Enter desbloqueia · Esc limpa"),
            }) else C.row({
                C.text_field("input_power_lock_command", "overlays.power.lock_command", "loginctl lock-session", "󰌾", "Comando de bloqueio", "loginctl lock-session"),
            }),
        }),
        C.section("Central de Controle", "Painel agregado com alternâncias rápidas e sliders unificados.", {
            C.overlay_preview("preview_overlay_control_center", "ControlCenter"),
            C.row({
                C.button("btn_open_control_center", "󱗼", "Abrir Central de Controle", function()
                    Zenith.action("popup:toggle:ControlCenter")
                end),
            }),
            C.row({
                C.toggle("toggle_cc_wifi", "overlays.control_center.show_wifi", true, "󰤨", "Botão Wi-Fi", "Botão de conexão Wi-Fi na central"),
                C.toggle("toggle_cc_bluetooth", "overlays.control_center.show_bluetooth", true, "󰂯", "Botão Bluetooth", "Botão de Bluetooth na central"),
            }),
            C.row({
                C.toggle("toggle_cc_dark_mode", "overlays.control_center.show_dark_mode", true, "󰔎", "Botão Modo Escuro", "Alternância entre modo claro e escuro"),
                C.toggle("toggle_cc_dnd", "overlays.control_center.show_dnd", true, "󰂛", "Botão Não Perturbe", "Silencia avisos e notificações"),
            }),
            C.row({
                C.toggle("toggle_cc_volume", "overlays.control_center.show_volume", true, "󰕾", "Controle de Volume", "Controle deslizante de volume de áudio"),
                C.toggle("toggle_cc_brightness", "overlays.control_center.show_brightness", true, "󰃠", "Controle de Brilho", "Controle deslizante de brilho da tela"),
            }),
        }),
        C.section("Ilha Dinâmica (Dynamic Island)", "Pílula expansível no topo central da tela para mídia, alertas e OSD.", {
            C.overlay_preview("preview_overlay_dynamic_island", "DynamicIsland"),
            C.row({
                C.button("btn_open_dynamic_island", "󰘵", "Abrir Ilha Dinâmica", function()
                    Zenith.action("popup:toggle:DynamicIsland")
                end),
            }),
            C.row({
                C.stepper("stepper_dynamic_island_width", "Largura base (px)", "󰘵", tonumber(Store.get("overlays.dynamic_island.width", 380)) or 380, 320, 520, 10, { 340, 380, 420, 460 }, function(v: number)
                    Store.set("overlays.dynamic_island.width", v)
                end),
            }),
            C.row({
                C.toggle("toggle_di_media", "overlays.dynamic_island.show_media", true, "󰝚", "Estado de Mídia MPRIS", "Controles de reprodução automáticos"),
                C.toggle("toggle_di_alerts", "overlays.dynamic_island.show_alerts", true, "󰂚", "Alertas e Notificações", "Expansão para eventos"),
            }),
        }),
        C.section("Monitor do Sistema", "Telemetria de recursos em tempo real e atalho para monitor no terminal.", {
            C.overlay_preview("preview_overlay_system_monitor", "SystemMonitor"),
            C.row({
                C.button("btn_open_system_monitor", "󰍛", "Abrir Monitor do Sistema", function()
                    Zenith.action("popup:toggle:SystemMonitor")
                end),
            }),
            C.row({
                C.text_field("field_sysmon_cmd", "overlays.system_monitor.terminal_command", "foot -e htop", "󰄛", "Comando do terminal", "foot -e htop"),
            }),
            C.row({
                C.slider("slider_sysmon_warn", "overlays.system_monitor.cpu_warning_pct", 75, 50, 95, 5, "󰀦", "Alerta amarelo (%)", function(v) return string.format("%d%%", v) end),
                C.slider("slider_sysmon_danger", "overlays.system_monitor.cpu_danger_pct", 90, 80, 100, 5, "󰅚", "Alerta vermelho (%)", function(v) return string.format("%d%%", v) end),
            }),
        }),
        C.section("Dispositivos USB", "Gerenciamento de pendrives e mídias de armazenamento removíveis.", {
            C.overlay_preview("preview_overlay_usb", "USB"),
            C.row({
                C.button("btn_open_usb", "󱊞", "Abrir Dispositivos USB", function()
                    Zenith.action("popup:toggle:USB")
                end),
            }),
            C.row({
                C.toggle("toggle_usb_auto_mount", "overlays.usb.auto_mount", false, "󰐕", "Montar automaticamente", "Monta pendrives ao conectar"),
                C.toggle("toggle_usb_show_size", "overlays.usb.show_size", true, "󰋊", "Exibir capacidade", "Mostra o tamanho em GB"),
            }),
        }),
        C.section("Exposé (Alternador de Janelas)", "Visão geral e foco rápido em janelas abertas no Hyprland.", {
            C.overlay_preview("preview_overlay_expose", "Expose"),
            C.row({
                C.button("btn_open_expose", "󱂬", "Abrir Exposé", function()
                    Zenith.action("popup:toggle:Expose")
                end),
            }),
            C.chips("chip_expose_filter_", "overlays.expose.default_filter", "all", {
                { value = "all", label = "Todas as Janelas", hint = "Todos os workspaces" },
                { value = "current", label = "Workspace Atual", hint = "Somente a tela ativa" },
            }),
        }),
        C.section("Área Especial (Scratchpad)", "Janelas minimizadas em segundo plano nos workspaces especiais.", {
            C.overlay_preview("preview_overlay_scratchpad", "Scratchpad"),
            C.row({
                C.button("btn_open_scratchpad", "󰖯", "Abrir Scratchpad", function()
                    Zenith.action("popup:toggle:Scratchpad")
                end),
            }),
            C.row({
                C.text_field("field_scratchpad_cmd", "overlays.scratchpad.toggle_command", "hyprctl dispatch togglespecialworkspace", "󰖲", "Comando de alternância", "hyprctl dispatch togglespecialworkspace"),
            }),
        }),
        C.section("Área de Trabalho (Desktop Canvas)", "Widgets em segundo plano diretamente sobre o papel de parede.", {
            C.overlay_preview("preview_overlay_desktop_canvas", "DesktopCanvas"),
            C.row({
                C.button("btn_open_desktop_canvas", "󰹑", "Abrir Área de Trabalho", function()
                    Zenith.action("popup:toggle:DesktopCanvas")
                end),
            }),
            C.row({
                C.toggle("toggle_canvas_clock", "overlays.desktop_canvas.show_clock", true, "", "Relógio Gigante", "Exibir hora e data no canvas"),
                C.toggle("toggle_canvas_weather", "overlays.desktop_canvas.show_weather", true, "", "Previsão do Clima", "Exibir temperatura e condição"),
            }),
            C.row({
                C.toggle("toggle_canvas_notes", "overlays.desktop_canvas.show_notes", true, "", "Notas Rápidas", "Exibir bloco de anotações no desktop"),
            }),
        }),
        C.section("Anotações na Tela (Screen Draw)", "Ferramentas de desenho livre e marcação visual via gromit-mpx.", {
            C.overlay_preview("preview_overlay_screen_draw", "ScreenDraw"),
            C.row({
                C.button("btn_open_screen_draw", "󰏤", "Abrir Anotações na Tela", function()
                    Zenith.action("popup:toggle:ScreenDraw")
                end),
            }),
            C.row({
                C.text_field("field_screendraw_cmd", "overlays.screen_draw.command", "gromit-mpx", "", "Utilitário de desenho", "gromit-mpx"),
            }),
        }),
        C.section("Assistente de IA (AiChat)", "Chat lateral com assistentes neurais (Gemini, Claude, Ollama local e GPT-4o).", {
            C.overlay_preview("preview_overlay_aichat", "AiChat"),
            C.row({
                C.button("btn_open_aichat", "󰚩", "Abrir Assistente IA", function()
                    Zenith.action("popup:toggle:AiChat")
                end),
            }),
            C.chips("chip_aichat_model_", "overlays.aichat.model", "gemini", {
                { value = "gemini", label = "Google Gemini", hint = "Padrão" },
                { value = "claude", label = "Anthropic Claude", hint = "Raciocínio" },
                { value = "ollama", label = "Ollama Local", hint = "Offline" },
                { value = "gpt4o", label = "OpenAI GPT-4o", hint = "Multimodal" },
            }),
            C.grid({
                C.stepper("stepper_aichat_width", "Largura (px)", "󰹑", tonumber(Store.get("overlays.aichat.width", 420)) or 420, 360, 600, 20, { 380, 420, 480, 540 }, function(v: number)
                    Store.set("overlays.aichat.width", v)
                end),
                C.stepper("stepper_aichat_height", "Altura (px)", "󰹑", tonumber(Store.get("overlays.aichat.height", 640)) or 640, 480, 1000, 40, { 560, 640, 720, 800 }, function(v: number)
                    Store.set("overlays.aichat.height", v)
                end),
            }, 2),
        }),
        C.section("Tradutor Rápido (Translator)", "Tradução neural rápida com suporte a Translate Shell (trans) e Google Translate.", {
            C.overlay_preview("preview_overlay_translator", "Translator"),
            C.row({
                C.button("btn_open_translator", "󰗊", "Abrir Tradutor Rápido", function()
                    Zenith.action("popup:toggle:Translator")
                end),
            }),
            C.chips("chip_translator_target_", "overlays.translator.target_lang", "pt", {
                { value = "pt", label = "Português (PT)" },
                { value = "en", label = "Inglês (EN)" },
                { value = "es", label = "Espanhol (ES)" },
                { value = "de", label = "Alemão (DE)" },
                { value = "fr", label = "Francês (FR)" },
                { value = "ja", label = "Japonês (JA)" },
            }),
        }),
        C.section("Hub de Utilidades (Utility Menu)", "Capturas de tela, gravação, reconhecimento de texto e busca.", {
            C.overlay_preview("preview_overlay_utility", "Utility"),
            C.row({
                C.button("btn_open_utility", "󰚩", "Abrir Hub de Utilidades", function()
                    Zenith.action("popup:toggle:Utility")
                end),
                C.button("btn_open_recording_hud_ovl", "󰑋", "Abrir Gravador HUD", function()
                    Zenith.action("popup:toggle:RecordingHud")
                end),
            }),
            C.row({
                C.text_field("field_ovl_screenshots_dir", "overlays.utility.screenshots_dir", "$HOME/Pictures/Screenshots", "󰄀", "Diretório de Capturas", "$HOME/Pictures/Screenshots"),
            }),
            C.chips("chip_ovl_util_format_", "overlays.utility.format", "png", {
                { value = "png", label = "PNG", hint = "Sem perdas" },
                { value = "jpg", label = "JPEG", hint = "Compacto" },
                { value = "webp", label = "WebP", hint = "Moderno" },
            }),
            C.chips("chip_ovl_util_delay_", "overlays.utility.delay_s", 0, {
                { value = 0, label = "Instantâneo", hint = "0 s" },
                { value = 2, label = "2 segundos", hint = "2 s" },
                { value = 5, label = "5 segundos", hint = "5 s" },
            }),
            C.row({
                C.toggle("toggle_ovl_util_copy_only", "overlays.utility.copy_only", false, "󰆏", "Copiar para Área de Transferência", "Sem salvar no disco"),
            }),
            C.chips("chip_ovl_util_ocr_lang_", "overlays.utility.ocr_lang", "eng+por", {
                { value = "eng+por", label = "Português + Inglês", hint = "Recomendado" },
                { value = "por", label = "Português", hint = "Só PT" },
                { value = "eng", label = "Inglês", hint = "Só EN" },
                { value = "spa", label = "Espanhol", hint = "Só ES" },
            }),
            C.chips("chip_ovl_util_lens_", "overlays.utility.lens_provider", "google", {
                { value = "google", label = "Google Lens" },
                { value = "bing", label = "Bing Visual" },
                { value = "yandex", label = "Yandex Images" },
            }),
        }),
        C.section("Zonas e Layout de Janelas (Window Snapping)", "Divisão de tela em metades, terços, cantos e modo PIP.", {
            C.overlay_preview("preview_overlay_window_layout", "WindowLayout"),
            C.row({
                C.button("btn_open_window_layout", "󰖯", "Abrir Painel de Layouts", function()
                    Zenith.action("popup:toggle:WindowLayout")
                end),
            }),
        }),
        C.section("Integração Mobile (Smartphone)", "Controles e status do smartphone via KDE Connect.", {
            C.overlay_preview("preview_overlay_phone", "Phone"),
            C.row({
                C.button("btn_open_phone_overlay", "󰄡", "Abrir Painel do Telefone", function()
                    Zenith.action("popup:toggle:Phone")
                end),
            }),
        }),
        C.section("Diagnóstico & Log de Erros", "Visualizador de registros e falhas do sistema.", {
            C.overlay_preview("preview_overlay_error_log", "ErrorLog"),
            C.row({
                C.button("btn_open_errorlog_overlay", "󰀦", "Abrir Log de Erros", function()
                    Zenith.action("popup:toggle:ErrorLog")
                end),
            }),
        }),
        C.section("Identificador de Monitores", "Exibe nome, resolução e taxa de atualização em cada tela conectada.", {
            C.row({
                C.button("btn_open_display_identifier", "󰹑", "Identificar Telas na Área de Trabalho", function()
                    Zenith.action("popup:toggle:DisplayIdentifier")
                end),
            }),
        }),
        C.section("Atalhos do Teclado (CheatSheet)", "Mapa visual completo de atalhos configurados no Hyprland.", {
            C.overlay_preview("preview_overlay_cheatsheet", "CheatSheet"),
            C.row({
                C.button("btn_open_cheatsheet", "󰌌", "Abrir Mapa de Atalhos (CheatSheet)", function()
                    Zenith.action("popup:toggle:CheatSheet")
                end),
            }),
        }),
        C.section("Alternador de Workspaces (Workspace Switcher)", "Grade visual interativa com ícones e status de cada workspace.", {
            C.overlay_preview("preview_overlay_workspace_switcher", "WorkspaceSwitcher"),
            C.row({
                C.button("btn_open_workspace_switcher", "󰕰", "Abrir Alternador de Workspaces", function()
                    Zenith.action("popup:toggle:WorkspaceSwitcher")
                end),
            }),
        }),
    })
end

return OverlaysPage
