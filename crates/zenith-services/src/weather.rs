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

    fn fetch_wttr_native(city: &str, _units: &str) -> Option<String> {
        use std::io::{Read, Write};
        use std::net::{TcpStream, ToSocketAddrs};

        let addr = "wttr.in:80".to_socket_addrs().ok()?.next()?;
        let mut stream = TcpStream::connect_timeout(&addr, Duration::from_secs(3)).ok()?;
        let _ = stream.set_read_timeout(Some(Duration::from_secs(3)));
        let _ = stream.set_write_timeout(Some(Duration::from_secs(3)));

        let sanitized = Self::sanitize_city(city)?;
        let path = if sanitized.is_empty() {
            "/?format=j1".to_string()
        } else {
            format!("/{}?format=j1", sanitized)
        };

        let req = format!("GET {} HTTP/1.1\r\nHost: wttr.in\r\nUser-Agent: Zenith-Shell\r\nConnection: close\r\n\r\n", path);
        stream.write_all(req.as_bytes()).ok()?;

        let mut resp = Vec::new();
        stream.read_to_end(&mut resp).ok()?;

        let header_end = resp.windows(4).position(|w| w == b"\r\n\r\n")?;
        let header_bytes = &resp[..header_end];
        let body_bytes = &resp[header_end + 4..];

        let header_str = String::from_utf8_lossy(header_bytes);
        let status_line = header_str.lines().next()?;
        if !status_line.contains(" 200 ") && !status_line.ends_with(" 200") {
            return None;
        }

        let decoded_body_bytes = if header_str.to_lowercase().contains("transfer-encoding: chunked") {
            Self::decode_chunked_bytes(body_bytes)
        } else {
            body_bytes.to_vec()
        };

        let decoded_body = String::from_utf8_lossy(&decoded_body_bytes);
        let body_trimmed = decoded_body.trim();
        if !body_trimmed.is_empty() {
            return Some(body_trimmed.to_string());
        }

        None
    }

    fn fetch_remote() -> Option<WeatherSnapshot> {
        let (city_cfg, units_cfg) = Self::get_config();
        let body = Self::fetch_wttr_native(&city_cfg, &units_cfg)?;

        if let Some(snap) = Self::parse_j1(&body, &city_cfg, &units_cfg) {
            return Some(snap);
        }

        Self::parse_legacy_text(&body, &city_cfg)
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

    fn parse_legacy_text(text: &str, city_cfg: &str) -> Option<WeatherSnapshot> {
        let parts: Vec<&str> = text.split_whitespace().collect();
        if !parts.is_empty() {
            let temp_str = parts[0]
                .trim_end_matches("°C")
                .trim_end_matches("°F")
                .trim_start_matches('+');
            let temp = temp_str.parse::<f32>().unwrap_or(22.0);
            let condition = if parts.len() > 1 { parts[1..].join(" ") } else { "Clear".to_string() };
            let icon = Self::resolve_icon(&condition);
            let display_city = if city_cfg.is_empty() || city_cfg.eq_ignore_ascii_case("auto") {
                "Local".to_string()
            } else {
                city_cfg.to_string()
            };
            return Some(WeatherSnapshot {
                temp_c: temp,
                condition,
                icon,
                city: display_city,
                ..Default::default()
            });
        }
        None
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
}
