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
local Strings = Zenith.import("core/strings")

local MAX_DOTS = 24

local function read_signal(name: string): string
    local sigs = (Zenith :: any).Signals
    local sig = sigs and sigs[name]
    if sig == nil then
        return ""
    end
    if type(sig) == "string" then
        return sig
    end
    if type(sig) == "function" then
        local ok, v = pcall(sig)
        return if ok and type(v) == "string" then v else ""
    end
    if type(sig) == "table" then
        if type(sig.get) == "function" then
            local ok, v = pcall(sig.get, sig)
            if ok and type(v) == "string" and v ~= "" then
                return v
            end
        end
        if type(sig.value) == "string" and sig.value ~= "" then
            return sig.value
        end
    end
    return ""
end

local function read_time_and_date(): (string, string)
    local raw_time, raw_date = "", ""
    local services = (Zenith :: any).Services
    if services and type(services.time) == "function" then
        local ok, t, d = pcall(services.time)
        if ok then
            if type(t) == "string" then raw_time = t end
            if type(d) == "string" then raw_date = d end
        end
    end
    if raw_time == "" then
        raw_time = read_signal("Time")
    end
    if raw_date == "" then
        raw_date = read_signal("Date")
    end
    local hhmm = if #raw_time >= 5 then string.sub(raw_time, 1, 5) elseif raw_time ~= "" then raw_time else "12:00"
    return hhmm, raw_date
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
        gap = 8,
        width = 320,
        height = 46,
        padding = { left = 18, right = 9 },
        -- Pílula Matte Velvet ou vidro conforme surface_style
        background = Theme.surface_variant,
        gradient = if is_velvet then nil else { from = Theme.alpha(Theme.surface_container_high, 0.85), to = Theme.alpha(Theme.surface_container_low, 0.70), angle = 90 },
        inner_highlight = if is_velvet then nil else Theme.specular,
        border_width = 1,
        border_color = if failed then Theme.error elseif authenticating then Theme.hairline else Theme.alpha(Theme.primary, 0.6),
        shadow = if failed or is_velvet then nil else Theme.glow(nil, 0.22),
        border_radius = Theme.radius.full,
        opacity = if authenticating then 0.6 else 1.0,
        children = {
            Zenith.Box({
                direction = "row",
                align_items = "center",
                justify_content = "center",
                flex_grow = 1,
                min_width = 0,
                children = { content },
            }),
            Zenith.Box({
                width = 28,
                height = 28,
                direction = "row",
                align_items = "center",
                justify_content = "center",
                border_radius = Theme.radius.full,
                background = if len > 0 then Theme.primary else Theme.surface_container_high,
                children = {
                    Icons.node("chevron_right", 14, if len > 0 then Theme.on_primary else Theme.text_muted),
                },
            }),
        },
    })
end

