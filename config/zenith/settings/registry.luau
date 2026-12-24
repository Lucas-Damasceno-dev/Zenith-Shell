--!strict
-- Zenith Desktop Shell — Registro de categorias das Configurações
-- Fonte única da navegação: sidebar, breadcrumb, busca, selo "modificado" e restauração por página
-- saem daqui. Widgets da barra entram sozinhos a partir de bar/widgets (página settings/pages/<id>
-- ou, se não existir, a página genérica C.auto_page). Nova página = uma entrada em Registry.general.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Strings = Zenith.import("core/strings")
local Widgets = Zenith.import("bar/widgets")
local Formats = Zenith.import("bar/formats")

export type Category = {
    id: string, -- ui.settings.category; nav id = nav_item_<id>
    icon: string,
    label: string,
    breadcrumb: string,
    module: string?, -- página (função sem argumentos); nil = página genérica do widget
    widget: string?, -- id do widget da barra (página ganha o cartão de estilo/ações por widget)
    prefixes: { string }, -- chaves restauradas por "Restaurar página" e contadas como modificadas
    exclude_prefixes: { string }?, -- chaves excluídas de "Restaurar página" e contadas como modificadas
    keywords: string?, -- termos extras da busca
    badge: (() -> (string, boolean))?, -- selo da sidebar (texto, destacado)
}

export type SubItem = {
    id: string,
    label: string,
    store_key: string,
    keywords: string?,
}

export type TreeSubItem = SubItem

export type DeepSearchResult = {
    category: Category,
    subitem: TreeSubItem?,
}

local Registry = {}

local function enabled_badge(key: string, default_on: boolean): () -> (string, boolean)
    return function()
        local v = Store.get(key, default_on)
        local on = if default_on then v ~= false else v == true
        return (if on then "Ativo" else "Oculto"), on
    end
end

