--!strict
-- Zenith Desktop Shell — Overlay CheatSheet & Datasheet de Atalhos
-- Paridade visual e funcional estrita com overlays/CheatSheet.qml e shared/KeycapBadge.qml da Quickshell.
-- Deriva atalhos reais de `hyprctl binds -j` via Zenith.spawn com agrupamento inteligente por tags,
-- badges táteis de teclas (<kbd>), busca ao vivo, filtros por categoria e execução direta.

local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Store = Zenith.import("core/store")
local Keys = Zenith.import("core/keys")
local _Common = Zenith.import("bar/common")

export type ShortcutEntry = {
    mod: string,
    key: string,
    action: string,
    tag: string,
    body: string,
    dispatcher: string?,
    arg: string?,
}

export type CategoryDef = {
    id: string,
    name: string,
    icon: string,
    hint: string,
}

-- Constantes de layout
local PAD_Y = 28
local GAP = 10
local TITLE_H = 32
local NAV_H = 34
local SEARCH_H = 36
local TAGS_H = 28
local ITEM_H = 46
local LIST_GAP = 6
local EMPTY_H = 64
local MAX_VISIBLE_ITEMS = 7
local DEFAULT_WIDTH = 840

local QUERY_KEY = "ephemeral:cheatsheet.query"
local CAT_KEY = "ephemeral:cheatsheet.category"
local TAG_KEY = "ephemeral:cheatsheet.tag"
local BINDS_KEY = "ephemeral:cheatsheet.binds"
local BINDS_TS_KEY = "ephemeral:cheatsheet.binds_ts"

-- Categorias de referência do sistema
local CATEGORIES: { CategoryDef } = {
    { id = "hyprland", name = "Hyprland", icon = "󰣇", hint = "Atalhos reais extraídos dinamicamente do Hyprland" },
    { id = "zenith", name = "Zenith Shell", icon = "󰍹", hint = "Atalhos da interface desktop e overlays" },
    { id = "terminal", name = "Terminal", icon = "󰞷", hint = "Atalhos essenciais do terminal e shell" },
    { id = "neovim", name = "Neovim", icon = "󰕷", hint = "Comandos e navegação do editor Neovim" },
    { id = "tmux", name = "Tmux", icon = "󰓩", hint = "Atalhos do multiplexador tmux" },
    { id = "nixos", name = "NixOS", icon = "󱄅", hint = "Comandos de rebuild e manutenção NixOS" },
    { id = "antigravity", name = "Antigravity", icon = "󱚝", hint = "Comandos do assistente autônomo AGY" },
}

-- Normalizador de rótulos de teclas conforme shared/KeycapBadge.qml
local function normalize_token_name(name: string): string
    local lower = string.lower(name)
    if lower == "super" or lower == "mod" or lower == "mainmod" or lower == "super_l" or lower == "super_r" then
        return "SUPER"
    elseif lower == "ctrl" or lower == "control" then
        return "CTRL"
    elseif lower == "shift" then
        return "SHIFT"
    elseif lower == "alt" then
        return "ALT"
    elseif lower == "return" or lower == "enter" then
        return "󰌑 Enter"
    elseif lower == "escape" or lower == "esc" then
        return "Esc"
    elseif lower == "space" then
        return "󱁐 Space"
    elseif lower == "tab" then
        return "⇥ Tab"
    elseif lower == "backspace" then
        return "⌫"
    elseif lower == "left" then
        return "←"
    elseif lower == "right" then
        return "→"
    elseif lower == "up" then
        return "↑"
    elseif lower == "down" then
        return "↓"
    elseif lower == "equal" then
        return "="
    elseif lower == "minus" then
        return "-"
    end
    return name
end

