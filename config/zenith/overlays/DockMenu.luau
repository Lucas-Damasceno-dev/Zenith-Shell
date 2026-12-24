--!strict
-- Zenith Desktop Shell — Overlay DockMenu (Menu de Contexto do Dock)
-- Aberto via clique direito num ícone do dock ou no fundo (popup:toggle:DockMenu).
-- Ações: focar janelas, nova janela, fixar/desafixar e fechar todas as janelas.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Overlay = Zenith.import("core/overlay")
local Keys = Zenith.import("core/keys")
local DockPins = Zenith.import("core/dock_pins")

-- Layout e geometria
local PAD_Y = 28
local GAP = 10
local TITLE_H = 30
local BTN_H = 34
local LABEL_H = 16
local ITEM_H = 32
local EMPTY_H = 46
local LIST_GAP = 6
local WIDTH = 280
local MAX_MENU_H = 480

local function resolve_terminal(): string
    local configured = tostring(Store.get("services.terminal", "") or "")
    if configured ~= "" then
        return configured
    end
    local env_term = if type(Zenith.env) == "function" then Zenith.env("TERMINAL") else nil
    return if type(env_term) == "string" and env_term ~= "" then env_term else "foot"
end

Keys.on("dockmenu", function(key: string): any
    if key == "Escape" or key == "Esc" then
        Store.set("ephemeral:dock.kill_confirm", false)
        return "close"
    end
    return nil
end)

local function dock_window(card_node: any, win_h: number, is_prev: boolean)
    if is_prev then
        return card_node
    end
    local dock_pos = tostring(Store.get("dock.position", "bottom"))
    local dock_h = tonumber(Store.get("dock.height", 58)) or 58
    local win_anchor = if dock_pos == "top" or dock_pos == "left" or dock_pos == "right" then dock_pos else "bottom"
    local win_margins = if win_anchor == "top" then { top = dock_h + 8 }
        elseif win_anchor == "left" then { left = dock_h + 8 }
        elseif win_anchor == "right" then { right = dock_h + 8 }
        else { bottom = dock_h + 8 }
    return Zenith.Window({
        anchor = win_anchor, -- anchor = "bottom"
        margins = win_margins, -- margins = { bottom = dock_h + 8 }
        width = WIDTH,
        height = win_h,
        layer = "overlay",
        keyboard = "on_demand",
        ui_scale = Overlay.ui_scale(),
        children = { card_node },
    })
end

type AppInfo = {
    class: string,
    name: string?,
    exec: string?,
    icon: string?,
    is_pinned: boolean?,
}

type ClientInfo = {
    address: string,
    title: string?,
    class: string?,
    focused: boolean?,
}

local SAMPLE_APP: AppInfo = {
    class = "firefox",
    name = "Firefox",
    exec = "firefox",
    icon = "firefox",
    is_pinned = true,
}

local SAMPLE_CLIENTS: { ClientInfo } = {
    { address = "sample:1", title = "GitHub — Pull Requests", class = "firefox", focused = true },
    { address = "sample:2", title = "Zenith Shell Documentation", class = "firefox", focused = false },
}

