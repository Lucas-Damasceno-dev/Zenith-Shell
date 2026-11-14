--!strict
-- Zenith Launcher — Utilitários de cálculo aritmético e codificação de URL
-- Avaliador seguro de expressões aritméticas com parser próprio e percent-encoding RFC 3986

local Calc = {}

local Conversions = Zenith.import("launcher/conversions")

-- Sanitização de valor para cópia segura via wl-copy (só dígitos, ponto e sinais)
function Calc.sanitize_copy_val(str: string): string
    return (string.gsub(str, "[^%d%.%-%+]", ""))
end

-- Codificação percent-encoding para URLs (RFC 3986)
function Calc.url_encode(str: string): string
    return (string.gsub(str, "([^%w%-_.~])", function(c: string)
        return string.format("%%%02X", string.byte(c))
    end))
end

-- Avaliador seguro de expressões aritméticas com parser próprio
-- Suporta +, -, *, /, %, ^, parênteses e vírgula decimal
function Calc.evaluate_calc(raw_query: string): (number?, string?)
    local trimmed = string.match(raw_query, "^%s*(.-)%s*$") or ""
    if #trimmed == 0 then
        return nil, nil
    end

    local expr = trimmed
    if string.sub(trimmed, 1, 1) == "=" then
        expr = string.match(string.sub(trimmed, 2), "^%s*(.-)%s*$") or ""
        if #expr == 0 then
            return nil, nil
        end
    else
        -- Modo implícito (sem '='): exige pelo menos um operador e um dígito
        if not string.find(expr, "[%+%-*%%/%^]") or not string.find(expr, "%d") then
            return nil, nil
        end
    end

    -- Substitui vírgula decimal por ponto
    local normalized = string.gsub(expr, ",", ".")

    -- Validação estrita de caracteres permitidos (%% escapa % no padrão Luau)
    if string.find(normalized, "[^%d%s%+%-*%%/%^%(%)%.]") then
        -- Suporte a hexadecimais (ex: 0xff)
        local hex_num = string.match(expr, "^0x[%da-fA-F]+$")
        if hex_num then
            local val = tonumber(hex_num)
            if val then
                return val, string.format("%d (0x%X)", val, val)
            end
        end
        -- Suporte a conversões de unidades (ex: 10 km in mi, 25 c in f)
        if Conversions and type(Conversions.evaluate_conversion) == "function" then
            local conv = Conversions.evaluate_conversion(raw_query)
            if conv then
                return conv.value, conv.label
            end
        end
        return nil, nil
    end

    -- Tokenizer
    local tokens: { string } = {}
    local i = 1
    local len = #normalized
    local has_digit = false

    while i <= len do
        local c = string.sub(normalized, i, i)
        if string.find(c, "%s") then
            i += 1
        elseif string.find(c, "[%+%-*%%/%^%(%)]") then
            table.insert(tokens, c)
            i += 1
        elseif string.find(c, "[%d%.]") then
            local num_str = string.match(normalized, "^%d*%.?%d+", i)
            if not num_str then
                num_str = string.match(normalized, "^%d+%.?", i)
            end
            if not num_str or #num_str == 0 then
                return nil, nil
            end
            if string.find(num_str, "%d") then
                has_digit = true
            end
            table.insert(tokens, num_str)
            i += #num_str
        else
            return nil, nil
        end
    end

    if #tokens == 0 or not has_digit then
        return nil, nil
    end

    -- Parser recursivo descendente
    local pos = 1
    local function peek(): string?
        return tokens[pos]
    end
    local function get(): string?
        local t = tokens[pos]
        pos += 1
        return t
    end

    local parse_expr: () -> number?
    local parse_term: () -> number?
    local parse_power: () -> number?
    local parse_unary: () -> number?
    local parse_factor: () -> number?

    parse_expr = function(): number?
        local left = parse_term()
        if left == nil then return nil end
        while peek() == "+" or peek() == "-" do
            local op = get()
            local right = parse_term()
            if right == nil then return nil end
            if op == "+" then
                left = left + right
            else
                left = left - right
            end
        end
        return left
    end

    parse_term = function(): number?
        local left = parse_power()
        if left == nil then return nil end
        while peek() == "*" or peek() == "/" or peek() == "%" do
            local op = get()
            local right = parse_power()
            if right == nil then return nil end
            if op == "*" then
                left = left * right
            elseif op == "/" then
                if right == 0 then return nil end
                left = left / right
            elseif op == "%" then
                if right == 0 then return nil end
                left = left % right
            end
        end
        return left
    end

    parse_power = function(): number?
        local left = parse_unary()
        if left == nil then return nil end
        if peek() == "^" then
            get()
            local right = parse_power()
            if right == nil then return nil end
            left = left ^ right
        end
        return left
    end

    parse_unary = function(): number?
        if peek() == "+" then
            get()
            return parse_unary()
        elseif peek() == "-" then
            get()
            local sub = parse_unary()
            return if sub ~= nil then -sub else nil
        end
        return parse_factor()
    end

    parse_factor = function(): number?
        local t = get()
        if t == nil then return nil end
        if t == "(" then
            local inside = parse_expr()
            if inside == nil then return nil end
            if get() ~= ")" then return nil end
            return inside
        end
        local n = tonumber(t)
        return n
    end

    local res = parse_expr()
    if res == nil or pos <= #tokens then
        return nil, nil
    end

    if res ~= res or res == math.huge or res == -math.huge then
        return nil, nil
    end

    local formatted: string
    if math.floor(res) == res and math.abs(res) < 1e14 then
        formatted = string.format("%.0f", res)
    else
        formatted = string.format("%.10g", res)
    end

    return res, formatted
end

return Calc
