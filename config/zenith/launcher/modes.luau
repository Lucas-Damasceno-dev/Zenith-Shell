--!strict
-- Zenith Launcher — Definição de modos, detecção de prefixos e segurança de comandos
-- Paridade com LauncherModes.js, LauncherParsing.js e LauncherDangerousPatterns.js da Quickshell

local Modes = {}

export type ModeDef = {
    id: string,
    label: string,
    icon: string,
    prefix: string,
    shortcut: string,
    placeholder: string,
    color_role: string,
}

local MODES: { ModeDef } = {
    { id = "apps", label = "Apps", icon = "󰀻", prefix = "", shortcut = "0", placeholder = "Pesquise aplicativos...", color_role = "primary" },
    { id = "calc", label = "Calc", icon = "󰪚", prefix = "=", shortcut = "1", placeholder = "Digite uma conta ou conversão (ex: 2+2, 50km in mi)...", color_role = "warning" },
    { id = "web", label = "Web", icon = "󰖟", prefix = "g?", shortcut = "2", placeholder = "Pesquisar na web (g?)...", color_role = "success" },
    { id = "files", label = "Arquivos", icon = "󰉋", prefix = "/", shortcut = "3", placeholder = "Buscar arquivos e pastas (/)...", color_role = "warning" },
    { id = "cmd", label = "Cmd", icon = "󰞷", prefix = ">", shortcut = "4", placeholder = "Executar comando shell (> ou :)...", color_role = "error" },
    { id = "windows", label = "Janelas", icon = "󰖲", prefix = "w?", shortcut = "5", placeholder = "Filtrar janelas abertas (w? ou @)...", color_role = "primary" },
    { id = "clipboard", label = "Clipboard", icon = "󰅌", prefix = "cb?", shortcut = "6", placeholder = "Histórico da área de transferência (cb?)...", color_role = "primary" },
    { id = "emoji", label = "Emoji", icon = "󰞅", prefix = "em?", shortcut = "7", placeholder = "Buscar emojis por nome ou palavra-chave (em?)...", color_role = "warning" },
    { id = "snippets", label = "Snippets", icon = "󰈮", prefix = "sn?", shortcut = "8", placeholder = "Comandos e manutenção rápida do sistema (sn?)...", color_role = "primary" },
    { id = "unicode", label = "Unicode", icon = "󰬚", prefix = "uc?", shortcut = "9", placeholder = "Símbolos especiais e caracteres matemáticos (uc?)...", color_role = "primary" },
    { id = "recentFiles", label = "Recentes", icon = "󰈙", prefix = "rf?", shortcut = "R", placeholder = "Arquivos acessados recentemente (rf?)...", color_role = "primary" },
    { id = "recentProjects", label = "Projetos", icon = "󰗊", prefix = "rp?", shortcut = "P", placeholder = "Projetos de desenvolvimento (rp?)...", color_role = "primary" },
    { id = "volume", label = "Volume", icon = "󰕾", prefix = "vol ", shortcut = "V", placeholder = "Ajustar volume (ex: vol 80, vol mute)...", color_role = "primary" },
    { id = "brightness", label = "Brilho", icon = "󰃠", prefix = "bri ", shortcut = "B", placeholder = "Ajustar brilho da tela (ex: bri 70)...", color_role = "warning" },
}

Modes.MODES = MODES

export type SystemEntry = {
    id: string,
    name: string,
    description: string,
    icon: string,
    action: string,
    keywords: { string },
}