-- Categorias gerais (ordem da sidebar). Hora e Data e Telemetria são gerenciados em Widgets.
Registry.general = {
    { id = "home", icon = "home", label = "Início", breadcrumb = "Início", module = "settings/pages/home",
        prefixes = { "services.terminal", "appearance.low_power" },
        keywords = "inicio home resumo ambiente terminal foot energia baixo consumo perfis alteracoes modificadas" },
    { id = "appearance", icon = "palette", label = "Aparência", breadcrumb = "Aparência", module = "settings/pages/appearance",
        prefixes = { "appearance" }, keywords = "tema cor paleta matugen catppuccin destaque fonte tipografia escuro claro escala ui radius borda fontUI zoom dpi superficies vidro glass transparencia movimento animacao reduzido baixo consumo",
        badge = function() return (if Theme.is_dark then "Escuro" else "Claro"), true end },
    { id = "bar", icon = "panel_top", label = "Barra", breadcrumb = "Barra", module = "settings/pages/bar",
        prefixes = { "bar.format_preset", "bar.position", "bar.layer", "bar.geometry", "bar.styling_scope", "bar.autoHide",
            "bar.autoHideDelayMs", "bar.autohide_mode", "bar.autohide_block_fullscreen", "bar.trigger_height", "bar.opacity",
            "bar.exclusive_zone", "bar.monitor_mode", "bar.cluster_left_visible", "bar.cluster_right_visible",
            "bar.border_color_type", "bar.border_color_custom", "bar.icon_tint", "bar.tooltips" },
        keywords = "formato preset geometria altura margem raio padding clusters vagas ocultar autohide camada monitor estilo painel borda resolucao refresh taxa hz monitores script personalizado bash tooltip tooltips dicas",
        badge = function() return Strings.truncate(Formats.get(Store.get("bar.format_preset", "split_islands")).name, 11), true end },
    { id = "wallpaper", icon = "image", label = "Papel de Parede", breadcrumb = "Papel de Parede", module = "settings/pages/wallpaper",
        prefixes = { "wallpaper", "overlays.wallpaper" }, keywords = "wallpaper papel de parede fundo galeria diretório swww matugen tema random fotos imagens miniaturas",
        badge = function() return "Galeria", false end },
    { id = "dynamic_island", icon = "panel_top", label = "Ilha Dinâmica", breadcrumb = "Ilha Dinâmica", module = "settings/pages/dynamic_island",
        prefixes = { "overlays.dynamic_island" },
        keywords = "ilha dinamica dynamic island largura media mpris alertas" },
    { id = "dock", icon = "dock", label = "Dock", breadcrumb = "Dock", module = "settings/pages/dock",
        prefixes = { "dock" }, keywords = "dock fixados ampliação ampliacao apps aplicativos barra de tarefas tamanho ícones icones autohide", badge = enabled_badge("dock.enabled", false) },
    { id = "launcher", icon = "search", label = "Launcher", breadcrumb = "Launcher", module = "settings/pages/launcher",
        prefixes = { "launcher" }, keywords = "launcher aplicativos busca comandos super janela dimensão dimensao frequente ordenar visualização visualizacao lista grid",
        badge = function() return "Lista", false end },
    { id = "desktop", icon = "layers", label = "Área de Trabalho", breadcrumb = "Área de Trabalho", module = "settings/pages/desktop",
        prefixes = { "overlays.desktop_canvas", "overlays.screen_frame" },
        keywords = "desktop canvas area de trabalho relogio clima notas persistente screenframe moldura borda trilhos" },
    { id = "panels", icon = "grid", label = "Painéis Laterais", breadcrumb = "Painéis Laterais", module = "settings/pages/panels",
        prefixes = { "overlays.position_mode", "overlays.geometry", "overlays.control_center", "overlays.aichat", "overlays.ai_chat", "overlays.translator", "overlays.system_monitor", "overlays.phone", "overlays.error_log" },
        keywords = "paineis central controle control center ia aichat gemini claude ollama tradutor translator monitor sistema btop htop phone celular kdeconnect smartphone errorlog log erros geometria margem gap posicao" },
    { id = "bubbles", icon = "bell", label = "Bolhas & OSD", breadcrumb = "Bolhas & OSD", module = "settings/pages/bubbles",
        prefixes = { "overlays.osd", "notifications.toasts", "notifications.toast_show_body", "notifications.toast_timeout_ms", "notifications.toast_urgent_timeout_ms", "notifications.toast_side", "overlays.recording_hud", "overlays.lock", "overlays.lock_screen" },
        keywords = "bolhas osd toast notificacoes gravador recording hud lockscreen tela bloqueio duracao lado brilho" },
    { id = "tools", icon = "window", label = "Janelas & Ferramentas", breadcrumb = "Janelas & Ferramentas", module = "settings/pages/tools",
        prefixes = { "overlays.expose", "overlays.scratchpad", "overlays.window_layout", "overlays.workspace_switcher", "overlays.utility", "overlays.screen_draw", "overlays.cheatsheet" },
        keywords = "ferramentas expose scratchpad layout janelas workspaces utilidades utility screendraw desenho gromit cheatsheet binds guia rapido monitores display identifier" },
    { id = "shortcuts", icon = "keyboard", label = "Atalhos", breadcrumb = "Atalhos de Teclado", module = "settings/pages/shortcuts",
        prefixes = {}, keywords = "teclado atalho atalhos tecla teclas hotkey hotkeys keybind keybinds navegação navegacao screenshot print captura cheatsheet", },
    { id = "hyprland", icon = "window", label = "Hyprland", breadcrumb = "Hyprland", module = "settings/pages/hyprland",
        prefixes = { "hyprland" },
        keywords = "hyprland compositor gaps borda border rounding blur sombra shadow animacao animacoes animation bezier input teclado mouse touchpad layout dwindle master vrr vfr performance monitor monitores dpms tearing hyprmod overrides windowrule regras",
        badge = function()
            local services = (Zenith :: any).Services
            local comp_fn = if services then (services.Compositor or services.compositor) else nil
            if type(comp_fn) == "function" then
                local ok, comp = pcall(comp_fn)
                if ok and type(comp) == "table" and comp.supports_hypr_config == false then
                    return "Somente Hyprland", false
                end
            end
            local count = 0
            for k in pairs(Store.overrides()) do
                if string.sub(k, 1, 9) == "hyprland." and k ~= "hyprland.auto_save" then
                    count += 1
                end
            end
            if count > 0 then
                return tostring(count) .. " alt.", true
            end
            return "Padrão", false
        end },
    { id = "custom", icon = "code", label = "Personalizados", breadcrumb = "Personalizados", module = "settings/pages/custom",
        prefixes = {}, keywords = "custom personalizado comando script shell catalogo catálogo modelos widget", },
    { id = "system", icon = "settings", label = "Sistema", breadcrumb = "Sistema", module = "settings/pages/system",
        prefixes = { "services" }, exclude_prefixes = { "services.weather", "services.weatherCity", "services.weatherUnits", "services.systemMonitor", "services.terminal" },
        keywords = "sistema salvar sincronizar restaurar padrões padroes backup overrides comandos perfil perfis exportar importar limpar storage serviços servicos reset profile", },
} :: { Category }

