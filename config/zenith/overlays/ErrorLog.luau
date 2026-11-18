--!strict
-- Zenith Desktop Shell — Overlay Log de Erros do Sistema
-- Paridade visual e funcional estrita com ErrorLogPopup.qml da Quickshell.
-- Captura erros do journalctl (--user -p warning), unidades falhas do systemd,
-- diagnóstico rápido via IA, cópia instantânea para a área de transferência e atualização manual.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Overlay = Zenith.import("core/overlay")
local Keys = Zenith.import("core/keys")

type LogLine = {
    text: string,
    issue: boolean,
}

-- Amostras isoladas estritamente para o modo de prévia (Overlay.is_preview)
local PREVIEW_LINES: { LogLine } = {
    { text = "[systemd] user-backup.service: Unit entered failed state (code 1)", issue = true },
    { text = "[pipewire] Buffer underrun detected on default audio sink", issue = true },
    { text = "[network] Wi-Fi link re-authenticated successfully on wlan0", issue = false },
    { text = "[zenith] Shell runtime healthy, Luau VM memory 21MB, VmRSS stable", issue = false },
    { text = "[systemd] user-cron.timer: Scheduled timer triggered cleanly", issue = false },
}

local function is_issue_line(line_text: string): boolean
    local l = string.lower(line_text or "")
    if string.find(l, "ignoring duplicate name") ~= nil then
        return false
    end
    if string.find(l, "could not load icon") ~= nil then
        return false
    end
    return string.find(l, "error") ~= nil
        or string.find(l, "fail") ~= nil
        or string.find(l, "falha") ~= nil
        or string.find(l, "warn") ~= nil
        or string.find(l, "cannot") ~= nil
        or string.find(l, "traceback") ~= nil
        or string.find(l, "exception") ~= nil
        or string.find(l, "critical") ~= nil
end

local function fetch_system_logs()
    if Overlay.is_preview() then
        return
    end
    if Store.get("ephemeral:errorlog.loading", false) == true then
        return
    end

    local spawn = (Zenith :: any).spawn
    if type(spawn) ~= "function" then
        return
    end

    Store.set("ephemeral:errorlog.loading", true)
    local ok, promise = pcall(spawn, "journalctl", {
        "--user",
        "-p", "warning",
        "--since", "-2h",
        "--no-pager",
        "-n", "80",
    }, 5000)

    if not ok or type(promise) ~= "table" then
        Store.set("ephemeral:errorlog.loading", false)
        return
    end

    promise:andThen(function(res: any): any
        Store.set("ephemeral:errorlog.last_fetch", os.time())
        local out = tostring(res and res.stdout or "")
        local lines: { LogLine } = {}
        local issue_count = 0

        for line in string.gmatch(out, "[^\r\n]+") do
            local clean_line = string.gsub(line, "^%s*(.-)%s*$", "%1")
            if clean_line ~= "" then
                local is_issue = is_issue_line(clean_line)
                if is_issue then
                    issue_count += 1
                end
                table.insert(lines, {
                    text = clean_line,
                    issue = is_issue,
                })
            end
        end

        Store.set("ephemeral:errorlog.lines", lines)
        Store.set("ephemeral:errorlog.issue_count", issue_count)
        Store.set("ephemeral:errorlog.snapshot", out)
        Store.set("ephemeral:system.failed_units_count", issue_count)
        Store.set("ephemeral:errorlog.loading", false)
        return nil
    end, function(_): any
        Store.set("ephemeral:errorlog.loading", false)
        return nil
    end)
end

local function copy_logs_to_clipboard()
    if Overlay.is_preview() then
        return
    end
    local snapshot = tostring(Store.get("ephemeral:errorlog.snapshot", "") or "")
    if snapshot == "" then
        fetch_system_logs()
        return
    end

    local spawn = (Zenith :: any).spawn
    if type(spawn) == "function" then
        pcall(spawn, "bash", { "-c", "printf '%s' \"$1\" | wl-copy", "--", snapshot }, 3000)
        pcall(spawn, "notify-send", {
            "-a", "Painel de Erros",
            "Logs copiados",
            "Snapshot de erros copiado para o clipboard.",
        }, 3000)
    end
end

local function format_diagnostic_prompt(): string
    local raw_lines = Store.get("ephemeral:errorlog.lines", nil)
    local out_lines: { string } = {}
    if type(raw_lines) == "table" then
        for _, entry in ipairs(raw_lines :: { LogLine }) do
            if type(entry) == "table" and entry.issue and type(entry.text) == "string" then
                table.insert(out_lines, entry.text)
            end
        end
    end
    if #out_lines == 0 then
        local snap = tostring(Store.get("ephemeral:errorlog.snapshot", "") or "")
        if snap ~= "" then
            table.insert(out_lines, snap)
        end
    end
    if #out_lines == 0 then
        return ""
    end
    return "Analise os seguintes erros/avisos recentes do systemd/journalctl (--user) e sugira causa raiz e correção:\n\n```log\n"
        .. table.concat(out_lines, "\n")
        .. "\n```"