local SYSTEM_ENTRIES: { SystemEntry } = {
    {
        id = "system_audio",
        name = "Painel de Áudio",
        description = "Volume mestre, mutar e saídas de áudio disponíveis",
        icon = "󰕾",
        action = "popup:toggle:Audio",
        keywords = { "audio", "som", "volume", "speaker", "saida", "saída", "fone", "headphone", "sink" },
    },
    {
        id = "system_bluetooth",
        name = "Bluetooth",
        description = "Bateria, conexão e gerenciamento de dispositivos",
        icon = "󰂯",
        action = "popup:toggle:Bluetooth",
        keywords = { "bluetooth", "fone bluetooth", "earbuds", "headset", "parear" },
    },
    {
        id = "system_wifi",
        name = "Wi-Fi & Rede",
        description = "Status da rede, conexões sem fio e rádio Wi-Fi",
        icon = "󰖩",
        action = "popup:toggle:Network",
        keywords = { "wifi", "wi-fi", "rede", "internet", "network", "ethernet", "ip" },
    },
    {
        id = "system_power",
        name = "Energia & Sessão",
        description = "Bloquear tela, suspender, reiniciar ou desligar",
        icon = "󰐥",
        action = "popup:toggle:Power",
        keywords = { "power", "energia", "desligar", "reiniciar", "reboot", "shutdown", "lock", "logout", "sessao", "sessão", "suspender" },
    },
    {
        id = "system_brightness",
        name = "Brilho & Tela",
        description = "Ajuste rápido de brilho e controles da tela",
        icon = "󰃠",
        action = "popup:toggle:ControlCenter",
        keywords = { "brilho", "brightness", "tela", "screen", "backlight", "display" },
    },
}

Modes.SYSTEM_ENTRIES = SYSTEM_ENTRIES

function Modes.match_system_entries(query: string): { SystemEntry }
    local norm = string.lower(string.match(query, "^%s*(.-)%s*$") or "")
    if #norm < 2 then
        return {}
    end
    local matches: { SystemEntry } = {}
    for _, entry in ipairs(SYSTEM_ENTRIES) do
        local found = false
        for _, kw in ipairs(entry.keywords) do
            if string.find(kw, norm, 1, true) or string.find(norm, kw, 1, true) then
                found = true
                break
            end
        end
        if found then
            table.insert(matches, entry)
        end
    end
    return matches
end

local DANGEROUS_PATTERNS = {
    "%f[%w]rm%s+%-rf[%s$]",
    "%f[%w]mkfs[%s$]",
    "%f[%w]dd%s+if=",
    "%f[%w]shutdown[%s$]",
    "%f[%w]reboot[%s$]",
    "%f[%w]poweroff[%s$]",
    "%f[%w]halt[%s$]",
    "%f[%w]systemctl%s+poweroff",
    "%f[%w]systemctl%s+reboot",
    "%f[%w]kill%s+%-9%s+1[%s$]",
    ">%s*/dev/sd[a-z]",
    ":%(%)%s*{%s*:|:&%s*};:",
    "%f[%w]eval%s+",
}

function Modes.is_dangerous_command(cmd: string): boolean
    local lower = string.lower(cmd)
    for _, pat in ipairs(DANGEROUS_PATTERNS) do
        if string.find(lower, pat) then
            return true
        end
    end
    return false
end

function Modes.get_mode_def(mode_id: string): ModeDef
    for _, m in ipairs(MODES) do
        if m.id == mode_id then
            return m
        end
    end
    return MODES[1]
end