local function detect_role(class: string, name: string?, exec: string?): string
    local text = string.lower(class .. " " .. (name or "") .. " " .. (exec or ""))
    local function has_any(needles: { string }): boolean
        for _, n in ipairs(needles) do
            if string.find(text, n, 1, true) then
                return true
            end
        end
        return false
    end

    if has_any({ "webbrowser", "browser", "chrome", "chromium", "firefox", "brave", "vivaldi", "opera", "edge", "zen", "librewolf" }) then
        return "browser"
    end
    if has_any({ "filemanager", "file manager", "files", "folder", "yazi", "floating-yazi", "nautilus", "thunar", "dolphin", "nemo", "pcmanfm" }) then
        return "filemanager"
    end
    if has_any({ "spotify", "spotube", "tidal", "deezer", "music" }) then
        return "musicstream"
    end
    if has_any({ "audiovideo", "media player", "player", "vlc", "mpv", "celluloid", "totem" }) then
        return "media"
    end
    if has_any({ "terminalemulator", "terminal", "foot", "kitty", "alacritty", "wezterm", "konsole" }) then
        return "terminal"
    end
    if has_any({ "code", "vscode", "codium", "sublime", "atom", "zed", "helix", "neovim", "texteditor", "ide" }) then
        return "editor"
    end
    if has_any({ "discord", "telegram", "signal", "element", "matrix", "slack", "teams", "whatsapp" }) then
        return "messenger"
    end
    if has_any({ "steam", "lutris", "heroic", "bottles", "game" }) then
        return "gaming"
    end
    if has_any({ "obs", "screenrecord", "screencapture", "kooha" }) then
        return "recorder"
    end
    return "generic"
end

-- Abre diretórios diretamente no `yazi` (TUI em `foot --app-id floating-yazi -e yazi`) e URIs especiais via `xdg-open`.
local function open_path(target: string): () -> ()
    return function()
        local is_uri = string.find(target, "://", 1, true) ~= nil
        if is_uri then
            Zenith.spawn("xdg-open", { target }, 3000)
            return
        end
        local home = (if type(Zenith.env) == "function" then Zenith.env("HOME") else nil)
            or ("/home/" .. tostring(if type(Zenith.user) == "function" then Zenith.user() else "lucas"))
        local resolved = if target == "~"
            then home
            elseif string.sub(target, 1, 2) == "~/"
            then home .. string.sub(target, 2)
            else target
        local term = resolve_terminal()
        if term == "foot" then
            Zenith.spawn("foot", { "--app-id", "floating-yazi", "-e", "yazi", resolved }, 3000)
        else
            Zenith.spawn(term, { "-e", "yazi", resolved }, 3000)
        end
    end
end

local function file_basename(path: string): string
    local base = string.match(path, "([^/]+)$") or path
    return base
end

local function file_icon(path: string): string
    local ext = string.lower(string.match(path, "%.([^%.]+)$") or "")
    if ext == "pdf" then
        return "file"
    elseif ext == "png" or ext == "jpg" or ext == "jpeg" or ext == "webp" or ext == "gif" or ext == "svg" then
        return "image"
    elseif ext == "mp3" or ext == "flac" or ext == "wav" or ext == "ogg" or ext == "m4a" then
        return "music"
    elseif ext == "mp4" or ext == "mkv" or ext == "avi" or ext == "webm" then
        return "video"
    elseif ext == "zip" or ext == "tar" or ext == "gz" or ext == "7z" then
        return "folder"
    elseif ext == "sh" or ext == "py" or ext == "lua" or ext == "luau" or ext == "rs" or ext == "js" or ext == "ts" then
        return "code"
    end
    return "file"
end

