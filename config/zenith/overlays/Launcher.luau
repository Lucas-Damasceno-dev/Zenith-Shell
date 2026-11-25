--!strict
-- Zenith Desktop Shell — Application Launcher (Cápsula Flutuante em Lista com Prévia Lateral)
-- Busca rápida, barra de modos, categorias, ícones nativos, execução de aplicativos e painel de prévia

local Store = Zenith.import("core/store")
local Overlay = Zenith.import("core/overlay")
local Theme = Zenith.import("core/theme")
local Keys = Zenith.import("core/keys")
local Calc = Zenith.import("launcher/calc")
local Apps = Zenith.import("launcher/apps")
local Windows = Zenith.import("launcher/windows")
local View = Zenith.import("launcher/view")
local Modes = Zenith.import("launcher/modes")
local Emojis = Zenith.import("launcher/emojis")
local Snippets = Zenith.import("launcher/snippets")
local Unicode = Zenith.import("launcher/unicode")
local Preview = Zenith.import("launcher/preview")
local Common = Zenith.import("bar/common")
local Recent = Zenith.import("launcher/recent")

type Category = { id: string, label: string, icon: string, pattern: string? }
type PreviewContext = {
    type: string,
    data: any,
    is_preview: boolean,
    matching_windows: { any }?,
}

local CATEGORIES: { Category } = Apps.CATEGORIES
local evaluate_calc = Calc.evaluate_calc
local _sanitize_copy_val = Calc.sanitize_copy_val
local url_encode = Calc.url_encode
local filter_and_sort_windows = Windows.filter_and_sort_windows
local build_window_item = Windows.build_window_item

local function set_active_category(cat_id: string)
    Store.set("ui.launcher.category", cat_id)
    Store.set("selected_index", 1)
    if type((Zenith :: any).set_selected_index) == "function" then
        (Zenith :: any).set_selected_index(1)
    end
end

local function current_category_index(): number
    local cur = Store.get("ui.launcher.category", "all")
    for i, cat in ipairs(CATEGORIES) do
        if cat.id == cur then
            return i
        end
    end
    return 1
end

local function cycle_category(delta: number)
    local cur_idx = current_category_index()
    local n = #CATEGORIES
    local next_idx = ((cur_idx - 1 + delta) % n + n) % n + 1
    local cat = CATEGORIES[next_idx]
    if cat then
        set_active_category(cat.id)
    end
end

local last_actionable_count = 0

Keys.on("launcher", function(key: string, mods: any): any
    if key == "Escape" or key == "Esc" then
        local query = if type((Zenith :: any).get_search_query) == "function"
            then (Zenith :: any).get_search_query()
            else Store.get("search_query", "")
        local query_str = tostring(query or "")
        if #query_str > 0 then
            Store.set("search_query", "")
            Store.set("selected_index", 1)
            if type((Zenith :: any).set_search_query) == "function" then
                (Zenith :: any).set_search_query("")
            end
            if type((Zenith :: any).set_selected_index) == "function" then
                (Zenith :: any).set_selected_index(1)
            end
            return true
        end
        return "close"
    end

    -- Alt+P ou Ctrl+O: alterna painel de prévia lateral
    if (mods and mods.alt and (key == "p" or key == "P")) or (mods and mods.ctrl and (key == "o" or key == "O")) then
        local cur_p = Store.get("launcher.show_preview", true)
        Store.set("launcher.show_preview", not cur_p)
        return true
    end

    -- Alt+M: alterna barra de modos (ModeBar)
    if mods and mods.alt and (key == "m" or key == "M") then
        local cur_m = Store.get("launcher.show_mode_bar", true)
        Store.set("launcher.show_mode_bar", not cur_m)
        return true
    end

    -- Alt+C: alterna barra de categorias (CategoryBar)
    if mods and mods.alt and (key == "c" or key == "C") then
        local cur_c = Store.get("launcher.show_categories", true)
        Store.set("launcher.show_categories", not cur_c)
        return true
    end

    -- Alt+1..Alt+N: vai direto à N-ésima categoria
    if mods and mods.alt and not mods.ctrl then
        local num = tonumber(key)
        if num and num >= 1 and num <= #CATEGORIES then
            local cat = CATEGORIES[num]
            if cat then
                set_active_category(cat.id)
                return true
            end
        end
    end

    -- Tab / Shift+Tab (ou Ctrl+Tab / Ctrl+Shift+Tab): navegação circular entre categorias
    if (key == "Tab" or key == "tab" or key == "ISO_Left_Tab") and not (mods and mods.alt) then
        local is_ctrl = mods and mods.ctrl == true
        local tab_behavior = Store.get("launcher.tab_behavior", "categories")
        if is_ctrl or tab_behavior == "categories" then
            local delta = if mods and mods.shift then -1 else 1
            cycle_category(delta)
            return true
        end
        return nil
    end

    -- Atalhos Readline / Vim: Ctrl+N / Ctrl+J (baixo), Ctrl+P / Ctrl+K (cima)
    if mods and mods.ctrl and not mods.alt then
        local lkey = string.lower(key)
        if lkey == "n" or lkey == "j" then
            local max_count = if last_actionable_count > 0 then last_actionable_count else 30
            local cur = if type((Zenith :: any).get_selected_index) == "function"
                then (Zenith :: any).get_selected_index()
                else Store.get("selected_index", 1)
            local next_idx = math.min(cur + 1, max_count)
            if next_idx ~= cur then
                Store.set("selected_index", next_idx)
                if type((Zenith :: any).set_selected_index) == "function" then
                    (Zenith :: any).set_selected_index(next_idx)
                end
            end
            return true
        elseif lkey == "p" or lkey == "k" then
            local cur = if type((Zenith :: any).get_selected_index) == "function"
                then (Zenith :: any).get_selected_index()
                else Store.get("selected_index", 1)
            local next_idx = math.max(cur - 1, 1)
            if next_idx ~= cur then
                Store.set("selected_index", next_idx)
                if type((Zenith :: any).set_selected_index) == "function" then
                    (Zenith :: any).set_selected_index(next_idx)
                end
            end
            return true
        end
    end

    return nil
end)

