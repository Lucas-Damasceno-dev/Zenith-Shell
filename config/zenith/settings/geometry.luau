--!strict
local Overlay = Zenith.import("core/overlay")

export type WindowGeometry = {
    width: number,
    height: number,
    sidebar_width: number,
    content_width: number,
    is_compact: boolean,
}

local Geometry = {}

function Geometry.calculate(outputs: { any }?, scale: number?): WindowGeometry
    local s = if scale and scale > 0 then scale else 1
    local mon: any = nil
    if type(outputs) == "table" and #outputs > 0 then
        for _, o in ipairs(outputs) do
            if o.focused then
                mon = o
                break
            end
        end
        mon = mon or outputs[1]
    end

    local w, h = 1040, 660
    if mon and mon.width and mon.height then
        w = math.max(720, math.min(1040, math.floor((mon.width / s) * 0.92)))
        h = math.max(480, math.min(660, math.floor((mon.height / s) * 0.88)))
    end

    local is_compact = w < 900
    local sb = if is_compact then 180 else 220
    return {
        width = w,
        height = h,
        sidebar_width = sb,
        -- divisória (1) + padding do conteúdo (16+16) + respiro da rolagem (15): antes "- 80" deixava
        -- ~47 px vazios só à direita (seções desalinhadas da área)
        content_width = w - sb - 48,
        is_compact = is_compact,
    }
end

function Geometry.current(): WindowGeometry
    local ok, outs = pcall((Zenith :: any).outputs)
    return Geometry.calculate(if ok and type(outs) == "table" then outs else nil, Overlay.ui_scale())
end

return Geometry