-- Decomposição de ação em tag contextual e corpo (ex: "[Janelas] Fechar" -> "Janelas", "Fechar")
local function split_action_text(text: string): (string, string)
    local clean = string.gsub(text, "[%*_`]", "")
    local tag_match, body_match = string.match(clean, "^%[([^%]]+)%]%s*(.*)$")
    if tag_match and body_match then
        return string.gsub(tag_match, "^%s*(.-)%s*$", "%1"), string.gsub(body_match, "^%s*(.-)%s*$", "%1")
    end

    local lower = string.lower(clean)
    if string.find(lower, "workspace", 1, true) then
        return "Workspaces", clean
    elseif string.find(lower, "janela", 1, true) or string.find(lower, "window", 1, true) or string.find(lower, "fechar", 1, true) or string.find(lower, "flutuante", 1, true) or string.find(lower, "fullscreen", 1, true) then
        return "Janelas", clean
    elseif string.find(lower, "foco", 1, true) or string.find(lower, "mover", 1, true) or string.find(lower, "navega", 1, true) then
        return "Navegação", clean
    elseif string.find(lower, "volume", 1, true) or string.find(lower, "audio", 1, true) or string.find(lower, "mudo", 1, true) then
        return "Áudio", clean
    elseif string.find(lower, "terminal", 1, true) or string.find(lower, "browser", 1, true) or string.find(lower, "exec", 1, true) then
        return "Apps", clean
    elseif string.find(lower, "zenith", 1, true) or string.find(lower, "overlay", 1, true) or string.find(lower, "menu", 1, true) then
        return "Shell", clean
    end
    return "Geral", clean
end

-- Parser de JSON para saída de `hyprctl -j binds`
local function parse_hyprctl_binds(raw: string): { ShortcutEntry }
    local entries: { ShortcutEntry } = {}
    local seen: { [string]: boolean } = {}

    for block in string.gmatch(raw, "%b{}") do
        local mouse = string.match(block, '"mouse":%s*(%a+)')
        local key = string.match(block, '"key":%s*"([^"]*)"') or ""
        if mouse ~= "true" and key ~= "" and not string.match(key, "^mouse:") and not string.match(key, "^switch:") then
            local modmask = tonumber(string.match(block, '"modmask":%s*(%d+)')) or 0
            local dispatcher = string.match(block, '"dispatcher":%s*"([^"]*)"') or ""
            local arg = string.match(block, '"arg":%s*"([^"]*)"') or ""
            local desc = string.match(block, '"description":%s*"([^"]*)"') or ""
            local submap = string.match(block, '"submap":%s*"([^"]*)"') or ""

            local mods: { string } = {}
            if bit32.band(modmask, 64) ~= 0 then
                table.insert(mods, "SUPER")
            end
            if bit32.band(modmask, 8) ~= 0 then
                table.insert(mods, "ALT")
            end
            if bit32.band(modmask, 4) ~= 0 then
                table.insert(mods, "CTRL")
            end
            if bit32.band(modmask, 1) ~= 0 then
                table.insert(mods, "SHIFT")
            end
            local mod_str = table.concat(mods, " + ")

            local action = ""
            if submap ~= "" and mod_str == "" then
                if dispatcher == "submap" and arg == "reset" then
                    action = ""
                else
                    action = string.format("[Submap: %s] %s %s", submap, dispatcher, arg)
                end
            elseif desc ~= "" then
                action = desc
            elseif dispatcher ~= "" then
                action = dispatcher .. (if arg ~= "" then (" " .. arg) else "")
            end

            if action ~= "" then
                -- Humanização estrita conforme get_cheatsheets.py
                if string.find(action, "wpctl set-volume.-5%%+", 1) then
                    action = "[Áudio] Volume: Aumentar (+5%)"
                elseif string.find(action, "wpctl set-volume.-5%%-", 1) then
                    action = "[Áudio] Volume: Diminuir (-5%)"
                elseif string.find(action, "wpctl set-mute", 1) then
                    action = "[Áudio] Alternar Mudo"
                elseif string.find(action, "zenith toggle", 1) then
                    local target = string.match(action, "zenith toggle%s+([%w_]+)") or "Menu"
                    action = "[Zenith] Alternar " .. target
                elseif dispatcher == "workspace" then
                    action = "[Workspaces] Mudar para Workspace " .. arg
                elseif dispatcher == "movetoworkspace" then
                    action = "[Workspaces] Mover janela para Workspace " .. arg
                elseif dispatcher == "movetoworkspacesilent" then
                    action = "[Workspaces] Mover silencioso para Workspace " .. arg
                elseif dispatcher == "togglespecialworkspace" then
                    action = "[Workspaces] Alternar Workspace Especial (Scratchpad)"
                elseif dispatcher == "killactive" then
                    action = "[Janelas] Fechar janela ativa"
                elseif dispatcher == "togglefloating" then
                    action = "[Janelas] Alternar modo flutuante"
                elseif dispatcher == "fullscreen" then
                    action = "[Janelas] Alternar tela cheia"
                elseif dispatcher == "movefocus" then
                    action = "[Navegação] Mover foco para " .. arg
                elseif dispatcher == "swapwindow" then
                    action = "[Janelas] Trocar janela para " .. arg
                elseif dispatcher == "splitratio" then
                    action = "[Layout] Ajustar proporção (" .. arg .. ")"
                end

                local tag, body = split_action_text(action)
                local sig = string.lower(mod_str .. ":" .. key)
                if not seen[sig] then
                    seen[sig] = true
                    table.insert(entries, {
                        mod = mod_str,
                        key = key,
                        action = action,
                        tag = tag,
                        body = body,
                        dispatcher = dispatcher,
                        arg = arg,
                    })
                end
            end
        end
    end
    return entries