local SAMPLE_APPS = {
    {
        name = "Terminal",
        comment = "Emulador de terminal",
        exec = "foot",
        icon = "foot",
        categories = { "System", "Utility" },
    },
    {
        name = "Navegador Web",
        comment = "Navegador de internet veloz e seguro",
        exec = "brave",
        icon = "brave-browser",
        categories = { "Network", "WebBrowser" },
    },
    {
        name = "Editor de Código",
        comment = "Ambiente de desenvolvimento",
        exec = "code",
        icon = "code",
        categories = { "Development", "IDE" },
    },
    {
        name = "Gerenciador de Arquivos",
        comment = "Acesse e organize seus arquivos",
        exec = "foot --app-id floating-yazi -e yazi",
        icon = "yazi",
        categories = { "System", "FileManager" },
    },
    {
        name = "Reprodutor de Música",
        comment = "Ouça suas músicas e podcasts",
        exec = "spotify",
        icon = "spotify",
        categories = { "AudioVideo", "Audio", "Player" },
    },
}

local SAMPLE_CLIPBOARD = {
    { id = "1", text = "git commit -m 'feat: paridade quickshell'", is_image = false },
    { id = "2", text = "https://github.com/lucas/zenith-shell", is_image = false },
    { id = "3", text = "nh os switch /etc/nixos", is_image = false },
    { id = "4", text = "wl-copy --trim-newline", is_image = false },
    { id = "5", text = "foot --hold --title 'Terminal'", is_image = false },
}

local function set_search_mode_prefix(prefix: string)
    Store.set("search_query", prefix)
    Store.set("selected_index", 1)
    if type((Zenith :: any).set_search_query) == "function" then
        (Zenith :: any).set_search_query(prefix)
    end
    if type((Zenith :: any).set_selected_index) == "function" then
        (Zenith :: any).set_selected_index(1)
    end
end

