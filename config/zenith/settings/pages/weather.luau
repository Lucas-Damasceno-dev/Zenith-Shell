--!strict
-- Zenith Desktop Shell — Settings: Clima
-- Cidade, unidades e condição; dados de wttr.in com cache de 10 minutos no engine.

local Store = Zenith.import("core/store")
local C = Zenith.import("settings/components")

local function WeatherPage()
    return C.page("settings_page_weather", "Clima", "", {
        C.preview("weather_showcase_banner", "weather"),
        C.section("Menu ao clicar", "", {
            C.overlay_preview("preview_weather", "Weather"),
        }),
        C.enable_card("weather", ""),
        C.section("Local e unidades", "", {
            C.row({ C.text_field("input_weather_city", "services.weatherCity", "", "󰖐", "Cidade", "vazio = por IP") }),
            C.chips("chip_weather_units_", "services.weatherUnits", "metric", {
                { value = "metric", label = "°C" },
                { value = "imperial", label = "°F" },
            }),
        }),
        C.section("Rótulo", "", {
            C.row({
                C.toggle("toggle_weather_condition", "bar.weather.show_condition", false, "󰖐", "Condição", nil),
                C.toggle("toggle_weather_show_city", "bar.weather.show_city", false, "󰖐", "Cidade", nil),
            }),
        }),
        C.section("Clique", "", {
            C.chips("chip_weather_click_action_", "bar.weather.click_action", "popup:toggle:Weather", {
                { value = "popup:toggle:Weather", label = "Abrir Clima" },
                { value = "none", label = "Nenhuma" },
            }),
            C.row({
                C.button("btn_open_weather_popup", "󰖐", "Abrir Clima", function()
                    Zenith.action("popup:toggle:Weather")
                end),
            }),
        }),
        C.section("Ações rápidas", "", {
            C.grid({
                C.button("btn_weather_refresh", "󰖐", "Atualizar", function()
                    Zenith.action("weather:refresh")
                end),
                C.button("btn_weather_reset", "󰦨", "Redefinir", function()
                    Store.reset("bar.weather")
                    Store.reset("services.weatherCity")
                    Store.reset("services.weatherUnits")
                end),
            }, 2),
        }),
    })
end

return WeatherPage