-- Metadados de widgets promovidos ao domínio de Widgets com página dedicada:
-- id = "clock", widget = "clock", module = "settings/pages/clock", "Hora e Data"
-- id = "telemetry", widget = "telemetry", module = "settings/pages/telemetry", "Telemetria"
local DEDICATED_WIDGET_CONFIG: { [string]: { module: string, prefixes: { string }, keywords: string } } = {
    clock = {
        module = "settings/pages/clock",
        prefixes = { "bar.clock" },
        keywords = "relógio relogio 24h segundos data hora tempo calendário calendario formato",
    },
    telemetry = {
        module = "settings/pages/telemetry",
        prefixes = { "bar.telemetry", "services.systemMonitor" },
        keywords = "cpu memória memoria ram recursos hardware btop carga uso disco telemetria",
    },
}

-- Chaves fora de bar.<id> editadas na página do widget (Restaurar página e selo "modificado")
local EXTRA_PREFIXES: { [string]: { string } } = {
    clipboard = { "overlays.clipboard" },
    clock = { "overlays.calendar" },
    media = { "overlays.media" },
    notifications = { "notifications.daemon", "notifications.toasts" },
    power = { "overlays.power" },
    telemetry = { "services.systemMonitor" },
    weather = { "services.weatherCity", "services.weatherUnits" },
    utility = { "overlays.utility", "bar.recorder.fps" },
    pomodoro = { "services.pomodoro" },
    kdeconnect = { "ephemeral:kdeconnect" },
    degraded = { "system.degraded" },
    taskbar = { "bar.taskbar" },
    overview = { "overlays.expose" },
    usb = { "overlays.usb" },
}

-- Palavras-chave adicionais para widgets da barra (enriquecimento sem tocar em bar/widgets)
local EXTRA_KEYWORDS: { [string]: string } = {
    app_launcher = "iniciar pesquisa atalho icone ícone menu",
    network = "senha password ssid nmtui ip conexao roteador cabo ethernet wifi wi-fi rj45",
    bluetooth = "headset fone fones fone de ouvido parear pareamento bluetoothctl headphone caixa de som speaker",
    volume = "mute mudo microfone som audio áudio mixer alto-falante headphone caixa de som speaker",
    power = "reboot logout lock suspender desligar reiniciar sessao dormir bloqueio travar tela",
    battery = "alerta saúde saude health limite carga",
    brightness = "scroll backlight passo nível nivel",
    media = "player spotify reprodutor musica música faixa artista",
    caffeine = "tela ativa manter acesa acordada dormir sono",
    clipboard = "historico histórico cliphist copiar colar area de transferencia",
    disk = "armazenamento livre ocupado df particao partição",
    keyboard = "idioma abnt layout xkb bandeira troca",
    recorder = "screenshot print captura tela gravar gravação wf-recorder",
    pomodoro = "pomodoro timer foco pausa produtividade intervalo relogio tempo",
    utility = "utilitarios utility hub ferramentas ia agy captura gravacao ocr lens cor seletor",
    privacy = "privacidade microfone camera cam mic gravacao seguranca dispositivos ativos",
    kdeconnect = "celular smartphone telefone mobile sincronizacao carga ping ring kdeconnect",
    degraded = "degraded falha erros logs issue servicos systemd status alerta diagnostico",
    taskbar = "tarefas taskbar dock janelas abertas alternador foco",
    overview = "visao geral overview expose workspaces janelas tarefas switcher",
}

