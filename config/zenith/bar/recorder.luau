--!strict
-- Zenith Desktop Shell — Indicador de Gravação de Tela (wf-recorder)
-- Ponto vermelho enquanto grava; clique para a gravação. Oculto quando parado (padrão).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")

local function Recorder(props: any?)
    if Store.get("bar.recorder.enabled", true) == false then
        return Common.hidden("zenith_recorder_widget")
    end
    local compact = Common.style(props)
    local show_label = Store.get("bar.recorder.show_label", false) == true
    local recording = Common.service("IsRecording") == true
    if not recording and Store.get("bar.recorder.hide_when_idle", true) ~= false then
        return Common.hidden("zenith_recorder_widget")
    end

    local children: { any } = {
        Zenith.Text({ id = "recorder_widget_icon", text = if recording then "󰑊" else "󰑋", font_size = Common.icon_size(compact), color = if recording then Theme.error else Theme.text_muted }),
    }
    if show_label and recording then
        table.insert(children, Zenith.Text({
            id = "recorder_widget_text",
            text = "REC",
            font_size = Common.text_size(compact),
            font_weight = "bold",
            color = Theme.error,
        }))
    end

    return Common.frame("zenith_recorder_widget", props, {
        tooltip = if recording then "Gravando tela • clique para parar" else "Clique para gravar a tela (região)",
        on_click = "record:toggle",
        children = children,
    })
end

return Recorder
