//! Translation layer from legacy Hyprland IPC syntax to Hyprland 0.57+ Lua API.

/// Safely escapes a string literal for Lua syntax enclosing it in double quotes.
pub fn lua_str(s: &str) -> String {
    let mut out = String::with_capacity(s.len() + 2);
    out.push('"');
    for c in s.chars() {
        match c {
            '\\' => out.push_str("\\\\"),
            '"' => out.push_str("\\\""),
            '\n' => out.push_str("\\n"),
            '\r' => out.push_str("\\r"),
            '\t' => out.push_str("\\t"),
            '\0' => out.push_str("\\0"),
            c => out.push(c),
        }
    }
    out.push('"');
    out
}

/// Helper to parse "W[,WIN]" arguments commonly found in window move dispatchers.
fn parse_workspace_window_arg(arg: &str) -> (&str, Option<&str>) {
    if let Some((ws, win)) = arg.split_once(',') {
        let ws = ws.trim();
        let win = win.trim();
        (ws, if win.is_empty() { None } else { Some(win) })
    } else {
        (arg.trim(), None)
    }
}

/// Parses legacy pixel args `"[exact ]X Y[,WINDOW]"` used by resizewindowpixel/movewindowpixel.
/// Returns (x, y, relative, window). Coordinates must be integers.
fn parse_pixel_arg(arg: &str) -> Result<(i64, i64, bool, Option<&str>), String> {
    let (coords, win) = parse_workspace_window_arg(arg);
    let (relative, rest) = match coords.strip_prefix("exact") {
        Some(r) => (false, r.trim()),
        None => (true, coords),
    };
    let mut it = rest.split_whitespace();
    let x = it.next().and_then(|v| v.parse::<i64>().ok());
    let y = it.next().and_then(|v| v.parse::<i64>().ok());
    match (x, y, it.next()) {
        (Some(x), Some(y), None) => Ok((x, y, relative, win)),
        _ => Err(format!("invalid pixel argument: {}", arg)),
    }
}

/// Lua fragment `, window = "<sel>"` (empty when the active window is the target).
fn window_field(win: Option<&str>) -> String {
    match win {
        Some(w) => format!(", window = {}", lua_str(w)),
        None => String::new(),
    }
}

/// Maps legacy direction shorthands to Hyprland 0.57 direction strings.
fn map_direction(dir: &str) -> Result<&'static str, String> {
    match dir.trim().to_ascii_lowercase().as_str() {
        "l" | "left" => Ok("left"),
        "r" | "right" => Ok("right"),
        "u" | "up" => Ok("up"),
        "d" | "down" => Ok("down"),
        unknown => Err(format!("invalid direction: {}", unknown)),
    }
}

