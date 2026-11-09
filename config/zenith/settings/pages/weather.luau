--!strict
-- Zenith Desktop Shell — Settings: Clima
-- Cidade, unidades e condição; dados de wttr.in com cache de 10 minutos no engine.

local C = Zenith.import("settings/components")

local function WeatherPage()
    return C.page("settings_page_weather", "Clima", "Consulta wttr.in a cada 10 min (requer rede; a cidade é enviada ao serviço). Cidade vazia = localização por IP.", {
        C.preview("weather_showcase_banner", "weather"),
        C.enable_card("weather", "Habilita ou oculta o widget de clima."),
        C.section("Local", "Cidade consultada (também em Sistema › Comandos & Serviços).", {
            C.row({ C.text_field("input_weather_city", "services.weatherCity", "", "󰖐", "Cidade", "Recife (vazio = por IP)") }),
        }),
        C.section("Unidades", "Sistema de medida da temperatura.", {
            C.chips("chip_weather_units_", "services.weatherUnits", "metric", {
                { value = "metric", label = "°C", hint = "métrico" },
                { value = "imperial", label = "°F", hint = "imperial" },
            }),
        }),
        C.section("Exibição", "Conteúdo mostrado na barra.", {
            C.row({
                C.toggle("toggle_weather_condition", "bar.weather.show_condition", false, "󰖐", "Condição"),
                C.toggle("toggle_weather_show_city", "bar.weather.show_city", false, "󰖐", "Exibir Cidade"),
            }),
        }),
    })
end

return WeatherPage
