//! Weather telemetry service for Zenith Shell.
//!
//! Fetches ambient temperature and weather conditions with non-blocking caching.

use std::sync::{Arc, Mutex, OnceLock};
use std::time::{Duration, Instant};
use serde::{Deserialize, Serialize};

/// Hourly forecast item.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct HourlyForecast {
    pub time: String,
    pub temp: f32,
    pub icon: String,
    pub rain: String,
}

/// Daily forecast item.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct DailyForecast {
    pub day: String,
    pub min: f32,
    pub max: f32,
    pub icon: String,
    #[serde(default)]
    pub precip_prob: Option<u8>,
}

/// Weather condition snapshot.
#[derive(Debug, Clone, Serialize, Deserialize, PartialEq)]
pub struct WeatherSnapshot {
    pub temp_c: f32,
    pub condition: String,
    pub icon: String,
    pub city: String,
    pub feels_like: Option<f32>,
    pub humidity: Option<u32>,
    pub wind_kmh: Option<f32>,
    pub wind_dir: Option<String>,
    pub uv: Option<u32>,
    pub pressure: Option<f32>,
    pub sunrise: Option<String>,
    pub sunset: Option<String>,
    pub hourly: Vec<HourlyForecast>,
    pub daily: Vec<DailyForecast>,
}

impl Default for WeatherSnapshot {
    fn default() -> Self {
        Self {
            temp_c: 22.0,
            condition: "Clear".to_string(),
            icon: "󰖙".to_string(),
            city: "Local".to_string(),
            feels_like: None,
            humidity: None,
            wind_kmh: None,
            wind_dir: None,
            uv: None,
            pressure: None,
            sunrise: None,
            sunset: None,
            hourly: Vec::new(),
            daily: Vec::new(),
        }
    }
}

struct WeatherCache {
    snapshot: WeatherSnapshot,
    last_fetch: Instant,
    force_refresh: bool,
}

static CACHE: OnceLock<Arc<Mutex<WeatherCache>>> = OnceLock::new();
static WEATHER_CONFIG: OnceLock<std::sync::RwLock<(String, String)>> = OnceLock::new();

pub struct WeatherService;

impl WeatherService {
    /// Configure city name and temperature unit ("metric" or "imperial").
    pub fn set_config(city: &str, units: &str) {
        let lock = WEATHER_CONFIG.get_or_init(|| std::sync::RwLock::new(("auto".into(), "metric".into())));
        if let Ok(mut g) = lock.write() {
            *g = (city.to_string(), units.to_string());
        }
    }

    fn get_config() -> (String, String) {
        let lock = WEATHER_CONFIG.get_or_init(|| std::sync::RwLock::new(("auto".into(), "metric".into())));
        lock.read()
            .map(|g| g.clone())
            .unwrap_or_else(|_| ("auto".into(), "metric".into()))
    }

