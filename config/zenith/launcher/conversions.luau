--!strict
-- Zenith Launcher — Conversões de unidades, temperaturas e bases numéricas
-- Paridade com LauncherConversions.js da Quickshell

local Conversions = {}

export type ConversionResult = {
    value: number,
    value_str: string,
    unit: string,
    label: string,
}

local LENGTH_METERS: { [string]: number } = {
    m = 1,
    km = 1000,
    cm = 0.01,
    mm = 0.001,
    mi = 1609.344,
    ft = 0.3048,
    ["in"] = 0.0254,
    yd = 0.9144,
}

local WEIGHT_KG: { [string]: number } = {
    kg = 1,
    g = 0.001,
    mg = 0.000001,
    lb = 0.453592,
    oz = 0.0283495,
    ton = 1000,
}

local DATA_BYTES: { [string]: number } = {
    b = 1,
    kb = 1024,
    mb = 1048576,
    gb = 1073741824,
    tb = 1099511627776,
}

local TIME_SEC: { [string]: number } = {
    s = 1,
    ms = 0.001,
    min = 60,
    h = 3600,
    d = 86400,
    w = 604800,
}

local UNIT_ALIASES: { [string]: string } = {
    metro = "m", metros = "m", meter = "m", meters = "m", m = "m",
    km = "km", quilometro = "km", quilometros = "km", kilometer = "km", kilometers = "km",
    cm = "cm", centimetro = "cm", centimetros = "cm", centimeter = "cm",
    mm = "mm", milimetro = "mm", milimetros = "mm", millimeter = "mm",
    mi = "mi", milha = "mi", milhas = "mi", mile = "mi", miles = "mi",
    ft = "ft", pe = "ft", pes = "ft", foot = "ft", feet = "ft",
    ["in"] = "in", pol = "in", polegada = "in", polegadas = "in", inch = "in", inches = "in",
    yd = "yd", jarda = "yd", jardas = "yd", yard = "yd", yards = "yd",
    kg = "kg", kilo = "kg", kilos = "kg", quilograma = "kg", quilogramas = "kg",
    g = "g", grama = "g", gramas = "g", gram = "g", grams = "g",
    mg = "mg", miligrama = "mg", miligramas = "mg", milligram = "mg",
    lb = "lb", lbs = "lb", libra = "lb", libras = "lb", pound = "lb", pounds = "lb",
    oz = "oz", onca = "oz", oncas = "oz", ounce = "oz", ounces = "oz",
    ton = "ton", tonelada = "ton", toneladas = "ton",
    b = "b", byte = "b", bytes = "b",
    kb = "kb", kilobyte = "kb", kilobytes = "kb",
    mb = "mb", megabyte = "mb", megabytes = "mb",
    gb = "gb", gigabyte = "gb", gigabytes = "gb",
    tb = "tb", terabyte = "tb", terabytes = "tb",
    s = "s", seg = "s", segundo = "s", segundos = "s", second = "s", seconds = "s",
    ms = "ms", milissegundo = "ms", milissegundos = "ms", millisecond = "ms",
    min = "min", minuto = "min", minutos = "min", minute = "min", minutes = "min",
    h = "h", hr = "h", hrs = "h", hora = "h", horas = "h", hour = "h", hours = "h",
    d = "d", dia = "d", dias = "d", day = "d", days = "d",
    w = "w", semana = "w", semanas = "w", week = "w", weeks = "w",
    c = "c", celsius = "c",
    f = "f", fahrenheit = "f",
    k = "k", kelvin = "k",
}

local function normalize_unit(unit: string): string?
    local clean = string.lower((string.gsub(unit, "[^%w]", "")))
    return UNIT_ALIASES[clean]
end

local function format_num(val: number): string
    if math.floor(val) == val then
        return string.format("%d", val)
    elseif math.abs(val) >= 100 then
        return string.format("%.2f", val)
    elseif math.abs(val) >= 1 then
        return string.format("%.4f", val)
    else
        return string.format("%.6g", val)
    end
end

-- Tenta converter uma expressão do tipo "100 km in mi", "50 kg to lb", "100 c in f"
function Conversions.evaluate_conversion(query: string): ConversionResult?
    local trimmed = string.match(query, "^%s*(.-)%s*$") or ""
    -- Remove '=' inicial se houver
    if string.sub(trimmed, 1, 1) == "=" then
        trimmed = string.match(string.sub(trimmed, 2), "^%s*(.-)%s*$") or ""
    end

    local amount_str, from_unit_raw, to_unit_raw = string.match(trimmed, "^([%d%.]+)%s*([%a]+)%s+(?:in|to|em|para)%s+([%a]+)$")
    if not amount_str or not from_unit_raw or not to_unit_raw then
        return nil
    end

    local amount = tonumber(amount_str)
    if not amount then
        return nil
    end

    local from_u = normalize_unit(from_unit_raw)
    local to_u = normalize_unit(to_unit_raw)
    if not from_u or not to_u then
        return nil
    end

    -- Conversão de Temperatura
    if (from_u == "c" or from_u == "f" or from_u == "k") and (to_u == "c" or to_u == "f" or to_u == "k") then
        local kelvin = amount
        if from_u == "c" then
            kelvin = amount + 273.15
        elseif from_u == "f" then
            kelvin = (amount - 32) * 5 / 9 + 273.15
        end

        local result = kelvin
        if to_u == "c" then
            result = kelvin - 273.15
        elseif to_u == "f" then
            result = (kelvin - 273.15) * 9 / 5 + 32
        end

        local label = string.format("%s %s = %s %s", amount_str, string.upper(from_u), format_num(result), string.upper(to_u))
        return {
            value = result,
            value_str = format_num(result),
            unit = string.upper(to_u),
            label = label,
        }
    end

    -- Comprimento
    if LENGTH_METERS[from_u] and LENGTH_METERS[to_u] then
        local meters = amount * LENGTH_METERS[from_u]
        local result = meters / LENGTH_METERS[to_u]
        local label = string.format("%s %s = %s %s", amount_str, from_u, format_num(result), to_u)
        return {
            value = result,
            value_str = format_num(result),
            unit = to_u,
            label = label,
        }
    end

    -- Peso / Massa
    if WEIGHT_KG[from_u] and WEIGHT_KG[to_u] then
        local kg = amount * WEIGHT_KG[from_u]
        local result = kg / WEIGHT_KG[to_u]
        local label = string.format("%s %s = %s %s", amount_str, from_u, format_num(result), to_u)
        return {
            value = result,
            value_str = format_num(result),
            unit = to_u,
            label = label,
        }
    end

    -- Dados digitais
    if DATA_BYTES[from_u] and DATA_BYTES[to_u] then
        local bytes = amount * DATA_BYTES[from_u]
        local result = bytes / DATA_BYTES[to_u]
        local label = string.format("%s %s = %s %s", amount_str, string.upper(from_u), format_num(result), string.upper(to_u))
        return {
            value = result,
            value_str = format_num(result),
            unit = string.upper(to_u),
            label = label,
        }
    end

    -- Tempo
    if TIME_SEC[from_u] and TIME_SEC[to_u] then
        local sec = amount * TIME_SEC[from_u]
        local result = sec / TIME_SEC[to_u]
        local label = string.format("%s %s = %s %s", amount_str, from_u, format_num(result), to_u)
        return {
            value = result,
            value_str = format_num(result),
            unit = to_u,
            label = label,
        }
    end

    return nil
end

return Conversions
