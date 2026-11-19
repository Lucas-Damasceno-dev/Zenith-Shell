--!strict
-- Zenith Desktop Shell — Settings: Clima
-- Cidade, unidades e condição; dados de wttr.in com cache de 10 minutos no engine.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function WeatherPage()
    return C.page("settings_page_weather", "Clima", "Previsão do tempo e temperatura. Cidade vazia busca por localização IP.", {
        C.preview("weather_showcase_banner", "weather"),
        C.section("Menu ao clicar", "Prévia da previsão completa aberta ao clicar no widget.", {
            C.overlay_preview("preview_weather", "Weather"),
        }),
        C.enable_card("weather", "Habilita ou oculta o widget de clima."),
        C.section("Local e unidades", "Cidade consultada e escala métrica ou imperial de temperatura.", {
            C.row({ C.text_field("input_weather_city", "services.weatherCity", "", "󰖐", "Cidade", "Recife (vazio = por IP)") }),
            C.chips("chip_weather_units_", "services.weatherUnits", "metric", {
                { value = "metric", label = "°C", hint = "métrico" },
                { value = "imperial", label = "°F", hint = "imperial" },
            }),
        }),
        C.section("Exibição", "Conteúdo mostrado na barra.", {
            C.row({
                C.toggle("toggle_weather_condition", "bar.weather.show_condition", false, "󰖐", "Condição", "Exibe descrição do tempo como Ensolarado ou Chuva"),
                C.toggle("toggle_weather_show_city", "bar.weather.show_city", false, "󰖐", "Exibir Cidade", "Exibe o nome do município junto à temperatura"),
            }),
        }),
        C.section("Ação ao Clicar", "Comportamento ao interagir com o widget de clima na barra.", {
            C.chips("chip_weather_click_action_", "bar.weather.click_action", "popup:toggle:Weather", {
                { value = "popup:toggle:Weather", label = "Previsão Completa", hint = "Abre overlay" },
                { value = "none", label = "Nenhuma", hint = "Sem ação" },
            }),
            C.row({
                C.button("btn_open_weather_popup", "󰖐", "Abrir Previsão Completa", function()
                    Zenith.action("popup:toggle:Weather")
                end),
            }),
        }),
        C.section("Ações rápidas", "Atualização forçada do tempo e redefinição.", {
            C.grid({
                C.button("btn_weather_refresh", "󰖐", "Atualizar Clima", function()
                    Zenith.action("weather:refresh")
                end),
                C.button("btn_weather_reset", "󰦨", "Redefinir Opções", function()
                    Store.reset("bar.weather")
                    Store.reset("services.weatherCity")
                    Store.reset("services.weatherUnits")
                end),
            }, 2),
        }),
    })
end

return WeatherPage