end

local function explain_errors_with_ai()
    if Overlay.is_preview() then
        return
    end
    local spawn = (Zenith :: any).spawn
    if type(spawn) ~= "function" then
        return
    end
    local prompt_payload = format_diagnostic_prompt()
    if prompt_payload == "" then
        fetch_system_logs()
        pcall(spawn, "notify-send", {
            "-a", "Painel de Erros",
            "Nenhum erro capturado",
            "Atualizando logs recentes; tente novamente se houver ocorrências.",
        }, 3000)
        return
    end
    pcall(spawn, "bash", { "-c", "printf '%s' \"$1\" | wl-copy", "--", prompt_payload }, 3000)
    pcall(spawn, "notify-send", {
        "-a", "Painel de Erros",
        "Erros copiados para análise",
        "Log formatado copiado para o clipboard (wl-copy) para colar no seu assistente de IA.",
    }, 3000)
end

Keys.on("errorlog", function(key: string): any
    if key == "Escape" or key == "Esc" then
        return "close"
    end
    return nil
end)

local function ErrorLogOverlay()
    local is_prev = Overlay.is_preview()
    local lines: { LogLine }
    local issue_count: number

    if is_prev then
        lines = PREVIEW_LINES
        issue_count = 2
    else
        local now = os.time()
        local last_fetch = tonumber(Store.get("ephemeral:errorlog.last_fetch", 0)) or 0
        if now - last_fetch > 30 then
            fetch_system_logs()
        end

        local raw_lines = Store.get("ephemeral:errorlog.lines", nil)
        if type(raw_lines) == "table" then
            lines = raw_lines :: { LogLine }
            issue_count = tonumber(Store.get("ephemeral:errorlog.issue_count", 0)) or 0
        else
            lines = {}
            issue_count = 0
        end
    end

    local children: { any } = {}

    -- 1. Cabeçalho / Título + Badge de Ocorrências
    local count_label = string.format("%d %s", issue_count, if issue_count == 1 then "ocorrência" else "ocorrências")
    -- Overlay.title(icon, texto, subtítulo): a contagem vai no subtítulo
    table.insert(children, Overlay.title("󰅚", "Registro de Erros", count_label))

    -- 2. Barra de Ferramentas / Ações Rápidas (AI Explain, Copy logs, Refresh)
    local action_buttons: { any } = {
        Overlay.button(
            "errorlog_explain_btn",
            "✨",
            "AI Explain",
            if is_prev then nil else explain_errors_with_ai,
            { accent = issue_count > 0 }
        ),
        Overlay.button(
            "errorlog_copy_btn",
            "󰅌",
            "Copiar logs",
            if is_prev then nil else copy_logs_to_clipboard
        ),
        Overlay.button(
            "errorlog_refresh_btn",
            "󰑐",
            "Atualizar",
            if is_prev then nil else fetch_system_logs
        ),
    }

    local toolbar = Zenith.Box({
        id = "errorlog_toolbar",
        direction = "row",
        align_items = "center",
        justify_content = "flex_end",
        gap = 8,
        width = "100%",
        children = action_buttons,
    })
    table.insert(children, toolbar)

    -- 3. Lista de Ocorrências / Linhas de Log
    if #lines == 0 then
        table.insert(children, Overlay.empty("󰄬", "Nenhum erro registrado no sistema"))
    else
        local log_items: { any } = {}
        for i, item in ipairs(lines) do
            local line_box = Zenith.Box({
                id = "errorlog_line_" .. tostring(i),
                direction = "row",
                align_items = "center",
                width = "100%",
                padding = { horizontal = 10, vertical = 6 },
                border_radius = Theme.radius.sm,
                background = if item.issue
                    then Theme.alpha(Theme.error, 0.14)
                    else Theme.alpha(Theme.surface, 0.20),
                border_width = if item.issue then 1 else 0,
                border_color = if item.issue then Theme.alpha(Theme.error, 0.35) else nil,
                children = {
                    Zenith.Text({
                        text = item.text,
                        font_size = Theme.font.caption,
                        color = if item.issue then Theme.error else Theme.text_muted,
                        truncate = true,
                    }),
                },
            })
            table.insert(log_items, line_box)
        end

        table.insert(children, Overlay.list("errorlog_scroll", log_items, { max_height = 320 }))
    end

    return Overlay.window({
        side = "right",
        overlay_name = "degraded",
        width = 500,
        height = 460,
    }, children)
end

Overlay.register("errorlog", ErrorLogOverlay)
Overlay.register("ErrorLog", ErrorLogOverlay)

return ErrorLogOverlay()