end

-- Amostras determinísticas para testes e modo prévia (Overlay.is_preview)
local SAMPLE_HYPRLAND_BINDS: { ShortcutEntry } = {
    { mod = "SUPER", key = "q", action = "[Apps] Abrir Terminal", tag = "Apps", body = "Abrir Terminal", dispatcher = "exec", arg = "foot" },
    { mod = "SUPER", key = "c", action = "[Janelas] Fechar janela ativa", tag = "Janelas", body = "Fechar janela ativa", dispatcher = "killactive", arg = "" },
    { mod = "SUPER", key = "v", action = "[Janelas] Alternar modo flutuante", tag = "Janelas", body = "Alternar modo flutuante", dispatcher = "togglefloating", arg = "" },
    { mod = "SUPER", key = "f", action = "[Janelas] Alternar tela cheia", tag = "Janelas", body = "Alternar tela cheia", dispatcher = "fullscreen", arg = "" },
    { mod = "SUPER", key = "Space", action = "[Shell] Abrir Lançador de Aplicativos", tag = "Shell", body = "Abrir Lançador de Aplicativos", dispatcher = "exec", arg = "zenith toggle Launcher" },
    { mod = "SUPER", key = "Tab", action = "[Workspaces] Alternar Seletor de Workspaces", tag = "Workspaces", body = "Alternar Seletor de Workspaces", dispatcher = "exec", arg = "zenith toggle WorkspaceSwitcher" },
    { mod = "SUPER", key = "1", action = "[Workspaces] Mudar para Workspace 1", tag = "Workspaces", body = "Mudar para Workspace 1", dispatcher = "workspace", arg = "1" },
    { mod = "SUPER", key = "2", action = "[Workspaces] Mudar para Workspace 2", tag = "Workspaces", body = "Mudar para Workspace 2", dispatcher = "workspace", arg = "2" },
    { mod = "SUPER", key = "3", action = "[Workspaces] Mudar para Workspace 3", tag = "Workspaces", body = "Mudar para Workspace 3", dispatcher = "workspace", arg = "3" },
    { mod = "SUPER + SHIFT", key = "1", action = "[Workspaces] Mover janela para Workspace 1", tag = "Workspaces", body = "Mover janela para Workspace 1", dispatcher = "movetoworkspace", arg = "1" },
    { mod = "SUPER", key = "h", action = "[Navegação] Mover foco para esquerda", tag = "Navegação", body = "Mover foco para esquerda", dispatcher = "movefocus", arg = "l" },
    { mod = "SUPER", key = "l", action = "[Navegação] Mover foco para direita", tag = "Navegação", body = "Mover foco para direita", dispatcher = "movefocus", arg = "r" },
    { mod = "SUPER", key = "k", action = "[Navegação] Mover foco para cima", tag = "Navegação", body = "Mover foco para cima", dispatcher = "movefocus", arg = "u" },
    { mod = "SUPER", key = "j", action = "[Navegação] Mover foco para baixo", tag = "Navegação", body = "Mover foco para baixo", dispatcher = "movefocus", arg = "d" },
}