/// Translates a legacy Hyprland dispatch call (e.g. `("workspace", "1")`)
/// into a Hyprland 0.57 Lua expression (e.g. `hl.dsp.focus({ workspace = 1 })`).
pub fn legacy_dispatch_to_lua(dispatcher: &str, arg: &str) -> Result<String, String> {
    let disp = dispatcher.trim();
    let arg_trimmed = arg.trim();

    if disp.starts_with("hl.") {
        if arg_trimmed.is_empty() {
            return Ok(disp.to_string());
        }
        if disp.contains('(') {
            return Ok(disp.to_string());
        }
        return Ok(format!("{}({})", disp, arg_trimmed));
    }

    match disp {
        "workspace" => {
            if arg_trimmed.is_empty() {
                return Err("workspace dispatcher requires an argument".to_string());
            }
            if !arg_trimmed.starts_with('+') && arg_trimmed.parse::<i64>().is_ok() {
                Ok(format!("hl.dsp.focus({{ workspace = {} }})", arg_trimmed))
            } else {
                Ok(format!("hl.dsp.focus({{ workspace = {} }})", lua_str(arg_trimmed)))
            }
        }
        "movetoworkspace" => {
            if arg_trimmed.is_empty() {
                return Err("movetoworkspace requires an argument".to_string());
            }
            let (ws_part, win_part) = parse_workspace_window_arg(arg_trimmed);
            let ws_expr = if !ws_part.starts_with('+') && ws_part.parse::<i64>().is_ok() {
                ws_part.to_string()
            } else {
                lua_str(ws_part)
            };
            if let Some(win) = win_part {
                Ok(format!(
                    "hl.dsp.window.move({{ workspace = {}, window = {} }})",
                    ws_expr,
                    lua_str(win)
                ))
            } else {
                Ok(format!("hl.dsp.window.move({{ workspace = {} }})", ws_expr))
            }
        }
        "movetoworkspacesilent" => {
            if arg_trimmed.is_empty() {
                return Err("movetoworkspacesilent requires an argument".to_string());
            }
            let (ws_part, win_part) = parse_workspace_window_arg(arg_trimmed);
            let ws_expr = if !ws_part.starts_with('+') && ws_part.parse::<i64>().is_ok() {
                ws_part.to_string()
            } else {
                lua_str(ws_part)
            };
            if let Some(win) = win_part {
                Ok(format!(
                    "hl.dsp.window.move({{ workspace = {}, window = {}, follow = false }})",
                    ws_expr,
                    lua_str(win)
                ))
            } else {
                Ok(format!(
                    "hl.dsp.window.move({{ workspace = {}, follow = false }})",
                    ws_expr
                ))
            }
        }
        "togglespecialworkspace" => {
            let name = if arg_trimmed.is_empty() {
                "special"
            } else {
                let stripped = arg_trimmed.strip_prefix("special:").unwrap_or(arg_trimmed).trim();
                if stripped.is_empty() {
                    "special"
                } else {
                    stripped
                }
            };
            Ok(format!("hl.dsp.workspace.toggle_special({})", lua_str(name)))
        }
        "focuswindow" => {
            if arg_trimmed.is_empty() {
                return Err("focuswindow requires an argument".to_string());
            }
            Ok(format!("hl.dsp.focus({{ window = {} }})", lua_str(arg_trimmed)))
        }
        "focusmonitor" => {
            if arg_trimmed.is_empty() {
                return Err("focusmonitor requires an argument".to_string());
            }
            Ok(format!("hl.dsp.focus({{ monitor = {} }})", lua_str(arg_trimmed)))
        }
        "closewindow" => {
            if arg_trimmed.is_empty() {
                Ok("hl.dsp.window.close()".to_string())
            } else {
                Ok(format!("hl.dsp.window.close({{ window = {} }})", lua_str(arg_trimmed)))
            }
        }
        "killactive" => Ok("hl.dsp.window.close()".to_string()),
        "togglefloating" => {
            if arg_trimmed.is_empty() {
                Ok("hl.dsp.window.float({ action = \"toggle\" })".to_string())
            } else {
                Ok(format!(
                    "hl.dsp.window.float({{ action = \"toggle\", window = {} }})",
                    lua_str(arg_trimmed)
                ))
            }
        }
        "centerwindow" => Ok("hl.dsp.window.center()".to_string()),
        "pin" => {
            if arg_trimmed.is_empty() {
                Ok("hl.dsp.window.pin()".to_string())
            } else {
                Ok(format!("hl.dsp.window.pin({{ window = {} }})", lua_str(arg_trimmed)))
            }
        }
        "setfloating" | "settiled" => {
            let action = if disp == "setfloating" { "enable" } else { "disable" };
            let win = if arg_trimmed.is_empty() { None } else { Some(arg_trimmed) };
            Ok(format!("hl.dsp.window.float({{ action = \"{}\"{} }})", action, window_field(win)))
        }
        "resizewindowpixel" | "movewindowpixel" => {
            let (x, y, relative, win) = parse_pixel_arg(arg_trimmed)?;
            let func = if disp == "resizewindowpixel" { "resize" } else { "move" };
            Ok(format!(
                "hl.dsp.window.{}({{ x = {}, y = {}, relative = {}{} }})",
                func, x, y, relative, window_field(win)
            ))
        }
        "resizeactive" | "moveactive" => {
            let (x, y, relative, _) = parse_pixel_arg(arg_trimmed)?;
            let func = if disp == "resizeactive" { "resize" } else { "move" };
            Ok(format!("hl.dsp.window.{}({{ x = {}, y = {}, relative = {} }})", func, x, y, relative))
        }
        "pseudo" => Ok("hl.dsp.window.pseudo()".to_string()),
        "fullscreen" => {
            let mode = match arg_trimmed {
                "1" | "maximized" => "maximized",
                _ => "fullscreen",
            };
            Ok(format!("hl.dsp.window.fullscreen({{ mode = \"{}\" }})", mode))
        }
        "movefocus" => {
            let dir = map_direction(arg_trimmed)?;
            Ok(format!("hl.dsp.focus({{ direction = \"{}\" }})", dir))
        }
        "movewindow" => {
            // "mon:<id|nome|+1|-1>[,janela]" move para outro monitor
            if let Some(rest) = arg_trimmed.strip_prefix("mon:") {
                let (mon, win) = parse_workspace_window_arg(rest);
                if mon.is_empty() {
                    return Err("movewindow mon: requires a monitor".to_string());
                }
                return Ok(format!("hl.dsp.window.move({{ monitor = {}{} }})", lua_str(mon), window_field(win)));
            }
            let dir = map_direction(arg_trimmed)?;
            Ok(format!("hl.dsp.window.move({{ direction = \"{}\" }})", dir))
        }
        "swapwindow" => {
            let dir = map_direction(arg_trimmed)?;
            Ok(format!("hl.dsp.window.swap({{ direction = \"{}\" }})", dir))
        }
        "exec" => {
            if arg_trimmed.is_empty() {
                return Err("exec requires a command".to_string());
            }
            Ok(format!("hl.dsp.exec_cmd({})", lua_str(arg_trimmed)))
        }
        "exit" => Ok("hl.dsp.exit()".to_string()),
        "global" => {
            if arg_trimmed.is_empty() {
                return Err("global requires an argument".to_string());
            }
            Ok(format!("hl.dsp.global({})", lua_str(arg_trimmed)))
        }
        "dpms" => {
            let parts: Vec<&str> = arg_trimmed.split_whitespace().collect();
            let action_raw = parts.first().copied().unwrap_or("toggle");
            let action_lower = action_raw.to_ascii_lowercase();
            let action = match action_lower.as_str() {
                "on" | "enable" => "enable",
                "off" | "disable" => "disable",
                "toggle" => "toggle",
                _ => action_raw,
            };
            if let Some(mon) = parts.get(1) {
                Ok(format!("hl.dsp.dpms({{ action = \"{}\", monitor = {} }})", action, lua_str(mon)))
            } else {
                Ok(format!("hl.dsp.dpms({{ action = \"{}\" }})", action))
            }
        }
        "layoutmsg" => {
            if arg_trimmed.is_empty() {
                return Err("layoutmsg requires an argument".to_string());
            }
            Ok(format!("hl.dsp.layout({})", lua_str(arg_trimmed)))
        }
        "submap" => {
            if arg_trimmed.is_empty() {
                return Err("submap requires an argument".to_string());
            }
            Ok(format!("hl.dsp.submap({})", lua_str(arg_trimmed)))
        }
        "togglegroup" => Ok("hl.dsp.group.toggle()".to_string()),
        "changegroupactive" => {
            let next = !matches!(arg_trimmed.to_ascii_lowercase().as_str(), "b" | "prev" | "previous" | "backward");
            if next {
                Ok("hl.dsp.group.next()".to_string())
            } else {
                Ok("hl.dsp.group.prev()".to_string())
            }
        }
        unknown => Err(format!("unknown dispatcher: {}", unknown)),
    }
}

