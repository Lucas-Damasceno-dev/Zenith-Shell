//! Luau UI node, style, dimension and color AST parser.

use crate::LuauRuntime;
use mlua::prelude::*;
use zenith_layout::{
    AlignItems, Color, FlexDirection, JustifyContent, NodeStyle, ShadowStyle, UiNode,
};

impl LuauRuntime {

    #[allow(dead_code)]
    fn parse_ui_node(lua: &Lua, tbl: &LuaTable) -> Result<UiNode, LuaError> {
        let mut path = Vec::new();
        Self::parse_ui_node_tracked(lua, tbl, &mut path, None, None, None)
    }

    pub(crate) fn parse_ui_node_tracked(
        lua: &Lua,
        tbl: &LuaTable,
        path: &mut Vec<usize>,
        reactive: Option<&crate::reactive::ReactiveGraph>,
        tree_id: Option<&str>,
        editor_ctx: Option<(&Option<String>, &std::collections::HashMap<String, zenith_layout::TextEditorEngine>)>,
    ) -> Result<UiNode, LuaError> {
        let node_type: String = tbl.get("__type").unwrap_or_else(|_| "Box".to_string());
        let style = Self::parse_style(tbl)?;

        if let (Some(rg), Some(tid)) = (reactive, tree_id) {
            for (key, prop) in [
                ("width", crate::reactive::BoundProperty::Width),
                ("height", crate::reactive::BoundProperty::Height),
                ("opacity", crate::reactive::BoundProperty::Opacity),
                ("scale", crate::reactive::BoundProperty::Scale),
                ("background", crate::reactive::BoundProperty::Background),
                ("background_color", crate::reactive::BoundProperty::Background),
            ] {
                if let Ok(sig_tbl) = tbl.get::<LuaTable>(key) {
                    if let Ok(sig_id) = sig_tbl.get::<u64>("__signal_id") {
                        rg.bind_node(
                            sig_id,
                            crate::reactive::NodeBinding {
                                tree_id: tid.to_string(),
                                node_path: path.to_vec(),
                                property: prop,
                            },
                        );
                    }
                }
            }
        }

        if node_type == "Text" {
            let (text, maybe_sig_id): (String, Option<u64>) = if let Ok(sig_tbl) = tbl.get::<LuaTable>("text") {
                let sig_id: Option<u64> = sig_tbl.get("__signal_id").ok();
                let s = if let Ok(get_fn) = sig_tbl.get::<LuaFunction>("get") {
                    get_fn.call::<String>(Some(sig_tbl.clone())).unwrap_or_default()
                } else {
                    sig_tbl.get::<String>("value").unwrap_or_default()
                };
                (s, sig_id)
            } else if let Ok(s) = tbl.get::<String>("text") {
                (s, None)
            } else if let Ok(func) = tbl.get::<LuaFunction>("text") {
                (func.call::<String>(()).unwrap_or_default(), None)
            } else {
                (tbl.get::<f64>("text").map(|n| n.to_string()).unwrap_or_default(), None)
            };

            if let (Some(sig_id), Some(rg), Some(tid)) = (maybe_sig_id, reactive, tree_id) {
                rg.bind_node(
                    sig_id,
                    crate::reactive::NodeBinding {
                        tree_id: tid.to_string(),
                        node_path: path.to_vec(),
                        property: crate::reactive::BoundProperty::Text,
                    },
                );
            }

            if let (Some(rg), Some(tid)) = (reactive, tree_id) {
                if let Ok(sig_tbl) = tbl.get::<LuaTable>("color") {
                    if let Ok(sig_id) = sig_tbl.get::<u64>("__signal_id") {
                        rg.bind_node(
                            sig_id,
                            crate::reactive::NodeBinding {
                                tree_id: tid.to_string(),
                                node_path: path.to_vec(),
                                property: crate::reactive::BoundProperty::Color,
                            },
                        );
                    }
                }
            }

            let font_size: f32 = tbl.get("font_size").unwrap_or(14.0);
            let color = tbl.get::<LuaValue>("color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgb(255, 255, 255));
            let font_family = tbl.get::<String>("font_family").ok();
            let font_weight = if let Ok(w_str) = tbl.get::<String>("font_weight") {
                match w_str.to_lowercase().as_str() {
                    "thin" => Some(100),
                    "extralight" => Some(200),
                    "light" => Some(300),
                    "normal" | "regular" => Some(400),
                    "medium" => Some(500),
                    "semibold" => Some(600),
                    "bold" => Some(700),
                    "extrabold" => Some(800),
                    "black" => Some(900),
                    _ => None,
                }
            } else {
                tbl.get::<u16>("font_weight").ok()
            };

            Ok(UiNode::Text {
                text: text.into(),
                font_size,
                color,
                font_family: font_family.map(Into::into),
                font_weight,
                style,
            })
        } else if node_type == "TextInput" {
            let id = tbl.get::<String>("id").ok();
            let (mut text, maybe_sig_id): (String, Option<u64>) = if let Ok(sig_tbl) = tbl.get::<LuaTable>("text") {
                let sig_id: Option<u64> = sig_tbl.get("__signal_id").ok();
                let s = if let Ok(get_fn) = sig_tbl.get::<LuaFunction>("get") {
                    get_fn.call::<String>(Some(sig_tbl.clone())).unwrap_or_default()
                } else {
                    sig_tbl.get::<String>("value").unwrap_or_default()
                };
                (s, sig_id)
            } else if let Ok(s) = tbl.get::<String>("text") {
                (s, None)
            } else if let Ok(func) = tbl.get::<LuaFunction>("text") {
                (func.call::<String>(()).unwrap_or_default(), None)
            } else {
                (tbl.get::<f64>("text").map(|n| n.to_string()).unwrap_or_default(), None)
            };

            if let (Some(sig_id), Some(rg), Some(tid)) = (maybe_sig_id, reactive, tree_id) {
                rg.bind_node(
                    sig_id,
                    crate::reactive::NodeBinding {
                        tree_id: tid.to_string(),
                        node_path: path.to_vec(),
                        property: crate::reactive::BoundProperty::Text,
                    },
                );
            }

            let placeholder: String = tbl.get("placeholder").unwrap_or_default();
            let font_size: f32 = tbl.get("font_size").unwrap_or(14.0);
            let color = tbl.get::<LuaValue>("color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgb(255, 255, 255));
            let placeholder_color = tbl.get::<LuaValue>("placeholder_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgba(255, 255, 255, 120));
            let accent_color = tbl.get::<LuaValue>("accent_color").ok().and_then(|v| Self::parse_color_value(&v));
            let mut active: bool = tbl.get("active").unwrap_or(false);
            let mut cursor_pos: usize = tbl.get("cursor_pos").unwrap_or(text.len());
            let mut selection_range: Option<(usize, usize)> = None;

            if let Some(ref input_id) = id {
                if let Some((focused, engines)) = editor_ctx {
                    if focused.as_deref() == Some(input_id.as_str()) {
                        active = true;
                    }
                    if let Some(engine) = engines.get(input_id) {
                        text = engine.text().to_string();
                        cursor_pos = engine.cursor;
                        selection_range = engine.selection_range();
                    }
                }
            }

            // Senha: só a exibição é mascarada (o editor do runtime guarda o texto real para on_submit);
            // cursor/seleção são índices de byte, então são remapeados para o texto de •
            let secret: bool = tbl.get("secret").unwrap_or(false);
            if secret {
                cursor_pos = zenith_layout::secret_to_display(&text, cursor_pos);
                selection_range = selection_range.map(|(a, b)| (zenith_layout::secret_to_display(&text, a), zenith_layout::secret_to_display(&text, b)));
                text = zenith_layout::secret_mask(&text);
            }

            let on_change: Option<String> = if let Ok(func) = tbl.get::<LuaFunction>("on_change") {
                static CB_CHANGE_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_CHANGE_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("change_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                tbl.get::<String>("on_change").ok()
            };

            let on_submit: Option<String> = if let Ok(func) = tbl.get::<LuaFunction>("on_submit") {
                static CB_SUBMIT_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_SUBMIT_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("submit_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                tbl.get::<String>("on_submit").ok()
            };

            Ok(UiNode::TextInput {
                id,
                text,
                placeholder,
                font_size,
                color,
                placeholder_color,
                active,
                cursor_pos,
                selection_range,
                accent_color,
                secret,
                style,
                on_change: on_change.map(Into::into),
                on_submit: on_submit.map(Into::into),
            })
        } else if node_type == "Image" {
            let src: String = tbl.get("src").unwrap_or_default();
            Ok(UiNode::Image {
                src: src.into(),
                style,
            })
        } else if node_type == "Shader" {
            let fragment: String = tbl.get("fragment").or_else(|_| tbl.get("shader")).unwrap_or_default();
            let mut uniforms = Vec::new();
            if let Ok(u_tbl) = tbl.get::<LuaTable>("uniforms") {
                for pair in u_tbl.pairs::<String, f32>().flatten() {
                    uniforms.push(pair);
                }
            }
            Ok(UiNode::Shader {
                fragment,
                uniforms,
                style,
            })
        } else if node_type == "Slider" {
            let id = tbl.get::<String>("id").ok();
            let min: f32 = tbl.get::<f32>("min").unwrap_or(0.0);
            let max: f32 = tbl.get::<f32>("max").unwrap_or(100.0);
            let value: f32 = tbl.get::<f32>("value").unwrap_or(0.0);
            let track_height: f32 = tbl.get::<f32>("track_height").unwrap_or(6.0);
            let thumb_radius: f32 = tbl.get::<f32>("thumb_radius").unwrap_or(10.0);
            let track_color = tbl.get::<LuaValue>("track_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgba(255, 255, 255, 50));
            let active_track_color = tbl.get::<LuaValue>("active_track_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgb(124, 77, 255));
            let thumb_color = tbl.get::<LuaValue>("thumb_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgb(255, 255, 255));

            let on_change: Option<String> = if let Ok(func) = tbl.get::<LuaFunction>("on_change") {
                static CB_SLIDER_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_SLIDER_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("slider_change_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                tbl.get::<String>("on_change").ok()
            };

            Ok(UiNode::Slider {
                id,
                min,
                max,
                value,
                track_height,
                thumb_radius,
                track_color,
                active_track_color,
                thumb_color,
                style,
                on_change: on_change.map(Into::into),
            })
        } else if node_type == "Switch" {
            let id = tbl.get::<String>("id").ok();
            let checked: bool = tbl.get::<bool>("checked").unwrap_or(false);
            let active_color = tbl.get::<LuaValue>("active_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgb(124, 77, 255));
            let inactive_color = tbl.get::<LuaValue>("inactive_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgba(255, 255, 255, 50));
            let thumb_color = tbl.get::<LuaValue>("thumb_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgb(255, 255, 255));

            let on_toggle: Option<String> = if let Ok(func) = tbl.get::<LuaFunction>("on_toggle") {
                static CB_SWITCH_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_SWITCH_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("switch_toggle_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                tbl.get::<String>("on_toggle").ok()
            };

            Ok(UiNode::Switch {
                id,
                checked,
                active_color,
                inactive_color,
                thumb_color,
                style,
                on_toggle: on_toggle.map(Into::into),
            })
        } else if node_type == "VirtualList" {
            let item_height: f32 = tbl.get::<f32>("item_height").unwrap_or(40.0);
            let visible_height: f32 = tbl.get::<f32>("visible_height").unwrap_or(300.0);
            let scroll_offset: f32 = tbl.get::<f32>("scroll_offset").unwrap_or(0.0);
            let items: LuaTable = tbl.get("items")?;
            let total_count = items.len().unwrap_or(0) as usize;

            let start_idx = ((scroll_offset / item_height).floor() as usize).min(total_count);
            let visible_count = ((visible_height / item_height).ceil() as usize + 2).min(total_count.saturating_sub(start_idx));
            let end_idx = (start_idx + visible_count).min(total_count);

            let top_spacer_height = start_idx as f32 * item_height;
            let bottom_spacer_height = (total_count - end_idx) as f32 * item_height;

            let mut list_children = Vec::new();
            if top_spacer_height > 0.0 {
                list_children.push(UiNode::Box {
                    style: zenith_layout::NodeStyle {
                        height: Some(zenith_layout::length(top_spacer_height)),
                        ..Default::default()
                    },
                    children: Vec::new(),
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                });
            }

            if let Ok(render_item_fn) = tbl.get::<LuaFunction>("render_item") {
                for i in (start_idx + 1)..=(end_idx) {
                    if let Ok(item_val) = items.get::<LuaValue>(i) {
                        if let Ok(item_node_tbl) = render_item_fn.call::<LuaTable>((item_val, i)) {
                            path.push(i);
                            if let Ok(child_node) = Self::parse_ui_node_tracked(lua, &item_node_tbl, path, reactive, tree_id, editor_ctx) {
                                list_children.push(child_node);
                            }
                            path.pop();
                        }
                    }
                }
            }

            if bottom_spacer_height > 0.0 {
                list_children.push(UiNode::Box {
                    style: zenith_layout::NodeStyle {
                        height: Some(zenith_layout::length(bottom_spacer_height)),
                        ..Default::default()
                    },
                    children: Vec::new(),
                    on_click: None,
                    on_right_click: None,
                    on_middle_click: None,
                    on_scroll_up: None,
                    on_scroll_down: None,
                    tooltip: None,
                });
            }

            let mut list_style = style;
            if list_style.height.is_none() {
                list_style.height = Some(zenith_layout::length(visible_height));
            }
            list_style.flex_direction = zenith_layout::FlexDirection::Column;
            list_style.overflow = zenith_layout::Overflow::Scroll;
            list_style.scroll_offset_y = scroll_offset;

            Ok(UiNode::Box {
                style: list_style,
                children: list_children,
                on_click: None,
                on_right_click: None,
                on_middle_click: None,
                on_scroll_up: None,
                on_scroll_down: None,
                tooltip: None,
            })
        } else if node_type == "Window" {
            let meta = Self::parse_window_meta(tbl);
            let mut children = Vec::new();
            if let Ok(child_tbl) = tbl.get::<LuaTable>("children") {
                for (i, child) in child_tbl.sequence_values::<LuaTable>().flatten().enumerate() {
                    path.push(i);
                    let child_node = Self::parse_ui_node_tracked(lua, &child, path, reactive, tree_id, editor_ctx)?;
                    path.pop();
                    children.push(child_node);
                }
            }
            Ok(UiNode::Window {
                meta,
                style,
                children,
            })
        } else {
            let mut children = Vec::new();
            if let Ok(child_tbl) = tbl.get::<LuaTable>("children") {
                for (i, child) in child_tbl.sequence_values::<LuaTable>().flatten().enumerate() {
                    path.push(i);
                    let child_node = Self::parse_ui_node_tracked(lua, &child, path, reactive, tree_id, editor_ctx)?;
                    path.pop();
                    children.push(child_node);
                }
            }

            let on_click: Option<String> = if let Ok(func) = tbl.get::<LuaFunction>("on_click") {
                static CB_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("click_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                tbl.get::<String>("on_click").ok()
            };

            let on_right_click: Option<String> = if let Ok(func) = tbl.get::<LuaFunction>("on_right_click") {
                static CB_RIGHT_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_RIGHT_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("right_click_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                tbl.get::<String>("on_right_click").ok()
            };

            let on_middle_click: Option<String> = if let Ok(func) = tbl.get::<LuaFunction>("on_middle_click") {
                static CB_MIDDLE_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_MIDDLE_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("middle_click_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                tbl.get::<String>("on_middle_click").ok()
            };

            let on_scroll_up: Option<String> = if let Ok(func) = tbl.get::<LuaFunction>("on_scroll_up") {
                static CB_SCROLL_UP_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_SCROLL_UP_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("scroll_up_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                tbl.get::<String>("on_scroll_up").ok()
            };

            let on_scroll_down: Option<String> = if let Ok(func) = tbl.get::<LuaFunction>("on_scroll_down") {
                static CB_SCROLL_DOWN_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_SCROLL_DOWN_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("scroll_down_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                tbl.get::<String>("on_scroll_down").ok()
            };

            let tooltip: Option<String> = tbl.get::<String>("tooltip").ok();

            // Alvo de soltura: função Luau (recebe o drag_id) ou string de ação
            let mut style = style;
            style.on_drop = if let Ok(func) = tbl.get::<LuaFunction>("on_drop") {
                static CB_DROP_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_DROP_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("drop_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key.into())
            } else {
                tbl.get::<String>("on_drop").ok().map(Into::into)
            };

            Ok(UiNode::Box {
                style,
                children,
                on_click: on_click.map(Into::into),
                on_right_click: on_right_click.map(Into::into),
                on_middle_click: on_middle_click.map(Into::into),
                on_scroll_up: on_scroll_up.map(Into::into),
                on_scroll_down: on_scroll_down.map(Into::into),
                tooltip: tooltip.map(Into::into),
            })
        }
    }

    fn parse_window_meta(tbl: &LuaTable) -> zenith_layout::WindowMeta {
        let mut meta = zenith_layout::WindowMeta::default();

        if let Ok(anchor_str) = tbl.get::<String>("anchor") {
            let s = anchor_str.to_lowercase();
            let is_all = s == "all" || s == "fill";
            meta.anchor_top = is_all || s.contains("top");
            meta.anchor_bottom = is_all || s.contains("bottom");
            meta.anchor_left = is_all || s.contains("left");
            meta.anchor_right = is_all || s.contains("right");
        } else if let Ok(anchor_tbl) = tbl.get::<LuaTable>("anchor") {
            meta.anchor_top = anchor_tbl.get("top").unwrap_or(false);
            meta.anchor_bottom = anchor_tbl.get("bottom").unwrap_or(false);
            meta.anchor_left = anchor_tbl.get("left").unwrap_or(false);
            meta.anchor_right = anchor_tbl.get("right").unwrap_or(false);
        }

        if let Ok(m) = tbl.get::<i32>("margins") {
            meta.margin_top = m;
            meta.margin_right = m;
            meta.margin_bottom = m;
            meta.margin_left = m;
        } else if let Ok(m_tbl) = tbl.get::<LuaTable>("margins") {
            meta.margin_top = m_tbl.get("top").unwrap_or(0);
            meta.margin_right = m_tbl.get("right").unwrap_or(0);
            meta.margin_bottom = m_tbl.get("bottom").unwrap_or(0);
            meta.margin_left = m_tbl.get("left").unwrap_or(0);
        }

        if let Ok(w) = tbl.get::<u32>("width") {
            meta.width = Some(w);
        }
        if let Ok(h) = tbl.get::<u32>("height") {
            meta.height = Some(h);
        }
        if let Ok(l) = tbl.get::<String>("layer") {
            meta.layer = Some(l);
        }
        if let Ok(ez) = tbl.get::<i32>("exclusive_zone") {
            meta.exclusive_zone = Some(ez);
        }
        if let Ok(kb) = tbl.get::<String>("keyboard") {
            meta.keyboard_mode = Some(kb);
        }
        if let Ok(focus) = tbl.get::<String>("focus") {
            meta.focus = Some(focus);
        }
        if let Ok(ms) = tbl.get::<u32>("auto_close_ms") {
            meta.auto_close_ms = Some(ms);
        }
        if let Ok(s) = tbl.get::<f32>("ui_scale") {
            meta.ui_scale = Some(s.clamp(0.5, 2.0));
        }

        meta
    }

    pub fn parse_dimension(val: &LuaValue) -> Option<zenith_layout::Dimension> {
        match val {
            LuaValue::Number(n) => Some(zenith_layout::length(*n as f32)),
            LuaValue::Integer(i) => Some(zenith_layout::length(*i as f32)),
            LuaValue::String(s) => {
                let str_val = s.to_str().ok()?;
                let trimmed = str_val.trim();
                if trimmed.eq_ignore_ascii_case("auto") {
                    Some(zenith_layout::auto())
                } else if trimmed.ends_with('%') {
                    let num_str = trimmed.trim_end_matches('%').trim();
                    let pct = num_str.parse::<f32>().ok()?;
                    Some(zenith_layout::percent(pct / 100.0))
                } else if let Ok(num) = trimmed.parse::<f32>() {
                    Some(zenith_layout::length(num))
                } else {
                    None
                }
            }
            LuaValue::Table(tbl) => {
                if let Ok(get_fn) = tbl.get::<LuaFunction>("get") {
                    if let Ok(res) = get_fn.call::<LuaValue>(Some(tbl.clone())) {
                        return Self::parse_dimension(&res);
                    }
                }
                if let Ok(res) = tbl.get::<LuaValue>("value") {
                    return Self::parse_dimension(&res);
                }
                None
            }
            _ => None,
        }
    }

    pub fn parse_color_str(hex: &str) -> Color {
        let hex = hex.trim();
        if hex.eq_ignore_ascii_case("transparent") {
            return Color::transparent();
        }
        let hex_clean = hex.trim_start_matches('#');
        if hex_clean.len() == 6 {
            let r = u8::from_str_radix(&hex_clean[0..2], 16).unwrap_or(0);
            let g = u8::from_str_radix(&hex_clean[2..4], 16).unwrap_or(0);
            let b = u8::from_str_radix(&hex_clean[4..6], 16).unwrap_or(0);
            Color::rgb(r, g, b)
        } else if hex_clean.len() == 8 {
            let r = u8::from_str_radix(&hex_clean[0..2], 16).unwrap_or(0);
            let g = u8::from_str_radix(&hex_clean[2..4], 16).unwrap_or(0);
            let b = u8::from_str_radix(&hex_clean[4..6], 16).unwrap_or(0);
            let a = u8::from_str_radix(&hex_clean[6..8], 16).unwrap_or(255);
            Color::rgba(r, g, b, a)
        } else if hex_clean.len() == 3 {
            let r = u8::from_str_radix(&hex_clean[0..1].repeat(2), 16).unwrap_or(0);
            let g = u8::from_str_radix(&hex_clean[1..2].repeat(2), 16).unwrap_or(0);
            let b = u8::from_str_radix(&hex_clean[2..3].repeat(2), 16).unwrap_or(0);
            Color::rgb(r, g, b)
        } else {
            Color::rgb(255, 255, 255)
        }
    }

    pub fn parse_color_value(val: &LuaValue) -> Option<Color> {
        match val {
            LuaValue::Table(tbl) => Some(Self::parse_color(tbl)),
            LuaValue::String(s) => {
                let s_str = s.to_str().ok()?;
                Some(Self::parse_color_str(&s_str))
            }
            _ => None,
        }
    }

    fn parse_style(tbl: &LuaTable) -> Result<NodeStyle, LuaError> {
        let mut style = NodeStyle {
            truncate: tbl.get::<bool>("truncate").unwrap_or(false),
            wrap: tbl.get::<bool>("wrap").unwrap_or(false),
            scroll_id: tbl.get::<String>("scroll_id").ok().map(Into::into),
            drag_id: tbl.get::<String>("drag_id").ok().map(Into::into),
            ..Default::default()
        };

        // animate = true: posição/tamanho com mola entre layouts; a chave é o id da Box
        if tbl.get::<bool>("animate").unwrap_or(false) {
            style.animate = tbl.get::<String>("id").ok().map(Into::into);
        }

        // transition = "fade"|"slide" + transition_key, ou { key = ..., kind = ... }
        if let Ok(t) = tbl.get::<LuaTable>("transition") {
            let kind = t.get::<String>("kind").ok().and_then(|k| zenith_layout::TransitionKind::parse(&k)).unwrap_or(zenith_layout::TransitionKind::Fade);
            if let Ok(key) = t.get::<LuaValue>("key") {
                let key = match key {
                    LuaValue::String(s) => s.to_str().map(|s| s.to_string()).unwrap_or_default(),
                    LuaValue::Boolean(b) => b.to_string(),
                    LuaValue::Integer(i) => i.to_string(),
                    LuaValue::Number(n) => n.to_string(),
                    _ => String::new(),
                };
                style.transition = Some((key.into(), kind));
            }
        } else if let Ok(kind) = tbl.get::<String>("transition") {
            if let Some(kind) = zenith_layout::TransitionKind::parse(&kind) {
                let key = tbl.get::<LuaValue>("transition_key").ok().map(|v| match v {
                    LuaValue::String(s) => s.to_str().map(|s| s.to_string()).unwrap_or_default(),
                    LuaValue::Boolean(b) => b.to_string(),
                    LuaValue::Integer(i) => i.to_string(),
                    LuaValue::Number(n) => n.to_string(),
                    _ => String::new(),
                }).unwrap_or_default();
                style.transition = Some((key.into(), kind));
            }
        }

        if let Ok(of) = tbl.get::<String>("overflow") {
            match of.to_lowercase().as_str() {
                "scroll" => style.overflow = zenith_layout::Overflow::Scroll,
                "hidden" => style.overflow = zenith_layout::Overflow::Hidden,
                _ => style.overflow = zenith_layout::Overflow::Visible,
            }
        }

        if let Ok(sy) = tbl.get::<f32>("scroll_offset_y") {
            style.scroll_offset_y = sy;
        }

        if let Ok(w_val) = tbl.get::<LuaValue>("width") {
            style.width = Self::parse_dimension(&w_val);
        }

        if let Ok(h_val) = tbl.get::<LuaValue>("height") {
            style.height = Self::parse_dimension(&h_val);
        }

        if let Ok(mw_val) = tbl.get::<LuaValue>("max_width") {
            style.max_width = Self::parse_dimension(&mw_val);
        }

        if let Ok(mw_val) = tbl.get::<LuaValue>("min_width") {
            style.min_width = Self::parse_dimension(&mw_val);
        }

        if let Ok(mh_val) = tbl.get::<LuaValue>("min_height") {
            style.min_height = Self::parse_dimension(&mh_val);
        }

        if let Ok(fb_val) = tbl.get::<LuaValue>("flex_basis") {
            style.flex_basis = Self::parse_dimension(&fb_val);
        }

        if let Ok(op) = tbl.get::<f32>("opacity") {
            style.opacity = Some(op);
        } else if let Ok(sig_tbl) = tbl.get::<LuaTable>("opacity") {
            if let Ok(get_fn) = sig_tbl.get::<LuaFunction>("get") {
                if let Ok(op) = get_fn.call::<f32>(Some(sig_tbl.clone())) {
                    style.opacity = Some(op);
                }
            } else if let Ok(op) = sig_tbl.get::<f32>("value") {
                style.opacity = Some(op);
            }
        }

        if let Ok(sc) = tbl.get::<f32>("scale") {
            style.scale = Some(sc);
        } else if let Ok(sig_tbl) = tbl.get::<LuaTable>("scale") {
            if let Ok(get_fn) = sig_tbl.get::<LuaFunction>("get") {
                if let Ok(sc) = get_fn.call::<f32>(Some(sig_tbl.clone())) {
                    style.scale = Some(sc);
                }
            } else if let Ok(sc) = sig_tbl.get::<f32>("value") {
                style.scale = Some(sc);
            }
        }

        if let Ok(dir) = tbl.get::<String>("flex_direction").or_else(|_| tbl.get::<String>("direction")) {
            match dir.to_lowercase().as_str() {
                "column" => {
                    style.flex_direction = FlexDirection::Column;
                    style.align_items = Some(AlignItems::STRETCH);
                }
                "row" => {
                    style.flex_direction = FlexDirection::Row;
                }
                "column-reverse" | "column_reverse" => {
                    style.flex_direction = FlexDirection::ColumnReverse;
                    style.align_items = Some(AlignItems::STRETCH);
                }
                "row-reverse" | "row_reverse" => {
                    style.flex_direction = FlexDirection::RowReverse;
                }
                _ => {}
            }
        }

        if let Ok(wrap_str) = tbl.get::<String>("flex_wrap").or_else(|_| tbl.get::<String>("wrap")) {
            match wrap_str.to_lowercase().as_str() {
                "wrap" => style.flex_wrap = zenith_layout::FlexWrap::Wrap,
                "wrap-reverse" | "wrap_reverse" => style.flex_wrap = zenith_layout::FlexWrap::WrapReverse,
                "no-wrap" | "nowrap" | "no_wrap" => style.flex_wrap = zenith_layout::FlexWrap::NoWrap,
                _ => {}
            }
        }

        if let Ok(jc) = tbl.get::<String>("justify_content") {
            style.justify_content = match jc.to_lowercase().as_str() {
                "center" => Some(JustifyContent::CENTER),
                "space-between" | "space_between" => Some(JustifyContent::SPACE_BETWEEN),
                "space-around" | "space_around" => Some(JustifyContent::SPACE_AROUND),
                "space-evenly" | "space_evenly" => Some(JustifyContent::SPACE_EVENLY),
                "flex-start" | "flex_start" | "start" => Some(JustifyContent::FLEX_START),
                "flex-end" | "flex_end" | "end" => Some(JustifyContent::FLEX_END),
                _ => None,
            };
        }

        if let Ok(ai) = tbl.get::<String>("align_items") {
            style.align_items = match ai.to_lowercase().as_str() {
                "center" => Some(AlignItems::CENTER),
                "flex-start" | "flex_start" | "start" => Some(AlignItems::FLEX_START),
                "flex-end" | "flex_end" | "end" => Some(AlignItems::FLEX_END),
                "stretch" => Some(AlignItems::STRETCH),
                "baseline" => Some(AlignItems::BASELINE),
                _ => None,
            };
        }

        if let Ok(grow) = tbl.get::<f32>("flex_grow") {
            style.flex_grow = grow;
        }

        if let Ok(shrink) = tbl.get::<f32>("flex_shrink") {
            style.flex_shrink = shrink;
        }

        if let Ok(gap) = tbl.get::<f32>("gap") {
            style.gap = gap;
        }

        if let Ok(pad) = tbl.get::<f32>("padding") {
            style.padding = [pad, pad, pad, pad];
        } else if let Ok(pad_tbl) = tbl.get::<LuaTable>("padding") {
            let h: f32 = pad_tbl.get("horizontal").or_else(|_| pad_tbl.get("x")).unwrap_or(0.0);
            let v: f32 = pad_tbl.get("vertical").or_else(|_| pad_tbl.get("y")).unwrap_or(0.0);
            let top: f32 = pad_tbl.get("top").unwrap_or(v);
            let right: f32 = pad_tbl.get("right").unwrap_or(h);
            let bottom: f32 = pad_tbl.get("bottom").unwrap_or(v);
            let left: f32 = pad_tbl.get("left").unwrap_or(h);
            style.padding = [top, right, bottom, left];
        }

        if let Ok(m) = tbl.get::<f32>("margin") {
            style.margin = [m, m, m, m];
        } else if let Ok(m_tbl) = tbl.get::<LuaTable>("margin") {
            let h: f32 = m_tbl.get("horizontal").or_else(|_| m_tbl.get("x")).unwrap_or(0.0);
            let v: f32 = m_tbl.get("vertical").or_else(|_| m_tbl.get("y")).unwrap_or(0.0);
            let top: f32 = m_tbl.get("top").unwrap_or(v);
            let right: f32 = m_tbl.get("right").unwrap_or(h);
            let bottom: f32 = m_tbl.get("bottom").unwrap_or(v);
            let left: f32 = m_tbl.get("left").unwrap_or(h);
            style.margin = [top, right, bottom, left];
        }

        if let Ok(radius) = tbl.get::<f32>("border_radius") {
            style.border_radius = radius;
        } else if let Ok(rt) = tbl.get::<LuaTable>("border_radius") {
            // Raio por canto: chaves explícitas vencem os atalhos de lado (top/bottom/left/right)
            let side = |k: &str| rt.get::<f32>(k).ok();
            let corner = |k: &str, a: &str, b: &str| side(k).or_else(|| side(a)).or_else(|| side(b)).unwrap_or(0.0);
            let radii = [
                corner("top_left", "top", "left"),
                corner("top_right", "top", "right"),
                corner("bottom_right", "bottom", "right"),
                corner("bottom_left", "bottom", "left"),
            ];
            style.border_radius = radii.iter().cloned().fold(0.0, f32::max);
            style.corner_radii = Some(radii);
        }

        if let Ok(bg_val) = tbl.get::<LuaValue>("background").or_else(|_| tbl.get::<LuaValue>("bg")) {
            if let Some(c) = Self::parse_color_value(&bg_val) {
                style.background_color = c;
            }
        }

        // Estados de hover (aplicados pelo engine sob o cursor, sem re-render do Luau)
        style.hover_background = tbl.get::<LuaValue>("hover_background").ok().and_then(|v| Self::parse_color_value(&v));
        style.hover_border_color = tbl.get::<LuaValue>("hover_border_color").ok().and_then(|v| Self::parse_color_value(&v));

        if let Ok(border_val) = tbl.get::<LuaValue>("border_color") {
            if let Some(c) = Self::parse_color_value(&border_val) {
                style.border_color = c;
            }
        }

        if let Ok(bw) = tbl.get::<f32>("border_width") {
            style.border_width = bw;
        }

        if let Ok(shadow_tbl) = tbl.get::<LuaTable>("shadow") {
            let color = shadow_tbl
                .get::<LuaValue>("color")
                .ok()
                .and_then(|v| Self::parse_color_value(&v))
                .unwrap_or(Color::rgba(0, 0, 0, 80));
            let blur = shadow_tbl.get::<f32>("blur").unwrap_or(8.0);
            let offset_x = shadow_tbl.get::<f32>("offset_x").unwrap_or(0.0);
            let offset_y = shadow_tbl.get::<f32>("offset_y").unwrap_or(4.0);
            style.shadow = Some(ShadowStyle {
                color,
                blur,
                offset_x,
                offset_y,
            });
        }

        if let Ok(frag) = tbl.get::<String>("shader") {
            let mut uniforms = Vec::new();
            if let Ok(u_tbl) = tbl.get::<LuaTable>("uniforms") {
                for pair in u_tbl.pairs::<String, f32>().flatten() {
                    uniforms.push(pair);
                }
            }
            style.custom_shader = Some(zenith_layout::CustomShaderStyle {
                fragment: frag,
                uniforms,
            });
        }

        Ok(style)
    }

    fn parse_color(tbl: &LuaTable) -> Color {
        let r: u8 = tbl.get("r").unwrap_or(0);
        let g: u8 = tbl.get("g").unwrap_or(0);
        let b: u8 = tbl.get("b").unwrap_or(0);
        let a: u8 = tbl.get("a").unwrap_or(255);
        Color::rgba(r, g, b, a)
    }
}