local function DockMenuOverlay(): any
    local is_prev = Overlay.is_preview()
    local raw_app = Store.get("ephemeral:dock.menu", nil)
    local app: AppInfo? = if is_prev then SAMPLE_APP elseif type(raw_app) == "table" then raw_app else nil

    local app_clients: { ClientInfo } = {}
    if is_prev then
        app_clients = SAMPLE_CLIENTS
    elseif app and app.class and app.class ~= "" then
        local ok, live_clients = pcall(function()
            local fn = if Zenith.Services and type(Zenith.Services.Clients) == "function" then Zenith.Services.Clients else nil
            if fn then
                return fn()
            end
            return {}
        end)
        if ok and type(live_clients) == "table" then
            local target_class = string.lower(app.class)
            for _, c in ipairs(live_clients) do
                if type(c) == "table" and type(c.class) == "string" and string.lower(c.class) == target_class then
                    table.insert(app_clients, {
                        address = tostring(c.address or ""),
                        title = if type(c.title) == "string" and c.title ~= "" then c.title else nil,
                        class = c.class,
                        focused = c.focused == true,
                    })
                end
            end
        end
    end

    if not app then
        local body: { any } = {
            Overlay.title("grid", "Dock"),
            Overlay.empty("grid", "Sem seleção"),
            Overlay.button("dock_menu_settings", "settings", "Configurações do dock", if is_prev then nil else function()
                Store.set("ui.settings.category", "dock")
                Zenith.action("popup:toggle:Settings")
            end, { grow = true }),
            Overlay.button("dock_menu_autohide", "pin", "Alternar ocultação", if is_prev then nil else function()
                if type(Zenith.action) == "function" then
                    Zenith.action("dock:toggle_autohide")
                else
                    Store.set("dock.autoHide", not Store.get("dock.autoHide", true))
                end
                Zenith.close()
            end, { grow = true }),
            Overlay.button("dock_menu_expose", "grid", "Visão geral (Exposé)", if is_prev then nil else function()
                Zenith.action("popup:toggle:Expose")
            end, { grow = true }),
            Overlay.button("dock_menu_scratchpad", "window", "Gaveta de Scratchpad", if is_prev then nil else function()
                Zenith.action("popup:toggle:Scratchpad")
            end, { grow = true }),
            Overlay.button("dock_menu_save_layout", "save", "Salvar layout da dock", if is_prev then nil else function()
                local pins = Store.get("dock.pinned", nil)
                if type(pins) == "table" then
                    Store.set("dock.saved_layout", pins)
                end
                Zenith.close()
            end, { grow = true }),
            Overlay.button("dock_menu_restore_layout", "refresh", "Restaurar layout da dock", if is_prev then nil else function()
                local saved = Store.get("dock.saved_layout", nil)
                if type(saved) == "table" then
                    Store.set("dock.pinned", saved)
                elseif type(DockPins.DEFAULT_PINNED) == "table" then
                    Store.set("dock.pinned", DockPins.DEFAULT_PINNED)
                end
                Zenith.close()
            end, { grow = true }),
        }
        local win_height = PAD_Y + TITLE_H + EMPTY_H + (6 * BTN_H) + (7 * GAP)
        local card = Zenith.Box({
            direction = "column",
            gap = GAP,
            width = WIDTH,
            height = win_height,
            padding = 14,
            background = Theme.background,
            border_width = 1,
            border_color = Theme.alpha(Theme.outline, 0.35),
            border_radius = Theme.radius.xl,
            children = body,
        })
        return dock_window(card, win_height, is_prev)
    end

    app = app :: any

    if app.class == "trash" then
        local is_confirmed = Store.get("ephemeral:dock.trash_confirm", false) == true
        local real_count = tonumber(Store.get("ephemeral:dock.trash_count", 0)) or 0
        local count_label = if is_prev then "2 itens" elseif real_count > 0 then string.format("%d itens", real_count) else "Vazia"
        local empty_label = if is_confirmed then "Confirmar esvaziamento" else "Esvaziar lixeira"

        local on_empty_action: any = if is_prev then nil else function()
            if is_confirmed then
                Store.set("ephemeral:dock.trash_confirm", false)
                Store.set("ephemeral:dock.trash_count", 0)
                pcall(function()
                    if type(Zenith.Services) == "table" then
                        local fn = (Zenith.Services :: any).EmptyTrash
                        if type(fn) == "function" then
                            fn()
                        end
                    end
                end)
                Zenith.close()
            else
                Store.set("ephemeral:dock.trash_confirm", true)
            end
        end

        local trash_body: { any } = {
            Overlay.title("trash", "Lixeira", count_label),
            Overlay.button("dock_menu_open_trash", "folder", "Abrir Lixeira", if is_prev then nil else open_path("trash:///"), { grow = true }),
            Overlay.button("dock_menu_empty_trash", "trash", empty_label, on_empty_action, { danger = true, grow = true }),
        }
        local win_height = PAD_Y + TITLE_H + (2 * BTN_H) + (2 * GAP)
        local card = Zenith.Box({
            direction = "column",
            gap = GAP,
            width = WIDTH,
            height = win_height,
            padding = 14,
            background = Theme.background,
            border_width = 1,
            border_color = Theme.alpha(Theme.outline, 0.35),
            border_radius = Theme.radius.xl,
            children = trash_body,
        })
        return dock_window(card, win_height, is_prev)
    end

    if app.class == "recent_files" then
        local raw_recent = Store.get("ephemeral:dock.recent_files", nil)
        local sample_recent = { "/home/lucas/Downloads/documento.pdf", "/home/lucas/Downloads/relatorio.docx", "/home/lucas/Downloads/captura.png" }
        local recent_list: { string } = if is_prev then sample_recent elseif type(raw_recent) == "table" then raw_recent else {}

        local recent_items: { any } = {}
        for i, file_path in ipairs(recent_list) do
            local base_name = file_basename(file_path)
            local icon_str = file_icon(file_path)
            table.insert(recent_items, Overlay.item("dock_recent_file_" .. tostring(i), {
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 8,
                    width = "100%",
                    children = {
                        Icons.node(icon_str, Theme.font.label, Theme.primary),
                        Zenith.Text({
                            text = base_name,
                            font_size = Theme.font.label,
                            color = Theme.text,
                            truncate = true,
                        }),
                    },
                }),
            }, {
                height = ITEM_H,
                tooltip = file_path,
                on_click = if is_prev then nil else open_path(file_path),
            }))
        end

        local recent_body: { any } = {
            Overlay.title("folder", "Recentes"),
        }

        local list_h = 0
        if #recent_items > 0 then
            list_h = #recent_items * ITEM_H + (#recent_items - 1) * LIST_GAP
            table.insert(recent_body, Zenith.Box({
                direction = "column",
                gap = LIST_GAP,
                width = "100%",
                children = recent_items,
            }))
        else
            table.insert(recent_body, Overlay.empty("folder", "Sem recentes"))
            list_h = EMPTY_H
        end

        table.insert(recent_body, Overlay.button("dock_menu_open_recent_mgr", "folder", "Gerenciador", if is_prev then nil else open_path("recent:///"), { grow = true }))

        local win_height = PAD_Y + TITLE_H + list_h + BTN_H + (3 * GAP)
        local card = Zenith.Box({
            direction = "column",
            gap = GAP,
            width = WIDTH,
            height = win_height,
            padding = 14,
            background = Theme.background,
            border_width = 1,
            border_color = Theme.alpha(Theme.outline, 0.35),
            border_radius = Theme.radius.xl,
            children = recent_body,
        })
        return dock_window(card, win_height, is_prev)
    end

    local app_name = tostring(app.name or app.class or "Aplicativo")
    local app_icon = tostring(app.icon or app.class or "grid")
    local title_node = Overlay.title(app_icon, app_name, app.class)
    local body: { any } = {}

    local sections_count = 1
    local content_height = TITLE_H

    -- Ações por papel do aplicativo (paridade Quickshell)
    local role = detect_role(app.class, app.name, app.exec)
    if role == "browser" then
        local private_flag = if string.find(string.lower(app.class .. " " .. (app.exec or "")), "firefox", 1, true) or string.find(string.lower(app.class), "zen", 1, true)
            then "--private-window"
            else "--incognito"
        local on_private: any = if is_prev then nil else ("launch:" .. (app.exec or app.class) .. " " .. private_flag)
        table.insert(body, Overlay.button("dock_menu_private_window", "eye", "Abrir janela privada", on_private, { grow = true }))
        sections_count += 1
        content_height += BTN_H
    elseif role == "filemanager" then
        table.insert(body, Overlay.button("dock_menu_folder_home", "home", "Pasta pessoal", if is_prev then nil else open_path("~"), { grow = true }))
        table.insert(body, Overlay.button("dock_menu_folder_downloads", "folder_down", "Downloads", if is_prev then nil else open_path("~/Downloads"), { grow = true }))
        table.insert(body, Overlay.button("dock_menu_folder_documents", "file", "Documentos", if is_prev then nil else open_path("~/Documents"), { grow = true }))
        table.insert(body, Overlay.button("dock_menu_folder_desktop", "monitor", "Área de trabalho", if is_prev then nil else open_path("~/Desktop"), { grow = true }))
        sections_count += 4
        content_height += 4 * BTN_H
    elseif role == "media" or role == "musicstream" then
        table.insert(body, Overlay.button("dock_menu_media_play", "media_play", "Reproduzir / Pausar", if is_prev then nil else "media:play_pause", { grow = true }))
        table.insert(body, Overlay.button("dock_menu_media_prev", "media_prev", "Faixa anterior", if is_prev then nil else "media:previous", { grow = true }))
        table.insert(body, Overlay.button("dock_menu_media_next", "media_next", "Próxima faixa", if is_prev then nil else "media:next", { grow = true }))
        sections_count += 3
        content_height += 3 * BTN_H
    elseif role == "editor" then
        table.insert(body, Overlay.button("dock_menu_open_home", "home", "Abrir pasta home", if is_prev then nil else ("launch:" .. (app.exec or app.class) .. " ~"), { grow = true }))
        sections_count += 1
        content_height += BTN_H
    elseif role == "gaming" then
        table.insert(body, Overlay.button("dock_menu_steam_library", "gamepad", "Biblioteca", if is_prev then nil else "launch:steam steam://open/games", { grow = true }))
        sections_count += 1
        content_height += BTN_H
    elseif role == "messenger" then
        table.insert(body, Overlay.button("dock_menu_messenger_bg", "eye", "Iniciar em segundo plano", if is_prev then nil else ("launch:" .. (app.exec or app.class) .. " --start-minimized"), { grow = true }))
        sections_count += 1
        content_height += BTN_H
    elseif role == "recorder" then
        table.insert(body, Overlay.button("dock_menu_record_start", "video", "Iniciar gravação", if is_prev then nil else "launch:obs --startrecording", { grow = true }))
        table.insert(body, Overlay.button("dock_menu_record_stream", "video", "Iniciar stream", if is_prev then nil else "launch:obs --startstreaming", { grow = true }))
        sections_count += 2
        content_height += 2 * BTN_H
    end

    if #app_clients > 0 then
        table.insert(body, Overlay.label("Janelas"))
        sections_count += 1
        content_height += LABEL_H

        local win_items: { any } = {}
        for i, client in ipairs(app_clients) do
            local win_title = client.title or app_name
            local win_addr = client.address
            local on_click_action: any = if is_prev then nil else ("focus:" .. win_addr)
            table.insert(win_items, Overlay.item("dock_menu_win_" .. tostring(i), {
                Zenith.Text({
                    text = win_title,
                    font_size = Theme.font.label,
                    color = Theme.text,
                    truncate = true,
                }),
            }, {
                height = ITEM_H,
                selected = client.focused,
                on_click = on_click_action,
            }))
        end

        local list_h = #app_clients * ITEM_H + (#app_clients - 1) * LIST_GAP
        table.insert(body, Zenith.Box({
            direction = "column",
            gap = LIST_GAP,
            width = "100%",
            children = win_items,
        }))
        sections_count += 1
        content_height += list_h

        if #app_clients > 1 then
            local on_next: any = if is_prev then nil else function()
                local cycle_key = "ephemeral:dock.cycle." .. string.lower(app.class)
                local cur_idx = tonumber(Store.get(cycle_key, 0)) or 1
                local next_idx = (cur_idx % #app_clients) + 1
                Store.set(cycle_key, next_idx)
                local target = app_clients[next_idx]
                if target and target.address ~= "" then
                    Zenith.dispatch("focuswindow", "address:" .. target.address)
                end
                Zenith.close()
            end
            table.insert(body, Overlay.button("dock_menu_next_win", "chevron_down", "Próxima janela", on_next, { grow = true }))
            sections_count += 1
            content_height += BTN_H

            local on_prev_win: any = if is_prev then nil else function()
                local cycle_key = "ephemeral:dock.cycle." .. string.lower(app.class)
                local cur_idx = tonumber(Store.get(cycle_key, 0)) or 1
                local prev_idx = if cur_idx > 1 then (cur_idx - 1) else #app_clients
                Store.set(cycle_key, prev_idx)
                local target = app_clients[prev_idx]
                if target and target.address ~= "" then
                    Zenith.dispatch("focuswindow", "address:" .. target.address)
                end
                Zenith.close()
            end
            table.insert(body, Overlay.button("dock_menu_prev_win", "chevron_up", "Janela anterior", on_prev_win, { grow = true }))
            sections_count += 1
            content_height += BTN_H
        end
    end

    if app.exec and app.exec ~= "" then
        local on_launch: any = if is_prev then nil else ("launch:" .. app.exec)
        table.insert(body, Overlay.button("dock_menu_new_window", "plus", "Nova janela", on_launch, { grow = true }))
        sections_count += 1
        content_height += BTN_H

        local term_bin = resolve_terminal()
        local on_term: any = if is_prev then nil else ("launch:" .. term_bin .. " -e " .. app.exec)
        table.insert(body, Overlay.button("dock_menu_terminal", "terminal", "Rodar no Terminal", on_term, { grow = true }))
        sections_count += 1
        content_height += BTN_H
    end

    local is_pinned = if app.is_pinned ~= nil then app.is_pinned else (type(DockPins.is_pinned) == "function" and DockPins.is_pinned(app.class))
    local pin_label = if is_pinned then "Desafixar do dock" else "Fixar no dock"
    local on_pin: any = if is_prev then nil else function()
        if type(DockPins.toggle_pin) == "function" then
            DockPins.toggle_pin(app.class, app.name, app.exec, app.icon)
        end
        Zenith.close()
    end
    table.insert(body, Overlay.button("dock_menu_toggle_pin", "pin", pin_label, on_pin, { grow = true }))
    sections_count += 1
    content_height += BTN_H

    if #app_clients > 0 then
        local on_min_all: any = if is_prev then nil else function()
            for _, client in ipairs(app_clients) do
                if client.address and client.address ~= "" then
                    Zenith.dispatch("movetoworkspacesilent", "special:minimized,address:" .. client.address)
                end
            end
            Zenith.close()
        end
        table.insert(body, Overlay.button("dock_menu_toggle_minimize", "pin", "Minimizar todas", on_min_all, { grow = true }))
        sections_count += 1
        content_height += BTN_H

        local on_toggle_float: any = if is_prev then nil else function()
            for _, client in ipairs(app_clients) do
                if client.address and client.address ~= "" then
                    Zenith.dispatch("togglefloating", "address:" .. client.address)
                end
            end
            Zenith.close()
        end
        table.insert(body, Overlay.button("dock_menu_toggle_floating", "layers", "Tornar flutuante", on_toggle_float, { grow = true }))
        sections_count += 1
        content_height += BTN_H

        local on_bring_ws: any = if is_prev then nil else function()
            for _, client in ipairs(app_clients) do
                if client.address and client.address ~= "" then
                    Zenith.dispatch("movetoworkspace", "e+0,address:" .. client.address)
                end
            end
            Zenith.close()
        end
        table.insert(body, Overlay.button("dock_menu_bring_ws", "chevron_left", "Trazer para workspace atual", on_bring_ws, { grow = true }))
        sections_count += 1
        content_height += BTN_H

        local on_move_empty_ws: any = if is_prev then nil else function()
            for _, client in ipairs(app_clients) do
                if client.address and client.address ~= "" then
                    Zenith.dispatch("movetoworkspace", "empty,address:" .. client.address)
                end
            end
            Zenith.close()
        end
        table.insert(body, Overlay.button("dock_menu_move_empty_ws", "layers", "Mover para novo workspace", on_move_empty_ws, { grow = true }))
        sections_count += 1
        content_height += BTN_H
    end

    if app.exec and app.exec ~= "" then
        local on_gpu: any = if is_prev then nil else ("launch:env DRI_PRIME=1 " .. (app.exec or app.class))
        table.insert(body, Overlay.button("dock_menu_gpu", "gpu", "Rodar com GPU dedicada", on_gpu, { grow = true }))
        sections_count += 1
        content_height += BTN_H
    end

    local on_shortcut_dir: any = if is_prev then nil else open_path("~/.local/share/applications")
    table.insert(body, Overlay.button("dock_menu_shortcut_dir", "folder", "Abrir pasta do atalho", on_shortcut_dir, { grow = true }))
    sections_count += 1
    content_height += BTN_H

    local on_copy_id: any = if is_prev then nil else ("copy:" .. app.class)
    table.insert(body, Overlay.button("dock_menu_copy_class", "copy", "Copiar ID da classe", on_copy_id, { grow = true }))
    sections_count += 1
    content_height += BTN_H

    if #app_clients > 0 then
        local on_close_all: any = if is_prev then nil else function()
            Store.set("ephemeral:dock.kill_confirm", false)
            for _, client in ipairs(app_clients) do
                if client.address and client.address ~= "" then
                    Zenith.dispatch("closewindow", "address:" .. client.address)
                end
            end
            Zenith.close()
        end
        -- Fallback dispatch:closewindow:address: para 1 janela ou teste estático
        if not is_prev and #app_clients == 1 and app_clients[1].address ~= "" then
            on_close_all = "dispatch:closewindow:address:" .. app_clients[1].address
        end
        table.insert(body, Overlay.button("dock_menu_close_all", "close", "Fechar todas as janelas", on_close_all, { danger = true, grow = true }))
        sections_count += 1
        content_height += BTN_H
    end

    -- Classe vem da janela (controlada pelo app): argv, nunca string de shell
    local is_kill_confirmed = Store.get("ephemeral:dock.kill_confirm", false) == true
    local on_kill: any = if is_prev then nil else function()
        if is_kill_confirmed then
            Store.set("ephemeral:dock.kill_confirm", false)
            Zenith.spawn("killall", { "-9", "--", app.class })
            Zenith.close()
        else
            Store.set("ephemeral:dock.kill_confirm", true)
        end
    end
    local kill_label = if is_kill_confirmed then "Confirmar?" else "Forçar encerramento (SIGKILL)"
    table.insert(body, Overlay.button("dock_menu_kill", "close", kill_label, on_kill, { danger = true, grow = true }))
    sections_count += 1
    content_height += BTN_H

    local win_height = PAD_Y + content_height + ((sections_count - 1) * GAP)
    local card_height = math.min(win_height, MAX_MENU_H)
    local card = Zenith.Box({
        direction = "column",
        gap = GAP,
        width = WIDTH,
        height = card_height,
        padding = 14,
        background = Theme.background,
        border_width = 1,
        border_color = Theme.alpha(Theme.outline, 0.35),
        border_radius = Theme.radius.xl,
        children = {
            title_node,
            Zenith.Box({
                id = "dock_menu_scroll",
                scroll_id = "dock_menu_scroll",
                direction = "column",
                gap = GAP,
                width = "100%",
                flex_grow = 1,
                flex_basis = 0,
                min_height = 0,
                overflow = "scroll",
                children = body,
            }),
        },
    })

    return dock_window(card, card_height, is_prev)
end

Overlay.register("DockMenu", DockMenuOverlay)
return DockMenuOverlay()