    fn cache() -> &'static Arc<Mutex<WeatherCache>> {
        CACHE.get_or_init(|| {
            Arc::new(Mutex::new(WeatherCache {
                snapshot: WeatherSnapshot::default(),
                last_fetch: Instant::now() - Duration::from_secs(3600),
                force_refresh: false,
            }))
        })
    }

    /// Invalidate the weather cache, forcing a new query on the next poll.
    /// Does not block the current thread or perform network I/O synchronously.
    pub fn refresh() {
        let cache_arc = Self::cache();
        if let Ok(mut guard) = cache_arc.lock() {
            guard.force_refresh = true;
            guard.last_fetch = Instant::now()
                .checked_sub(Duration::from_secs(3600))
                .unwrap_or_else(Instant::now);
        }
    }

    /// Check whether the cache is considered stale or marked for refresh.
    pub fn is_cache_stale() -> bool {
        let cache_arc = Self::cache();
        if let Ok(guard) = cache_arc.lock() {
            guard.force_refresh || guard.last_fetch.elapsed() > Duration::from_secs(600)
        } else {
            false
        }
    }

    /// Retrieve current weather conditions with 10-minute cache TTL.
    pub fn snapshot() -> WeatherSnapshot {
        let cache_arc = Self::cache();
        let mut guard = cache_arc.lock().unwrap_or_else(std::sync::PoisonError::into_inner);

        if guard.force_refresh || guard.last_fetch.elapsed() > Duration::from_secs(600) {
            guard.force_refresh = false;
            guard.last_fetch = Instant::now();
            let c_clone = cache_arc.clone();
            std::thread::spawn(move || {
                if let Some(snap) = Self::fetch_remote() {
                    let mut g = c_clone.lock().unwrap_or_else(std::sync::PoisonError::into_inner);
                    g.snapshot = snap;
                }
            });
        }

        guard.snapshot.clone()
    }

    pub const MAX_WEATHER_PAYLOAD: usize = 512 * 1024; // 512 KB

    /// Decodes HTTP chunked transfer encoding raw bytes into assembled payload bytes,
    /// avoiding UTF-8 multibyte boundary slicing panics and imposing maximum payload bounds.
    pub fn decode_chunked_bytes(raw: &[u8]) -> Vec<u8> {
        let mut result = Vec::new();
        let mut remaining = raw;
        while !remaining.is_empty() && result.len() < Self::MAX_WEATHER_PAYLOAD {
            let crlf_pos = match remaining.windows(2).position(|w| w == b"\r\n") {
                Some(pos) => pos,
                None => {
                    let take = (Self::MAX_WEATHER_PAYLOAD - result.len()).min(remaining.len());
                    result.extend_from_slice(&remaining[..take]);
                    break;
                }
            };

            let size_line = &remaining[..crlf_pos];
            let rest = &remaining[crlf_pos + 2..];

            let size_str = match std::str::from_utf8(size_line) {
                Ok(s) => s.trim().split(';').next().unwrap_or("").trim(),
                Err(_) => {
                    let take = (Self::MAX_WEATHER_PAYLOAD - result.len()).min(remaining.len());
                    result.extend_from_slice(&remaining[..take]);
                    break;
                }
            };

            if let Ok(size) = usize::from_str_radix(size_str, 16) {
                if size == 0 {
                    break;
                }
                if size > Self::MAX_WEATHER_PAYLOAD {
                    break;
                }

                if rest.len() >= size {
                    let take = (Self::MAX_WEATHER_PAYLOAD - result.len()).min(size);
                    result.extend_from_slice(&rest[..take]);
                    let after = &rest[size..];
                    remaining = if after.starts_with(b"\r\n") {
                        &after[2..]
                    } else {
                        after
                    };
                } else {
                    let take = (Self::MAX_WEATHER_PAYLOAD - result.len()).min(rest.len());
                    result.extend_from_slice(&rest[..take]);
                    break;
                }
            } else {
                let take = (Self::MAX_WEATHER_PAYLOAD - result.len()).min(remaining.len());
                result.extend_from_slice(&remaining[..take]);
                break;
            }
        }
        result
    }

    /// Decodes HTTP chunked transfer encoding payload.
    pub fn decode_chunked(raw: &str) -> String {
        let bytes = Self::decode_chunked_bytes(raw.as_bytes());
        String::from_utf8_lossy(&bytes).into_owned()
    }

    /// Sanitizes city name against CRLF injection and HTTP request smuggling.
    /// Returns percent-encoded URL-safe query string, or None if illegal control characters are detected.
    pub fn sanitize_city(city: &str) -> Option<String> {
        let trimmed = city.trim();
        if trimmed.is_empty() || trimmed.eq_ignore_ascii_case("auto") || trimmed.eq_ignore_ascii_case("local") {
            return Some(String::new());
        }
        if trimmed.chars().any(|c| c.is_control() || c == '\r' || c == '\n' || c == '\0') {
            return None;
        }

        let mut encoded = String::with_capacity(trimmed.len());
        for b in trimmed.bytes() {
            match b {
                b'a'..=b'z' | b'A'..=b'Z' | b'0'..=b'9' | b'-' | b'_' | b'.' | b'~' => {
                    encoded.push(b as char);
                }
                b' ' => {
                    encoded.push('+');
                }
                _ => {
                    use std::fmt::Write;
                    let _ = write!(encoded, "%{:02X}", b);
                }
            }
        }
        Some(encoded)
    }

    pub const DEFAULT_LATITUDE: f64 = -12.2664;
    pub const DEFAULT_LONGITUDE: f64 = -38.9663;
    pub const DEFAULT_CITY: &'static str = "Feira de Santana";

    /// Converts wind direction degrees `[0..360)` into a 16-point compass label.
    pub fn degrees_to_compass(deg: f32) -> &'static str {
        const DIRS: [&str; 16] = [
            "N", "NNE", "NE", "ENE", "E", "ESE", "SE", "SSE",
            "S", "SSW", "SW", "WSW", "W", "WNW", "NW", "NNW",
        ];
        let normalized = deg.rem_euclid(360.0);
        let idx = ((normalized + 11.25) / 22.5).floor() as usize % 16;
        DIRS[idx]
    }

    /// Exhaustive WMO weather interpretation code (`0..=99`) mapping to Portuguese description and Nerd Font icon.
    pub fn wmo_code_to_condition_and_icon(code: u32, is_day: bool) -> (String, String) {
        let sun_or_moon = if is_day { "󰖙" } else { "󰖔" };
        let partly_icon = if is_day { "󰖕" } else { "󰼱" };
        let (desc, icon) = match code {
            0 => ("Céu limpo", sun_or_moon),
            1 => ("Predominantemente limpo", sun_or_moon),
            2 => ("Parcialmente nublado", partly_icon),
            3 => ("Encoberto", "󰖐"),
            4..=9 => ("Névoa seca", "󰖑"),
            10..=12 => ("Névoa úmida", "󰖑"),
            13 | 17 => ("Relâmpagos distantes", "󰖓"),
            14..=16 => ("Precipitação à vista", "󰖖"),
            18 | 19 => ("Rajadas de vento", "󰖐"),
            20 => ("Garoa recente", "󰖖"),
            21 | 25 => ("Chuva recente", "󰖖"),
            22..=24 | 26 | 27 => ("Neve ou granizo recente", "󰖘"),
            28 => ("Neblina recente", "󰖑"),
            29 => ("Tempestade recente", "󰖓"),
            30..=35 => ("Poeira ou areia", "󰖑"),
            36..=39 => ("Neve soprada", "󰖘"),
            40..=47 => ("Neblina", "󰖑"),
            48 | 49 => ("Neblina com geada", "󰖑"),
            50 | 51 => ("Garoa leve", "󰖖"),
            52 | 53 => ("Garoa moderada", "󰖖"),
            54 | 55 => ("Garoa densa", "󰖖"),
            56 | 57 => ("Garoa congelante", "󰖘"),
            58 | 59 => ("Garoa e chuva", "󰖖"),
            60 | 61 => ("Chuva leve", "󰖖"),
            62 | 63 => ("Chuva moderada", "󰖖"),
            64 | 65 => ("Chuva forte", "󰖖"),
            66 | 67 => ("Chuva congelante", "󰖘"),
            68 | 69 => ("Chuva com neve", "󰖘"),
            70 | 71 => ("Neve leve", "󰖘"),
            72 | 73 => ("Neve moderada", "󰖘"),
            74 | 75 => ("Neve intensa", "󰖘"),
            76..=79 => ("Grãos de neve", "󰖘"),
            80 => ("Pancadas leves de chuva", "󰖖"),
            81 => ("Pancadas moderadas de chuva", "󰖖"),
            82 => ("Pancadas fortes de chuva", "󰖖"),
            83 | 84 => ("Pancadas mistas", "󰖘"),
            85 | 86 => ("Pancadas de neve", "󰖘"),
            87..=90 => ("Granizo leve", "󰖘"),
            91..=94 => ("Chuva pós-tempestade", "󰖖"),
            95 => ("Tempestade", "󰖓"),
            96..=99 => ("Tempestade com granizo", "󰖓"),
            _ => ("Nublado", "󰖐"),
        };
        (desc.to_string(), icon.to_string())
    }

    /// Builds the Open-Meteo HTTPS forecast URL for the given coordinates and units.
    pub fn build_open_meteo_forecast_url(lat: f64, lon: f64, units: &str) -> String {
        let mut url = format!(
            "https://api.open-meteo.com/v1/forecast?latitude={:.4}&longitude={:.4}&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code,surface_pressure,wind_speed_10m,wind_direction_10m&hourly=temperature_2m,precipitation_probability,weather_code,uv_index&daily=weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max,sunrise,sunset,uv_index_max&timezone=auto&forecast_days=7",
            lat, lon
        );
        if units.eq_ignore_ascii_case("imperial") {
            url.push_str("&temperature_unit=fahrenheit&wind_speed_unit=mph");
        }
        url
    }

    /// Builds the Open-Meteo HTTPS geocoding URL for a nominal city query.
    pub fn build_open_meteo_geocoding_url(city: &str) -> Option<String> {
        let encoded = Self::sanitize_city(city)?;
        if encoded.is_empty() {
            return None;
        }
        Some(format!(
            "https://geocoding-api.open-meteo.com/v1/search?name={}&count=1&language=pt&format=json",
            encoded
        ))
    }

    /// Parses Open-Meteo Geocoding JSON into `(latitude, longitude, display_name)`.
    pub fn parse_open_meteo_geocoding(raw_json: &str) -> Option<(f64, f64, String)> {
        let v: serde_json::Value = serde_json::from_str(raw_json).ok()?;
        let first = v.get("results")?.as_array()?.first()?;
        let lat = first.get("latitude")?.as_f64()?;
        let lon = first.get("longitude")?.as_f64()?;
        if !(-90.0..=90.0).contains(&lat) || !(-180.0..=180.0).contains(&lon) {
            return None;
        }
        let name = first
            .get("name")
            .and_then(|n| n.as_str())
            .filter(|s| !s.trim().is_empty())
            .unwrap_or(Self::DEFAULT_CITY)
            .to_string();
        Some((lat, lon, name))
    }

    /// Parses Open-Meteo Forecast JSON into `WeatherSnapshot`.
    pub fn parse_open_meteo_forecast(
        raw_json: &str,
        display_city: &str,
        _units_cfg: &str,
    ) -> Option<WeatherSnapshot> {
        let v: serde_json::Value = serde_json::from_str(raw_json).ok()?;
        let cur = v.get("current")?;

        let temp = cur.get("temperature_2m")?.as_f64()? as f32;
        let wmo_code = cur.get("weather_code").and_then(|c| c.as_u64()).unwrap_or(0) as u32;
        let is_day = cur
            .get("is_day")
            .and_then(|d| d.as_u64())
            .map(|d| d != 0)
            .unwrap_or(true);
        let (condition, icon) = Self::wmo_code_to_condition_and_icon(wmo_code, is_day);

        let feels_like = cur.get("apparent_temperature").and_then(|x| x.as_f64()).map(|x| x as f32);
        let humidity = cur.get("relative_humidity_2m").and_then(|x| x.as_u64()).map(|x| x as u32);
        let wind_kmh = cur.get("wind_speed_10m").and_then(|x| x.as_f64()).map(|x| x as f32);
        let wind_dir = cur
            .get("wind_direction_10m")
            .and_then(|x| x.as_f64())
            .map(|deg| Self::degrees_to_compass(deg as f32).to_string());
        let pressure = cur.get("surface_pressure").and_then(|x| x.as_f64()).map(|x| x as f32);
        let cur_time = cur.get("time").and_then(|t| t.as_str()).unwrap_or("");

        let mut uv: Option<u32> = cur
            .get("uv_index")
            .and_then(|x| x.as_f64())
            .map(|x| x.round().max(0.0) as u32);
        let mut sunrise = None;
        let mut sunset = None;
        let mut hourly = Vec::new();
        let mut daily = Vec::new();

        if let Some(h_obj) = v.get("hourly") {
            let times = h_obj.get("time").and_then(|a| a.as_array());
            let temps = h_obj.get("temperature_2m").and_then(|a| a.as_array());
            let probs = h_obj.get("precipitation_probability").and_then(|a| a.as_array());
            let codes = h_obj.get("weather_code").and_then(|a| a.as_array());
            let uvs = h_obj.get("uv_index").and_then(|a| a.as_array());

            if let (Some(times), Some(temps)) = (times, temps) {
                let start_idx = if !cur_time.is_empty() {
                    let prefix = &cur_time[..cur_time.len().min(13)];
                    times
                        .iter()
                        .position(|t| t.as_str().is_some_and(|s| s >= prefix))
                        .unwrap_or(0)
                } else {
                    0
                };

                if uv.is_none() {
                    uv = uvs
                        .and_then(|arr| arr.get(start_idx))
                        .and_then(|x| x.as_f64())
                        .map(|x| x.round().max(0.0) as u32);
                }

                for i in start_idx..(start_idx + 8).min(times.len()).min(temps.len()) {
                    let raw_t = times[i].as_str().unwrap_or("00:00");
                    let hhmm = raw_t.split('T').nth(1).unwrap_or(raw_t).to_string();
                    let h_temp = temps[i].as_f64().unwrap_or(0.0) as f32;
                    let h_code = codes
                        .and_then(|arr| arr.get(i))
                        .and_then(|c| c.as_u64())
                        .unwrap_or(wmo_code as u64) as u32;
                    let (_, h_icon) = Self::wmo_code_to_condition_and_icon(h_code, true);
                    let rain_pct = probs
                        .and_then(|arr| arr.get(i))
                        .and_then(|p| p.as_u64())
                        .unwrap_or(0);

                    hourly.push(HourlyForecast {
                        time: hhmm,
                        temp: h_temp,
                        icon: h_icon,
                        rain: format!("{}%", rain_pct),
                    });
                }
            }
        }

        if let Some(d_obj) = v.get("daily") {
            let dates = d_obj.get("time").and_then(|a| a.as_array());
            let mins = d_obj.get("temperature_2m_min").and_then(|a| a.as_array());
            let maxs = d_obj.get("temperature_2m_max").and_then(|a| a.as_array());
            let codes = d_obj.get("weather_code").and_then(|a| a.as_array());
            let precip_probs = d_obj.get("precipitation_probability_max").and_then(|a| a.as_array());
            let sunrises = d_obj.get("sunrise").and_then(|a| a.as_array());
            let sunsets = d_obj.get("sunset").and_then(|a| a.as_array());
            let uv_maxs = d_obj.get("uv_index_max").and_then(|a| a.as_array());

            sunrise = sunrises
                .and_then(|a| a.first())
                .and_then(|s| s.as_str())
                .map(|s| s.split('T').nth(1).unwrap_or(s).to_string());
            sunset = sunsets
                .and_then(|a| a.first())
                .and_then(|s| s.as_str())
                .map(|s| s.split('T').nth(1).unwrap_or(s).to_string());

            if uv.is_none() {
                uv = uv_maxs
                    .and_then(|a| a.first())
                    .and_then(|x| x.as_f64())
                    .map(|x| x.round().max(0.0) as u32);
            }

            if let (Some(dates), Some(mins), Some(maxs)) = (dates, mins, maxs) {
                let len = dates.len().min(mins.len()).min(maxs.len()).min(7);
                for idx in 0..len {
                    let date_str = dates[idx].as_str().unwrap_or("");
                    let day_label = Self::format_day_name(date_str, idx == 0);
                    let min_t = mins[idx].as_f64().unwrap_or(0.0) as f32;
                    let max_t = maxs[idx].as_f64().unwrap_or(0.0) as f32;
                    let d_code = codes
                        .and_then(|a| a.get(idx))
                        .and_then(|c| c.as_u64())
                        .unwrap_or(wmo_code as u64) as u32;
                    let (_, d_icon) = Self::wmo_code_to_condition_and_icon(d_code, true);
                    let precip_prob = precip_probs
                        .and_then(|a| a.get(idx))
                        .and_then(|p| p.as_f64())
                        .map(|p| p.round().clamp(0.0, 100.0) as u8);

                    daily.push(DailyForecast {
                        day: day_label,
                        min: min_t,
                        max: max_t,
                        icon: d_icon,
                        precip_prob,
                    });
                }
            }
        }

        let city = if display_city.trim().is_empty()
            || display_city.eq_ignore_ascii_case("auto")
            || display_city.eq_ignore_ascii_case("local")
        {
            Self::DEFAULT_CITY.to_string()
        } else {
            display_city.trim().to_string()
        };

        Some(WeatherSnapshot {
            temp_c: temp,
            condition,
            icon,
            city,
            feels_like,
            humidity,
            wind_kmh,
            wind_dir,
            uv,
            pressure,
            sunrise,
            sunset,
            hourly,
            daily,
        })
    }

    /// Executes an HTTPS GET via `curl` with separated argv (`-fsSL --max-time 8 -- <url>`),
    /// rejecting any non-HTTPS URL or control characters (zero shell injection).
    fn curl_get_https(url: &str) -> Option<String> {
        if !url.starts_with("https://") || url.chars().any(|c| c.is_control()) {
            return None;
        }
        let out = std::process::Command::new("curl")
            .args(["-fsSL", "--max-time", "8", "--", url])
            .stdin(std::process::Stdio::null())
            .stderr(std::process::Stdio::null())
            .output()
            .ok()?;
        if !out.status.success() || out.stdout.is_empty() {
            return None;
        }
        let slice = &out.stdout[..out.stdout.len().min(Self::MAX_WEATHER_PAYLOAD)];
        let body = String::from_utf8_lossy(slice).trim().to_string();
        if body.is_empty() {
            None
        } else {
            Some(body)
        }
    }

    fn resolve_coordinates(city_cfg: &str) -> Option<(f64, f64, String)> {
        let trimmed = city_cfg.trim();
        if trimmed.is_empty()
            || trimmed.eq_ignore_ascii_case("auto")
            || trimmed.eq_ignore_ascii_case("local")
        {
            return Some((
                Self::DEFAULT_LATITUDE,
                Self::DEFAULT_LONGITUDE,
                Self::DEFAULT_CITY.to_string(),
            ));
        }

        if let Some((lat_s, lon_s)) = trimmed.split_once(',') {
            if let (Ok(lat), Ok(lon)) = (lat_s.trim().parse::<f64>(), lon_s.trim().parse::<f64>()) {
                if (-90.0..=90.0).contains(&lat) && (-180.0..=180.0).contains(&lon) {
                    return Some((lat, lon, trimmed.to_string()));
                }
            }
        }

        let geo_url = Self::build_open_meteo_geocoding_url(trimmed)?;
        let geo_body = Self::curl_get_https(&geo_url)?;
        Self::parse_open_meteo_geocoding(&geo_body)
    }

    fn fetch_remote() -> Option<WeatherSnapshot> {
        let (city_cfg, units_cfg) = Self::get_config();
        let (lat, lon, resolved_city) = Self::resolve_coordinates(&city_cfg)?;
        let forecast_url = Self::build_open_meteo_forecast_url(lat, lon, &units_cfg);
        let body = Self::curl_get_https(&forecast_url)?;
        Self::parse_open_meteo_forecast(&body, &resolved_city, &units_cfg)
    }

    /// Formats weekday label in Portuguese ("Hoje", "Dom", "Seg", "Ter", "Qua", "Qui", "Sex", "Sáb").
    pub fn format_day_name(date_str: &str, is_today: bool) -> String {
        if is_today {
            return "Hoje".to_string();
        }
        let parts: Vec<&str> = date_str.split('-').collect();
        if parts.len() == 3 {
            if let (Ok(y), Ok(m), Ok(d)) = (
                parts[0].parse::<i32>(),
                parts[1].parse::<i32>(),
                parts[2].parse::<i32>(),
            ) {
                let t = [0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4];
                let y_adj = if m < 3 { y - 1 } else { y };
                let w = (y_adj + y_adj / 4 - y_adj / 100 + y_adj / 400 + t[(m - 1) as usize] + d) % 7;
                return match w {
                    0 => "Dom",
                    1 => "Seg",
                    2 => "Ter",
                    3 => "Qua",
                    4 => "Qui",
                    5 => "Sex",
                    6 => "Sáb",
                    _ => "—",
                }
                .to_string();
            }
        }
        "—".to_string()
    }

    /// Parses wttr.in JSON j1 payload into a rich WeatherSnapshot.
    pub fn parse_j1(raw_json: &str, city_cfg: &str, units_cfg: &str) -> Option<WeatherSnapshot> {
        let v: serde_json::Value = serde_json::from_str(raw_json).ok()?;
        let is_imperial = units_cfg.eq_ignore_ascii_case("imperial");

        let cur_arr = v.get("current_condition")?.as_array()?;
        let cc = cur_arr.first()?;

        let temp_str = if is_imperial {
            cc.get("temp_F").and_then(|t| t.as_str())
        } else {
            cc.get("temp_C").and_then(|t| t.as_str())
        }?;
        let temp = temp_str.parse::<f32>().ok()?;

        let condition = cc
            .get("weatherDesc")
            .and_then(|vd| vd.as_array())
            .and_then(|a| a.first())
            .and_then(|o| o.get("value"))
            .and_then(|s| s.as_str())
            .unwrap_or("Clear")
            .to_string();

        let weather_code = cc
            .get("weatherCode")
            .and_then(|c| c.as_str())
            .and_then(|s| s.parse::<u32>().ok());

        let icon = Self::icon_for_code_or_condition(weather_code, &condition);

        let feels_like = if is_imperial {
            cc.get("FeelsLikeF").and_then(|t| t.as_str()).and_then(|s| s.parse::<f32>().ok())
        } else {
            cc.get("FeelsLikeC").and_then(|t| t.as_str()).and_then(|s| s.parse::<f32>().ok())
        };

        let humidity = cc
            .get("humidity")
            .and_then(|h| h.as_str())
            .and_then(|s| s.parse::<u32>().ok());

        let wind_kmh = if is_imperial {
            cc.get("windspeedMiles").and_then(|w| w.as_str()).and_then(|s| s.parse::<f32>().ok())
        } else {
            cc.get("windspeedKmph").and_then(|w| w.as_str()).and_then(|s| s.parse::<f32>().ok())
        };

        let wind_dir = cc
            .get("winddir16Point")
            .and_then(|w| w.as_str())
            .map(|s| s.to_string());

        let uv = cc
            .get("uvIndex")
            .and_then(|u| u.as_str())
            .and_then(|s| s.parse::<u32>().ok());

        let pressure = cc
            .get("pressure")
            .and_then(|p| p.as_str())
            .and_then(|s| s.parse::<f32>().ok());

        let mut display_city = if city_cfg.is_empty()
            || city_cfg.eq_ignore_ascii_case("auto")
            || city_cfg.eq_ignore_ascii_case("local")
        {
            v.get("nearest_area")
                .and_then(|na| na.as_array())
                .and_then(|a| a.first())
                .and_then(|item| item.get("areaName"))
                .and_then(|an| an.as_array())
                .and_then(|a| a.first())
                .and_then(|o| o.get("value"))
                .and_then(|s| s.as_str())
                .unwrap_or("Local")
                .to_string()
        } else {
            city_cfg.to_string()
        };

        if display_city.is_empty() {
            display_city = "Local".to_string();
        }

        let mut sunrise = None;
        let mut sunset = None;
        let mut hourly = Vec::new();
        let mut daily = Vec::new();

        if let Some(weather_arr) = v.get("weather").and_then(|w| w.as_array()) {
            if let Some(w0) = weather_arr.first() {
                if let Some(astronomy) = w0.get("astronomy").and_then(|a| a.as_array()).and_then(|a| a.first()) {
                    sunrise = astronomy.get("sunrise").and_then(|s| s.as_str()).map(|s| s.to_string());
                    sunset = astronomy.get("sunset").and_then(|s| s.as_str()).map(|s| s.to_string());
                }

                if let Some(h_arr) = w0.get("hourly").and_then(|h| h.as_array()) {
                    for h_val in h_arr.iter().take(8) {
                        let time_str = h_val.get("time").and_then(|t| t.as_str()).unwrap_or("0");
                        let time_num: u32 = time_str.parse().unwrap_or(0);
                        let hour_formatted = format!("{:02}:00", time_num / 100);

                        let h_temp = if is_imperial {
                            h_val.get("tempF").and_then(|t| t.as_str()).and_then(|s| s.parse::<f32>().ok()).unwrap_or(0.0)
                        } else {
                            h_val.get("tempC").and_then(|t| t.as_str()).and_then(|s| s.parse::<f32>().ok()).unwrap_or(0.0)
                        };

                        let h_desc = h_val
                            .get("weatherDesc")
                            .and_then(|a| a.as_array())
                            .and_then(|a| a.first())
                            .and_then(|o| o.get("value"))
                            .and_then(|s| s.as_str())
                            .unwrap_or("Clear");

                        let h_code = h_val
                            .get("weatherCode")
                            .and_then(|s| s.as_str())
                            .and_then(|s| s.parse::<u32>().ok());

                        let h_icon = Self::icon_for_code_or_condition(h_code, h_desc);

                        let rain_pct = h_val
                            .get("chanceofrain")
                            .and_then(|r| r.as_str())
                            .map(|s| format!("{}%", s))
                            .unwrap_or_else(|| "0%".to_string());

                        hourly.push(HourlyForecast {
                            time: hour_formatted,
                            temp: h_temp,
                            icon: h_icon,
                            rain: rain_pct,
                        });
                    }
                }
            }

            for (idx, w_item) in weather_arr.iter().take(3).enumerate() {
                let date_str = w_item.get("date").and_then(|d| d.as_str()).unwrap_or("");
                let day_label = Self::format_day_name(date_str, idx == 0);

                let min_temp = if is_imperial {
                    w_item.get("mintempF").and_then(|t| t.as_str()).and_then(|s| s.parse::<f32>().ok()).unwrap_or(0.0)
                } else {
                    w_item.get("mintempC").and_then(|t| t.as_str()).and_then(|s| s.parse::<f32>().ok()).unwrap_or(0.0)
                };

                let max_temp = if is_imperial {
                    w_item.get("maxtempF").and_then(|t| t.as_str()).and_then(|s| s.parse::<f32>().ok()).unwrap_or(0.0)
                } else {
                    w_item.get("maxtempC").and_then(|t| t.as_str()).and_then(|s| s.parse::<f32>().ok()).unwrap_or(0.0)
                };

                let d_hourly = w_item.get("hourly").and_then(|h| h.as_array());
                let mid_h = d_hourly.and_then(|arr| arr.get(4).or_else(|| arr.first()));
                let (d_code, d_desc) = if let Some(mh) = mid_h {
                    let c = mh.get("weatherCode").and_then(|s| s.as_str()).and_then(|s| s.parse::<u32>().ok());
                    let desc = mh
                        .get("weatherDesc")
                        .and_then(|a| a.as_array())
                        .and_then(|a| a.first())
                        .and_then(|o| o.get("value"))
                        .and_then(|s| s.as_str())
                        .unwrap_or("Clear");
                    (c, desc)
                } else {
                    (None, "Clear")
                };
                let d_icon = Self::icon_for_code_or_condition(d_code, d_desc);

                daily.push(DailyForecast {
                    day: day_label,
                    min: min_temp,
                    max: max_temp,
                    icon: d_icon,
                    precip_prob: None,
                });
            }
        }

        Some(WeatherSnapshot {
            temp_c: temp,
            condition,
            icon,
            city: display_city,
            feels_like,
            humidity,
            wind_kmh,
            wind_dir,
            uv,
            pressure,
            sunrise,
            sunset,
            hourly,
            daily,
        })
    }

    /// Resolves Nerd Font icon based on WWO weatherCode or condition name.
    pub fn icon_for_code_or_condition(code: Option<u32>, cond: &str) -> String {
        if let Some(c) = code {
            match c {
                113 => "󰖙".to_string(), // Sunny / Clear
                116 => "󰖕".to_string(), // PartlyCloudy
                119 | 122 => "󰖐".to_string(), // Cloudy / Overcast
                143 | 248 | 260 => "󰖑".to_string(), // Fog / Mist
                176 | 263 | 266 | 281 | 284 | 293 | 296 | 299 | 302 | 305 | 308 | 311 | 314 | 353 | 356 | 359 => {
                    "󰖖".to_string()
                } // Rain
                200 | 386 | 389 | 392 | 395 => "󰖓".to_string(), // Thunder / Storm
                179 | 182 | 185 | 227 | 230 | 317 | 320 | 323 | 326 | 329 | 332 | 335 | 338 | 350 | 362 | 365
                | 368 | 371 | 374 | 377 => "󰖘".to_string(), // Snow / Ice
                _ => Self::resolve_icon(cond),
            }
        } else {
            Self::resolve_icon(cond)
        }
    }

    fn resolve_icon(cond: &str) -> String {
        let c = cond.to_lowercase();
        if c.contains("sun") || c.contains("clear") {
            "󰖙".to_string()
        } else if c.contains("cloud") || c.contains("overcast") {
            "󰖐".to_string()
        } else if c.contains("rain") || c.contains("drizzle") {
            "󰖖".to_string()
        } else if c.contains("thunder") || c.contains("storm") {
            "󰖓".to_string()
        } else if c.contains("snow") || c.contains("ice") {
            "󰖘".to_string()
        } else if c.contains("fog") || c.contains("mist") {
            "󰖑".to_string()
        } else {
            "󰖐".to_string()
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_weather_snapshot_fallback() {
        let snap = WeatherService::snapshot();
        assert!(!snap.icon.is_empty());
        assert!(!snap.condition.is_empty());
    }

    #[test]
    fn test_decode_chunked() {
        let chunked = "7\r\nMozilla\r\n9\r\nDeveloper\r\n7\r\nNetwork\r\n0\r\n\r\n";
        let decoded = WeatherService::decode_chunked(chunked);
        assert_eq!(decoded, "MozillaDeveloperNetwork");
    }

    #[test]
    fn test_set_config() {
        WeatherService::set_config("Tokyo", "imperial");
        let (city, units) = WeatherService::get_config();
        assert_eq!(city, "Tokyo");
        assert_eq!(units, "imperial");
    }

    #[test]
    fn test_weather_refresh_invalidates_cache() {
        // Calling snapshot populates the cache
        let _ = WeatherService::snapshot();
        // Trigger non-blocking refresh
        WeatherService::refresh();
        assert!(WeatherService::is_cache_stale(), "refresh() must mark cache as stale");
        // Next poll consumes the refresh flag
        let _ = WeatherService::snapshot();
        assert!(!WeatherService::is_cache_stale(), "subsequent snapshot() clears the refresh flag");
    }

    const FIXTURE_WTTR_J1: &str = r#"{
        "current_condition": [
            {
                "FeelsLikeC": "25",
                "FeelsLikeF": "77",
                "cloudcover": "15",
                "humidity": "68",
                "observation_time": "12:00 PM",
                "precipMM": "0.0",
                "pressure": "1015",
                "temp_C": "24",
                "temp_F": "75",
                "uvIndex": "5",
                "weatherCode": "116",
                "weatherDesc": [{"value": "Partly cloudy"}],
                "winddir16Point": "SW",
                "windspeedKmph": "12",
                "windspeedMiles": "7"
            }
        ],
        "nearest_area": [
            {
                "areaName": [{"value": "Recife"}]
            }
        ],
        "weather": [
            {
                "date": "2026-11-13",
                "mintempC": "19",
                "maxtempC": "26",
                "mintempF": "66",
                "maxtempF": "79",
                "astronomy": [
                    {
                        "sunrise": "05:42 AM",
                        "sunset": "06:25 PM"
                    }
                ],
                "hourly": [
                    {
                        "time": "0",
                        "tempC": "20",
                        "tempF": "68",
                        "weatherCode": "113",
                        "weatherDesc": [{"value": "Clear"}],
                        "chanceofrain": "5"
                    },
                    {
                        "time": "300",
                        "tempC": "19",
                        "tempF": "66",
                        "weatherCode": "113",
                        "weatherDesc": [{"value": "Clear"}],
                        "chanceofrain": "0"
                    },
                    {
                        "time": "600",
                        "tempC": "21",
                        "tempF": "70",
                        "weatherCode": "116",
                        "weatherDesc": [{"value": "Partly cloudy"}],
                        "chanceofrain": "10"
                    },
                    {
                        "time": "900",
                        "tempC": "23",
                        "tempF": "73",
                        "weatherCode": "116",
                        "weatherDesc": [{"value": "Partly cloudy"}],
                        "chanceofrain": "15"
                    },
                    {
                        "time": "1200",
                        "tempC": "25",
                        "tempF": "77",
                        "weatherCode": "116",
                        "weatherDesc": [{"value": "Partly cloudy"}],
                        "chanceofrain": "10"
                    },
                    {
                        "time": "1500",
                        "tempC": "24",
                        "tempF": "75",
                        "weatherCode": "176",
                        "weatherDesc": [{"value": "Patchy rain nearby"}],
                        "chanceofrain": "40"
                    },
                    {
                        "time": "1800",
                        "tempC": "22",
                        "tempF": "72",
                        "weatherCode": "116",
                        "weatherDesc": [{"value": "Partly cloudy"}],
                        "chanceofrain": "20"
                    },
                    {
                        "time": "2100",
                        "tempC": "21",
                        "tempF": "70",
                        "weatherCode": "113",
                        "weatherDesc": [{"value": "Clear"}],
                        "chanceofrain": "5"
                    }
                ]
            },
            {
                "date": "2026-11-14",
                "mintempC": "18",
                "maxtempC": "27",
                "mintempF": "64",
                "maxtempF": "81",
                "hourly": [
                    {
                        "time": "1200",
                        "tempC": "27",
                        "tempF": "81",
                        "weatherCode": "113",
                        "weatherDesc": [{"value": "Sunny"}]
                    }
                ]
            },
            {
                "date": "2026-11-15",
                "mintempC": "19",
                "maxtempC": "25",
                "mintempF": "66",
                "maxtempF": "77",
                "hourly": [
                    {
                        "time": "1200",
                        "tempC": "25",
                        "tempF": "77",
                        "weatherCode": "176",
                        "weatherDesc": [{"value": "Patchy rain nearby"}]
                    }
                ]
            }
        ]
    }"#;

    #[test]
    fn test_parse_j1_metric() {
        let snap = WeatherService::parse_j1(FIXTURE_WTTR_J1, "auto", "metric")
            .expect("parse_j1 should succeed on valid fixture");

        assert_eq!(snap.temp_c, 24.0);
        assert_eq!(snap.condition, "Partly cloudy");
        assert_eq!(snap.icon, "󰖕"); // Partly cloudy code 116
        assert_eq!(snap.city, "Recife");
        assert_eq!(snap.feels_like, Some(25.0));
        assert_eq!(snap.humidity, Some(68));
        assert_eq!(snap.wind_kmh, Some(12.0));
        assert_eq!(snap.wind_dir, Some("SW".to_string()));
        assert_eq!(snap.uv, Some(5));
        assert_eq!(snap.pressure, Some(1015.0));
        assert_eq!(snap.sunrise, Some("05:42 AM".to_string()));
        assert_eq!(snap.sunset, Some("06:25 PM".to_string()));

        assert_eq!(snap.hourly.len(), 8);
        assert_eq!(snap.hourly[0].time, "00:00");
        assert_eq!(snap.hourly[0].temp, 20.0);
        assert_eq!(snap.hourly[0].rain, "5%");
        assert_eq!(snap.hourly[4].time, "12:00");
        assert_eq!(snap.hourly[5].time, "15:00");
        assert_eq!(snap.hourly[5].rain, "40%");
        assert_eq!(snap.hourly[5].icon, "󰖖"); // rain code 176

        assert_eq!(snap.daily.len(), 3);
        assert_eq!(snap.daily[0].day, "Hoje");
        assert_eq!(snap.daily[0].min, 19.0);
        assert_eq!(snap.daily[0].max, 26.0);
    }

    #[test]
    fn test_parse_j1_imperial() {
        let snap = WeatherService::parse_j1(FIXTURE_WTTR_J1, "New York", "imperial")
            .expect("parse_j1 should succeed on imperial");

        assert_eq!(snap.temp_c, 75.0);
        assert_eq!(snap.feels_like, Some(77.0));
        assert_eq!(snap.wind_kmh, Some(7.0)); // Miles
        assert_eq!(snap.city, "New York");
        assert_eq!(snap.daily[0].min, 66.0);
        assert_eq!(snap.daily[0].max, 79.0);
        assert_eq!(snap.hourly[0].temp, 68.0);
    }

    #[test]
    fn test_format_day_name() {
        assert_eq!(WeatherService::format_day_name("2026-11-13", true), "Hoje");
        // 2026-11-14 is Saturday
        assert_eq!(WeatherService::format_day_name("2026-11-14", false), "Sáb");
        // 2026-11-15 is Sunday
        assert_eq!(WeatherService::format_day_name("2026-11-15", false), "Dom");
        // 2026-11-16 is Monday
        assert_eq!(WeatherService::format_day_name("2026-11-16", false), "Seg");
    }

    #[test]
    fn test_icon_for_code_or_condition() {
        assert_eq!(WeatherService::icon_for_code_or_condition(Some(113), "Sunny"), "󰖙");
        assert_eq!(WeatherService::icon_for_code_or_condition(Some(116), "Partly cloudy"), "󰖕");
        assert_eq!(WeatherService::icon_for_code_or_condition(Some(119), "Cloudy"), "󰖐");
        assert_eq!(WeatherService::icon_for_code_or_condition(Some(176), "Rain"), "󰖖");
        assert_eq!(WeatherService::icon_for_code_or_condition(Some(200), "Thunder"), "󰖓");
        assert_eq!(WeatherService::icon_for_code_or_condition(Some(227), "Snow"), "󰖘");
        assert_eq!(WeatherService::icon_for_code_or_condition(None, "Thunderstorm"), "󰖓");
    }

    #[test]
    fn test_decode_chunked_multibyte_boundary_no_panic() {
        // Emoji '⛅' is 3 bytes: [0xE2, 0x9B, 0x85]
        // Chunk 1 has 2 bytes [0xE2, 0x9B], Chunk 2 has 1 byte [0x85]
        let mut raw = Vec::new();
        // Chunk 1: size 2\r\n + [0xE2, 0x9B] + \r\n
        raw.extend_from_slice(b"2\r\n");
        raw.push(0xE2);
        raw.push(0x9B);
        raw.extend_from_slice(b"\r\n");
        // Chunk 2: size 1\r\n + [0x85] + \r\n
        raw.extend_from_slice(b"1\r\n");
        raw.push(0x85);
        raw.extend_from_slice(b"\r\n");
        // Chunk 3: terminal chunk 0\r\n\r\n
        raw.extend_from_slice(b"0\r\n\r\n");

        let decoded_bytes = WeatherService::decode_chunked_bytes(&raw);
        assert_eq!(decoded_bytes, vec![0xE2, 0x9B, 0x85]);
        let decoded_str = String::from_utf8(decoded_bytes).expect("Valid UTF-8 emoji");
        assert_eq!(decoded_str, "⛅");
    }

    #[test]
    fn test_sanitize_city_rejects_crlf_and_controls() {
        assert_eq!(WeatherService::sanitize_city("London\r\nHost: evil.com"), None);
        assert_eq!(WeatherService::sanitize_city("Paris\nInjected: yes"), None);
        assert_eq!(WeatherService::sanitize_city("Rome\0Zero"), None);
        assert_eq!(WeatherService::sanitize_city(""), Some("".to_string()));
        assert_eq!(WeatherService::sanitize_city("auto"), Some("".to_string()));
        assert_eq!(WeatherService::sanitize_city("São Paulo"), Some("S%C3%A3o+Paulo".to_string()));
        assert_eq!(WeatherService::sanitize_city("New York"), Some("New+York".to_string()));
    }

    #[test]
    fn test_decode_chunked_payload_limit_enforced() {
        // Enormous chunk size indicator
        let malicious = b"FFFFFFFF\r\nboom\r\n";
        let res = WeatherService::decode_chunked_bytes(malicious);
        assert!(res.is_empty(), "Chunk size bomb should be rejected");
    }

    const FIXTURE_OPEN_METEO_GEO: &str = r#"{
        "results": [
            {
                "id": 3463648,
                "name": "Feira de Santana",
                "latitude": -12.2664,
                "longitude": -38.9663,
                "country": "Brasil",
                "admin1": "Bahia"
            }
        ]
    }"#;

    const FIXTURE_OPEN_METEO_FORECAST: &str = r#"{
        "latitude": -12.25,
        "longitude": -39.0,
        "current": {
            "time": "2026-11-18T14:00",
            "temperature_2m": 29.4,
            "relative_humidity_2m": 61,
            "apparent_temperature": 31.2,
            "is_day": 1,
            "weather_code": 2,
            "surface_pressure": 1012.5,
            "wind_speed_10m": 16.8,
            "wind_direction_10m": 135
        },
        "hourly": {
            "time": [
                "2026-11-18T13:00",
                "2026-11-18T14:00",
                "2026-11-18T15:00",
                "2026-11-18T16:00",
                "2026-11-18T17:00",
                "2026-11-18T18:00",
                "2026-11-18T19:00",
                "2026-11-18T20:00",
                "2026-11-18T21:00"
            ],
            "temperature_2m": [28.0, 29.4, 28.8, 27.5, 26.0, 24.5, 23.8, 23.1, 22.6],
            "precipitation_probability": [5, 10, 35, 65, 40, 20, 10, 5, 0],
            "weather_code": [1, 2, 3, 61, 80, 2, 1, 0, 0],
            "uv_index": [8.0, 7.4, 5.2, 2.8, 0.8, 0.0, 0.0, 0.0, 0.0]
        },
        "daily": {
            "time": ["2026-11-18", "2026-11-19", "2026-11-20"],
            "weather_code": [2, 61, 0],
            "temperature_2m_max": [30.5, 27.0, 31.2],
            "temperature_2m_min": [21.0, 20.4, 21.5],
            "sunrise": ["2026-11-18T05:08", "2026-11-19T05:08", "2026-11-20T05:08"],
            "sunset": ["2026-11-18T17:49", "2026-11-19T17:49", "2026-11-20T17:50"],
            "uv_index_max": [9.2, 6.5, 10.1]
        }
    }"#;

    #[test]
    fn test_open_meteo_geocoding_and_url_builders() {
        let (lat, lon, name) = WeatherService::parse_open_meteo_geocoding(FIXTURE_OPEN_METEO_GEO)
            .expect("geocoding fixture must parse");
        assert!((lat - (-12.2664)).abs() < 1e-4);
        assert!((lon - (-38.9663)).abs() < 1e-4);
        assert_eq!(name, "Feira de Santana");

        let geo_url = WeatherService::build_open_meteo_geocoding_url("São Paulo")
            .expect("geocoding url");
        assert!(geo_url.starts_with("https://geocoding-api.open-meteo.com/v1/search?name=S%C3%A3o+Paulo"));
        assert!(WeatherService::build_open_meteo_geocoding_url("auto").is_none());
        assert!(WeatherService::build_open_meteo_geocoding_url("evil\nheader").is_none());

        let forecast_metric = WeatherService::build_open_meteo_forecast_url(
            WeatherService::DEFAULT_LATITUDE,
            WeatherService::DEFAULT_LONGITUDE,
            "metric",
        );
        assert!(forecast_metric.starts_with("https://api.open-meteo.com/v1/forecast?latitude=-12.2664&longitude=-38.9663"));
        assert!(forecast_metric.contains("precipitation_probability_max"));
        assert!(forecast_metric.contains("timezone=auto"));
        assert!(!forecast_metric.contains("fahrenheit"));

        let forecast_imp = WeatherService::build_open_meteo_forecast_url(-12.2664, -38.9663, "imperial");
        assert!(forecast_imp.contains("temperature_unit=fahrenheit"));
        assert!(forecast_imp.contains("wind_speed_unit=mph"));
    }

    #[test]
    fn test_open_meteo_forecast_parser_and_exhaustive_wmo_codes() {
        let snap = WeatherService::parse_open_meteo_forecast(FIXTURE_OPEN_METEO_FORECAST, "", "metric")
            .expect("Open-Meteo forecast fixture must parse");

        assert_eq!(snap.city, "Feira de Santana");
        assert!((snap.temp_c - 29.4).abs() < 1e-3);
        assert_eq!(snap.condition, "Parcialmente nublado");
        assert_eq!(snap.icon, "󰖕");
        assert_eq!(snap.feels_like, Some(31.2));
        assert_eq!(snap.humidity, Some(61));
        assert_eq!(snap.wind_kmh, Some(16.8));
        assert_eq!(snap.wind_dir.as_deref(), Some("SE"));
        assert_eq!(snap.uv, Some(7));
        assert_eq!(snap.pressure, Some(1012.5));
        assert_eq!(snap.sunrise.as_deref(), Some("05:08"));
        assert_eq!(snap.sunset.as_deref(), Some("17:49"));

        assert_eq!(snap.hourly.len(), 8);
        assert_eq!(snap.hourly[0].time, "14:00");
        assert_eq!(snap.hourly[0].rain, "10%");
        assert_eq!(snap.hourly[2].time, "16:00");
        assert_eq!(snap.hourly[2].rain, "65%");
        assert_eq!(snap.hourly[2].icon, "󰖖");

        assert_eq!(snap.daily.len(), 3);
        assert_eq!(snap.daily[0].day, "Hoje");
        assert_eq!(snap.daily[0].min, 21.0);
        assert_eq!(snap.daily[0].max, 30.5);

        // Exhaustive check across all WMO codes 0..=99 (day and night)
        for code in 0..=99 {
            let (desc_d, icon_d) = WeatherService::wmo_code_to_condition_and_icon(code, true);
            let (desc_n, icon_n) = WeatherService::wmo_code_to_condition_and_icon(code, false);
            assert!(!desc_d.is_empty() && !icon_d.is_empty(), "WMO {} day empty", code);
            assert!(!desc_n.is_empty() && !icon_n.is_empty(), "WMO {} night empty", code);
        }
        assert_eq!(WeatherService::wmo_code_to_condition_and_icon(0, true).1, "󰖙");
        assert_eq!(WeatherService::wmo_code_to_condition_and_icon(45, true).1, "󰖑");
        assert_eq!(WeatherService::wmo_code_to_condition_and_icon(63, true).1, "󰖖");
        assert_eq!(WeatherService::wmo_code_to_condition_and_icon(75, true).1, "󰖘");
        assert_eq!(WeatherService::wmo_code_to_condition_and_icon(95, true).1, "󰖓");
    }

    #[test]
    fn test_open_meteo_daily_precip_prob_present_absent_and_serde_compat() {
        // Sem `precipitation_probability_max` na resposta: retrocompatível -> None
        let snap_absent = WeatherService::parse_open_meteo_forecast(FIXTURE_OPEN_METEO_FORECAST, "", "metric")
            .expect("fixture without precip_prob must parse");
        assert!(snap_absent.daily.iter().all(|d| d.precip_prob.is_none()));

        // Com `precipitation_probability_max`, incluindo valores fora da faixa e null
        let with_precip = r#"{
            "current": { "time": "2026-11-18T14:00", "temperature_2m": 25.0, "weather_code": 2 },
            "daily": {
                "time": ["2026-11-18", "2026-11-19", "2026-11-20", "2026-11-21"],
                "weather_code": [2, 61, 0, 3],
                "temperature_2m_max": [30.0, 27.0, 31.0, 28.0],
                "temperature_2m_min": [21.0, 20.0, 21.5, 22.0],
                "precipitation_probability_max": [65, 135, -10, null]
            }
        }"#;
        let snap = WeatherService::parse_open_meteo_forecast(with_precip, "Recife", "metric")
            .expect("fixture with precip_prob must parse");
        assert_eq!(snap.daily.len(), 4);
        assert_eq!(snap.daily[0].precip_prob, Some(65));
        assert_eq!(snap.daily[1].precip_prob, Some(100));
        assert_eq!(snap.daily[2].precip_prob, Some(0));
        assert_eq!(snap.daily[3].precip_prob, None);

        // Serde retrocompatível sem o campo `precip_prob`
        let old_json = r#"{"day":"Hoje","min":20.0,"max":30.0,"icon":"󰖙"}"#;
        let parsed: DailyForecast = serde_json::from_str(old_json).expect("legacy DailyForecast JSON");
        assert_eq!(parsed.precip_prob, None);
    }
}
