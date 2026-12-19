--!strict
-- Zenith Desktop Shell — Tela de bloqueio
-- Desenhada pelo engine em cada superfície do ext-session-lock-v1 (uma por monitor) ou, sem o
-- protocolo, como overlay de tela cheia. O engine captura o teclado: a senha vai para um buffer
-- seguro em Rust (o Luau só vê o tamanho), Enter autentica via PAM, Esc limpa e há bloqueio
-- temporário após falhas seguidas. Estado da autenticação: ephemeral:lock.authenticating e
-- ephemeral:lock.failures. overlays.lock.{show_date,show_hint} vêm de Configurações › Energia.

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Icons = Zenith.import("core/icons")
local Common = Zenith.import("bar/common")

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
        return string.format("Aguarde %ds", math.ceil(Zenith.lockout_remaining_secs())), Theme.error
    end
    if Store.get("ephemeral:lock.authenticating", false) == true then
        return "Verificando…", Theme.text_muted
    end
    local failures = tonumber(Store.get("ephemeral:lock.failures", 0)) or 0
    if failures > 0 then
        return if failures == 1 then "Senha incorreta" else string.format("Senha incorreta (%d)", failures), Theme.error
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
            table.insert(dots, Zenith.Box({ width = 8, height = 8, border_radius = Theme.radius.full, background = Theme.primary, gradient = Theme.gradient("accent") }))
        end
        content = Zenith.Box({ direction = "row", align_items = "center", gap = 6, children = dots })
    else
        content = Zenith.Text({ text = "Digite a senha", font_size = Theme.font.body, color = Theme.text_muted })
    end
    local is_velvet = Theme.surface_style == "matte_velvet"
    return Zenith.Box({
        id = "lock_password_field",
        direction = "row",
        align_items = "center",
        justify_content = "center",
        width = 320,
        height = 44,
        padding = { horizontal = 16 },
        -- Pílula Matte Velvet ou vidro conforme surface_style
        background = Theme.surface_variant,
        gradient = if is_velvet then nil else { from = Theme.alpha(Theme.surface_container_high, 0.85), to = Theme.alpha(Theme.surface_container_low, 0.70), angle = 90 },
        inner_highlight = if is_velvet then nil else Theme.specular,
        border_width = 1,
        border_color = if failed then Theme.error elseif authenticating then Theme.hairline else Theme.alpha(Theme.primary, 0.6),
        shadow = if failed or is_velvet then nil else Theme.glow(nil, 0.22),
        border_radius = Theme.radius.full,
        opacity = if authenticating then 0.6 else 1.0,
        children = { content },
    })
end

local function LockScreen()
    local time = service("Time")
    local hhmm = if #time >= 5 then string.sub(time, 1, 5) else time
    local message, message_color = status_line()
    local user_name = tostring(Store.get("overlays.lock.user_label", "Sessão bloqueada") or "Sessão bloqueada")

    local children: { any } = {
        -- Emblema Oficial da Zenith: Zênite de Sextante Orgânico em 52px
        Icons.emblem(52, Theme.text, Theme.primary, Theme.background, "lock_sextant_emblem"),
        -- Card de Usuário
        Zenith.Box({
            id = "lock_user_badge",
            direction = "row",
            align_items = "center",
            gap = 8,
            padding = { horizontal = 14, vertical = 6 },
            background = Theme.surface_variant,
            gradient = if Theme.surface_style == "matte_velvet" then nil else Theme.gradient("soft"),
            border_width = 1,
            border_color = Theme.hairline,
            border_radius = Theme.radius.full,
            children = {
                Icons.node("lock", 14, Theme.primary),
                Zenith.Text({ text = user_name, font_size = Theme.font.body, font_weight = "semibold", color = Theme.text }),
            },
        }),
        -- Relógio Grande e Data
        -- Tipografia de pôster: Inter Display enorme e fina (o bold pesava)
        Zenith.Text({ id = "lock_clock", text = hhmm, font_size = Theme.font.display * 6, font_weight = "extralight", font_family = "Inter Display", letter_spacing = -0.03, color = Theme.text }),
    }
    if Store.get("overlays.lock.show_date", true) ~= false then
        table.insert(children, Zenith.Text({ id = "lock_date", text = service("Date"), font_size = Theme.font.headline, color = Theme.text_muted }))
    end

    -- Widgets Secundários (Clima e Mídia)
    local widgets_row: { any } = {}

    -- Widget de Clima (LockWeatherWidget)
    local weather = Common.service("Weather")
    if type(weather) == "table" and weather.temp ~= nil then
        table.insert(widgets_row, Zenith.Box({
            id = "lock_weather_widget",
            direction = "row",
            align_items = "center",
            gap = 6,
            padding = { horizontal = 12, vertical = 6 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.border,
            border_radius = Theme.radius.full,
            children = {
                Icons.resolve(tostring(weather.icon or "weather_cloud"), 14, Theme.primary),
                Zenith.Text({ text = string.format("%d°C", math.floor(tonumber(weather.temp) or 0)), font_size = Theme.font.caption, font_weight = "bold", color = Theme.text }),
                if weather.condition ~= nil and weather.condition ~= "" then
                    Zenith.Text({ text = tostring(weather.condition), font_size = Theme.font.caption, color = Theme.text_muted, truncate = true })
                else
                    Zenith.Box({ width = 0, height = 0 }),
            },
        }))
    end

    -- Widget de Mídia (LockMediaWidget)
    local media = Common.service("Media")
    if type(media) == "table" and media.is_available == true and type(media.title) == "string" and media.title ~= "" then
        table.insert(widgets_row, Zenith.Box({
            id = "lock_media_widget",
            direction = "row",
            align_items = "center",
            gap = 8,
            padding = { horizontal = 12, vertical = 6 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.border,
            border_radius = Theme.radius.full,
            children = {
                Icons.node("music", 14, Theme.primary),
                Zenith.Text({ text = tostring(media.title), font_size = Theme.font.caption, font_weight = "bold", color = Theme.text, truncate = true }),
                Zenith.Text({ text = "•", font_size = Theme.font.caption, color = Theme.text_muted }),
                Zenith.Text({ text = tostring(media.artist or ""), font_size = Theme.font.caption, color = Theme.primary, truncate = true }),
                Icons.node(if media.status == "Playing" then "media_pause" else "media_play", 13, Theme.primary),
            },
        }))
    end

    if #widgets_row > 0 then
        table.insert(children, Zenith.Box({
            id = "lock_widgets_row",
            direction = "row",
            align_items = "center",
            gap = 10,
            children = widgets_row,
        }))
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
                -- Fundo de pôster OPACO (nada da sessão aparece atrás): noite tingida pelo destaque
                -- no alto à esquerda, descendo para a cor-irmã quase apagada
                background = Theme.background,
                gradient = {
                    from = Theme.mix(string.sub(Theme.background, 1, 7), string.sub(Theme.primary, 1, 7), if Theme.is_dark then 0.16 else 0.10),
                    to = Theme.mix(string.sub(Theme.background, 1, 7), string.sub(Theme.accent_companion, 1, 7), if Theme.is_dark then 0.05 else 0.04),
                    angle = 120,
                },
                children = children,
            }),
        },
    } :: any)
end

return LockScreen()