-- Uma categoria por widget do registro da barra (página dedicada ou genérica)
function Registry.widgets(): { Category }
    local out: { Category } = {}
    for _, def in ipairs(Widgets.all()) do
        local dedicated = DEDICATED_WIDGET_CONFIG[def.id]
        local extra_kw = EXTRA_KEYWORDS[def.id] or (if dedicated then dedicated.keywords else nil)
        local kw = if extra_kw then (def.keywords or "") .. " " .. extra_kw else def.keywords
        local prefixes = if def.custom then {}
            elseif dedicated then dedicated.prefixes
            else { "bar." .. def.id, table.unpack(EXTRA_PREFIXES[def.id] or {}) }
        local mod = if dedicated then dedicated.module else (def.page or ("settings/pages/" .. def.id))
        table.insert(out, {
            id = def.id,
            icon = def.icon,
            label = def.label,
            breadcrumb = def.label,
            module = mod,
            widget = def.id,
            -- Personalizado: as opções só existem em overrides (restaurar apagaria o comando)
            prefixes = prefixes,
            keywords = kw,
            badge = enabled_badge("bar." .. def.id .. ".enabled", def.default_enabled ~= false),
        })
    end
    return out
end

-- Subitens da navegação em árvore centralizados por categoria (fonte única para settings/init)
Registry.subitems = {
    appearance = {
        { id = "all", label = "Tudo", store_key = "ephemeral:settings.appearance_tab" },
        { id = "theme", label = "Tema & Cores", store_key = "ephemeral:settings.appearance_tab", keywords = "tema cor paleta matugen catppuccin escuro claro destaque accent" },
        { id = "surfaces", label = "Superfícies & Vidro", store_key = "ephemeral:settings.appearance_tab", keywords = "superficies vidro transparencia opacidade glass borda border blur" },
        { id = "typography", label = "Tipografia", store_key = "ephemeral:settings.appearance_tab", keywords = "fonte tipografia fontUI inter mono" },
        { id = "scale", label = "Escala & Tokens", store_key = "ephemeral:settings.appearance_tab", keywords = "escala zoom dpi tokens paleta" },
        { id = "motion", label = "Movimento", store_key = "ephemeral:settings.appearance_tab", keywords = "movimento animacao reduzido reduced motion low power baixo consumo" },
    },
    bar = {
        { id = "formats", label = "Formatos", store_key = "ui.settings.bar_tab", keywords = "formato formatos preset presets notch ilha barra estilo caelestia quickshell" },
        { id = "geometry", label = "Geometria", store_key = "ui.settings.bar_tab", keywords = "altura margem opacidade raio borda tamanho padding" },
        { id = "clusters", label = "Clusters", store_key = "ui.settings.bar_tab", keywords = "vagas arrastar ordem posicoes widgets" },
        { id = "behavior", label = "Comportamento", store_key = "ui.settings.bar_tab", keywords = "autohide ocultar camada monitor dicas tooltip" },
    },
    dock = {
        { id = "all", label = "Tudo", store_key = "ui.settings.dock_tab" },
        { id = "general", label = "Geral & Estilo", store_key = "ui.settings.dock_tab", keywords = "geral estilo posicao monitor tamanho icones opacidade borda" },
        { id = "behavior", label = "Comportamento", store_key = "ui.settings.dock_tab", keywords = "autohide ocultar intellihide atraso ampliacao" },
        { id = "pinned", label = "Fixados", store_key = "ui.settings.dock_tab", keywords = "fixados apps aplicativos" },
    },
    wallpaper = {
        { id = "all", label = "Tudo", store_key = "ephemeral:settings.wallpaper_tab" },
        { id = "gallery", label = "Galeria", store_key = "ephemeral:settings.wallpaper_tab", keywords = "galeria fotos imagens miniaturas random" },
        { id = "matugen", label = "Matugen M3", store_key = "ephemeral:settings.wallpaper_tab", keywords = "matugen esquema tema cores m3" },
        { id = "paths", label = "Caminhos & Cache", store_key = "ephemeral:settings.wallpaper_tab", keywords = "pasta diretorio script cache miniaturas" },
    },
    hyprland = {
        { id = "geral", label = "Disposição & Gaps", store_key = "ui.settings.hyprland_tab", keywords = "disposicao gaps layout dwindle master borda border tearing" },
        { id = "decoracao", label = "Vidro & Efeitos", store_key = "ui.settings.hyprland_tab", keywords = "vidro efeitos blur sombra shadow rounding opacidade borda" },
        { id = "animacoes", label = "Animações", store_key = "ui.settings.hyprland_tab", keywords = "animacao animacoes bezier speed velocidade vrr vfr dpms" },
        { id = "entrada", label = "Entrada", store_key = "ui.settings.hyprland_tab", keywords = "teclado mouse touchpad input gestos cursor" },
        { id = "regras", label = "Janelas & Regras", store_key = "ui.settings.hyprland_tab", keywords = "janelas regras binds atalhos windowrule windowrulev2 float opacity workspace" },
        { id = "overrides", label = "Monitores & Overrides", store_key = "ui.settings.hyprland_tab", keywords = "monitores monitor resolucao hz escala overrides modificadas diff reset config" },
    },
    system = {
        { id = "all", label = "Tudo", store_key = "ephemeral:settings.system_tab" },
        { id = "session", label = "Sessão & Backup", store_key = "ephemeral:settings.system_tab", keywords = "salvar sincronizar restaurar backup config" },
        { id = "profiles", label = "Perfis", store_key = "ephemeral:settings.system_tab", keywords = "perfil perfis exportar importar" },
        { id = "overrides", label = "Modificadas", store_key = "ephemeral:settings.system_tab", keywords = "overrides modificadas diff padrao" },
        { id = "services", label = "Serviços & Manutenção", store_key = "ephemeral:settings.system_tab", keywords = "servicos comandos manutencao nixos" },
    },
} :: { [string]: { SubItem } }