local function LockScreen()
    local hhmm, raw_date = read_time_and_date()
    local message, message_color = status_line()
    local user_name = tostring(Store.get("overlays.lock.user_label", "Sessão bloqueada") or "Sessão bloqueada")
    local is_velvet = Theme.surface_style == "matte_velvet"

    -- Pílula de clima no canto superior direito (LockWeatherWidget)
    local weather = Common.service("Weather")
    local weather_pill: any
    if type(weather) == "table" and weather.temp ~= nil then
        local weather_children: { any } = {
            Icons.resolve(tostring(weather.icon or "weather_cloud"), 14, Theme.primary),
            Zenith.Text({
                text = string.format("%d°C", math.floor(tonumber(weather.temp) or 0)),
                font_size = Theme.font.label,
                font_weight = "bold",
                color = Theme.text,
            }),
        }
        if weather.condition ~= nil and weather.condition ~= "" then
            table.insert(weather_children, Zenith.Box({
                width = 1,
                height = 14,
                background = Theme.alpha(Theme.outline, 0.35),
                children = {},
            }))
            table.insert(weather_children, Zenith.Text({
                text = Strings.truncate(tostring(weather.condition), 22),
                font_size = Theme.font.caption,
                color = Theme.text_muted,
                max_width = 140,
                truncate = true,
            }))
        end
        weather_pill = Zenith.Box({
            id = "lock_weather_widget",
            direction = "row",
            align_items = "center",
            gap = 6,
            height = 34,
            padding = { horizontal = 14 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.border,
            border_radius = Theme.radius.full,
            children = weather_children,
        })
    else
        weather_pill = Zenith.Box({ width = 0, height = 0, children = {} })
    end

    local top_bar = Zenith.Box({
        id = "lock_top_bar",
        width = "100%",
        direction = "row",
        justify_content = "space_between",
        align_items = "center",
        padding = { horizontal = 24, top = 20 },
        children = {
            Zenith.Box({
                id = "lock_user_badge",
                direction = "row",
                align_items = "center",
                gap = 8,
                height = 34,
                padding = { horizontal = 14 },
                background = Theme.surface_variant,
                gradient = if is_velvet then nil else Theme.gradient("soft"),
                border_width = 1,
                border_color = Theme.hairline,
                border_radius = Theme.radius.full,
                children = {
                    Icons.node("lock", 14, Theme.primary),
                    Zenith.Text({ text = user_name, font_size = Theme.font.body, font_weight = "semibold", color = Theme.text }),
                },
            }),
            weather_pill,
        },
    })

    local center_children: { any } = {
        -- Emblema Oficial da Zenith: Zênite de Sextante Orgânico em 52px
        Icons.emblem(52, Theme.text, Theme.primary, Theme.background, "lock_sextant_emblem"),
        -- Relógio editorial legível em 1366×768 (Inter Display fina)
        Zenith.Text({ id = "lock_clock", text = hhmm, font_size = Theme.font.display * 4 + 4, font_weight = "light", font_family = "Inter Display", letter_spacing = -0.03, color = Theme.text }),
    }
    if Store.get("overlays.lock.show_date", true) ~= false then
        table.insert(center_children, Zenith.Text({ id = "lock_date", text = raw_date, font_size = Theme.font.headline, color = Theme.text_muted }))
    end

    -- Card de mídia (LockMediaWidget)
    local media = Common.service("Media")
    if type(media) == "table" and media.is_available == true and type(media.title) == "string" and media.title ~= "" then
        local has_art = type(media.art_url) == "string" and media.art_url ~= ""
        local art_node: any
        if has_art then
            art_node = Zenith.Image({
                src = media.art_url,
                width = 44,
                height = 44,
                border_radius = Theme.radius.sm,
                object_fit = "cover",
            })
        else
            art_node = Zenith.Box({
                width = 44,
                height = 44,
                direction = "row",
                align_items = "center",
                justify_content = "center",
                border_radius = Theme.radius.sm,
                background = Theme.alpha(Theme.primary_container, 0.45),
                border_width = 1,
                border_color = Theme.hairline,
                children = { Icons.node("music", 18, Theme.primary) },
            })
        end
        local artist = if type(media.artist) == "string" and media.artist ~= "" then media.artist else "Artista desconhecido"
        table.insert(center_children, Zenith.Box({
            id = "lock_media_widget",
            direction = "row",
            align_items = "center",
            gap = 12,
            width = 320,
            padding = { horizontal = 12, vertical = 10 },
            background = Theme.surface_variant,
            border_width = 1,
            border_color = Theme.border,
            border_radius = Theme.radius.lg,
            children = {
                art_node,
                Zenith.Box({
                    direction = "column",
                    gap = 2,
                    flex_grow = 1,
                    min_width = 0,
                    children = {
                        Zenith.Text({ text = Strings.truncate(tostring(media.title), 28), font_size = Theme.font.label, font_weight = "bold", color = Theme.text, truncate = true }),
                        Zenith.Text({ text = Strings.truncate(artist, 30), font_size = Theme.font.caption, color = Theme.primary, truncate = true }),
                    },
                }),
                Zenith.Box({
                    width = 32,
                    height = 32,
                    direction = "row",
                    align_items = "center",
                    justify_content = "center",
                    border_radius = Theme.radius.full,
                    background = Theme.primary,
                    children = {
                        Icons.node(if media.status == "Playing" then "media_pause" else "media_play", 14, Theme.on_primary),
                    },
                }),
            },
        }))
    end

    table.insert(center_children, Zenith.Box({ height = 12 }))
    table.insert(center_children, password_field())
    table.insert(center_children, Zenith.Text({ id = "lock_status", text = message, font_size = Theme.font.label, color = message_color }))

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
                justify_content = "flex_start",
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
                children = {
                    top_bar,
                    Zenith.Box({
                        direction = "column",
                        align_items = "center",
                        justify_content = "center",
                        gap = 12,
                        flex_grow = 1,
                        width = "100%",
                        padding = { bottom = 34 },
                        children = center_children,
                    }),
                },
            }),
        },
    } :: any)
end

return LockScreen()