local function Launcher()
    local is_prev = Overlay.is_preview()
    local query = if is_prev
        then ""
        elseif type((Zenith :: any).get_search_query) == "function"
        then (Zenith :: any).get_search_query()
        else Store.get("search_query", "")
    local selected_idx = if is_prev
        then 1
        elseif type((Zenith :: any).get_selected_index) == "function"
        then (Zenith :: any).get_selected_index()
        else Store.get("selected_index", 1)
    local max_apps = math.max(1, tonumber(Store.get("launcher.max_results", 30)) or 30)
    local active_cat = if is_prev then "all" else Store.get("ui.launcher.category", "all")
    local launcher_w = Store.get("launcher.width", 640)
    local _launcher_h = Store.get("launcher.height", 580)
    local item_h = Store.get("launcher.item_height", 52)
    local view_mode = Store.get("launcher.view_mode", "list")
    local sort_mode = Store.get("launcher.sort_mode", "frequent")
    local show_categories = Store.get("launcher.show_categories", true)
    local enable_cmd_mode = Store.get("launcher.enable_cmd_mode", true)
    local enable_calc_mode = Store.get("launcher.enable_calc_mode", true)
    local tab_behavior = Store.get("launcher.tab_behavior", "categories")
    local score_frequency_boost = Store.get("launcher.score_frequency_boost", true) ~= false
    local enable_windows_search = Store.get("launcher.enable_windows_search", true)
    local show_preview = not is_prev and Store.get("launcher.show_preview", true)
    local show_mode_bar = Store.get("launcher.show_mode_bar", true)
    local enable_emojis = Store.get("launcher.enable_emojis", true)
    local enable_snippets = Store.get("launcher.enable_snippets", true)
    local enable_clipboard = Store.get("launcher.enable_clipboard", true)
    local enable_recent_files = Store.get("launcher.enable_recent_files", true)
    local enable_unicode = Store.get("launcher.enable_unicode", true)
    local enable_system_entries = Store.get("launcher.enable_system_entries", true)
    local enable_hardware_controls = Store.get("launcher.enable_hardware_controls", true)

    -- Detectar modo ativo via Modes.detect_mode
    local detected_mode, mode_payload = Modes.detect_mode(query)
    local mode_def = Modes.get_mode_def(detected_mode)

    -- Modo @ (janelas abertas direto)
    local is_at_mode = not is_prev and enable_windows_search and (string.sub(query, 1, 1) == "@" or detected_mode == "windows")
    local at_term = if is_at_mode then mode_payload else ""

    -- Modo de comando (: ou > ou !)
    local is_cmd_mode = not is_prev and enable_cmd_mode and not is_at_mode and (detected_mode == "cmd" or string.sub(query, 1, 1) == ":" or string.sub(query, 1, 1) == ">" or string.sub(query, 1, 1) == "!")
    local raw_cmd = if is_cmd_mode then (if #mode_payload > 0 then mode_payload else string.sub(query, 2)) else ""
    local cmd_trimmed = string.gsub(raw_cmd, "^%s+", "")

    local _calc_num: number?, calc_str: string? = nil
    if not is_prev and enable_calc_mode and not is_cmd_mode and not is_at_mode and #query > 0 then
        _calc_num, calc_str = evaluate_calc(query)
    end

    -- Obter lista de aplicativos via serviço nativo do Zenith
    local filtered_apps = {}
    if is_prev then
        for _, app in ipairs(SAMPLE_APPS) do
            table.insert(filtered_apps, app)
        end
    elseif detected_mode == "apps" then
        local apps = {}
        local search_term = if is_cmd_mode then "" else query
        local pattern = if active_cat == "all" then nil else Apps.category_pattern(active_cat)
        local whole_index = search_term == "" or pattern ~= nil
        local ok, res = pcall(function()
            local get_apps = (Zenith :: any).Services.Launcher
            if not is_at_mode and type(get_apps) == "function" then
                return get_apps(search_term, if whole_index then 2000 else max_apps)
            end
            return {}
        end)
        if ok and type(res) == "table" then
            apps = res
        end

        local counts = Store.get("ui.launcher.counts", {})
        local lasts = Store.get("ui.launcher.last", {})
        local counts_tbl = if type(counts) == "table" then counts else {}
        local lasts_tbl = if type(lasts) == "table" then lasts else {}
        local now: number? = nil
        if type(os) == "table" and type(os.time) == "function" then
            local ok_time, cur_time = pcall(os.time)
            if ok_time and type(cur_time) == "number" then
                now = cur_time
            end
        end

        filtered_apps = Apps.filter_and_sort_apps(
            apps,
            active_cat,
            search_term,
            sort_mode,
            score_frequency_boost,
            max_apps,
            counts_tbl,
            lasts_tbl,
            now
        )
    end

    -- Obter lista de janelas abertas via serviço nativo do Zenith (Hyprland / Clients)
    local raw_clients = {}
    if enable_windows_search then
        if is_prev then
            raw_clients = Windows.SAMPLE_WINDOWS
        else
            local ok_c, res_c = pcall(function()
                local get_clients = (Zenith :: any).Services.Clients
                if type(get_clients) == "function" then
                    return get_clients()
                end
                return {}
            end)
            if ok_c and type(res_c) == "table" then
                raw_clients = res_c
            end
        end
    end

    local matching_windows = {}
    if enable_windows_search then
        if is_at_mode then
            matching_windows = filter_and_sort_windows(raw_clients, at_term)
            while #matching_windows > max_apps do
                table.remove(matching_windows)
            end
        elseif is_prev or #query > 0 then
            matching_windows = filter_and_sort_windows(raw_clients, query)
        end
    end
    local normal_window_count = if is_at_mode then 0 else math.min(#matching_windows, 3)

    -- Construtor de Linhas de Resultados
    local app_items = {}
    local actionable_count = 0
    local selected_item_context: PreviewContext? = nil

    local is_compact = (view_mode == "compact")
    local effective_item_h = if is_compact then math.min(item_h, 44) else item_h
    local icon_box_size = if is_compact then 28 else 36
    local icon_img_size = if is_compact then 18 else 24

    -- Se estiver em modo de comando, adicionar card de execução rápida no topo
    if is_cmd_mode and #cmd_trimmed > 0 then
        actionable_count += 1
        local is_selected = (actionable_count == selected_idx)
        if is_selected then
            selected_item_context = { type = "cmd", data = { cmd = cmd_trimmed }, is_preview = is_prev }
        end
        table.insert(app_items, View.build_cmd_card(cmd_trimmed, is_selected))
    end

    -- Se houver resultado aritmético ou conversão válida, adicionar card de calculadora no topo
    if not is_prev and calc_str ~= nil then
        actionable_count += 1
        local is_selected = (actionable_count == selected_idx)
        if is_selected then
            selected_item_context = { type = "calc", data = { str = calc_str, num = _calc_num }, is_preview = is_prev }
        end
        table.insert(app_items, View.build_calc_card(calc_str, is_selected))
    end

    -- Resultados em Modo Emojis
    if not is_prev and detected_mode == "emoji" and enable_emojis then
        local emoji_results = Emojis.search(mode_payload, max_apps)
        for _, em in ipairs(emoji_results) do
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)
            if is_selected then
                selected_item_context = { type = "emoji", data = em, is_preview = is_prev }
            end
            table.insert(app_items, View.build_emoji_item(em, actionable_count, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
        end
    end

    -- Resultados em Modo Snippets
    if not is_prev and detected_mode == "snippets" and enable_snippets then
        local snippet_results = Snippets.search(mode_payload, max_apps)
        for _, sn in ipairs(snippet_results) do
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)
            if is_selected then
                selected_item_context = { type = "snippet", data = sn, is_preview = is_prev }
            end
            table.insert(app_items, View.build_snippet_item(sn, actionable_count, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
        end
    end

    -- Resultados em Modo Unicode
    if not is_prev and detected_mode == "unicode" and enable_unicode then
        local unicode_results = Unicode.search(mode_payload, max_apps)
        for _, uni in ipairs(unicode_results) do
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)
            if is_selected then
                selected_item_context = { type = "unicode", data = uni, is_preview = is_prev }
            end
            table.insert(app_items, View.build_unicode_item(uni, actionable_count, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
        end
    end

    -- Resultados em Modo Clipboard (dados reais de Common.service("ClipboardHistory"))
    if detected_mode == "clipboard" and enable_clipboard then
        local raw_clip = Common.service("ClipboardHistory")
        local clip_items: { any } = if is_prev
            then SAMPLE_CLIPBOARD
            elseif type(raw_clip) == "table"
            then raw_clip
            else {}

        local filter_term = string.lower(mode_payload)
        for _, clip in ipairs(clip_items) do
            local text = if clip.is_image then "[imagem]" else string.gsub(tostring(clip.text or ""), "%s+", " ")
            if #filter_term == 0 or string.find(string.lower(text), filter_term, 1, true) then
                actionable_count += 1
                local is_selected = (actionable_count == selected_idx)
                if is_selected then
                    selected_item_context = { type = "clipboard", data = clip, is_preview = is_prev }
                end
                table.insert(app_items, View.build_clipboard_item(clip, actionable_count, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
                if actionable_count >= max_apps then
                    break
                end
            end
        end
    end

    -- Resultados em Modo Arquivos Recentes (leitura real de ~/.local/share/recently-used.xbel)
    if detected_mode == "recentFiles" and enable_recent_files then
        local rf_items = Recent.get_recent_files(mode_payload, is_prev)
        for _, fpath in ipairs(rf_items) do
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)
            if is_selected then
                selected_item_context = { type = "recentFiles", data = fpath, is_preview = is_prev }
            end
            table.insert(app_items, View.build_file_item(fpath, actionable_count, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
            if actionable_count >= max_apps then
                break
            end
        end
    end

    -- Resultados em Modo Arquivos (busca real com fd em $HOME)
    if detected_mode == "files" and enable_recent_files then
        local fd_items = Recent.get_files(mode_payload, is_prev)
        for _, fpath in ipairs(fd_items) do
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)
            if is_selected then
                selected_item_context = { type = "file", data = fpath, is_preview = is_prev }
            end
            table.insert(app_items, View.build_file_item(fpath, actionable_count, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
            if actionable_count >= max_apps then
                break
            end
        end
    end

    -- Resultados em Modo Projetos Recentes (busca real em ~/Documents, /etc/nixos)
    if detected_mode == "recentProjects" and enable_recent_files then
        local rp_items = Recent.get_recent_projects(mode_payload, is_prev)
        for _, ppath in ipairs(rp_items) do
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)
            if is_selected then
                selected_item_context = { type = "recentProjects", data = ppath, is_preview = is_prev }
            end
            table.insert(app_items, View.build_file_item(ppath, actionable_count, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
            if actionable_count >= max_apps then
                break
            end
        end
    end

    -- Resultados em Modo Volume (vol 0..150, vol mute)
    if not is_prev and detected_mode == "volume" and enable_hardware_controls then
        local vol_query = string.match(mode_payload, "^%s*(.-)%s*$") or ""
        local vol_num = tonumber(vol_query)
        local vol_items = {}
        if vol_num then
            local clamped = math.max(0, math.min(150, vol_num))
            table.insert(vol_items, {
                label = string.format("Volume %d%%", clamped),
                desc = string.format("Definir volume da saída de áudio para %d%%", clamped),
                action = "audio:set_volume:" .. tostring(clamped),
                is_mute = false,
            })
        else
            table.insert(vol_items, {
                label = "Volume: Alternar Mute",
                desc = "Mutar ou desmutar saída padrão de áudio",
                action = "audio:toggle_mute",
                is_mute = true,
            })
            for _, pct in ipairs({ 25, 50, 75, 100 }) do
                table.insert(vol_items, {
                    label = string.format("Volume %d%%", pct),
                    desc = string.format("Definir volume para %d%%", pct),
                    action = "audio:set_volume:" .. tostring(pct),
                    is_mute = false,
                })
            end
        end
        for _, vi in ipairs(vol_items) do
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)
            if is_selected then
                selected_item_context = { type = "volume", data = vi, is_preview = is_prev }
            end
            table.insert(app_items, View.build_volume_item(vi, actionable_count, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
        end
    end

    -- Resultados em Modo Brilho (bri 1..100)
    if not is_prev and detected_mode == "brightness" and enable_hardware_controls then
        local bri_query = string.match(mode_payload, "^%s*(.-)%s*$") or ""
        local bri_num = tonumber(bri_query)
        local bri_items = {}
        if bri_num then
            local clamped = math.max(1, math.min(100, bri_num))
            table.insert(bri_items, {
                label = string.format("Brilho %d%%", clamped),
                desc = string.format("Ajustar brilho da tela para %d%%", clamped),
                action = "brightness:set:" .. tostring(clamped),
            })
        else
            for _, pct in ipairs({ 25, 50, 75, 100 }) do
                table.insert(bri_items, {
                    label = string.format("Brilho %d%%", pct),
                    desc = string.format("Ajustar brilho da tela para %d%%", pct),
                    action = "brightness:set:" .. tostring(pct),
                })
            end
        end
        for _, bi in ipairs(bri_items) do
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)
            if is_selected then
                selected_item_context = { type = "brightness", data = bi, is_preview = is_prev }
            end
            table.insert(app_items, View.build_brightness_item(bi, actionable_count, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
        end
    end

    -- Resultados de Janelas Abertas (Modo @ ou até 3 janelas com rótulo "JANELAS" em busca normal)
    if is_at_mode then
        for i, win in ipairs(matching_windows) do
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)
            if is_selected then
                selected_item_context = { type = "window", data = win, is_preview = is_prev }
            end
            table.insert(app_items, build_window_item(win, i, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
        end
    elseif enable_windows_search and normal_window_count > 0 then
        table.insert(app_items, Zenith.Box({
            id = "launcher_section_windows",
            direction = "row",
            align_items = "center",
            width = "100%",
            padding = { horizontal = 4, vertical = 2 },
            margin = { top = 2 },
            children = {
                Zenith.Text({
                    text = "JANELAS",
                    font_size = Theme.font.caption,
                    font_weight = "bold",
                    letter_spacing = 0.06,
                    color = Theme.text_muted,
                }),
            },
        }))
        for i = 1, normal_window_count do
            local win = matching_windows[i]
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)
            if is_selected then
                selected_item_context = { type = "window", data = win, is_preview = is_prev }
            end
            table.insert(app_items, build_window_item(win, i, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
        end
    end

    -- Aplicativos (Modo apps) e Atalhos de Sistema
    if detected_mode == "apps" then
        -- Atalhos rápidos de sistema (Áudio, Bluetooth, Wi-Fi, Energia, Brilho)
        if #query >= 2 and enable_system_entries then
            local sys_matches = Modes.match_system_entries(query)
            for _, se in ipairs(sys_matches) do
                actionable_count += 1
                local is_selected = (actionable_count == selected_idx)
                if is_selected then
                    selected_item_context = {
                        type = "system",
                        data = se,
                        is_preview = is_prev,
                    }
                end
                table.insert(app_items, View.build_system_item(se, actionable_count, is_selected, is_prev, is_compact, effective_item_h, icon_box_size))
            end
        end

        local show_actions = #query > 0 and Store.get("launcher.show_actions", true) ~= false
        for i, app in ipairs(filtered_apps) do
            actionable_count += 1
            local is_selected = (actionable_count == selected_idx)

            -- Busca janelas abertas associadas a este aplicativo para o PreviewPanel e badge
            local app_windows = {}
            if type(raw_clients) == "table" and not is_prev then
                local app_exec_lower = string.lower(app.exec or "")
                local app_name_lower = string.lower(app.name or "")
                for _, c in ipairs(raw_clients) do
                    local c_class = string.lower(c.class or "")
                    local c_title = string.lower(c.title or "")
                    if (#c_class > 0 and (string.find(app_exec_lower, c_class, 1, true) or string.find(app_name_lower, c_class, 1, true)))
                        or (#c_title > 0 and string.find(c_title, app_name_lower, 1, true)) then
                        table.insert(app_windows, c)
                    end
                end
            end

            if is_selected then
                selected_item_context = {
                    type = "app",
                    data = app,
                    matching_windows = app_windows,
                    is_preview = is_prev,
                }
            end
            table.insert(app_items, View.build_app_item(app, actionable_count, is_selected, is_prev, is_compact, effective_item_h, icon_box_size, icon_img_size, #app_windows))
            -- Desktop Actions só do 1º resultado (até 4)
            local actions = (app :: any).actions
            if i == 1 and show_actions and type(actions) == "table" then
                for a_idx, action in ipairs(actions) do
                    if a_idx > 4 then
                        break
                    end
                    actionable_count += 1
                    table.insert(app_items, View.build_action_item(action, actionable_count, actionable_count == selected_idx, is_prev, math.floor(effective_item_h * 0.7)))
                end
            end
        end
    end

    -- Fallback de busca na web (sem resultados ou como último item da lista)
    local enable_web_search = Store.get("launcher.web_search_fallback", true)
    local engine_setting = tostring(Store.get("launcher.web_search_engine", "https://duckduckgo.com/?q=") or "")
    if not is_prev and not is_cmd_mode and not is_at_mode and enable_web_search and #query > 0 and engine_setting ~= "none" then
        local engine_url = "https://duckduckgo.com/?q="
        local engine_name = "DuckDuckGo"
        if engine_setting == "google" then
            engine_url = "https://www.google.com/search?q="
            engine_name = "Google"
        elseif engine_setting == "duckduckgo" then
            engine_url = "https://duckduckgo.com/?q="
            engine_name = "DuckDuckGo"
        elseif string.find(engine_setting, "^https?://") then
            engine_url = engine_setting
            if string.find(engine_setting, "google") then
                engine_name = "Google"
            elseif string.find(engine_setting, "duckduckgo") then
                engine_name = "DuckDuckGo"
            else
                engine_name = "Web"
            end
        end

        local search_url = string.gsub(engine_url, "'", "") .. url_encode(query)
        actionable_count += 1
        local is_selected = (actionable_count == selected_idx)
        local is_lone_result = (#filtered_apps == 0 and normal_window_count == 0)

        if is_selected then
            selected_item_context = {
                type = "web",
                data = { query = query, engine = engine_name, url = search_url },
                is_preview = is_prev,
            }
        end

        if #filtered_apps == 0 then
            table.insert(app_items, Zenith.Box({
                direction = "row",
                align_items = "center",
                padding = { horizontal = 14, vertical = 6 },
                children = {
                    Zenith.Text({
                        text = "Nenhum aplicativo para “" .. query .. "”",
                        font_size = Theme.font.caption,
                        color = Theme.text_muted,
                    }),
                },
            }))
        end

        table.insert(app_items, View.build_web_search_card(
            query,
            search_url,
            engine_name,
            is_selected,
            is_compact,
            effective_item_h,
            icon_box_size,
            is_lone_result
        ))
    end

    last_actionable_count = actionable_count

    -- Pílulas da Barra de Modos (ModeBar)
    local mode_pills = {}
    if show_mode_bar then
        for _, m in ipairs(Modes.MODES) do
            local is_active = (m.id == detected_mode)
            local m_color = if m.color_role == "warning" then Theme.warning elseif m.color_role == "error" then Theme.error elseif m.color_role == "success" then Theme.success else Theme.primary
            table.insert(mode_pills, Zenith.Box({
                id = "mode_pill_" .. m.id,
                direction = "row",
                align_items = "center",
                gap = 4,
                padding = { horizontal = 8, vertical = 3 },
                background = if is_active then Theme.primary else Theme.surface_variant,
                gradient = if is_active then Theme.gradient("accent") else nil,
                border_width = 1,
                border_color = if is_active then Theme.primary else Theme.hairline,
                border_radius = Theme.radius.full,
                hover_background = if is_prev then nil else Theme.surface_container_high,
                hover_border_color = if is_active or is_prev then nil else Theme.alpha(Theme.outline, 0.42),
                cursor = if is_prev then "default" else "pointer",
                tooltip = string.format("%s (Prefixo: %s)", m.label, if #m.prefix > 0 then m.prefix else "nenhum"),
                on_click = if is_prev then nil else function()
                    set_search_mode_prefix(m.prefix)
                end,
                children = {
                    Zenith.Text({
                        text = m.icon,
                        font_size = Theme.font.label,
                        color = if is_active then Theme.on_primary else m_color,
                    }),
                    -- Só o modo ativo mostra o rótulo (10 rótulos não cabiam e eram cortados à direita);
                    -- os demais ficam em ícone, com o nome no tooltip
                    if is_active then Zenith.Text({
                        text = m.label,
                        font_size = Theme.font.caption,
                        font_weight = "bold",
                        color = Theme.on_primary,
                    }) else nil,
                },
            }))
        end
    end

    -- Pílulas de Categoria (CategoryBar)
    local category_pills = {}
    for idx, cat in ipairs(CATEGORIES) do
        local is_active = (cat.id == active_cat)
        table.insert(category_pills, Zenith.Box({
            id = (if is_prev then "cat_pill_preview_" else "cat_pill_") .. cat.id,
            direction = "row",
            align_items = "center",
            gap = Theme.space.xs,
            padding = { horizontal = Theme.space.sm, vertical = 4 },
            background = if is_active then Theme.primary else Theme.surface_variant,
            gradient = if is_active then Theme.gradient("accent") else nil,
            border_width = 1,
            border_color = if is_active then Theme.primary else Theme.hairline,
            border_radius = Theme.radius.full,
            hover_border_color = if is_active or is_prev then nil else Theme.alpha(Theme.outline, 0.42),
            cursor = if is_prev then "default" else "pointer",
            -- Atalho (Alt+N) só no tooltip: o número repetido em cada chip empurrava os últimos para fora
            tooltip = string.format("%s (Alt+%d • Tab)", cat.label, idx),
            on_click = if is_prev then nil else function()
                set_active_category(cat.id)
            end,
            children = {
                Zenith.Text({
                    text = cat.icon,
                    font_size = Theme.font.body,
                    color = if is_active then Theme.on_primary else Theme.text_muted,
                }),
                Zenith.Text({
                    text = cat.label,
                    font_size = Theme.font.caption,
                    font_weight = if is_active then "bold" else "medium",
                    color = if is_active then Theme.on_primary else Theme.text,
                }),
            },
        }))
    end

    -- Main Card (Lado esquerdo do Launcher)
    local main_card = Zenith.Box({
        id = if is_prev then "zenith_launcher_preview" else "zenith_launcher_window",
        direction = "column",
        width = if is_prev then math.min(tonumber(launcher_w) or 640, 520) else launcher_w,
        height = if is_prev then 380 else "100%",
        background = Theme.alpha(Theme.surface_container_high, if Theme.is_dark then 0.72 else 0.88),
        gradient = Theme.gradient("glass"),
        inner_highlight = Theme.specular,
        border_width = 1,
        border_color = Theme.alpha(Theme.primary, if Theme.is_dark then 0.22 else 0.30),
        border_radius = Theme.radius.xl,
        padding = { horizontal = 16, top = 16, bottom = 16 },
        gap = 10,
        children = {
            -- Top Search Bar Header
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                height = 46,
                flex_shrink = 0,
                padding = { horizontal = 14, vertical = 6 },
                background = Theme.surface_container_low,
                border_width = 1,
                border_color = Theme.alpha(Theme.primary, 0.55),
                border_radius = Theme.radius.lg,
                children = {
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 10,
                        flex_grow = 1,
                        children = {
                            Zenith.Text({
                                text = if is_at_mode then "󰖲" elseif is_cmd_mode then "󰞷" elseif #query > 0 then mode_def.icon else "󰍉",
                                font_size = Theme.font.headline,
                                color = Theme.primary,
                            }),
                            Zenith.TextInput({
                                id = "launcher_search_input",
                                placeholder = if #query > 0 then mode_def.placeholder elseif enable_cmd_mode then "Pesquise aplicativos ou :comando..." else "Pesquise aplicativos...",
                                text = query,
                                font_size = Theme.font.body,
                                color = Theme.text,
                                placeholder_color = Theme.text_muted,
                                accent_color = Theme.alpha(Theme.primary, 0),
                                flex_grow = 1,
                                height = 32,
                                active = not is_prev,
                                on_change = if is_prev then nil else function(new_text: string)
                                    Store.set("search_query", new_text)
                                    Store.set("selected_index", 1)
                                    if type((Zenith :: any).set_search_query) == "function" then
                                        (Zenith :: any).set_search_query(new_text)
                                    end
                                    if type((Zenith :: any).set_selected_index) == "function" then
                                        (Zenith :: any).set_selected_index(1)
                                    end
                                end,
                            }),
                        },
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 6,
                        flex_shrink = 0,
                        children = {
                            if #query > 0 then
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "center",
                                    width = 24,
                                    height = 24,
                                    background = Theme.surface,
                                    border_radius = Theme.radius.sm,
                                    border_width = 1,
                                    border_color = Theme.hairline,
                                    hover_background = if is_prev then nil else Theme.surface_container_high,
                                    cursor = if is_prev then "default" else "pointer",
                                    on_click = if is_prev then nil else "search:clear",
                                    tooltip = "Limpar busca",
                                    children = {
                                        Zenith.Text({ text = "󰅖", font_size = Theme.font.label, color = Theme.text_muted }),
                                    },
                                })
                            else nil,
                            if not is_prev then
                                Zenith.Box({
                                    direction = "row",
                                    align_items = "center",
                                    justify_content = "center",
                                    width = 24,
                                    height = 24,
                                    background = if show_preview then Theme.primary_container else Theme.surface,
                                    border_radius = Theme.radius.sm,
                                    border_width = 1,
                                    border_color = if show_preview then Theme.primary else Theme.hairline,
                                    hover_background = Theme.surface_container_high,
                                    cursor = "pointer",
                                    tooltip = "Alternar painel de prévia (Alt+P)",
                                    on_click = function()
                                        Store.set("launcher.show_preview", not show_preview)
                                    end,
                                    children = {
                                        Zenith.Text({
                                            text = "󰹑",
                                            font_size = Theme.font.label,
                                            color = if show_preview then Theme.primary else Theme.text_muted,
                                        }),
                                    },
                                })
                            else nil,
                            Zenith.Box({
                                direction = "row",
                                align_items = "center",
                                padding = { horizontal = 6, vertical = 2 },
                                background = Theme.surface,
                                border_radius = Theme.radius.xs,
                                border_width = 1,
                                border_color = Theme.hairline,
                                hover_background = if is_prev then nil else Theme.surface_container_high,
                                cursor = if is_prev then "default" else "pointer",
                                on_click = if is_prev then nil else "popup:close",
                                children = {
                                    Zenith.Text({ text = "ESC", font_size = Theme.font.caption, font_weight = "bold", font_family = Theme.mono, color = Theme.text_muted }),
                                },
                            }),
                        },
                    }),
                },
            }),

            -- Barra de Modos (ModeBar: Apps, Calc, Web, Arquivos, Cmd, Janelas, etc.)
            if show_mode_bar and #mode_pills > 0 then
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 4,
                    width = "100%",
                    height = 26,
                    flex_shrink = 0,
                    overflow = "scroll",
                    scroll_id = "launcher_mode_bar_scroll",
                    children = mode_pills,
                })
            else nil,

            -- Categorias (CategoryBar, se ativadas e em modo apps)
            if show_categories and detected_mode == "apps" then
                Zenith.Box({
                    direction = "row",
                    align_items = "center",
                    gap = 6,
                    width = "100%",
                    height = 28,
                    flex_shrink = 0,
                    overflow = "scroll",
                    scroll_id = "launcher_cat_bar_scroll",
                    children = category_pills,
                })
            else nil,

            -- Lista de Resultados (Scroll Bounded)
            if #app_items > 0 then
                Zenith.Box({
                    id = "launcher_apps_scroll",
                    direction = "column",
                    width = "100%",
                    flex_grow = 1,
                    flex_basis = 0,
                    min_height = 0,
                    overflow = "scroll",
                    scroll_id = "launcher_apps_scroll",
                    gap = 6,
                    padding = { horizontal = 0, top = 2, bottom = 2 },
                    children = app_items,
                })
            else
                Overlay.empty("󰅙", if is_at_mode then "Nenhuma janela aberta corresponde" elseif #query > 0 then "Nenhum resultado para \"" .. query .. "\"" else "Nenhum aplicativo nesta categoria"),

            Zenith.Box({ width = "100%", height = 1, background = Theme.hairline }),

            -- Footer de Navegação e Atalhos
            Zenith.Box({
                id = "launcher_footer",
                direction = "row",
                align_items = "center",
                justify_content = "space_between",
                width = "100%",
                height = 24,
                flex_shrink = 0,
                border_width = 0,
                background = "transparent",
                margin = { top = 0 },
                padding = { horizontal = 4 },
                children = {
                    Zenith.Text({
                        text = if is_at_mode
                            then string.format("%d janelas", #matching_windows)
                            elseif detected_mode ~= "apps"
                            then string.format("%d resultados (%s)", #app_items, mode_def.label)
                            else string.format("%d apps%s", #filtered_apps, if enable_cmd_mode then " • : para comando" else ""),
                        font_size = Theme.font.caption,
                        font_family = Theme.mono,
                        color = Theme.text_muted,
                    }),
                    Zenith.Box({
                        direction = "row",
                        align_items = "center",
                        gap = 8,
                        children = {
                            if tab_behavior == "items" then
                                Zenith.Text({ text = "tab itens", font_size = Theme.font.caption, color = Theme.text_muted })
                            else
                                Zenith.Text({ text = "tab categoria", font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Text({ text = "alt+p prévia", font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Text({ text = "ctrl+n/p", font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Text({ text = "↑↓ navegar", font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Text({ text = "↵ abrir", font_size = Theme.font.caption, color = Theme.text_muted }),
                            Zenith.Text({ text = "esc fechar", font_size = Theme.font.caption, color = Theme.text_muted }),
                        },
                    }),
                },
            }),
        },
    })

    -- Se estiver em modo preview (Settings), retorna o card compacto diretamente
    if is_prev then
        return main_card
    end

    -- Se painel lateral de prévia estiver ativo, anexa o PreviewPanel ao lado direito
    if show_preview then
        local active_context: PreviewContext = selected_item_context or {
            type = if #filtered_apps > 0 then "app" else detected_mode,
            data = if #filtered_apps > 0 then filtered_apps[1] else nil,
            is_preview = is_prev,
        }

        return Zenith.Box({
            id = "launcher_container_row",
            direction = "row",
            align_items = "stretch",
            gap = 12,
            width = "100%",
            height = "100%",
            children = {
                main_card,
                Preview.build_panel(active_context),
            },
        })
    end

    return main_card
end

-- Janela layer-shell: teclado exclusivo e foco no campo de busca ao abrir
local function LauncherOverlay()
    local card = Launcher()
    if Overlay.is_preview() then
        return card
    end
    local anchor, margin = Overlay.placement(nil)
    local base_w = Store.get("launcher.width", 640)
    local base_h = Store.get("launcher.height", 580)
    local show_preview = Store.get("launcher.show_preview", true)
    local win_w = if show_preview then (base_w + 352) else base_w

    return Zenith.Window({
        anchor = anchor,
        margins = margin,
        width = win_w,
        height = base_h,
        layer = "overlay",
        keyboard = "exclusive",
        focus = "launcher_search_input",
        ui_scale = Overlay.ui_scale(),
        children = { card },
    } :: any)
end

Overlay.register("Launcher", LauncherOverlay)
return LauncherOverlay()