-- Catálogo de atalhos estáticos das outras categorias para referência completa
local STATIC_SHEETS: { [string]: { ShortcutEntry } } = {
    zenith = {
        { mod = "SUPER", key = "Space", action = "[Shell] Abrir Lançador de Aplicativos (Launcher)", tag = "Shell", body = "Abrir Lançador de Aplicativos (Launcher)" },
        { mod = "SUPER", key = "Tab", action = "[Janelas] Seletor de Workspaces (WorkspaceSwitcher)", tag = "Janelas", body = "Seletor de Workspaces (WorkspaceSwitcher)" },
        { mod = "SUPER", key = "v", action = "[Clipboard] Histórico da Área de Transferência", tag = "Clipboard", body = "Histórico da Área de Transferência" },
        { mod = "SUPER", key = "n", action = "[Notificações] Painel Central de Notificações", tag = "Notificações", body = "Painel Central de Notificações" },
        { mod = "SUPER", key = "b", action = "[Bluetooth] Adaptador e Dispositivos Bluetooth", tag = "Bluetooth", body = "Adaptador e Dispositivos Bluetooth" },
        { mod = "SUPER", key = "a", action = "[Áudio] Mixer de Volume e Saídas de Som", tag = "Áudio", body = "Mixer de Volume e Saídas de Som" },
        { mod = "SUPER", key = "m", action = "[Mídia] Controle e Metadados MPRIS2", tag = "Mídia", body = "Controle e Metadados MPRIS2" },
        { mod = "SUPER", key = "p", action = "[Energia] Menu de Sessão e Desligamento", tag = "Energia", body = "Menu de Sessão e Desligamento" },
        { mod = "SUPER", key = "s", action = "[Configurações] Abrir Painel de Configurações", tag = "Configurações", body = "Abrir Painel de Configurações" },
    },
    terminal = {
        { mod = "CTRL + SHIFT", key = "c", action = "[Clipboard] Copiar seleção do terminal", tag = "Clipboard", body = "Copiar seleção do terminal" },
        { mod = "CTRL + SHIFT", key = "v", action = "[Clipboard] Colar no terminal", tag = "Clipboard", body = "Colar no terminal" },
        { mod = "CTRL", key = "r", action = "[Histórico] Busca reversa interativa (fzf / zsh)", tag = "Histórico", body = "Busca reversa interativa (fzf / zsh)" },
        { mod = "CTRL", key = "l", action = "[Tela] Limpar buffer da tela do terminal", tag = "Tela", body = "Limpar buffer da tela do terminal" },
        { mod = "CTRL", key = "c", action = "[Processo] Interromper comando ativo (SIGINT)", tag = "Processo", body = "Interromper comando ativo (SIGINT)" },
        { mod = "CTRL", key = "z", action = "[Processo] Suspender para segundo plano (SIGTSTP)", tag = "Processo", body = "Suspender para segundo plano (SIGTSTP)" },
        { mod = "CTRL", key = "d", action = "[Terminal] Enviar EOF e fechar sessão", tag = "Terminal", body = "Enviar EOF e fechar sessão" },
        { mod = "ALT", key = ".", action = "[Histórico] Inserir último argumento do comando anterior", tag = "Histórico", body = "Inserir último argumento anterior" },
    },
    neovim = {
        { mod = "Space", key = "f + f", action = "[Busca] Localizar arquivos no projeto (Telescope)", tag = "Busca", body = "Localizar arquivos no projeto (Telescope)" },
        { mod = "Space", key = "f + g", action = "[Busca] Pesquisa textual live grep no repositório", tag = "Busca", body = "Pesquisa textual live grep" },
        { mod = "Space", key = "e", action = "[Navegação] Alternar árvore de arquivos (Neo-tree)", tag = "Navegação", body = "Alternar árvore de arquivos" },
        { mod = "", key = "g + d", action = "[LSP] Ir para definição do símbolo sob o cursor", tag = "LSP", body = "Ir para definição do símbolo" },
        { mod = "", key = "g + r", action = "[LSP] Listar todas as referências do símbolo", tag = "LSP", body = "Listar referências do símbolo" },
        { mod = "", key = "K", action = "[LSP] Exibir documentação de tipo (Hover doc)", tag = "LSP", body = "Exibir documentação de tipo" },
        { mod = "", key = ":w", action = "[Buffer] Salvar alterações no arquivo atual", tag = "Buffer", body = "Salvar alterações no arquivo atual" },
        { mod = "", key = ":q", action = "[Janela] Fechar buffer ou sair do editor", tag = "Janela", body = "Fechar buffer ou sair do editor" },
    },
    tmux = {
        { mod = "CTRL + a", key = "c", action = "[Janelas] Criar nova janela no tmux", tag = "Janelas", body = "Criar nova janela no tmux" },
        { mod = "CTRL + a", key = "%", action = "[Painéis] Dividir painel verticalmente", tag = "Painéis", body = "Dividir painel verticalmente" },
        { mod = "CTRL + a", key = '"', action = "[Painéis] Dividir painel horizontalmente", tag = "Painéis", body = "Dividir painel horizontalmente" },
        { mod = "CTRL + a", key = "z", action = "[Painéis] Alternar zoom máximo do painel ativo", tag = "Painéis", body = "Alternar zoom do painel ativo" },
        { mod = "CTRL + a", key = "d", action = "[Sessão] Desanexar sessão ativa (Detach)", tag = "Sessão", body = "Desanexar sessão ativa" },
        { mod = "CTRL + a", key = "[", action = "[Cópia] Entrar no modo de rolagem e seleção", tag = "Cópia", body = "Entrar no modo de rolagem e seleção" },
    },
    nixos = {
        { mod = "", key = "nh os switch", action = "[Sistema] Aplicar configuração e atualizar sistema", tag = "Sistema", body = "Aplicar configuração (Switch)" },
        { mod = "", key = "nh os test", action = "[Sistema] Testar configuração sem gravar no boot", tag = "Sistema", body = "Testar configuração sem gravar no boot" },
        { mod = "", key = "nix flake update", action = "[Flakes] Atualizar lockfile de dependências", tag = "Flakes", body = "Atualizar lockfile do flake" },
        { mod = "", key = "nh clean all", action = "[Limpeza] Limpar gerações antigas e lixo (GC)", tag = "Limpeza", body = "Limpar gerações antigas (GC)" },
        { mod = "", key = "just gate", action = "[Qualidade] Executar suíte de testes e validação", tag = "Qualidade", body = "Executar suíte de testes e validação" },
    },
    antigravity = {
        { mod = "", key = "agy run", action = "[Agente] Executar tarefa com modelo autônomo", tag = "Agente", body = "Executar tarefa com modelo autônomo" },
        { mod = "", key = "agy profile", action = "[Perfil] Alternar perfil de quota de IA ativo", tag = "Perfil", body = "Alternar perfil de quota de IA ativo" },
        { mod = "", key = "agy gate", action = "[Qualidade] Validar sanidade de branches e worktrees", tag = "Qualidade", body = "Validar sanidade de branches" },
        { mod = "", key = "agy memory", action = "[Memória] Consultar notas semânticas do ai-memory", tag = "Memória", body = "Consultar notas semânticas" },
    },
}

