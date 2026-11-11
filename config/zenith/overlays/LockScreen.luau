--!strict
-- Zenith Desktop Shell — Tela de bloqueio
-- Desenhada pelo engine em cada superfície do ext-session-lock-v1 (uma por monitor) ou, sem o
-- protocolo, como overlay de tela cheia. O engine captura o teclado: a senha vai para um buffer
-- seguro em Rust (o Luau só vê o tamanho), Enter autentica via PAM, Esc limpa e há bloqueio
-- temporário após falhas seguidas. Estado da autenticação: ephemeral:lock.authenticating e
-- ephemeral:lock.failures. overlays.lock.{show_date,show_hint} vêm de Configurações › Energia.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")

local MAX_DOTS = 24

local function service(name: string): string
    local s = (Zenith :: any).Services
    local fn = s and s[name]
    if type(fn) ~= "function" then
        return ""
    end
    local ok, v = pcall(fn)
    return if ok and type(v) == "string" then v else ""
end

local function status_line(): (string, string)
    if Zenith.is_locked_out() then
        return string.format("Muitas tentativas: aguarde %ds", math.ceil(Zenith.lockout_remaining_secs())), Theme.error
    end
    if Store.get("ephemeral:lock.authenticating", false) == true then
        return "Verificando…", Theme.text_muted
    end
    local failures = tonumber(Store.get("ephemeral:lock.failures", 0)) or 0
    if failures > 0 then
        return if failures == 1 then "Senha incorreta" else string.format("Senha incorreta (%d tentativas)", failures), Theme.error
    end
    if Store.get("overlays.lock.show_hint", true) == false then
        return "", Theme.text_muted
    end
    return "Enter desbloqueia · Esc limpa", Theme.text_muted
end

local function password_field()
    local len = Zenith.lock_pass_len()
    local authenticating = Store.get("ephemeral:lock.authenticating", false) == true
    local failed = (tonumber(Store.get("ephemeral:lock.failures", 0)) or 0) > 0 and len == 0
    local content: any
    if len > 0 then
        local dots: { any } = {}
        for _ = 1, math.min(len, MAX_DOTS) do
            table.insert(dots, Zenith.Box({ width = 8, height = 8, border_radius = Theme.radius.full, background = Theme.text }))
        end
        content = Zenith.Box({ direction = "row", align_items = "center", gap = 6, children = dots })
    else
        content = Zenith.Text({ text = "Digite a senha", font_size = Theme.font.body, color = Theme.text_muted })
    end
    return Zenith.Box({
        id = "lock_password_field",
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = 320,
        height = 44,
        padding = { horizontal = 16 },
        background = Theme.surface_variant,
        border_width = 1,
        border_color = if failed then Theme.error elseif authenticating then Theme.outline else Theme.primary,
        border_radius = Theme.radius.full,
        opacity = if authenticating then 0.6 else 1.0,
        children = { content },
    })
end

local function LockScreen()
    local time = service("Time")
    local hhmm = if #time >= 5 then string.sub(time, 1, 5) else time
    local message, message_color = status_line()
    local children: { any } = {
        Zenith.Text({ id = "lock_clock", text = hhmm, font_size = Theme.font.display * 4, font_weight = "bold", color = Theme.text }),
    }
    if Store.get("overlays.lock.show_date", true) ~= false then
        table.insert(children, Zenith.Text({ id = "lock_date", text = service("Date"), font_size = Theme.font.headline, color = Theme.text_muted }))
    end
    table.insert(children, Zenith.Box({ height = 24 }))
    table.insert(children, password_field())
    table.insert(children, Zenith.Text({ id = "lock_status", text = message, font_size = Theme.font.label, color = message_color }))

    -- Tela cheia opaca: nada da sessão aparece atrás do bloqueio
    return Zenith.Window({
        anchor = "all",
        layer = "overlay",
        keyboard = "exclusive",
        children = {
            Zenith.Box({
                id = "zenith_lockscreen",
                direction = "column",
                align_items = "center",
                justify_content = "center",
                gap = 10,
                width = "100%",
                height = "100%",
                background = Theme.background,
                children = children,
            }),
        },
    } :: any)
end

return LockScreen()