/// Checks whether an identifier is a standard alphanumeric Lua identifier.
fn is_valid_lua_ident(s: &str) -> bool {
    if s.is_empty() {
        return false;
    }
    let mut chars = s.chars();
    let Some(first) = chars.next() else {
        return false;
    };
    if !first.is_ascii_alphabetic() && first != '_' {
        return false;
    }
    chars.all(|c| c.is_ascii_alphanumeric() || c == '_')
}

/// Attempts to parse a Hyprland color gradient definition (e.g. `"rgba(..) rgba(..) 45deg"`).
fn parse_gradient(value: &str) -> Option<String> {
    let tokens: Vec<&str> = value.split_whitespace().collect();
    if tokens.len() < 2 {
        return None;
    }

    let last = tokens.last()?;
    let (colors, angle) = match last.strip_suffix("deg").and_then(|d| d.parse::<i64>().ok()) {
        Some(angle_val) => (&tokens[..tokens.len() - 1], Some(angle_val)),
        None => (&tokens[..], None),
    };

    if colors.is_empty() {
        return None;
    }

    let is_color = |s: &str| {
        s.starts_with("rgba(") || s.starts_with("rgb(") || s.starts_with('#') || s.starts_with("0x")
    };

    if !colors.iter().all(|c| is_color(c)) {
        return None;
    }

    if colors.len() < 2 && angle.is_none() {
        return None;
    }

    let colors_str = colors
        .iter()
        .map(|c| lua_str(c))
        .collect::<Vec<_>>()
        .join(", ");

    if let Some(a) = angle {
        Some(format!("{{ colors = {{ {} }}, angle = {} }}", colors_str, a))
    } else {
        Some(format!("{{ colors = {{ {} }} }}", colors_str))
    }
}

