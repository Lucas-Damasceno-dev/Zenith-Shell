--!strict
-- Zenith Desktop Shell — Unicode-Safe String Utilities
-- Truncates strings respecting UTF-8 code points without byte boundary corruption

local Strings = {}

function Strings.truncate(s: string, max_chars: number, suffix: string?): string
    local len = utf8.len(s)
    if not len or len <= max_chars then
        return s
    end
    local byte_offset = utf8.offset(s, max_chars + 1)
    if byte_offset then
        return string.sub(s, 1, byte_offset - 1) .. (suffix or "…")
    end
    return s
end

-- Aspas simples POSIX para embutir texto arbitrário num comando de shell (`'` → `'\''`).
-- Prefira as ações `copy:`/`open:` (argv, sem shell); use isto só quando o shell é o objetivo
-- (ex.: rodar no terminal o comando que a pessoa digitou).
function Strings.shell_quote(s: string): string
    return "'" .. (string.gsub(s, "'", "'\\''")) .. "'"
end

return Strings
