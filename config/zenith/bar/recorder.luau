--!strict
-- Zenith Desktop Shell — Indicador de Gravação de Tela (wf-recorder)
-- Ponto vermelho enquanto grava; clique para a gravação. Oculto quando parado (padrão).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local Common = Zenith.import("bar/common")
local Strings = Zenith.import("core/strings")

local function build_record_action(): string
    local audio = Store.get("bar.recorder.audio", false) == true
    local fps = tonumber(Store.get("bar.recorder.fps", 0)) or 0
    local mode = tostring(Store.get("bar.recorder.mode", "fullscreen"))
    local raw_dir = tostring(Store.get("bar.recorder.dir", "/tmp"))

    local is_default = (not audio) and (fps <= 0) and (mode == "fullscreen") and (raw_dir == "/tmp")
    if is_default then
        return "record:toggle"
    end

    local home = if type((Zenith :: any).env) == "function" then (Zenith :: any).env("HOME") else nil
    local dir = raw_dir
    if dir == "" then
        dir = "/tmp"
    elseif type(home) == "string" and home ~= "" then
        if dir == "~" or dir == "$HOME" then
            dir = home
        elseif string.sub(dir, 1, 2) == "~/" then
            dir = home .. "/" .. string.sub(dir, 3)
        elseif string.sub(dir, 1, 6) == "$HOME/" then
            dir = home .. "/" .. string.sub(dir, 7)
        end
    elseif string.sub(dir, 1, 2) == "~/" then
        dir = "$HOME/" .. string.sub(dir, 3)
    elseif dir == "~" then
        dir = "$HOME"
    end
    if #dir > 1 and string.sub(dir, -1) == "/" then
        dir = string.sub(dir, 1, -2)
    end
    local quoted_dir: string
    if dir == "$HOME" then
        quoted_dir = '"$HOME"'
    elseif string.sub(dir, 1, 6) == "$HOME/" then
        quoted_dir = '"$HOME"/' .. Strings.shell_quote(string.sub(dir, 7))
    else
        quoted_dir = Strings.shell_quote(dir)
    end

    local parts: { string } = { "wf-recorder" }
    if audio then
        table.insert(parts, "-a")
    end
    if fps > 0 then
        table.insert(parts, "-r " .. tostring(fps))
    end
    if mode == "region" then
        table.insert(parts, '-g "$(slurp)"')
    end
    table.insert(parts, "-f " .. quoted_dir .. "/zenith-record-$(date +%s).mp4")

    return "cmd:" .. table.concat(parts, " ")
end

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

    local mode = tostring(Store.get("bar.recorder.mode", "fullscreen"))
    local idle_tooltip = if mode == "region" then "Clique para gravar a tela (região)" else "Clique para gravar a tela"

    return Common.frame("zenith_recorder_widget", props, {
        tooltip = if recording then "Gravando tela • clique para parar" else idle_tooltip,
        on_click = if recording then "record:toggle" else build_record_action(),
        children = children,
    })
end

return Recorder