/// Formats a value into its Lua representation (numbers/booleans literal, gradients table, string escaped).
fn format_lua_value(value: &str) -> String {
    if let Some(grad) = parse_gradient(value) {
        return grad;
    }
    if value == "true" || value == "false" {
        return value.to_string();
    }
    if (value.parse::<i64>().is_ok() || value.parse::<f64>().is_ok())
        && !value.eq_ignore_ascii_case("nan")
        && !value.eq_ignore_ascii_case("inf")
        && !value.eq_ignore_ascii_case("+inf")
        && !value.eq_ignore_ascii_case("-inf")
    {
        return value.to_string();
    }
    lua_str(value)
}

/// Translates a speed multiplier (`0.2..3.0`, default `1.0x`) into a Hyprland 0.57 `hl.animation`
/// call on the `"global"` tree node, converting multiplier to deciseconds (`10.0 / mult`, clamped to `[0.01, 100.0]`).
fn animation_speed_to_lua(value: &str) -> Result<String, String> {
    let speed_mult: f64 = value
        .parse()
        .map_err(|_| format!("invalid animations:speed value: {}", value))?;
    if !speed_mult.is_finite() || speed_mult <= 0.0 {
        return Err(format!("animations:speed must be a positive finite number: {}", value));
    }
    let speed_ds = (10.0 / speed_mult).clamp(0.01, 100.0);
    let formatted = format!("{:.2}", speed_ds);
    let speed_str = formatted.trim_end_matches('0').trim_end_matches('.');
    Ok(format!(
        "hl.animation({{ leaf = \"global\", enabled = true, speed = {}, bezier = \"default\" }})",
        speed_str
    ))
}