-- Dispara atualização assíncrona de `hyprctl binds -j`
local function refresh_hyprland_binds()
    if Overlay.is_preview() then
        return
    end
    local now = os.time()
    local last_ts = tonumber(Store.get(BINDS_TS_KEY, 0)) or 0
    if now - last_ts < 3 then
        return
    end
    Store.set(BINDS_TS_KEY, now)
    local native_binds = (Zenith.Services :: any).HyprKeybinds
    if type(native_binds) == "function" then
        native_binds():andThen(function(raw_json: any): any
            if type(raw_json) == "string" and raw_json ~= "" then
                local parsed = parse_hyprctl_binds(raw_json)
                if #parsed > 0 then
                    Store.set(BINDS_KEY, parsed)
                end
            end
            return nil
        end)
        return
    end
    local p = Zenith.spawn("hyprctl", { "-j", "binds" }, 3000)
    p:andThen(function(res: any): any
        local stdout = if type(res) == "table" and type(res.stdout) == "string" then res.stdout else ""
        if stdout ~= "" then
            local parsed = parse_hyprctl_binds(stdout)
            if #parsed > 0 then
                Store.set(BINDS_KEY, parsed)
            end
        end
        return nil
    end)
end

-- Componente de crachá de tecla tátil (<kbd> KeycapBadge)
local function render_keycap_badge(mod_str: string, key_str: string): any
    local tokens: { { text: string, is_mod: boolean } } = {}

    local raw_mod = string.gsub(mod_str or "", "^%s*(.-)%s*$", "%1")
    local raw_key = string.gsub(key_str or "", "^%s*(.-)%s*$", "%1")

    if raw_mod ~= "" then
        for part in string.gmatch(raw_mod, "[^%s%+]+") do
            table.insert(tokens, { text = normalize_token_name(part), is_mod = true })
        end
    end

    if raw_key ~= "" then
        table.insert(tokens, { text = normalize_token_name(raw_key), is_mod = false })
    end

    local children: { any } = {}
    for i, tok in ipairs(tokens) do
        local is_super = string.find(tok.text, "SUPER", 1, true) ~= nil
        local bg_color = if is_super then Theme.primary_container else Theme.surface_container_high
        local border_color = if is_super then Theme.primary else Theme.hairline
        local text_color = if is_super then Theme.primary else Theme.text

        table.insert(children, Zenith.Box({
            direction = "row",
            align_items = "center",
            justify_content = "center",
            height = 22,
            padding = { horizontal = 6, vertical = 2 },
            border_radius = Theme.radius.sm,
            background = bg_color,
            gradient = if is_super then Theme.gradient("soft") else Theme.gradient("control"),
            border_width = 1,
            border_color = border_color,
            children = {
                Zenith.Text({
                    text = tok.text,
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    font_family = Theme.mono,
                    color = text_color,
                }),
            },
        }))

        if i < #tokens then
            table.insert(children, Zenith.Text({
                text = "+",
                font_size = Theme.font.caption,
                font_weight = "bold",
                color = Theme.text_muted,
            }))
        end
    end

    return Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 4,
        children = children,
    })
