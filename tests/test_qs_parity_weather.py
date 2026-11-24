#!/usr/bin/env python3
"""Automated parity tests for Quickshell -> Zenith migration in AREA=weather.

Verifies parity across:
1. Weather.luau starts with --!strict and has zero hardcoded hex colors.
2. Layout structure has parity with BarWeatherPopup.qml (Hero Card, Hourly Forecast, Daily Forecast, Metrics Strip).
3. Rich layout is active both in preview and in real-time when extended fields are provided.
4. Conditional hiding when data fields are absent (no fake static data in real-time mode).
5. All 6 metric pills are supported: feels_like, wind, humidity, uv, pressure, sun.
6. Zenith definitions (zenith.d.luau) and Runtime bindings expose full WeatherSnapshot contract.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
OVERLAYS_DIR = ZENITH_DIR / "overlays"
SERVICES_DIR = ROOT / "crates" / "zenith-services" / "src"
RUNTIME_DIR = ROOT / "crates" / "zenith-runtime" / "src"


class TestQSParityWeather(unittest.TestCase):
    def setUp(self):
        self.weather_luau = (OVERLAYS_DIR / "Weather.luau").read_text(encoding="utf-8")
        self.zenith_d = (ZENITH_DIR / "zenith.d.luau").read_text(encoding="utf-8")
        self.weather_rs = (SERVICES_DIR / "weather.rs").read_text(encoding="utf-8")
        self.runtime_lib = (RUNTIME_DIR / "lib.rs").read_text(encoding="utf-8")
        if (RUNTIME_DIR / "services_bindings.rs").is_file():
            self.runtime_lib += "\n" + (RUNTIME_DIR / "services_bindings.rs").read_text(encoding="utf-8")

    def test_strict_mode_and_zero_hex(self):
        """Weather.luau must begin with --!strict and have zero hardcoded hex colors."""
        self.assertTrue(
            self.weather_luau.startswith("--!strict"),
            "Weather.luau must start with --!strict",
        )
        hex_pattern = re.compile(r"#[0-9a-fA-F]{3,8}\b")
        hexes = hex_pattern.findall(self.weather_luau)
        self.assertEqual(
            hexes,
            [],
            f"Weather.luau must not contain hardcoded hex codes: {hexes}",
        )

    def test_zenith_d_luau_weather_contract(self):
        """zenith.d.luau must declare WeatherSnapshot with all extended fields."""
        self.assertIn("type WeatherHourly", self.zenith_d)
        self.assertIn("type WeatherDaily", self.zenith_d)
        self.assertIn("type WeatherSnapshot", self.zenith_d)
        self.assertIn("feels_like: number?", self.zenith_d)
        self.assertIn("humidity: number?", self.zenith_d)
        self.assertIn("wind_kmh: number?", self.zenith_d)
        self.assertIn("wind_dir: string?", self.zenith_d)
        self.assertIn("uv: number?", self.zenith_d)
        self.assertIn("pressure: number?", self.zenith_d)
        self.assertIn("sunrise: string?", self.zenith_d)
        self.assertIn("sunset: string?", self.zenith_d)
        self.assertIn("hourly: { WeatherHourly }?", self.zenith_d)
        self.assertIn("daily: { WeatherDaily }?", self.zenith_d)
        self.assertIn("Weather: () -> WeatherSnapshot", self.zenith_d)

    def test_runtime_binding_exposes_extended_fields(self):
        """zenith-runtime binding must populate all optional weather fields into Luau table."""
        self.assertIn('tbl.set("feels_like"', self.runtime_lib)
        self.assertIn('tbl.set("humidity"', self.runtime_lib)
        self.assertIn('tbl.set("wind_kmh"', self.runtime_lib)
        self.assertIn('tbl.set("wind_dir"', self.runtime_lib)
        self.assertIn('tbl.set("uv"', self.runtime_lib)
        self.assertIn('tbl.set("pressure"', self.runtime_lib)
        self.assertIn('tbl.set("sunrise"', self.runtime_lib)
        self.assertIn('tbl.set("sunset"', self.runtime_lib)
        self.assertIn('tbl.set("hourly"', self.runtime_lib)
        self.assertIn('tbl.set("daily"', self.runtime_lib)

    def test_weather_rs_engine_architecture(self):
        """zenith-services weather.rs must implement Open-Meteo HTTPS + WMO forecast structures."""
        self.assertIn("pub struct HourlyForecast", self.weather_rs)
        self.assertIn("pub struct DailyForecast", self.weather_rs)
        self.assertIn("parse_open_meteo_forecast", self.weather_rs)
        self.assertIn("https://api.open-meteo.com/v1/forecast", self.weather_rs)
        self.assertIn("https://geocoding-api.open-meteo.com/v1/search", self.weather_rs)
        self.assertIn("wmo_code_to_condition_and_icon", self.weather_rs)
        self.assertIn("format_day_name", self.weather_rs)

    def test_overlay_layout_ids_and_parity(self):
        """Weather.luau must declare all required Quickshell parity node IDs."""
        expected_ids = [
            "weather_top_bar",
            "weather_tab_dashboard",
            "weather_tab_settings",
            "weather_hero_card",
            "weather_hero_condition",
            "weather_hero_icon",
            "weather_hero_temp",
            "weather_hourly_card",
            "weather_daily_card",
            "weather_metrics_strip",
            "weather_pill_feels",
            "weather_pill_wind",
            "weather_pill_humidity",
            "weather_pill_uv",
            "weather_pill_pressure",
            "weather_pill_sun",
        ]
        for node_id in expected_ids:
            self.assertIn(
                node_id,
                self.weather_luau,
                f"Weather.luau must contain node ID {node_id}",
            )

    def test_overlay_conditional_rendering_no_fake_data(self):
        """Real-time mode must conditionally render blocks without hardcoded fallback strings."""
        # Must not have hardcoded "Lacuna de engine" message anymore
        self.assertNotIn("Lacuna de engine", self.weather_luau)
        # Must inspect active_hourly and active_daily dynamically
        self.assertIn("active_hourly", self.weather_luau)
        self.assertIn("active_daily", self.weather_luau)
        # Hourly and daily cards are only constructed if data exists
        self.assertIn("if has_hourly and active_hourly then", self.weather_luau)
        self.assertIn("if has_daily and active_daily then", self.weather_luau)
        # Metric pills are populated conditionally into a list
        self.assertIn("local pills: { any } = {}", self.weather_luau)
        self.assertIn("if #pills > 0 then", self.weather_luau)


if __name__ == "__main__":
    unittest.main()
