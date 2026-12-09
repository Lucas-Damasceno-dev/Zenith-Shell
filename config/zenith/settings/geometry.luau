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
    -- Inclui o rail lateral (+26) para que sidebar_width seja a largura real do wrapper
    local sb = if is_compact then 206 else 246
    -- Padding horizontal do conteúdo (compacto: 14+14=28; normal: 18+18=36) + respiro da rolagem/borda (12)
    local content_width = if is_compact then w - sb - 28 - 12 else w - sb - 48
    return {
        width = w,
        height = h,
        sidebar_width = sb,
        content_width = content_width,
        is_compact = is_compact,
    }
end

function Geometry.current(): WindowGeometry
    local ok, outs = pcall((Zenith :: any).outputs)
    return Geometry.calculate(if ok and type(outs) == "table" then outs else nil, Overlay.ui_scale())
end

return Geometry