-- Detecta o modo a partir da consulta textual do usuário
function Modes.detect_mode(query: string): (string, string)
    local raw = query or ""
    local trimmed = string.match(raw, "^%s*(.-)%s*$") or ""
    if #trimmed == 0 then
        return "apps", ""
    end

    -- Modo @ (janelas abertas direto)
    if string.sub(trimmed, 1, 1) == "@" then
        local payload = string.match(string.sub(trimmed, 2), "^%s*(.-)%s*$") or ""
        return "windows", payload
    end

    -- Modos por prefixos pontuais
    if string.sub(trimmed, 1, 1) == "=" then
        local payload = string.match(string.sub(trimmed, 2), "^%s*(.-)%s*$") or ""
        return "calc", payload
    elseif string.sub(trimmed, 1, 1) == ">" or string.sub(trimmed, 1, 1) == "!" then
        local payload = string.match(string.sub(trimmed, 2), "^%s*(.-)%s*$") or ""
        return "cmd", payload
    elseif string.sub(trimmed, 1, 1) == "/" then
        local payload = string.match(string.sub(trimmed, 2), "^%s*(.-)%s*$") or ""
        return "files", payload
    end

    -- Prefixos de consulta pontual (? no final ou :comando)
    local lower = string.lower(trimmed)
    if string.sub(lower, 1, 3) == "cb?" then
        local payload = string.match(string.sub(trimmed, 4), "^%s*(.-)%s*$") or ""
        return "clipboard", payload
    elseif string.sub(lower, 1, 3) == "em?" then
        local payload = string.match(string.sub(trimmed, 4), "^%s*(.-)%s*$") or ""
        return "emoji", payload
    elseif string.sub(lower, 1, 3) == "sn?" then
        local payload = string.match(string.sub(trimmed, 4), "^%s*(.-)%s*$") or ""
        return "snippets", payload
    elseif string.sub(lower, 1, 3) == "uc?" or string.sub(lower, 1, 3) == "un?" then
        local payload = string.match(string.sub(trimmed, 4), "^%s*(.-)%s*$") or ""
        return "unicode", payload
    elseif string.sub(lower, 1, 3) == "rf?" then
        local payload = string.match(string.sub(trimmed, 4), "^%s*(.-)%s*$") or ""
        return "recentFiles", payload
    elseif string.sub(lower, 1, 3) == "rp?" then
        local payload = string.match(string.sub(trimmed, 4), "^%s*(.-)%s*$") or ""
        return "recentProjects", payload
    elseif string.sub(lower, 1, 2) == "w?" then
        local payload = string.match(string.sub(trimmed, 3), "^%s*(.-)%s*$") or ""
        return "windows", payload
    elseif string.sub(lower, 1, 2) == "g?" then
        local payload = string.match(string.sub(trimmed, 3), "^%s*(.-)%s*$") or ""
        return "web", payload
    elseif string.sub(lower, 1, 5) == "kill?" then
        local payload = string.match(string.sub(trimmed, 6), "^%s*(.-)%s*$") or ""
        return "kill", payload
    elseif string.sub(lower, 1, 4) == "vol " or string.sub(lower, 1, 4) == "vol:" then
        local payload = string.match(string.sub(trimmed, 5), "^%s*(.-)%s*$") or ""
        return "volume", payload
    elseif string.sub(lower, 1, 4) == "bri " or string.sub(lower, 1, 4) == "bri:" then
        local payload = string.match(string.sub(trimmed, 5), "^%s*(.-)%s*$") or ""
        return "brightness", payload
    end

    -- Prefixos estilo vim :modo
    local colon_cmd, colon_arg = string.match(trimmed, "^:(%w+)%s*(.*)$")
    if colon_cmd then
        colon_cmd = string.lower(colon_cmd)
        local payload = colon_arg or ""
        if colon_cmd == "calc" or colon_cmd == "c" then
            return "calc", payload
        elseif colon_cmd == "cmd" or colon_cmd == "sh" then
            return "cmd", payload
        elseif colon_cmd == "win" or colon_cmd == "w" then
            return "windows", payload
        elseif colon_cmd == "web" or colon_cmd == "g" then
            return "web", payload
        elseif colon_cmd == "clip" or colon_cmd == "cb" then
            return "clipboard", payload
        elseif colon_cmd == "emoji" or colon_cmd == "em" then
            return "emoji", payload
        elseif colon_cmd == "snip" or colon_cmd == "sn" then
            return "snippets", payload
        elseif colon_cmd == "uc" then
            return "unicode", payload
        elseif colon_cmd == "rec" or colon_cmd == "rf" then
            return "recentFiles", payload
        elseif colon_cmd == "proj" or colon_cmd == "rp" then
            return "recentProjects", payload
        elseif colon_cmd == "files" or colon_cmd == "f" then
            return "files", payload
        elseif colon_cmd == "kill" or colon_cmd == "k" then
            return "kill", payload
        elseif colon_cmd == "vol" or colon_cmd == "volume" then
            return "volume", payload
        elseif colon_cmd == "bri" or colon_cmd == "brightness" then
            return "brightness", payload
        else
            -- : comando genérico é modo cmd
            return "cmd", string.sub(trimmed, 2)
        end
    end

    return "apps", trimmed
end

return Modes