function Registry.all(): { Category }
    local out = table.clone(Registry.general)
    for _, c in ipairs(Registry.widgets()) do
        table.insert(out, c)
    end
    return out
end

function Registry.get(id: string): Category?
    for _, c in ipairs(Registry.all()) do
        if c.id == id then
            return c
        end
    end
    return nil
end

-- Busca sem acento/caixa sobre rótulo, id e palavras-chave
local ACCENTS = { ["á"] = "a", ["à"] = "a", ["â"] = "a", ["ã"] = "a", ["é"] = "e", ["ê"] = "e", ["í"] = "i",
    ["ó"] = "o", ["ô"] = "o", ["õ"] = "o", ["ú"] = "u", ["ç"] = "c" }

function Registry.normalize(s: string): string
    local lower = string.lower(s)
    for from, to in pairs(ACCENTS) do
        lower = string.gsub(lower, from, to)
    end
    -- Maiúsculas acentuadas (string.lower não as converte em UTF-8)
    for from, to in pairs({ ["Á"] = "a", ["É"] = "e", ["Í"] = "i", ["Ó"] = "o", ["Ú"] = "u", ["Ç"] = "c", ["Ã"] = "a", ["Õ"] = "o", ["Â"] = "a", ["Ê"] = "e", ["Ô"] = "o" }) do
        lower = string.gsub(lower, from, to)
    end
    -- Normaliza pontuação e hífens (ex: "wi-fi" -> "wifi", "alto-falante" -> "altofalante")
    lower = string.gsub(lower, "[%p]", "")
    lower = string.gsub(string.gsub(lower, "–", ""), "—", "")
    return lower
