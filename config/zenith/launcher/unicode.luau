--!strict
-- Zenith Launcher — Catálogo de símbolos e caracteres Unicode
-- Paridade com unicode_lookup.sh da Quickshell

local Unicode = {}

export type UnicodeItem = {
    char: string,
    codepoint: string,
    name: string,
    category: string,
}

local UNICODE_DB: { UnicodeItem } = {
    -- Setas
    { char = "→", codepoint = "U+2192", name = "Seta para direita (right arrow)", category = "Arrows" },
    { char = "←", codepoint = "U+2190", name = "Seta para esquerda (left arrow)", category = "Arrows" },
    { char = "↑", codepoint = "U+2191", name = "Seta para cima (up arrow)", category = "Arrows" },
    { char = "↓", codepoint = "U+2193", name = "Seta para baixo (down arrow)", category = "Arrows" },
    { char = "⇒", codepoint = "U+21D2", name = "Seta dupla direita (implies)", category = "Arrows" },
    { char = "⇐", codepoint = "U+21D0", name = "Seta dupla esquerda", category = "Arrows" },
    { char = "↔", codepoint = "U+2194", name = "Seta bidirecional (left-right arrow)", category = "Arrows" },
    { char = "↵", codepoint = "U+21B5", name = "Seta de retorno (return/enter)", category = "Arrows" },
    { char = "➜", codepoint = "U+279C", name = "Seta pesada para direita", category = "Arrows" },

    -- Matemática
    { char = "≠", codepoint = "U+2260", name = "Diferente de (not equal)", category = "Math" },
    { char = "≈", codepoint = "U+2248", name = "Aproximadamente (approximately)", category = "Math" },
    { char = "≤", codepoint = "U+2264", name = "Menor ou igual (less than or equal)", category = "Math" },
    { char = "≥", codepoint = "U+2265", name = "Maior ou igual (greater than or equal)", category = "Math" },
    { char = "±", codepoint = "U+00B1", name = "Mais ou menos (plus minus)", category = "Math" },
    { char = "×", codepoint = "U+00D7", name = "Multiplicação (multiplication)", category = "Math" },
    { char = "÷", codepoint = "U+00F7", name = "Divisão (division)", category = "Math" },
    { char = "∞", codepoint = "U+221E", name = "Infinito (infinity)", category = "Math" },
    { char = "∑", codepoint = "U+2211", name = "Somatório (summation)", category = "Math" },
    { char = "∏", codepoint = "U+220F", name = "Produtório (product)", category = "Math" },
    { char = "∫", codepoint = "U+222B", name = "Integral", category = "Math" },
    { char = "√", codepoint = "U+221A", name = "Raiz quadrada (square root)", category = "Math" },
    { char = "∂", codepoint = "U+2202", name = "Derivada parcial (partial)", category = "Math" },
    { char = "∈", codepoint = "U+2208", name = "Pertence a (element of)", category = "Math" },
    { char = "∉", codepoint = "U+2209", name = "Não pertence a (not an element of)", category = "Math" },
    { char = "⊂", codepoint = "U+2282", name = "Subconjunto próprio (subset of)", category = "Math" },

    -- Letras Gregas
    { char = "α", codepoint = "U+03B1", name = "Alfa minúsculo (alpha)", category = "Greek" },
    { char = "β", codepoint = "U+03B2", name = "Beta minúsculo (beta)", category = "Greek" },
    { char = "γ", codepoint = "U+03B3", name = "Gama minúsculo (gamma)", category = "Greek" },
    { char = "δ", codepoint = "U+03B4", name = "Delta minúsculo (delta)", category = "Greek" },
    { char = "Δ", codepoint = "U+0394", name = "Delta maiúsculo (Delta)", category = "Greek" },
    { char = "λ", codepoint = "U+03BB", name = "Lambda minúsculo (lambda)", category = "Greek" },
    { char = "μ", codepoint = "U+03BC", name = "Micro / Mi (mu/micro)", category = "Greek" },
    { char = "π", codepoint = "U+03C0", name = "Pi minúsculo (pi)", category = "Greek" },
    { char = "σ", codepoint = "U+03C3", name = "Sigma minúsculo (sigma)", category = "Greek" },
    { char = "Ω", codepoint = "U+03A9", name = "Ômega maiúsculo (ohm/Omega)", category = "Greek" },

    -- Tipografia e Símbolos
    { char = "©", codepoint = "U+00A9", name = "Copyright", category = "Typography" },
    { char = "®", codepoint = "U+00AE", name = "Marca registrada (registered)", category = "Typography" },
    { char = "™", codepoint = "U+2122", name = "Trade mark", category = "Typography" },
    { char = "•", codepoint = "U+2022", name = "Bullet ponto (bullet)", category = "Typography" },
    { char = "—", codepoint = "U+2014", name = "Travessão em-dash", category = "Typography" },
    { char = "–", codepoint = "U+2013", name = "Meia-risca en-dash", category = "Typography" },
    { char = "…", codepoint = "U+2026", name = "Reticências (ellipsis)", category = "Typography" },
    { char = "«", codepoint = "U+00AB", name = "Aspas angulares esquerdas (guillemet left)", category = "Typography" },
    { char = "»", codepoint = "U+00BB", name = "Aspas angulares direitas (guillemet right)", category = "Typography" },
    { char = "✓", codepoint = "U+2713", name = "Checkmark visto (check)", category = "Symbols" },
    { char = "✗", codepoint = "U+2717", name = "Cruz xis (ballot X)", category = "Symbols" },
    { char = "⚡", codepoint = "U+26A1", name = "Raio alta tensão (high voltage)", category = "Symbols" },
    { char = "★", codepoint = "U+2605", name = "Estrela preenchida (black star)", category = "Symbols" },

    -- Moedas
    { char = "€", codepoint = "U+20AC", name = "Euro", category = "Currency" },
    { char = "$", codepoint = "U+0024", name = "Dólar / Cifrão", category = "Currency" },
    { char = "£", codepoint = "U+00A3", name = "Libra esterlina (pound)", category = "Currency" },
    { char = "¥", codepoint = "U+00A5", name = "Iene (yen)", category = "Currency" },
    { char = "₿", codepoint = "U+20BF", name = "Bitcoin", category = "Currency" },
}

Unicode.UNICODE_DB = UNICODE_DB

function Unicode.search(term: string, limit: number?): { UnicodeItem }
    local max_items = limit or 30
    local raw_term = string.match(term or "", "^%s*(.-)%s*$") or ""
    local clean_term = string.lower(raw_term)

    if #clean_term == 0 then
        local res: { UnicodeItem } = {}
        for i = 1, math.min(#UNICODE_DB, max_items) do
            table.insert(res, UNICODE_DB[i])
        end
        return res
    end

    local results: { UnicodeItem } = {}
    for _, item in ipairs(UNICODE_DB) do
        local name_match = string.find(string.lower(item.name), clean_term, 1, true)
        local cp_match = string.find(string.lower(item.codepoint), clean_term, 1, true)
        local ch_match = string.find(item.char, raw_term, 1, true)
        if name_match or cp_match or ch_match then
            table.insert(results, item)
            if #results >= max_items then
                break
            end
        end
    end

    return results
end

return Unicode
