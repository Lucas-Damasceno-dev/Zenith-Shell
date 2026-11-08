--!strict
-- Zenith Desktop Shell — Configurações: Widget personalizado (saída de comando)
-- Uma página serve todas as instâncias (bar.custom_widgets): a categoria ativa é o id da instância.
-- Opções em bar.custom_<n>.*; estilo/ações comuns vêm do cartão C.widget_options (via contexto).

local Store = Zenith.import("core/store")
local Theme = Zenith.import("core/theme")
local C = Zenith.import("settings/components")
local Widgets = Zenith.import("bar/widgets")

local function CustomPage()
    local id = tostring(Store.get("ui.settings.category", ""))
    if not string.match(id, "^custom_%d+$") then
        return C.page("settings_page_custom", "Widget personalizado", "Crie um em Barra › Clusters › Novo widget personalizado.", {})
    end
    local prefix = "bar." .. id
    local output = tostring(Store.get("ephemeral:custom." .. id .. ".output", "—"))
    local err = Store.get("ephemeral:custom." .. id .. ".error", nil)
    return C.page("settings_page_" .. id, tostring(Store.get(prefix .. ".label", "Personalizado")),
        "Mostra a 1ª linha da saída de um comando (sh -c) e atualiza no intervalo escolhido. Clique no widget: atualizar agora.", {
            C.preview(id .. "_showcase_banner", id),
            C.enable_card(id, "Habilita ou oculta este widget sem perder o comando."),
            C.section("Comando", "Roda em segundo plano (5 s de limite) — não bloqueia a barra.", {
                C.row({ C.text_field("input_" .. id .. "_command", prefix .. ".command", "", "󰆍", "Comando", "ex.: curl -s wttr.in/?format=%t") }),
                Zenith.Text({ id = id .. "_last_output", text = "Última saída: " .. output .. (if err then " • " .. tostring(err) else ""), font_size = Theme.font.caption, color = Theme.text_muted, wrap = true }),
                C.row({
                    C.slider("slider_" .. id .. "_interval", prefix .. ".interval_s", 30, 1, 600, 1, "󱎫", "Intervalo",
                        function(v: number) return if v >= 60 then string.format("%d min %02d s", math.floor(v / 60), v % 60) else string.format("%d s", v) end),
                    C.slider("slider_" .. id .. "_chars", prefix .. ".max_chars", 24, 4, 80, 1, "󰬁", "Máx. caracteres",
                        function(v: number) return tostring(math.floor(v)) end),
                }),
            }),
            C.section("Aparência", "Rótulo (nome na barra e no menu) e ícone Nerd Font.", {
                C.row({
                    C.text_field("input_" .. id .. "_label", prefix .. ".label", "Personalizado", "󰑕", "Rótulo", "Personalizado"),
                    C.text_field("input_" .. id .. "_icon", prefix .. ".icon", "󰘦", "󰀻", "Ícone", "󰘦"),
                }),
                C.row({
                    C.toggle("toggle_" .. id .. "_show_icon", prefix .. ".show_icon", true, "󰀻", "Mostrar ícone"),
                    C.toggle("toggle_" .. id .. "_show_label", prefix .. ".show_label", false, "󰑕", "Rótulo antes da saída"),
                }),
            }),
            C.section("Remover", "Apaga este widget e as opções dele (Ctrl+Z desfaz).", {
                C.row({
                    C.confirm_button("btn_" .. id .. "_remove", "󰆴", "Remover widget", function()
                        Widgets.remove_custom(id)
                        Store.set("ui.settings.category", "bar")
                    end),
                }),
            }),
        })
end

return CustomPage