end

local function words_match(hay: string, q: string): boolean
    for word in string.gmatch(q, "%S+") do
        if not string.find(hay, word, 1, true) then
            return false
        end
    end
    return true
end

function Registry.matches(c: Category, query: string): boolean
    local q = Registry.normalize(query)
    if q == "" then
        return true
    end
    local hay = Registry.normalize(c.label .. " " .. c.id .. " " .. c.breadcrumb .. " " .. (c.keywords or ""))
    return words_match(hay, q)
end

function Registry.search(query: string): { Category }
    local out: { Category } = {}
    for _, c in ipairs(Registry.all()) do
        if Registry.matches(c, query) then
            table.insert(out, c)
        end
    end
    return out
end

-- Busca profunda: verifica subitens da árvore antes de cair na categoria inteira
function Registry.search_deep(query: string): { DeepSearchResult }
    local out: { DeepSearchResult } = {}
    local q = Registry.normalize(query)
    local has_terms = string.match(q, "%S") ~= nil
    for _, cat in ipairs(Registry.all()) do
        local matched_sub = false
        if has_terms then
            local subs = Registry.subitems[cat.id]
            if type(subs) == "table" then
                for _, sub in ipairs(subs) do
                    if sub.id ~= "all" then
                        local sub_hay = Registry.normalize(
                            sub.label .. " " .. (sub.keywords or "") .. " " .. cat.label .. " " .. cat.id
                        )
                        if words_match(sub_hay, q) then
                            table.insert(out, { category = cat, subitem = sub })
                            matched_sub = true
                        end
                    end
                end
            end
        end
        if not matched_sub and Registry.matches(cat, query) then
            table.insert(out, { category = cat, subitem = nil })
        end
    end
    return out
end

-- Casamento de chave contra prefixo ou folha exata
local function key_matches(path: string, prefix: string): boolean
    if path == prefix then
        return true
    end
    -- Só limite de segmento: "bar.custom_1" não casa "bar.custom_10"
    return string.sub(path, 1, #prefix + 1) == prefix .. "."
end

local function is_excluded(path: string, excludes: { string }?): boolean
    if not excludes then
        return false
    end
    for _, ex in ipairs(excludes) do
        if key_matches(path, ex) then
            return true
        end
    end
    return false
end

-- Verifica se uma chave pertence aos prefixos da categoria (respeitando exclude_prefixes)
function Registry.matches_key(c: Category, path: string): boolean
    local matched = false
    for _, p in ipairs(c.prefixes) do
        if key_matches(path, p) then
            matched = true
            break
        end
    end
    if matched and is_excluded(path, c.exclude_prefixes) then
        return false
    end
    return matched
end

-- Conta overrides de runtime sob os prefixos da categoria (respeitando exclusões)
function Registry.modified_count(c: Category, flat: { [string]: any }?): number
    local o = flat or Store.overrides()
    local n = 0
    for path in pairs(o) do
        if Registry.matches_key(c, path) then
            n += 1
        end
    end
    return n
end

-- Restaura a página: desfaz os overrides de todos os prefixos (volta ao config.json) em 1 passo
function Registry.reset(c: Category)
    Store.batch("Restaurar " .. c.label, function()
        local excludes = c.exclude_prefixes
        if excludes and #excludes > 0 then
            local o = Store.overrides()
            for path in pairs(o) do
                if Registry.matches_key(c, path) then
                    Store.reset(path)
                end
            end
        else
            for _, p in ipairs(c.prefixes) do
                Store.reset(p)
            end
        end
    end)
end

return Registry
