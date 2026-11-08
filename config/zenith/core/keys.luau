--!strict
-- Zenith Desktop Shell — Atalhos de teclado dos overlays
-- O engine chama `__zenith_on_key(popup, tecla, mods)` antes do comportamento padrão (Tab/setas/Enter
-- navegam e ativam controles sozinhos). Cada overlay registra um handler com Keys.on(nome, fn);
-- fn devolve true (tratado), "focus:<id do TextInput>", "close" ou nil (segue o padrão do engine).
-- Teclas: letras/dígitos em minúsculas ("z", "f"), nomeadas em inglês ("Enter", "Up", "PageDown").

export type Mods = { ctrl: boolean, shift: boolean, alt: boolean, input: boolean }
type Handler = (key: string, mods: Mods) -> any

local Keys = {}

local handlers: { [string]: Handler } = {}

function Keys.on(popup: string, handler: Handler)
    handlers[string.lower(popup)] = handler
end

function Keys.dispatch(popup: string, key: string, mods: Mods): any
    local h = handlers[string.lower(popup)]
    if not h then
        return nil
    end
    local ok, res = pcall(h, key, mods)
    return if ok then res else nil
end

_G.__zenith_on_key = function(popup: string, key: string, mods: any)
    return Keys.dispatch(popup, key, {
        ctrl = mods and mods.ctrl == true,
        shift = mods and mods.shift == true,
        alt = mods and mods.alt == true,
        input = mods and mods.input == true,
    })
end

return Keys
