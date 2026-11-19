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
                for (i, child) in ordered_child_tables(&child_tbl).into_iter().enumerate() {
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
                for (i, child) in ordered_child_tables(&child_tbl).into_iter().enumerate() {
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
            width_template: tbl.get::<String>("width_template").ok().filter(|t| !t.is_empty()).map(Into::into),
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

        // gradient = { from = cor, to = cor, angle = graus (padrão 90: de cima para baixo) }
        if let Ok(g) = tbl.get::<LuaTable>("gradient") {
            let from = g.get::<LuaValue>("from").ok().and_then(|v| Self::parse_color_value(&v));
            let to = g.get::<LuaValue>("to").ok().and_then(|v| Self::parse_color_value(&v));
            if let (Some(from), Some(to)) = (from, to) {
                let angle = g.get::<f32>("angle").unwrap_or(90.0);
                style.gradient = Some(zenith_layout::GradientStyle { from, to, angle });
            }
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

/// Filhos de `children` em ordem de índice, pulando buracos. Em Luau, `{ if c then A else nil, B }`
/// guarda B no índice 2 com o 1 vazio; `sequence_values` pararia no buraco e descartaria B (selos,
/// listas e botões opcionais sumiam). Chaves não inteiras e valores que não são tabela são ignorados.
fn ordered_child_tables(child_tbl: &LuaTable) -> Vec<LuaTable> {
    let mut items: Vec<(i64, LuaTable)> = child_tbl
        .pairs::<LuaValue, LuaValue>()
        .flatten()
        .filter_map(|(k, v)| {
            let idx = match k {
                LuaValue::Integer(i) => i,
                LuaValue::Number(n) if n.fract() == 0.0 => n as i64,
                _ => return None,
            };
            match v {
                LuaValue::Table(t) if idx >= 1 => Some((idx, t)),
                _ => None,
            }
        })
        .collect();
    items.sort_by_key(|(i, _)| *i);
    items.into_iter().map(|(_, t)| t).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn test_children_with_nil_holes_keep_later_siblings() {
        let lua = mlua::Lua::new();
        let tbl: LuaTable = lua
            .load(r#"return { type = "Box", children = { nil, { type = "Text", text = "b" }, nil, { type = "Text", text = "d" } } }"#)
            .eval()
            .unwrap();
        let kids = ordered_child_tables(&tbl.get::<LuaTable>("children").unwrap());
        let texts: Vec<String> = kids.iter().map(|t| t.get::<String>("text").unwrap()).collect();
        assert_eq!(texts, vec!["b", "d"]);
    }
    use mlua::Lua;
    use zenith_layout::{
        AlignItems, Color, FlexDirection, FlexWrap, JustifyContent, Overflow, TransitionKind,
        UiNode,
    };

    #[test]
    fn test_parse_color_str() {
        // 3-digit hex (#rgb) with and without '#'
        assert_eq!(LuauRuntime::parse_color_str("#f00"), Color::rgb(255, 0, 0));
        assert_eq!(LuauRuntime::parse_color_str("f00"), Color::rgb(255, 0, 0));
        assert_eq!(LuauRuntime::parse_color_str("#0f0"), Color::rgb(0, 255, 0));
        assert_eq!(LuauRuntime::parse_color_str("#00f"), Color::rgb(0, 0, 255));
        assert_eq!(LuauRuntime::parse_color_str("#abc"), Color::rgb(0xaa, 0xbb, 0xcc));

        // 6-digit hex (#rrggbb) with and without '#'
        assert_eq!(LuauRuntime::parse_color_str("#ff00aa"), Color::rgb(255, 0, 170));
        assert_eq!(LuauRuntime::parse_color_str("ff00aa"), Color::rgb(255, 0, 170));
        assert_eq!(LuauRuntime::parse_color_str("#123456"), Color::rgb(0x12, 0x34, 0x56));

        // 8-digit hex (#rrggbbaa) with and without '#'
        assert_eq!(LuauRuntime::parse_color_str("#11223344"), Color::rgba(0x11, 0x22, 0x33, 0x44));
        assert_eq!(LuauRuntime::parse_color_str("11223344"), Color::rgba(0x11, 0x22, 0x33, 0x44));
        assert_eq!(LuauRuntime::parse_color_str("#ffffffff"), Color::rgba(255, 255, 255, 255));
        assert_eq!(LuauRuntime::parse_color_str("#00000000"), Color::rgba(0, 0, 0, 0));

        // Uppercase and case-insensitivity
        assert_eq!(LuauRuntime::parse_color_str("#FF00AA"), Color::rgb(255, 0, 170));
        assert_eq!(LuauRuntime::parse_color_str("FF00AA"), Color::rgb(255, 0, 170));
        assert_eq!(LuauRuntime::parse_color_str("#ABC"), Color::rgb(0xaa, 0xbb, 0xcc));
        assert_eq!(LuauRuntime::parse_color_str("#112233AA"), Color::rgba(0x11, 0x22, 0x33, 0xaa));

        // "transparent" special string (case-insensitive)
        assert_eq!(LuauRuntime::parse_color_str("transparent"), Color::transparent());
        assert_eq!(LuauRuntime::parse_color_str("TRANSPARENT"), Color::transparent());
        assert_eq!(LuauRuntime::parse_color_str("  transparent  "), Color::transparent());

        // Leading / trailing whitespace trimming
        assert_eq!(LuauRuntime::parse_color_str("  #ff00aa  "), Color::rgb(255, 0, 170));

        // Fallback behavior:
        // When cleaned string length is NOT 3, 6, or 8, parse_color_str defaults to opaque white Color::rgb(255, 255, 255).
        assert_eq!(LuauRuntime::parse_color_str(""), Color::rgb(255, 255, 255));
        assert_eq!(LuauRuntime::parse_color_str("#1"), Color::rgb(255, 255, 255));
        assert_eq!(LuauRuntime::parse_color_str("#12"), Color::rgb(255, 255, 255));
        assert_eq!(LuauRuntime::parse_color_str("#1234"), Color::rgb(255, 255, 255));
        assert_eq!(LuauRuntime::parse_color_str("#12345"), Color::rgb(255, 255, 255));
        assert_eq!(LuauRuntime::parse_color_str("#1234567"), Color::rgb(255, 255, 255));
        assert_eq!(LuauRuntime::parse_color_str("#123456789"), Color::rgb(255, 255, 255));
        assert_eq!(LuauRuntime::parse_color_str("invalid_hex_string"), Color::rgb(255, 255, 255));

        // When length is 3, 6, or 8 but contains invalid hex digits:
        // u8::from_str_radix fails and .unwrap_or(0) yields 0 for RGB channels, or 255 for alpha if 8-char.
        assert_eq!(LuauRuntime::parse_color_str("#gggggg"), Color::rgb(0, 0, 0));
        assert_eq!(LuauRuntime::parse_color_str("#ggg"), Color::rgb(0, 0, 0));
        assert_eq!(LuauRuntime::parse_color_str("#000000zz"), Color::rgba(0, 0, 0, 255));
    }

    #[test]
    fn test_parse_dimension() -> LuaResult<()> {
        let lua = Lua::new();

        // Integer and float numbers -> length in pixels
        let int_val: LuaValue = lua.load("42").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&int_val), Some(zenith_layout::length(42.0)));

        let float_val: LuaValue = lua.load("123.5").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&float_val), Some(zenith_layout::length(123.5)));

        // Percentage string -> percent (0.0 to 1.0)
        let pct_val: LuaValue = lua.load("'50%'").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&pct_val), Some(zenith_layout::percent(0.5)));

        let pct_spaced: LuaValue = lua.load("' 100% '").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&pct_spaced), Some(zenith_layout::percent(1.0)));

        // "auto" string (case-insensitive)
        let auto_val: LuaValue = lua.load("'auto'").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&auto_val), Some(zenith_layout::auto()));

        let auto_upper: LuaValue = lua.load("'AUTO'").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&auto_upper), Some(zenith_layout::auto()));

        // Numeric string -> length
        let num_str: LuaValue = lua.load("'80'").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&num_str), Some(zenith_layout::length(80.0)));

        let num_str_float: LuaValue = lua.load("' 64.5 '").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&num_str_float), Some(zenith_layout::length(64.5)));

        // Invalid strings -> None
        let invalid_str: LuaValue = lua.load("'not_a_dimension'").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&invalid_str), None);

        let empty_str: LuaValue = lua.load("''").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&empty_str), None);

        // Unsupported types (boolean, nil) -> None
        let bool_val: LuaValue = lua.load("true").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&bool_val), None);
        assert_eq!(LuauRuntime::parse_dimension(&LuaValue::Nil), None);

        // Table with .value (signals or wrappers)
        let tbl_value: LuaValue = lua.load("return { value = 60 }").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&tbl_value), Some(zenith_layout::length(60.0)));

        let tbl_value_pct: LuaValue = lua.load("return { value = '25%' }").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&tbl_value_pct), Some(zenith_layout::percent(0.25)));

        // Table with :get() function
        let tbl_get: LuaValue = lua.load("return { get = function(self) return 96 end }").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&tbl_get), Some(zenith_layout::length(96.0)));

        // Table without .value or :get() -> None
        let tbl_empty: LuaValue = lua.load("return {}").eval()?;
        assert_eq!(LuauRuntime::parse_dimension(&tbl_empty), None);

        Ok(())
    }

    #[test]
    fn test_parse_color_value() -> LuaResult<()> {
        let lua = Lua::new();

        // String inputs
        let hex_val: LuaValue = lua.load("'#ff00aa'").eval()?;
        assert_eq!(LuauRuntime::parse_color_value(&hex_val), Some(Color::rgb(255, 0, 170)));

        let trans_val: LuaValue = lua.load("'transparent'").eval()?;
        assert_eq!(LuauRuntime::parse_color_value(&trans_val), Some(Color::transparent()));

        // Table inputs
        let rgba_tbl: LuaValue = lua.load("return { r = 10, g = 20, b = 30, a = 128 }").eval()?;
        assert_eq!(LuauRuntime::parse_color_value(&rgba_tbl), Some(Color::rgba(10, 20, 30, 128)));

        let rgb_tbl: LuaValue = lua.load("return { r = 100, g = 150, b = 200 }").eval()?;
        assert_eq!(LuauRuntime::parse_color_value(&rgb_tbl), Some(Color::rgba(100, 150, 200, 255)));

        let empty_tbl: LuaValue = lua.load("return {}").eval()?;
        assert_eq!(LuauRuntime::parse_color_value(&empty_tbl), Some(Color::rgba(0, 0, 0, 255)));

        // Unsupported types -> None
        let num_val: LuaValue = lua.load("12345").eval()?;
        assert_eq!(LuauRuntime::parse_color_value(&num_val), None);

        let bool_val: LuaValue = lua.load("false").eval()?;
        assert_eq!(LuauRuntime::parse_color_value(&bool_val), None);
        assert_eq!(LuauRuntime::parse_color_value(&LuaValue::Nil), None);

        Ok(())
    }

    #[test]
    fn test_parse_color_table_helper() -> LuaResult<()> {
        let lua = Lua::new();

        let tbl: LuaTable = lua.load("return { r = 50, g = 60, b = 70, a = 80 }").eval()?;
        assert_eq!(LuauRuntime::parse_color(&tbl), Color::rgba(50, 60, 70, 80));

        let partial_tbl: LuaTable = lua.load("return { r = 255 }").eval()?;
        assert_eq!(LuauRuntime::parse_color(&partial_tbl), Color::rgba(255, 0, 0, 255));

        Ok(())
    }

    #[test]
    fn test_parse_style_spacing_and_radius() -> LuaResult<()> {
        let lua = Lua::new();

        // Padding & margin as single numbers
        let tbl_num: LuaTable = lua.load("return { padding = 12, margin = 8 }").eval()?;
        let style_num = LuauRuntime::parse_style(&tbl_num)?;
        assert_eq!(style_num.padding, [12.0, 12.0, 12.0, 12.0]);
        assert_eq!(style_num.margin, [8.0, 8.0, 8.0, 8.0]);

        // Padding & margin as tables with horizontal/vertical and x/y
        let tbl_hv: LuaTable = lua.load(r##"
            return {
                padding = { horizontal = 16, vertical = 8 },
                margin = { x = 6, y = 4 }
            }
        "##).eval()?;
        let style_hv = LuauRuntime::parse_style(&tbl_hv)?;
        assert_eq!(style_hv.padding, [8.0, 16.0, 8.0, 16.0]);
        assert_eq!(style_hv.margin, [4.0, 6.0, 4.0, 6.0]);

        // Padding & margin with explicit top, right, bottom, left
        let tbl_explicit: LuaTable = lua.load(r##"
            return {
                padding = { top = 1, right = 2, bottom = 3, left = 4 },
                margin = { top = 5, right = 6, bottom = 7, left = 8 }
            }
        "##).eval()?;
        let style_explicit = LuauRuntime::parse_style(&tbl_explicit)?;
        assert_eq!(style_explicit.padding, [1.0, 2.0, 3.0, 4.0]);
        assert_eq!(style_explicit.margin, [5.0, 6.0, 7.0, 8.0]);

        // Border radius as single number
        let tbl_r_num: LuaTable = lua.load("return { border_radius = 10 }").eval()?;
        let style_r_num = LuauRuntime::parse_style(&tbl_r_num)?;
        assert_eq!(style_r_num.border_radius, 10.0);
        assert_eq!(style_r_num.corner_radii, None);

        // Border radius per corner shortcuts ({ top = 0, bottom = 8 })
        let tbl_r_sides: LuaTable = lua.load("return { border_radius = { top = 0, bottom = 8 } }").eval()?;
        let style_r_sides = LuauRuntime::parse_style(&tbl_r_sides)?;
        assert_eq!(style_r_sides.border_radius, 8.0);
        assert_eq!(style_r_sides.corner_radii, Some([0.0, 0.0, 8.0, 8.0]));

        // Border radius per explicit corner names
        let tbl_r_corners: LuaTable = lua.load(r##"
            return {
                border_radius = {
                    top_left = 2,
                    top_right = 4,
                    bottom_right = 6,
                    bottom_left = 8,
                }
            }
        "##).eval()?;
        let style_r_corners = LuauRuntime::parse_style(&tbl_r_corners)?;
        assert_eq!(style_r_corners.border_radius, 8.0);
        assert_eq!(style_r_corners.corner_radii, Some([2.0, 4.0, 6.0, 8.0]));

        Ok(())
    }

    #[test]
    fn test_parse_style_flex_and_layout() -> LuaResult<()> {
        let lua = Lua::new();

        let tbl: LuaTable = lua.load(r##"
            return {
                width = "100%",
                height = 200,
                min_width = 50,
                max_width = 500,
                min_height = 0,
                flex_basis = "auto",
                flex_direction = "column",
                flex_wrap = "wrap",
                justify_content = "space-between",
                align_items = "stretch",
                flex_grow = 1.5,
                flex_shrink = 0.5,
                gap = 10.0,
            }
        "##).eval()?;
        let style = LuauRuntime::parse_style(&tbl)?;
        assert_eq!(style.width, Some(zenith_layout::percent(1.0)));
        assert_eq!(style.height, Some(zenith_layout::length(200.0)));
        assert_eq!(style.min_width, Some(zenith_layout::length(50.0)));
        assert_eq!(style.max_width, Some(zenith_layout::length(500.0)));
        assert_eq!(style.min_height, Some(zenith_layout::length(0.0)));
        assert_eq!(style.flex_basis, Some(zenith_layout::auto()));
        assert_eq!(style.flex_direction, FlexDirection::Column);
        assert_eq!(style.flex_wrap, FlexWrap::Wrap);
        assert_eq!(style.justify_content, Some(JustifyContent::SPACE_BETWEEN));
        assert_eq!(style.align_items, Some(AlignItems::STRETCH));
        assert_eq!(style.flex_grow, 1.5);
        assert_eq!(style.flex_shrink, 0.5);
        assert_eq!(style.gap, 10.0);

        // Direction and wrap aliases
        let tbl_aliases: LuaTable = lua.load(r##"
            return {
                direction = "row-reverse",
                wrap = "wrap-reverse",
                justify_content = "center",
                align_items = "baseline",
            }
        "##).eval()?;
        let style_aliases = LuauRuntime::parse_style(&tbl_aliases)?;
        assert_eq!(style_aliases.flex_direction, FlexDirection::RowReverse);
        assert_eq!(style_aliases.flex_wrap, FlexWrap::WrapReverse);
        assert_eq!(style_aliases.justify_content, Some(JustifyContent::CENTER));
        assert_eq!(style_aliases.align_items, Some(AlignItems::BASELINE));

        Ok(())
    }

    #[test]
    fn test_parse_style_visual_and_animations() -> LuaResult<()> {
        let lua = Lua::new();

        let tbl: LuaTable = lua.load(r##"
            return {
                background = "#1a1b26",
                border_color = "#334455",
                border_width = 2.0,
                opacity = 0.85,
                scale = 1.1,
                hover_background = "#2a2b36",
                hover_border_color = "#445566",
                truncate = true,
                wrap = true,
                scroll_id = "sidebar_scroll",
                drag_id = "card_99",
                overflow = "scroll",
                scroll_offset_y = 75.0,
                animate = true,
                id = "animated_card",
                transition = { key = "tab_overview", kind = "slide" },
                shadow = { color = "#00000080", blur = 10, offset_x = 0, offset_y = 4 },
                shader = "void main() {}",
                uniforms = { u_time = 1.0 },
            }
        "##).eval()?;
        let style = LuauRuntime::parse_style(&tbl)?;

        assert_eq!(style.background_color, Color::rgb(0x1a, 0x1b, 0x26));
        assert_eq!(style.border_color, Color::rgb(0x33, 0x44, 0x55));
        assert_eq!(style.border_width, 2.0);
        assert_eq!(style.opacity, Some(0.85));
        assert_eq!(style.scale, Some(1.1));
        assert_eq!(style.hover_background, Some(Color::rgb(0x2a, 0x2b, 0x36)));
        assert_eq!(style.hover_border_color, Some(Color::rgb(0x44, 0x55, 0x66)));
        assert!(style.truncate);
        assert!(style.wrap);
        assert_eq!(style.scroll_id.as_deref(), Some("sidebar_scroll"));
        assert_eq!(style.drag_id.as_deref(), Some("card_99"));
        assert_eq!(style.overflow, Overflow::Scroll);
        assert_eq!(style.scroll_offset_y, 75.0);
        assert_eq!(style.animate.as_deref(), Some("animated_card"));
        assert_eq!(
            style.transition,
            Some(("tab_overview".into(), TransitionKind::Slide))
        );
        let shadow = style.shadow.expect("shadow expected");
        assert_eq!(shadow.color, Color::rgba(0, 0, 0, 0x80));
        assert_eq!(shadow.blur, 10.0);
        assert_eq!(shadow.offset_x, 0.0);
        assert_eq!(shadow.offset_y, 4.0);

        let shader = style.custom_shader.expect("shader expected");
        assert_eq!(shader.fragment, "void main() {}");
        assert_eq!(shader.uniforms, vec![("u_time".to_string(), 1.0)]);

        // Animate without id evaluates to None
        let tbl_no_id: LuaTable = lua.load("return { animate = true }").eval()?;
        let style_no_id = LuauRuntime::parse_style(&tbl_no_id)?;
        assert_eq!(style_no_id.animate, None);

        // String transition with transition_key
        let tbl_str_trans: LuaTable = lua.load(r##"
            return {
                transition = "fade",
                transition_key = "step_2",
            }
        "##).eval()?;
        let style_str_trans = LuauRuntime::parse_style(&tbl_str_trans)?;
        assert_eq!(
            style_str_trans.transition,
            Some(("step_2".into(), TransitionKind::Fade))
        );

        // Opacity and scale through signal-like tables with .value
        let tbl_sig_props: LuaTable = lua.load(r##"
            return {
                opacity = { value = 0.5 },
                scale = { value = 1.25 },
            }
        "##).eval()?;
        let style_sig = LuauRuntime::parse_style(&tbl_sig_props)?;
        assert_eq!(style_sig.opacity, Some(0.5));
        assert_eq!(style_sig.scale, Some(1.25));

        // Background color
        let tbl_bg: LuaTable = lua.load("return { background = '#ff5500' }").eval()?;
        let style_bg = LuauRuntime::parse_style(&tbl_bg)?;
        assert_eq!(style_bg.background_color, Color::rgb(255, 85, 0));

        // Note: In parse_style, `tbl.get::<LuaValue>("background").or_else(|_| tbl.get::<LuaValue>("bg"))`
        // returns Ok(LuaValue::Nil) when "background" is omitted, so the "bg" alias fallback is never reached.
        let tbl_bg_alias: LuaTable = lua.load("return { bg = '#ff5500' }").eval()?;
        let style_bg_alias = LuauRuntime::parse_style(&tbl_bg_alias)?;
        assert_eq!(style_bg_alias.background_color, Color::transparent());

        Ok(())
    }

    #[test]
    fn test_parse_ui_node_box_nested() -> LuaResult<()> {
        let lua = Lua::new();

        let tbl: LuaTable = lua.load(r##"
            return {
                __type = "Box",
                tooltip = "Parent Tooltip",
                on_click = "cmd:parent_clicked",
                on_right_click = "cmd:menu",
                on_middle_click = "cmd:close",
                on_scroll_up = "cmd:up",
                on_scroll_down = "cmd:down",
                on_drop = "action:handle_drop",
                children = {
                    {
                        __type = "Text",
                        text = "Nested Item",
                        font_size = 13.0,
                    }
                }
            }
        "##).eval()?;

        let node = LuauRuntime::parse_ui_node(&lua, &tbl)?;
        match node {
            UiNode::Box {
                style,
                children,
                on_click,
                on_right_click,
                on_middle_click,
                on_scroll_up,
                on_scroll_down,
                tooltip,
            } => {
                assert_eq!(tooltip.as_deref(), Some("Parent Tooltip"));
                assert_eq!(on_click.as_deref(), Some("cmd:parent_clicked"));
                assert_eq!(on_right_click.as_deref(), Some("cmd:menu"));
                assert_eq!(on_middle_click.as_deref(), Some("cmd:close"));
                assert_eq!(on_scroll_up.as_deref(), Some("cmd:up"));
                assert_eq!(on_scroll_down.as_deref(), Some("cmd:down"));
                assert_eq!(style.on_drop.as_deref(), Some("action:handle_drop"));
                assert_eq!(children.len(), 1);
                match &children[0] {
                    UiNode::Text { text, font_size, .. } => {
                        assert_eq!(text.as_ref(), "Nested Item");
                        assert_eq!(*font_size, 13.0);
                    }
                    _ => panic!("Expected child UiNode::Text"),
                }
            }
            _ => panic!("Expected UiNode::Box"),
        }

        // Test function callback generating dynamic callback key (on_click and on_drop)
        let tbl_fn_cb: LuaTable = lua.load(r##"
            return {
                __type = "Box",
                on_click = function() return "clicked" end,
                on_drop = function(id) return id end,
            }
        "##).eval()?;
        let node_fn_cb = LuauRuntime::parse_ui_node(&lua, &tbl_fn_cb)?;
        match node_fn_cb {
            UiNode::Box { style, on_click, .. } => {
                let key = on_click.expect("Callback key should be generated");
                assert!(key.starts_with("click_"), "Generated key must start with click_");
                let drop_key = style.on_drop.expect("Drop callback key should be generated");
                assert!(drop_key.starts_with("drop_"), "Generated key must start with drop_");
            }
            _ => panic!("Expected UiNode::Box"),
        }

        Ok(())
    }

    #[test]
    fn test_parse_ui_node_text() -> LuaResult<()> {
        let lua = Lua::new();

        // Normal text node with font weights
        let tbl_bold: LuaTable = lua.load(r##"
            return {
                __type = "Text",
                text = "Bold Text",
                font_size = 18.0,
                color = "#ff0000",
                font_family = "Inter",
                font_weight = "bold",
            }
        "##).eval()?;
        let node_bold = LuauRuntime::parse_ui_node(&lua, &tbl_bold)?;
        match node_bold {
            UiNode::Text {
                text,
                font_size,
                color,
                font_family,
                font_weight,
                ..
            } => {
                assert_eq!(text.as_ref(), "Bold Text");
                assert_eq!(font_size, 18.0);
                assert_eq!(color, Color::rgb(255, 0, 0));
                assert_eq!(font_family.as_deref(), Some("Inter"));
                assert_eq!(font_weight, Some(700));
            }
            _ => panic!("Expected UiNode::Text"),
        }

        // Numeric text coercion (text = 123)
        let tbl_num_text: LuaTable = lua.load(r##"
            return {
                __type = "Text",
                text = 42,
            }
        "##).eval()?;
        let node_num = LuauRuntime::parse_ui_node(&lua, &tbl_num_text)?;
        match node_num {
            UiNode::Text { text, .. } => assert_eq!(text.as_ref(), "42"),
            _ => panic!("Expected UiNode::Text"),
        }

        // Function text evaluation
        let tbl_fn_text: LuaTable = lua.load(r##"
            return {
                __type = "Text",
                text = function() return "computed text" end,
            }
        "##).eval()?;
        let node_fn = LuauRuntime::parse_ui_node(&lua, &tbl_fn_text)?;
        match node_fn {
            UiNode::Text { text, .. } => assert_eq!(text.as_ref(), "computed text"),
            _ => panic!("Expected UiNode::Text"),
        }

        // Font weight name mappings
        for (name, expected) in [
            ("thin", 100),
            ("extralight", 200),
            ("light", 300),
            ("normal", 400),
            ("regular", 400),
            ("medium", 500),
            ("semibold", 600),
            ("bold", 700),
            ("extrabold", 800),
            ("black", 900),
        ] {
            let tbl_w: LuaTable = lua.load(format!(r#"return {{ __type = "Text", text = "T", font_weight = "{}" }}"#, name)).eval()?;
            match LuauRuntime::parse_ui_node(&lua, &tbl_w)? {
                UiNode::Text { font_weight, .. } => assert_eq!(font_weight, Some(expected)),
                _ => panic!("Expected UiNode::Text"),
            }
        }

        // Note: mlua automatically coerces numbers to strings on `tbl.get::<String>`,
        // so a numeric `font_weight = 600` is parsed as string `"600"` and matches `_ => None`.
        let tbl_num_w: LuaTable = lua.load("return { __type = 'Text', text = 'T', font_weight = 600 }").eval()?;
        match LuauRuntime::parse_ui_node(&lua, &tbl_num_w)? {
            UiNode::Text { font_weight, .. } => assert_eq!(font_weight, None),
            _ => panic!("Expected UiNode::Text"),
        }

        Ok(())
    }

    #[test]
    fn test_parse_ui_node_text_input() -> LuaResult<()> {
        let lua = Lua::new();

        let tbl: LuaTable = lua.load(r##"
            return {
                __type = "TextInput",
                id = "search_box",
                text = "secret123",
                secret = true,
                placeholder = "Enter password...",
                font_size = 14.0,
                color = "#ffffff",
                placeholder_color = "#aaaaaa",
                accent_color = "#7c4dff",
                active = true,
                on_change = "cmd:on_change",
                on_submit = "cmd:on_submit",
            }
        "##).eval()?;

        let node = LuauRuntime::parse_ui_node(&lua, &tbl)?;
        match node {
            UiNode::TextInput {
                id,
                text,
                placeholder,
                font_size,
                color,
                placeholder_color,
                active,
                accent_color,
                secret,
                on_change,
                on_submit,
                ..
            } => {
                assert_eq!(id.as_deref(), Some("search_box"));
                assert!(secret);
                // Secret text must be masked with bullet characters
                assert_eq!(text, "•••••••••");
                assert_eq!(placeholder, "Enter password...");
                assert_eq!(font_size, 14.0);
                assert_eq!(color, Color::rgb(255, 255, 255));
                assert_eq!(placeholder_color, Color::rgb(0xaa, 0xaa, 0xaa));
                assert_eq!(accent_color, Some(Color::rgb(124, 77, 255)));
                assert!(active);
                assert_eq!(on_change.as_deref(), Some("cmd:on_change"));
                assert_eq!(on_submit.as_deref(), Some("cmd:on_submit"));
            }
            _ => panic!("Expected UiNode::TextInput"),
        }

        Ok(())
    }

    #[test]
    fn test_parse_ui_node_widgets() -> LuaResult<()> {
        let lua = Lua::new();

        // Slider
        let tbl_slider: LuaTable = lua.load(r##"
            return {
                __type = "Slider",
                id = "volume_slider",
                min = 0,
                max = 100,
                value = 50,
                track_height = 4,
                thumb_radius = 8,
                track_color = "#222222",
                active_track_color = "#7c4dff",
                thumb_color = "#ffffff",
                on_change = "cmd:set_vol",
            }
        "##).eval()?;
        match LuauRuntime::parse_ui_node(&lua, &tbl_slider)? {
            UiNode::Slider {
                id,
                min,
                max,
                value,
                track_height,
                thumb_radius,
                track_color,
                active_track_color,
                thumb_color,
                on_change,
                ..
            } => {
                assert_eq!(id.as_deref(), Some("volume_slider"));
                assert_eq!(min, 0.0);
                assert_eq!(max, 100.0);
                assert_eq!(value, 50.0);
                assert_eq!(track_height, 4.0);
                assert_eq!(thumb_radius, 8.0);
                assert_eq!(track_color, Color::rgb(0x22, 0x22, 0x22));
                assert_eq!(active_track_color, Color::rgb(124, 77, 255));
                assert_eq!(thumb_color, Color::rgb(255, 255, 255));
                assert_eq!(on_change.as_deref(), Some("cmd:set_vol"));
            }
            _ => panic!("Expected UiNode::Slider"),
        }

        // Switch
        let tbl_switch: LuaTable = lua.load(r##"
            return {
                __type = "Switch",
                id = "dark_mode_switch",
                checked = true,
                active_color = "#7c4dff",
                inactive_color = "#444444",
                thumb_color = "#ffffff",
                on_toggle = "cmd:toggle_dark",
            }
        "##).eval()?;
        match LuauRuntime::parse_ui_node(&lua, &tbl_switch)? {
            UiNode::Switch {
                id,
                checked,
                active_color,
                inactive_color,
                thumb_color,
                on_toggle,
                ..
            } => {
                assert_eq!(id.as_deref(), Some("dark_mode_switch"));
                assert!(checked);
                assert_eq!(active_color, Color::rgb(124, 77, 255));
                assert_eq!(inactive_color, Color::rgb(0x44, 0x44, 0x44));
                assert_eq!(thumb_color, Color::rgb(255, 255, 255));
                assert_eq!(on_toggle.as_deref(), Some("cmd:toggle_dark"));
            }
            _ => panic!("Expected UiNode::Switch"),
        }

        // Image
        let tbl_image: LuaTable = lua.load(r##"
            return {
                __type = "Image",
                src = "/usr/share/icons/app.png",
            }
        "##).eval()?;
        match LuauRuntime::parse_ui_node(&lua, &tbl_image)? {
            UiNode::Image { src, .. } => assert_eq!(src.as_ref(), "/usr/share/icons/app.png"),
            _ => panic!("Expected UiNode::Image"),
        }

        // Shader
        let tbl_shader: LuaTable = lua.load(r##"
            return {
                __type = "Shader",
                fragment = "void main() { gl_FragColor = vec4(1.0); }",
                uniforms = { u_ratio = 1.6 },
            }
        "##).eval()?;
        match LuauRuntime::parse_ui_node(&lua, &tbl_shader)? {
            UiNode::Shader { fragment, uniforms, .. } => {
                assert_eq!(fragment, "void main() { gl_FragColor = vec4(1.0); }");
                assert_eq!(uniforms, vec![("u_ratio".to_string(), 1.6)]);
            }
            _ => panic!("Expected UiNode::Shader"),
        }

        // Window
        let tbl_window: LuaTable = lua.load(r##"
            return {
                __type = "Window",
                anchor = "top",
                children = {
                    { __type = "Text", text = "Bar content" }
                }
            }
        "##).eval()?;
        match LuauRuntime::parse_ui_node(&lua, &tbl_window)? {
            UiNode::Window { meta, children, .. } => {
                assert!(meta.anchor_top);
                assert_eq!(children.len(), 1);
            }
            _ => panic!("Expected UiNode::Window"),
        }

        Ok(())
    }

    #[test]
    fn test_parse_ui_node_unknown_type_fallback() -> LuaResult<()> {
        let lua = Lua::new();

        // Documented behavior: When __type is unrecognized or missing,
        // the parser falls back to UiNode::Box with its style and children intact.
        let tbl_unknown: LuaTable = lua.load(r##"
            return {
                __type = "CustomExperimentalComponent",
                tooltip = "Custom Tooltip",
                children = {
                    { __type = "Text", text = "Inner" }
                }
            }
        "##).eval()?;

        let node = LuauRuntime::parse_ui_node(&lua, &tbl_unknown)?;
        match node {
            UiNode::Box { tooltip, children, .. } => {
                assert_eq!(tooltip.as_deref(), Some("Custom Tooltip"));
                assert_eq!(children.len(), 1);
            }
            _ => panic!("Expected unknown type to fall back to UiNode::Box"),
        }

        // Missing __type defaults to "Box"
        let tbl_no_type: LuaTable = lua.load(r##"
            return {
                tooltip = "No Type Tooltip",
            }
        "##).eval()?;
        let node_no_type = LuauRuntime::parse_ui_node(&lua, &tbl_no_type)?;
        match node_no_type {
            UiNode::Box { tooltip, .. } => assert_eq!(tooltip.as_deref(), Some("No Type Tooltip")),
            _ => panic!("Expected missing __type to default to UiNode::Box"),
        }

        Ok(())
    }

    #[test]
    fn test_parse_style_gradient() -> LuaResult<()> {
        let lua = Lua::new();
        let tbl: LuaTable = lua.load(r##"return { gradient = { from = "#cba6f7", to = "#f5c2e7", angle = 135 } }"##).eval()?;
        let style = LuauRuntime::parse_style(&tbl)?;
        let g = style.gradient.expect("gradiente");
        assert_eq!(g.from, Color::rgb(0xcb, 0xa6, 0xf7));
        assert_eq!(g.to, Color::rgb(0xf5, 0xc2, 0xe7));
        assert_eq!(g.angle, 135.0);
        // Ângulo padrão 90° (cima→baixo); faltando uma cor, sem gradiente
        let d: LuaTable = lua.load(r##"return { gradient = { from = "#000000", to = "#ffffff" } }"##).eval()?;
        assert_eq!(LuauRuntime::parse_style(&d)?.gradient.map(|g| g.angle), Some(90.0));
        let bad: LuaTable = lua.load(r##"return { gradient = { from = "#000000" } }"##).eval()?;
        assert!(LuauRuntime::parse_style(&bad)?.gradient.is_none());
        Ok(())
    }

    #[test]
    fn test_parse_window_meta_defaults_and_explicit() -> LuaResult<()> {
        let lua = Lua::new();

        // Defaults when all fields are omitted
        let empty_tbl: LuaTable = lua.load("return {}").eval()?;
        let default_meta = LuauRuntime::parse_window_meta(&empty_tbl);
        assert!(!default_meta.anchor_top);
        assert!(!default_meta.anchor_bottom);
        assert!(!default_meta.anchor_left);
        assert!(!default_meta.anchor_right);
        assert_eq!(default_meta.margin_top, 0);
        assert_eq!(default_meta.margin_right, 0);
        assert_eq!(default_meta.margin_bottom, 0);
        assert_eq!(default_meta.margin_left, 0);
        assert_eq!(default_meta.width, None);
        assert_eq!(default_meta.height, None);
        assert_eq!(default_meta.layer, None);
        assert_eq!(default_meta.exclusive_zone, None);
        assert_eq!(default_meta.keyboard_mode, None);
        assert_eq!(default_meta.focus, None);
        assert_eq!(default_meta.auto_close_ms, None);
        assert_eq!(default_meta.ui_scale, None);

        // Explicit fields
        let explicit_tbl: LuaTable = lua.load(r##"
            return {
                width = 800,
                height = 600,
                layer = "overlay",
                exclusive_zone = 32,
                keyboard = "exclusive",
                focus = "search_input",
                auto_close_ms = 3500,
                ui_scale = 1.25,
            }
        "##).eval()?;
        let meta = LuauRuntime::parse_window_meta(&explicit_tbl);
        assert_eq!(meta.width, Some(800));
        assert_eq!(meta.height, Some(600));
        assert_eq!(meta.layer.as_deref(), Some("overlay"));
        assert_eq!(meta.exclusive_zone, Some(32));
        assert_eq!(meta.keyboard_mode.as_deref(), Some("exclusive"));
        assert_eq!(meta.focus.as_deref(), Some("search_input"));
        assert_eq!(meta.auto_close_ms, Some(3500));
        assert_eq!(meta.ui_scale, Some(1.25));

        // ui_scale clamping: clamped to 0.5 .. 2.0
        let clamp_high_tbl: LuaTable = lua.load("return { ui_scale = 3.5 }").eval()?;
        assert_eq!(LuauRuntime::parse_window_meta(&clamp_high_tbl).ui_scale, Some(2.0));

        let clamp_low_tbl: LuaTable = lua.load("return { ui_scale = 0.1 }").eval()?;
        assert_eq!(LuauRuntime::parse_window_meta(&clamp_low_tbl).ui_scale, Some(0.5));

        Ok(())
    }

    #[test]
    fn test_parse_window_meta_anchors_and_margins() -> LuaResult<()> {
        let lua = Lua::new();

        // String anchor: single side
        let meta_top = LuauRuntime::parse_window_meta(&lua.load("return { anchor = 'top' }").eval()?);
        assert!(meta_top.anchor_top);
        assert!(!meta_top.anchor_bottom);
        assert!(!meta_top.anchor_left);
        assert!(!meta_top.anchor_right);

        // String anchor: multiple sides
        let meta_top_left = LuauRuntime::parse_window_meta(&lua.load("return { anchor = 'top,left' }").eval()?);
        assert!(meta_top_left.anchor_top);
        assert!(!meta_top_left.anchor_bottom);
        assert!(meta_top_left.anchor_left);
        assert!(!meta_top_left.anchor_right);

        // String anchor: "all" / "fill"
        let meta_all = LuauRuntime::parse_window_meta(&lua.load("return { anchor = 'all' }").eval()?);
        assert!(meta_all.anchor_top && meta_all.anchor_bottom && meta_all.anchor_left && meta_all.anchor_right);

        let meta_fill = LuauRuntime::parse_window_meta(&lua.load("return { anchor = 'fill' }").eval()?);
        assert!(meta_fill.anchor_top && meta_fill.anchor_bottom && meta_fill.anchor_left && meta_fill.anchor_right);

        // Table anchor
        let meta_tbl_anchor = LuauRuntime::parse_window_meta(&lua.load(r##"
            return {
                anchor = { top = true, right = true, bottom = false, left = false }
            }
        "##).eval()?);
        assert!(meta_tbl_anchor.anchor_top);
        assert!(meta_tbl_anchor.anchor_right);
        assert!(!meta_tbl_anchor.anchor_bottom);
        assert!(!meta_tbl_anchor.anchor_left);

        // Margins as single integer
        let meta_margin_int = LuauRuntime::parse_window_meta(&lua.load("return { margins = 16 }").eval()?);
        assert_eq!(meta_margin_int.margin_top, 16);
        assert_eq!(meta_margin_int.margin_right, 16);
        assert_eq!(meta_margin_int.margin_bottom, 16);
        assert_eq!(meta_margin_int.margin_left, 16);

        // Margins as table
        let meta_margin_tbl = LuauRuntime::parse_window_meta(&lua.load(r##"
            return {
                margins = { top = 5, right = 10, bottom = 15, left = 20 }
            }
        "##).eval()?);
        assert_eq!(meta_margin_tbl.margin_top, 5);
        assert_eq!(meta_margin_tbl.margin_right, 10);
        assert_eq!(meta_margin_tbl.margin_bottom, 15);
        assert_eq!(meta_margin_tbl.margin_left, 20);

        Ok(())
    }
}

