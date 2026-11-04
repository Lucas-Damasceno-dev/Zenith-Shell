--!strict
-- Zenith Desktop Shell — Theme System & Token Resolver

local Store = Zenith.import("core/store")

local function resolve_tokens()
    local ok, tokens = pcall(function()
        if type(Zenith.Theme) == "function" then
            return Zenith.Theme()
        end
        return nil
    end)

    if ok and tokens and type(tokens) == "table" then
        return tokens
    end

    -- Fallback theme tokens (Catppuccin Mocha / Tokyo Night inspired)
    return {
        background = "#11111b",
        surface = "#181825",
        surface_variant = "#1e1e2e",
        surface_container_low = "#14141e",
        primary = "#7c4dff",
        primary_container = "#7c4dff33",
        text = "#cdd6f4",
        text_muted = "#a6adc8",
        border = "#313244",
        outline = "#45475a",
        error = "#f38ba8",
    }
end

local tokens = resolve_tokens()

local Theme = {
    background = tokens.background or "#11111b",
    surface = tokens.surface or "#181825",
    surface_variant = tokens.surface_variant or "#1e1e2e",
    surface_container_low = tokens.surface_container_low or "#14141e",
    primary = Store.get("accentColor", tokens.primary or "#7c4dff"),
    primary_container = tokens.primary_container or "#7c4dff33",
    text = tokens.text or "#cdd6f4",
    text_muted = tokens.text_muted or "#a6adc8",
    border = tokens.border or "#313244",
    error = tokens.error or "#f38ba8",
}

function Theme.get(name: string, fallback: string?): string
    local val = (Theme :: any)[name]
    if val ~= nil and type(val) == "string" then
        return val
    end
    return fallback or "#cdd6f4"
end

function Theme.alpha(color: string, alpha_val: number): string
    if string.sub(color, 1, 1) ~= "#" then
        return color
    end
    local hex = string.sub(color, 2)
    local r, g, b = "00", "00", "00"
    if #hex >= 6 then
        r = string.sub(hex, 1, 2)
        g = string.sub(hex, 3, 4)
        b = string.sub(hex, 5, 6)
    elseif #hex == 3 then
        local c1 = string.sub(hex, 1, 1)
        local c2 = string.sub(hex, 2, 2)
        local c3 = string.sub(hex, 3, 3)
        r = c1 .. c1
        g = c2 .. c2
        b = c3 .. c3
    else
        return color
    end
    local a_num = alpha_val
    if a_num <= 1.0 then
        a_num = math.floor(a_num * 255 + 0.5)
    end
    a_num = math.max(0, math.min(255, math.floor(a_num)))
    local a_hex = string.format("%02x", a_num)
    return "#" .. r .. g .. b .. a_hex
end

function Theme.glass(opacity: number?): string
    local op = opacity or 0.75
    return Theme.alpha(Theme.surface, op)
end

function Theme.tokens(): { [string]: string }
    return {
        background = Theme.background,
        surface = Theme.surface,
        surface_variant = Theme.surface_variant,
        surface_container_low = Theme.surface_container_low,
        primary = Theme.primary,
        primary_container = Theme.primary_container,
        text = Theme.text,
        text_muted = Theme.text_muted,
        border = Theme.border,
        error = Theme.error,
    }
end

return Theme