end

-- Handler de atalhos de teclado do overlay (Keys.on)
Keys.on("cheatsheet", function(key: string, mods: any): any
    if (key == "f" or key == "F") and mods and mods.ctrl then
        return "focus:cheatsheet_search_input"
    elseif key == "/" and (not mods or not mods.input) then
        return "focus:cheatsheet_search_input"
    elseif key == "Escape" or key == "Esc" then
        local q = tostring(Store.get(QUERY_KEY, "") or "")
        local tag = tostring(Store.get(TAG_KEY, "") or "")
        if #q > 0 or #tag > 0 then
            Store.set(QUERY_KEY, "")
            Store.set(TAG_KEY, "")
            return true
        end
        return "close"
    elseif key == "Tab" and (not mods or not mods.input) then
        local cur_cat = tostring(Store.get(CAT_KEY, "hyprland"))
        local cur_idx = 1
        for i, c in ipairs(CATEGORIES) do
            if c.id == cur_cat then
                cur_idx = i
                break
            end
        end
        local dir = if mods and mods.shift then -1 else 1
        local next_idx = ((cur_idx - 1 + dir + #CATEGORIES) % #CATEGORIES) + 1
        Store.set(CAT_KEY, CATEGORIES[next_idx].id)
        Store.set(TAG_KEY, "")
        return true
    elseif string.match(key, "^[1-7]$") and (not mods or not mods.input) then
        local idx = tonumber(key) or 1
        if idx >= 1 and idx <= #CATEGORIES then
            Store.set(CAT_KEY, CATEGORIES[idx].id)
            Store.set(TAG_KEY, "")
            return true
        end
    end
    return nil
end)

local function CheatSheetOverlay(): any
    local is_preview = Overlay.is_preview()
    refresh_hyprland_binds()

    local active_cat = tostring(Store.get(CAT_KEY, "hyprland"))
    local active_tag = tostring(Store.get(TAG_KEY, ""))
    local query = string.lower((string.gsub(tostring(Store.get(QUERY_KEY, "") or ""), "^%s*(.-)%s*$", "%1")))

    -- Resolução das entradas da categoria ativa (SAMPLE_HYPRLAND_BINDS somente em Overlay.is_preview)
    local raw_entries: { ShortcutEntry } = {}
    if active_cat == "hyprland" then
        if is_preview then
            raw_entries = SAMPLE_HYPRLAND_BINDS
        else
            local dynamic = Store.get(BINDS_KEY, nil)
            if type(dynamic) == "table" and #dynamic > 0 then
                raw_entries = dynamic
            else
                raw_entries = {}
            end
        end
    else
        raw_entries = STATIC_SHEETS[active_cat] or {}
    end

    -- Extração de tags disponíveis na categoria
    local tag_counts: { [string]: number } = {}
    local unique_tags: { string } = {}
    for _, e in ipairs(raw_entries) do
        local t = e.tag
        if t ~= "" then
            if not tag_counts[t] then
                tag_counts[t] = 0
                table.insert(unique_tags, t)
            end
            tag_counts[t] += 1
        end
    end
    table.sort(unique_tags)

    -- Filtragem por tag e busca textual
    local filtered: { ShortcutEntry } = {}
    for _, e in ipairs(raw_entries) do
        local match_tag = (active_tag == "") or (e.tag == active_tag)
        local match_query = true

        if query ~= "" then
            local haystack = string.lower(string.format("%s %s %s %s %s", e.mod, e.key, e.action, e.tag, e.body))
            for word in string.gmatch(query, "%S+") do
                if not string.find(haystack, word, 1, true) then
                    match_query = false
                    break
                end
            end
        end

        if match_tag and match_query then
            table.insert(filtered, e)
        end
    end

    -- ── 1. Top Bar: Título e Identidade do CheatSheet ──
    local header_row = Overlay.title(
        "󰣇",
        "CheatSheet & Atalhos",
        string.format("Referência do sistema • %d atalhos disponíveis", #filtered),
        true
    )

    -- ── 2. Category Switcher (Abas / Pílulas de categorias) ──
    local cat_buttons: { any } = {}
    for i, c in ipairs(CATEGORIES) do
        local is_selected = (c.id == active_cat)
        table.insert(cat_buttons, Zenith.Box({
            id = "cat_btn_" .. c.id,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 6,
            height = NAV_H,
            padding = { horizontal = 10, vertical = 4 },
            border_radius = Theme.radius.sm,
            background = if is_selected then Theme.primary else Theme.surface_container_low,
            gradient = if is_selected then Theme.gradient("accent") else nil,
            border_width = 1,
            border_color = if is_selected then Theme.primary else Theme.hairline,
            hover_background = if is_selected then Theme.primary else Theme.surface_container_high,
            hover_border_color = if is_selected then nil else Theme.alpha(Theme.outline, 0.42),
            cursor = "pointer",
            tooltip = c.hint,
            on_click = function()
                Store.set(CAT_KEY, c.id)
                Store.set(TAG_KEY, "")
            end,
            children = {
                Zenith.Text({
                    text = c.icon,
                    font_size = Theme.font.body,
                    color = if is_selected then Theme.on_primary else Theme.primary,
                }),
                Zenith.Text({
                    text = c.name,
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    color = if is_selected then Theme.on_primary else Theme.text,
                }),
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    width = 16,
                    height = 16,
                    border_radius = Theme.radius.xs,
                    background = if is_selected then Theme.alpha(Theme.on_primary, 0.22) else Theme.surface_container_high,
                    gradient = if is_selected then nil else Theme.gradient("control"),
                    border_width = 1,
                    border_color = if is_selected then Theme.alpha(Theme.on_primary, 0.3) else Theme.hairline,
                    children = {
                        Zenith.Text({
                            text = tostring(i),
                            font_size = Theme.font.caption,
                            font_weight = "bold",
                            font_family = Theme.mono,
                            color = if is_selected then Theme.on_primary else Theme.text_muted,
                        }),
                    },
                }),
            },
        }))
    end

    local categories_bar = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 6,
        width = "100%",
        wrap = true,
        children = cat_buttons,
    })

    -- ── 3. Search Bar & Tag Chips Row ──
    local search_box = Overlay.search(
        "cheatsheet_search_input",
        QUERY_KEY,
        "Buscar por tecla, comando, tag ou descrição..."
    )

    local tag_chips: { any } = {}
    local is_all = (active_tag == "")
    table.insert(tag_chips, Zenith.Box({
        id = "tag_chip_all",
        direction = "row",
        align_items = "center",
        justify_content = "center",
        height = TAGS_H,
        padding = { horizontal = 10, vertical = 2 },
        border_radius = Theme.radius.full,
        background = if is_all then Theme.primary_container else Theme.surface_container_low,
        border_width = 1,
        border_color = if is_all then Theme.primary else Theme.hairline,
        hover_background = Theme.surface_container_high,
        hover_border_color = if is_all then nil else Theme.alpha(Theme.outline, 0.42),
        cursor = "pointer",
        on_click = function()
            Store.set(TAG_KEY, "")
        end,
        children = {
            Zenith.Text({
                text = "Todos",
                font_size = Theme.font.caption,
                font_weight = "bold",
                color = if is_all then Theme.primary else Theme.text_muted,
            }),
        },
    }))

    for _, tag in ipairs(unique_tags) do
        local is_cur_tag = (active_tag == tag)
        local count = tag_counts[tag] or 0
        table.insert(tag_chips, Zenith.Box({
            id = "tag_chip_" .. tag,
            direction = "row",
            align_items = "center",
            justify_content = "center",
            gap = 4,
            height = TAGS_H,
            padding = { horizontal = 10, vertical = 2 },
            border_radius = Theme.radius.full,
            background = if is_cur_tag then Theme.primary_container else Theme.surface_container_low,
            border_width = 1,
            border_color = if is_cur_tag then Theme.primary else Theme.hairline,
            hover_background = Theme.surface_container_high,
            hover_border_color = if is_cur_tag then nil else Theme.alpha(Theme.outline, 0.42),
            cursor = "pointer",
            on_click = function()
                Store.set(TAG_KEY, if is_cur_tag then "" else tag)
            end,
            children = {
                Zenith.Text({
                    text = tag,
                    font_size = Theme.font.caption,
                    font_weight = if is_cur_tag then "bold" else "normal",
                    color = if is_cur_tag then Theme.primary else Theme.text,
                }),
                Zenith.Text({
                    text = string.format("(%d)", count),
                    font_size = Theme.font.caption,
                    font_family = Theme.mono,
                    color = if is_cur_tag then Theme.primary else Theme.text_muted,
                }),
            },
        }))
    end

    local tags_row = Zenith.Box({
        direction = "row",
        align_items = "center",
        gap = 6,
        width = "100%",
        wrap = true,
        children = tag_chips,
    })

    -- ── 4. Main Shortcuts List ──
    local list_items: { any } = {}
    for idx, entry in ipairs(filtered) do
        local card_children: { any } = {
            -- Coluna esquerda: Badges táteis das teclas (<kbd>)
            Zenith.Box({
                direction = "row",
                align_items = "center",
                flex_shrink = 0,
                width = 240,
                children = {
                    render_keycap_badge(entry.mod, entry.key),
                },
            }),
            -- Coluna central: Badge de tag + Descrição legível
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 8,
                flex_grow = 1,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        justify_content = "center",
                        padding = { horizontal = 6, vertical = 2 },
                        border_radius = Theme.radius.xs,
                        background = Theme.surface_container_high,
                        border_width = 1,
                        border_color = Theme.hairline,
                        children = {
                            Zenith.Text({
                                text = entry.tag,
                                font_size = Theme.font.caption,
                                font_weight = "bold",
                                color = Theme.primary,
                            }),
                        },
                    }),
                    Zenith.Text({
                        text = entry.body,
                        font_size = Theme.font.body,
                        font_weight = "bold",
                        color = Theme.text,
                        truncate = true,
                    }),
                },
            }),
            -- Coluna direita: Ações rápidas (Executar ou Copiar)
            Zenith.Box({
                direction = "row",
                align_items = "center",
                gap = 6,
                flex_shrink = 0,
                children = {
                    Overlay.icon_button(
                        "copy_btn_" .. tostring(idx),
                        "󰆏",
                        function()
                            local full_key = (if entry.mod ~= "" then (entry.mod .. " + ") else "") .. entry.key
                            if not is_preview then
                                Zenith.spawn("wl-copy", { full_key }, 2000)
                            end
                        end,
                        "Copiar atalho"
                    ),
                },
            }),
        }

        -- Se houver dispatcher do Hyprland suportado, adiciona botão de execução imediata
        if active_cat == "hyprland" and entry.dispatcher and entry.dispatcher ~= "" and entry.dispatcher ~= "submap" then
            table.insert(card_children[3].children, Overlay.icon_button(
                "exec_btn_" .. tostring(idx),
                "󰐊",
                function()
                    if not is_preview then
                        Zenith.dispatch(entry.dispatcher :: string, entry.arg or "")
                        Zenith.action("popup:close")
                    end
                end,
                "Executar ação agora"
            ))
        end

        table.insert(list_items, Zenith.Box({
            id = "shortcut_item_" .. tostring(idx),
            direction = "row",
            align_items = "center",
            justify_content = "space_between",
            width = "100%",
            height = ITEM_H,
            padding = { horizontal = 12, vertical = 6 },
            border_radius = Theme.radius.md,
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.hairline,
            hover_background = Theme.surface_container_high,
            hover_border_color = Theme.alpha(Theme.outline, 0.42),
            children = card_children,
        }))
    end

    local body: { any } = {
        header_row,
        categories_bar,
        search_box,
        tags_row,
    }

    if #raw_entries == 0 then
        table.insert(body, Overlay.empty("󰅌", "Carregando atalhos do sistema..."))
    elseif #filtered == 0 then
        table.insert(body, Overlay.empty("󰍉", "Nenhum atalho corresponde aos filtros"))
    else
        table.insert(body, Overlay.list("cheatsheet_scroll", list_items))
    end

    -- Cálculo de altura proporcional estável
    local visible_count = math.max(1, math.min(#filtered, MAX_VISIBLE_ITEMS))
    local list_h = if #filtered == 0
        then EMPTY_H
        else (visible_count * ITEM_H + (visible_count - 1) * LIST_GAP)

    local win_height = PAD_Y + TITLE_H + NAV_H + SEARCH_H + TAGS_H + (5 * GAP) + list_h

    return Overlay.window({
        side = "center",
        width = DEFAULT_WIDTH,
        height = win_height,
        focus = "cheatsheet_search_input",
    }, body)
end

Overlay.register("CheatSheet", CheatSheetOverlay)
return CheatSheetOverlay()