/// Translates a legacy Hyprland keyword call (e.g. `("general:gaps_in", "5")` or `("layerrule", "blur, NS")`)
/// into Hyprland 0.57+ Lua code (e.g. `hl.config({ general = { gaps_in = 5 } })`, `hl.layer_rule(...)`, or `hl.animation(...)`).
pub fn legacy_keyword_to_lua(key: &str, value: &str) -> Result<String, String> {
    let key = key.trim();
    let value = value.trim();

    if key.is_empty() {
        return Err("keyword key cannot be empty".to_string());
    }

    if key.eq_ignore_ascii_case("layerrule") {
        let (rule_type, ns) = value.split_once(',').unwrap_or((value, ""));
        let rule_type = rule_type.trim();
        let ns = ns.trim();
        match rule_type {
            "blur" => Ok(format!(
                "hl.layer_rule({{ match = {{ namespace = {} }}, blur = true }})",
                lua_str(ns)
            )),
            "ignorezero" => Ok(format!(
                "hl.layer_rule({{ match = {{ namespace = {} }}, ignore_alpha = 0 }})",
                lua_str(ns)
            )),
            other => Err(format!("unsupported layerrule: {}", other)),
        }
    } else {
        let parts: Vec<&str> = key.split(':').map(|s| s.trim()).filter(|s| !s.is_empty()).collect();
        if parts.is_empty() {
            return Err("keyword key has no valid components".to_string());
        }

        if parts.len() == 2
            && parts[0].eq_ignore_ascii_case("animations")
            && parts[1].eq_ignore_ascii_case("speed")
        {
            return animation_speed_to_lua(value);
        }

        let lua_val = format_lua_value(value);
        let mut table = lua_val;
        for part in parts.into_iter().rev() {
            let key_repr = if is_valid_lua_ident(part) {
                part.to_string()
            } else {
                format!("[{}]", lua_str(part))
            };
            table = format!("{{ {} = {} }}", key_repr, table);
        }
        Ok(format!("hl.config({})", table))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_window_geometry_dispatchers_translate_to_lua() {
        assert_eq!(
            legacy_dispatch_to_lua("resizewindowpixel", "exact 683 740,address:0xabc").unwrap(),
            "hl.dsp.window.resize({ x = 683, y = 740, relative = false, window = \"address:0xabc\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("movewindowpixel", "exact 0 28").unwrap(),
            "hl.dsp.window.move({ x = 0, y = 28, relative = false })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("resizeactive", "-10 20").unwrap(),
            "hl.dsp.window.resize({ x = -10, y = 20, relative = true })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("setfloating", "address:0xabc").unwrap(),
            "hl.dsp.window.float({ action = \"enable\", window = \"address:0xabc\" })"
        );
        assert_eq!(legacy_dispatch_to_lua("settiled", "").unwrap(), "hl.dsp.window.float({ action = \"disable\" })");
        assert_eq!(
            legacy_dispatch_to_lua("movewindow", "mon:+1").unwrap(),
            "hl.dsp.window.move({ monitor = \"+1\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("pin", "address:0xabc").unwrap(),
            "hl.dsp.window.pin({ window = \"address:0xabc\" })"
        );
        assert_eq!(legacy_dispatch_to_lua("movewindow", "l").unwrap(), "hl.dsp.window.move({ direction = \"left\" })");
        assert!(legacy_dispatch_to_lua("resizewindowpixel", "exact abc 1").is_err());
        assert!(legacy_dispatch_to_lua("movewindowpixel", "exact 1 2 3").is_err());
    }

    #[test]
    fn test_lua_str_escaping() {
        assert_eq!(lua_str("hello"), "\"hello\"");
        assert_eq!(lua_str("hello \"world\""), "\"hello \\\"world\\\"\"");
        assert_eq!(lua_str("path\\to\\file"), "\"path\\\\to\\\\file\"");
        assert_eq!(lua_str("line1\nline2\r\ttest"), "\"line1\\nline2\\r\\ttest\"");
    }

    #[test]
    fn test_dispatch_passthrough() {
        assert_eq!(
            legacy_dispatch_to_lua("hl.dsp.focus({ workspace = 1 })", "").unwrap(),
            "hl.dsp.focus({ workspace = 1 })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("hl.dsp.focus", "{ workspace = 2 }").unwrap(),
            "hl.dsp.focus({ workspace = 2 })"
        );
    }

    #[test]
    fn test_dispatch_workspace() {
        assert_eq!(
            legacy_dispatch_to_lua("workspace", "1").unwrap(),
            "hl.dsp.focus({ workspace = 1 })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("workspace", "previous").unwrap(),
            "hl.dsp.focus({ workspace = \"previous\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("workspace", "e+1").unwrap(),
            "hl.dsp.focus({ workspace = \"e+1\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("workspace", "+1").unwrap(),
            "hl.dsp.focus({ workspace = \"+1\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("workspace", "name:coding").unwrap(),
            "hl.dsp.focus({ workspace = \"name:coding\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("workspace", "special:minimized").unwrap(),
            "hl.dsp.focus({ workspace = \"special:minimized\" })"
        );
        assert!(legacy_dispatch_to_lua("workspace", "").is_err());
    }

    #[test]
    fn test_dispatch_movetoworkspace() {
        assert_eq!(
            legacy_dispatch_to_lua("movetoworkspace", "2").unwrap(),
            "hl.dsp.window.move({ workspace = 2 })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("movetoworkspace", "2,address:0x1234").unwrap(),
            "hl.dsp.window.move({ workspace = 2, window = \"address:0x1234\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("movetoworkspace", "special:minimized_1,address:0x1234").unwrap(),
            "hl.dsp.window.move({ workspace = \"special:minimized_1\", window = \"address:0x1234\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("movetoworkspacesilent", "3").unwrap(),
            "hl.dsp.window.move({ workspace = 3, follow = false })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("movetoworkspacesilent", "3,address:0x5678").unwrap(),
            "hl.dsp.window.move({ workspace = 3, window = \"address:0x5678\", follow = false })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("movetoworkspacesilent", "special:scratch,address:0x5678").unwrap(),
            "hl.dsp.window.move({ workspace = \"special:scratch\", window = \"address:0x5678\", follow = false })"
        );
    }

    #[test]
    fn test_dispatch_togglespecialworkspace() {
        assert_eq!(
            legacy_dispatch_to_lua("togglespecialworkspace", "").unwrap(),
            "hl.dsp.workspace.toggle_special(\"special\")"
        );
        assert_eq!(
            legacy_dispatch_to_lua("togglespecialworkspace", "special:").unwrap(),
            "hl.dsp.workspace.toggle_special(\"special\")"
        );
        assert_eq!(
            legacy_dispatch_to_lua("togglespecialworkspace", "special:minimized").unwrap(),
            "hl.dsp.workspace.toggle_special(\"minimized\")"
        );
        assert_eq!(
            legacy_dispatch_to_lua("togglespecialworkspace", "scratch").unwrap(),
            "hl.dsp.workspace.toggle_special(\"scratch\")"
        );
    }

    #[test]
    fn test_dispatch_focus_and_close() {
        assert_eq!(
            legacy_dispatch_to_lua("focuswindow", "address:0x123").unwrap(),
            "hl.dsp.focus({ window = \"address:0x123\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("focusmonitor", "DP-1").unwrap(),
            "hl.dsp.focus({ monitor = \"DP-1\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("closewindow", "address:0x123").unwrap(),
            "hl.dsp.window.close({ window = \"address:0x123\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("closewindow", "").unwrap(),
            "hl.dsp.window.close()"
        );
        assert_eq!(
            legacy_dispatch_to_lua("killactive", "").unwrap(),
            "hl.dsp.window.close()"
        );
    }

    #[test]
    fn test_dispatch_floating_center_pin_pseudo_fullscreen() {
        assert_eq!(
            legacy_dispatch_to_lua("togglefloating", "").unwrap(),
            "hl.dsp.window.float({ action = \"toggle\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("togglefloating", "address:0x123").unwrap(),
            "hl.dsp.window.float({ action = \"toggle\", window = \"address:0x123\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("centerwindow", "").unwrap(),
            "hl.dsp.window.center()"
        );
        assert_eq!(
            legacy_dispatch_to_lua("pin", "").unwrap(),
            "hl.dsp.window.pin()"
        );
        assert_eq!(
            legacy_dispatch_to_lua("pseudo", "").unwrap(),
            "hl.dsp.window.pseudo()"
        );
        assert_eq!(
            legacy_dispatch_to_lua("fullscreen", "0").unwrap(),
            "hl.dsp.window.fullscreen({ mode = \"fullscreen\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("fullscreen", "1").unwrap(),
            "hl.dsp.window.fullscreen({ mode = \"maximized\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("fullscreen", "").unwrap(),
            "hl.dsp.window.fullscreen({ mode = \"fullscreen\" })"
        );
    }

    #[test]
    fn test_dispatch_movement_and_directions() {
        assert_eq!(
            legacy_dispatch_to_lua("movefocus", "l").unwrap(),
            "hl.dsp.focus({ direction = \"left\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("movefocus", "right").unwrap(),
            "hl.dsp.focus({ direction = \"right\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("movewindow", "u").unwrap(),
            "hl.dsp.window.move({ direction = \"up\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("movewindow", "down").unwrap(),
            "hl.dsp.window.move({ direction = \"down\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("swapwindow", "d").unwrap(),
            "hl.dsp.window.swap({ direction = \"down\" })"
        );
        assert!(legacy_dispatch_to_lua("movefocus", "invalid").is_err());
    }

    #[test]
    fn test_dispatch_exec_exit_dpms_misc() {
        assert_eq!(
            legacy_dispatch_to_lua("exec", "kitty").unwrap(),
            "hl.dsp.exec_cmd(\"kitty\")"
        );
        assert_eq!(
            legacy_dispatch_to_lua("exit", "").unwrap(),
            "hl.dsp.exit()"
        );
        assert_eq!(
            legacy_dispatch_to_lua("global", "shortcut1").unwrap(),
            "hl.dsp.global(\"shortcut1\")"
        );
        assert_eq!(
            legacy_dispatch_to_lua("dpms", "on").unwrap(),
            "hl.dsp.dpms({ action = \"enable\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("dpms", "off DP-1").unwrap(),
            "hl.dsp.dpms({ action = \"disable\", monitor = \"DP-1\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("dpms", "toggle").unwrap(),
            "hl.dsp.dpms({ action = \"toggle\" })"
        );
        assert_eq!(
            legacy_dispatch_to_lua("layoutmsg", "cyclenext").unwrap(),
            "hl.dsp.layout(\"cyclenext\")"
        );
        assert_eq!(
            legacy_dispatch_to_lua("submap", "reset").unwrap(),
            "hl.dsp.submap(\"reset\")"
        );
        assert_eq!(
            legacy_dispatch_to_lua("togglegroup", "").unwrap(),
            "hl.dsp.group.toggle()"
        );
        assert_eq!(
            legacy_dispatch_to_lua("changegroupactive", "f").unwrap(),
            "hl.dsp.group.next()"
        );
        assert_eq!(
            legacy_dispatch_to_lua("changegroupactive", "b").unwrap(),
            "hl.dsp.group.prev()"
        );
    }

    #[test]
    fn test_dispatch_unknown() {
        assert!(legacy_dispatch_to_lua("unknown_cmd", "123").is_err());
    }

    #[test]
    fn test_keyword_config() {
        assert_eq!(
            legacy_keyword_to_lua("general:gaps_in", "5").unwrap(),
            "hl.config({ general = { gaps_in = 5 } })"
        );
        assert_eq!(
            legacy_keyword_to_lua("general:gaps_out", "10").unwrap(),
            "hl.config({ general = { gaps_out = 10 } })"
        );
        assert_eq!(
            legacy_keyword_to_lua("misc:disable_hyprland_logo", "true").unwrap(),
            "hl.config({ misc = { disable_hyprland_logo = true } })"
        );
        // Modo Jogo (ControlCenter): opções de config, não dispatchers
        assert_eq!(
            legacy_keyword_to_lua("animations:enabled", "false").unwrap(),
            "hl.config({ animations = { enabled = false } })"
        );
        assert_eq!(
            legacy_keyword_to_lua("decoration:blur:enabled", "false").unwrap(),
            "hl.config({ decoration = { blur = { enabled = false } } })"
        );
        assert_eq!(
            legacy_keyword_to_lua("input:touchpad:disable_while_typing", "true").unwrap(),
            "hl.config({ input = { touchpad = { disable_while_typing = true } } })"
        );
        assert_eq!(
            legacy_keyword_to_lua("a:b:c", "foo").unwrap(),
            "hl.config({ a = { b = { c = \"foo\" } } })"
        );
        assert_eq!(
            legacy_keyword_to_lua(
                "general:col.active_border",
                "rgba(33ccffee) rgba(00ff99ee) 45deg"
            )
            .unwrap(),
            "hl.config({ general = { [\"col.active_border\"] = { colors = { \"rgba(33ccffee)\", \"rgba(00ff99ee)\" }, angle = 45 } } })"
        );
    }

    #[test]
    fn test_keyword_layerrule() {
        assert_eq!(
            legacy_keyword_to_lua("layerrule", "blur, zenith-bar").unwrap(),
            "hl.layer_rule({ match = { namespace = \"zenith-bar\" }, blur = true })"
        );
        assert_eq!(
            legacy_keyword_to_lua("layerrule", "ignorezero, zenith-bar").unwrap(),
            "hl.layer_rule({ match = { namespace = \"zenith-bar\" }, ignore_alpha = 0 })"
        );
        assert_eq!(
            legacy_keyword_to_lua("layerrule", "blur, zenith-popup-.*").unwrap(),
            "hl.layer_rule({ match = { namespace = \"zenith-popup-.*\" }, blur = true })"
        );
        assert_eq!(
            legacy_keyword_to_lua("layerrule", "ignorezero, zenith-popup-.*").unwrap(),
            "hl.layer_rule({ match = { namespace = \"zenith-popup-.*\" }, ignore_alpha = 0 })"
        );
        assert!(legacy_keyword_to_lua("layerrule", "unsupported, test").is_err());
        assert!(legacy_keyword_to_lua("", "val").is_err());
    }

    #[test]
    fn test_keyword_animations_speed() {
        assert_eq!(
            legacy_keyword_to_lua("animations:speed", "1.0").unwrap(),
            "hl.animation({ leaf = \"global\", enabled = true, speed = 10, bezier = \"default\" })"
        );
        assert_eq!(
            legacy_keyword_to_lua("animations:speed", "1.00").unwrap(),
            "hl.animation({ leaf = \"global\", enabled = true, speed = 10, bezier = \"default\" })"
        );
        assert_eq!(
            legacy_keyword_to_lua("animations:speed", "0.5").unwrap(),
            "hl.animation({ leaf = \"global\", enabled = true, speed = 20, bezier = \"default\" })"
        );
        assert_eq!(
            legacy_keyword_to_lua("animations:speed", "2.0").unwrap(),
            "hl.animation({ leaf = \"global\", enabled = true, speed = 5, bezier = \"default\" })"
        );
        assert_eq!(
            legacy_keyword_to_lua("animations:speed", "1.5").unwrap(),
            "hl.animation({ leaf = \"global\", enabled = true, speed = 6.67, bezier = \"default\" })"
        );
        assert_eq!(
            legacy_keyword_to_lua("animations:speed", "0.2").unwrap(),
            "hl.animation({ leaf = \"global\", enabled = true, speed = 50, bezier = \"default\" })"
        );
        assert_eq!(
            legacy_keyword_to_lua("animations:speed", "3.0").unwrap(),
            "hl.animation({ leaf = \"global\", enabled = true, speed = 3.33, bezier = \"default\" })"
        );
        assert_eq!(
            legacy_keyword_to_lua(" animations : speed ", " 2.5 ").unwrap(),
            "hl.animation({ leaf = \"global\", enabled = true, speed = 4, bezier = \"default\" })"
        );
        assert!(legacy_keyword_to_lua("animations:speed", "0").is_err());
        assert!(legacy_keyword_to_lua("animations:speed", "-1.0").is_err());
        assert!(legacy_keyword_to_lua("animations:speed", "").is_err());
        assert!(legacy_keyword_to_lua("animations:speed", "fast").is_err());
        assert!(legacy_keyword_to_lua("animations:speed", "nan").is_err());
        assert!(legacy_keyword_to_lua("animations:speed", "inf").is_err());
    }
}
