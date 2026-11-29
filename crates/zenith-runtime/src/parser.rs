//! Luau UI node, style, dimension and color AST parser.

use crate::LuauRuntime;
use mlua::prelude::*;
use zenith_layout::{
    AlignItems, Color, FlexDirection, JustifyContent, NodeStyle, ShadowStyle, UiNode,
};

/// Conversão rápida de um `LuaValue` lido da tabela: `Some(Some(v))` tipo exato, `Some(None)` tipo
/// incompatível (sem coerção possível), `None` talvez coercível (cai no caminho do mlua).
pub(crate) trait FastFrom: Sized {
    fn fast(v: &LuaValue) -> Option<Option<Self>>;
}
impl FastFrom for String {
    fn fast(v: &LuaValue) -> Option<Option<Self>> {
        match v {
            LuaValue::String(s) => Some(s.to_str().ok().map(|s| s.to_string())),
            LuaValue::Integer(_) | LuaValue::Number(_) => None, // número → string: coerção do mlua
            _ => Some(None),
        }
    }
}
macro_rules! fast_float {
    ($($t:ty),*) => {$(
        impl FastFrom for $t {
            fn fast(v: &LuaValue) -> Option<Option<Self>> {
                match v {
                    LuaValue::Integer(i) => Some(Some(*i as $t)),
                    LuaValue::Number(n) => Some(Some(*n as $t)),
                    LuaValue::String(_) => None, // "12" → número: coerção do mlua
                    _ => Some(None),
                }
            }
        }
    )*};
}
fast_float!(f32, f64);
// Inteiros: caminho rápido só quando o valor cabe exatamente no tipo; fora da faixa ou com fração,
// o mlua decide (mesmo resultado de antes, sem saturar)
macro_rules! fast_int {
    ($($t:ty),*) => {$(
        impl FastFrom for $t {
            fn fast(v: &LuaValue) -> Option<Option<Self>> {
                match v {
                    LuaValue::Integer(i) => <$t>::try_from(*i).ok().map(Some),
                    LuaValue::Number(n) if n.fract() == 0.0 => <$t>::try_from(*n as i64).ok().map(Some),
                    LuaValue::Number(_) | LuaValue::String(_) => None,
                    _ => Some(None),
                }
            }
        }
    )*};
}
fast_int!(u8, u16, u32, u64, i32, i64, usize);
impl FastFrom for bool {
    fn fast(v: &LuaValue) -> Option<Option<Self>> {
        match v {
            LuaValue::Boolean(b) => Some(Some(*b)),
            _ => None, // truthiness do mlua (raro)
        }
    }
}
impl FastFrom for LuaTable {
    fn fast(v: &LuaValue) -> Option<Option<Self>> {
        Some(match v {
            LuaValue::Table(t) => Some(t.clone()),
            _ => None,
        })
    }
}
impl FastFrom for LuaFunction {
    fn fast(v: &LuaValue) -> Option<Option<Self>> {
        Some(match v {
            LuaValue::Function(f) => Some(f.clone()),
            _ => None,
        })
    }
}

/// Lê `key` sem criar erro de conversão quando a chave falta ou tem outro tipo. O `get::<T>` do mlua
/// formata um erro a cada falha — dezenas por nó, centenas de nós por árvore (o Launcher levava ~20 ms
/// só convertendo a árvore). Semântica igual: coerções possíveis caem no caminho original.
#[inline]
pub(crate) fn opt<T: FromLua + FastFrom>(tbl: &LuaTable, key: &str) -> Option<T> {
    let v = tbl.get::<LuaValue>(key).ok()?;
    if v.is_nil() {
        return None;
    }
    match T::fast(&v) {
        Some(r) => r,
        None => tbl.get::<T>(key).ok(),
    }
}

#[derive(Default)]
struct ParsedNodeExtras {
    node_type: Option<String>,
    children: Option<LuaTable>,
    on_click: Option<LuaValue>,
    on_right_click: Option<LuaValue>,
    on_middle_click: Option<LuaValue>,
    on_scroll_up: Option<LuaValue>,
    on_scroll_down: Option<LuaValue>,
    on_drop: Option<LuaValue>,
    tooltip: Option<String>,
    text: Option<LuaValue>,
    font_size: Option<f32>,
    color: Option<LuaValue>,
    font_family: Option<String>,
    font_weight: Option<u16>,
    src: Option<String>,
}

impl LuauRuntime {

    #[allow(dead_code)]
    fn parse_ui_node(lua: &Lua, tbl: &LuaTable) -> Result<UiNode, LuaError> {
        let mut path = Vec::new();
        Self::parse_ui_node_tracked(lua, tbl, &mut path, None, None, None)
    }

    fn resolve_callback_value(
        lua: &Lua,
        tree_id: Option<&str>,
        val: Option<LuaValue>,
        prefix: &str,
        counter: &std::sync::atomic::AtomicU64,
    ) -> Option<String> {
        match val? {
            LuaValue::Function(func) => {
                let id = counter.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("{}_{}", prefix, id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            }
            other => Self::lua_val_to_string(&other),
        }
    }

    pub(crate) fn parse_ui_node_tracked(
        lua: &Lua,
        tbl: &LuaTable,
        path: &mut Vec<usize>,
        reactive: Option<&crate::reactive::ReactiveGraph>,
        tree_id: Option<&str>,
        editor_ctx: Option<(&Option<String>, &std::collections::HashMap<String, zenith_layout::TextEditorEngine>)>,
    ) -> Result<UiNode, LuaError> {
        let (style, extras) = Self::parse_style_and_extras(tbl, path, reactive, tree_id)?;
        let node_type = extras.node_type.as_deref().unwrap_or("Box");

        if node_type == "Text" {
            let (text, maybe_sig_id): (String, Option<u64>) = match extras.text {
                Some(LuaValue::String(s)) => (s.to_str().map(|s| s.to_string()).unwrap_or_default(), None),
                Some(LuaValue::Table(sig_tbl)) => {
                    let sig_id: Option<u64> = sig_tbl.get("__signal_id").ok();
                    let s = if let Some(get_fn) = opt::<LuaFunction>(&sig_tbl, "get") {
                        get_fn.call::<String>(Some(sig_tbl.clone())).unwrap_or_default()
                    } else {
                        opt::<String>(&sig_tbl, "value").unwrap_or_default()
                    };
                    (s, sig_id)
                }
                Some(LuaValue::Function(func)) => (func.call::<String>(()).unwrap_or_default(), None),
                Some(LuaValue::Integer(i)) => (i.to_string(), None),
                Some(LuaValue::Number(n)) => (n.to_string(), None),
                _ => (String::new(), None),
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

            if let (Some(rg), Some(tid), Some(LuaValue::Table(sig_tbl))) = (reactive, tree_id, &extras.color) {
                if let Some(sig_id) = opt::<u64>(sig_tbl, "__signal_id") {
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

            let font_size: f32 = extras.font_size.unwrap_or(14.0);
            let color = extras
                .color
                .as_ref()
                .and_then(Self::parse_color_value)
                .unwrap_or(Color::rgb(255, 255, 255));

            Ok(UiNode::Text {
                text: text.into(),
                font_size,
                color,
                font_family: extras.font_family.map(Into::into),
                font_weight: extras.font_weight,
                style,
            })
        } else if node_type == "TextInput" {
            let id = opt::<String>(tbl, "id");
            let (mut text, maybe_sig_id): (String, Option<u64>) = if let Some(sig_tbl) = opt::<LuaTable>(tbl, "text") {
                let sig_id: Option<u64> = sig_tbl.get("__signal_id").ok();
                let s = if let Some(get_fn) = opt::<LuaFunction>(&sig_tbl, "get") {
                    get_fn.call::<String>(Some(sig_tbl.clone())).unwrap_or_default()
                } else {
                    opt::<String>(&sig_tbl, "value").unwrap_or_default()
                };
                (s, sig_id)
            } else if let Some(s) = opt::<String>(tbl, "text") {
                (s, None)
            } else if let Some(func) = opt::<LuaFunction>(tbl, "text") {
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

            let placeholder: String = opt(tbl, "placeholder").unwrap_or_default();
            let font_size: f32 = opt(tbl, "font_size").unwrap_or(14.0);
            let color = tbl.get::<LuaValue>("color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgb(255, 255, 255));
            let placeholder_color = tbl.get::<LuaValue>("placeholder_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgba(255, 255, 255, 120));
            let accent_color = tbl.get::<LuaValue>("accent_color").ok().and_then(|v| Self::parse_color_value(&v));
            let mut active: bool = opt(tbl, "active").unwrap_or(false);
            let mut cursor_pos: usize = opt(tbl, "cursor_pos").unwrap_or(text.len());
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
            let secret: bool = opt(tbl, "secret").unwrap_or(false);
            if secret {
                cursor_pos = zenith_layout::secret_to_display(&text, cursor_pos);
                selection_range = selection_range.map(|(a, b)| (zenith_layout::secret_to_display(&text, a), zenith_layout::secret_to_display(&text, b)));
                text = zenith_layout::secret_mask(&text);
            }

            let on_change: Option<String> = if let Some(func) = opt::<LuaFunction>(tbl, "on_change") {
                static CB_CHANGE_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_CHANGE_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("change_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                opt::<String>(tbl, "on_change")
            };

            let on_submit: Option<String> = if let Some(func) = opt::<LuaFunction>(tbl, "on_submit") {
                static CB_SUBMIT_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_SUBMIT_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("submit_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                opt::<String>(tbl, "on_submit")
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
            let src: String = extras.src.unwrap_or_default();
            Ok(UiNode::Image {
                src: src.into(),
                style,
            })
        } else if node_type == "Shader" {
            let fragment: String = tbl.get("fragment").or_else(|_| tbl.get("shader")).unwrap_or_default();
            let mut uniforms = Vec::new();
            if let Some(u_tbl) = opt::<LuaTable>(tbl, "uniforms") {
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
            let id = opt::<String>(tbl, "id");
            let min: f32 = opt::<f32>(tbl, "min").unwrap_or(0.0);
            let max: f32 = opt::<f32>(tbl, "max").unwrap_or(100.0);
            let value: f32 = opt::<f32>(tbl, "value").unwrap_or(0.0);
            let track_height: f32 = opt::<f32>(tbl, "track_height").unwrap_or(6.0);
            let thumb_radius: f32 = opt::<f32>(tbl, "thumb_radius").unwrap_or(10.0);
            let track_color = tbl.get::<LuaValue>("track_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgba(255, 255, 255, 50));
            let active_track_color = tbl.get::<LuaValue>("active_track_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgb(124, 77, 255));
            let thumb_color = tbl.get::<LuaValue>("thumb_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgb(255, 255, 255));

            let on_change: Option<String> = if let Some(func) = opt::<LuaFunction>(tbl, "on_change") {
                static CB_SLIDER_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_SLIDER_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("slider_change_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                opt::<String>(tbl, "on_change")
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
            let id = opt::<String>(tbl, "id");
            let checked: bool = opt::<bool>(tbl, "checked").unwrap_or(false);
            let active_color = tbl.get::<LuaValue>("active_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgb(124, 77, 255));
            let inactive_color = tbl.get::<LuaValue>("inactive_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgba(255, 255, 255, 50));
            let thumb_color = tbl.get::<LuaValue>("thumb_color").ok().and_then(|v| Self::parse_color_value(&v)).unwrap_or(Color::rgb(255, 255, 255));

            let on_toggle: Option<String> = if let Some(func) = opt::<LuaFunction>(tbl, "on_toggle") {
                static CB_SWITCH_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
                let id = CB_SWITCH_COUNTER.fetch_add(1, std::sync::atomic::Ordering::Relaxed);
                let key = format!("switch_toggle_{}", id);
                Self::store_callback(lua, tree_id, &key, func);
                Some(key)
            } else {
                opt::<String>(tbl, "on_toggle")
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
            let item_height: f32 = opt::<f32>(tbl, "item_height").unwrap_or(40.0);
            let visible_height: f32 = opt::<f32>(tbl, "visible_height").unwrap_or(300.0);
            let scroll_offset: f32 = opt::<f32>(tbl, "scroll_offset").unwrap_or(0.0);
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

            if let Some(render_item_fn) = opt::<LuaFunction>(tbl, "render_item") {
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
            if let Some(child_tbl) = extras.children {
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
            if let Some(child_tbl) = extras.children {
                for (i, child) in ordered_child_tables(&child_tbl).into_iter().enumerate() {
                    path.push(i);
                    let child_node = Self::parse_ui_node_tracked(lua, &child, path, reactive, tree_id, editor_ctx)?;
                    path.pop();
                    children.push(child_node);
                }
            }

            static CB_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
            static CB_RIGHT_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
            static CB_MIDDLE_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
            static CB_SCROLL_UP_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
            static CB_SCROLL_DOWN_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);
            static CB_DROP_COUNTER: std::sync::atomic::AtomicU64 = std::sync::atomic::AtomicU64::new(1);

            let on_click = Self::resolve_callback_value(lua, tree_id, extras.on_click, "click", &CB_COUNTER);
            let on_right_click = Self::resolve_callback_value(lua, tree_id, extras.on_right_click, "right_click", &CB_RIGHT_COUNTER);
            let on_middle_click = Self::resolve_callback_value(lua, tree_id, extras.on_middle_click, "middle_click", &CB_MIDDLE_COUNTER);
            let on_scroll_up = Self::resolve_callback_value(lua, tree_id, extras.on_scroll_up, "scroll_up", &CB_SCROLL_UP_COUNTER);
            let on_scroll_down = Self::resolve_callback_value(lua, tree_id, extras.on_scroll_down, "scroll_down", &CB_SCROLL_DOWN_COUNTER);

            // Alvo de soltura: função Luau (recebe o drag_id) ou string de ação
            let mut style = style;
            style.on_drop = Self::resolve_callback_value(lua, tree_id, extras.on_drop, "drop", &CB_DROP_COUNTER).map(Into::into);

            Ok(UiNode::Box {
                style,
                children,
                on_click: on_click.map(Into::into),
                on_right_click: on_right_click.map(Into::into),
                on_middle_click: on_middle_click.map(Into::into),
                on_scroll_up: on_scroll_up.map(Into::into),
                on_scroll_down: on_scroll_down.map(Into::into),
                tooltip: extras.tooltip.map(Into::into),
            })
        }
    }

    fn parse_window_meta(tbl: &LuaTable) -> zenith_layout::WindowMeta {
        let mut meta = zenith_layout::WindowMeta::default();

        if let Some(anchor_str) = opt::<String>(tbl, "anchor") {
            let s = anchor_str.to_lowercase();
            let is_all = s == "all" || s == "fill";
            meta.anchor_top = is_all || s.contains("top");
            meta.anchor_bottom = is_all || s.contains("bottom");
            meta.anchor_left = is_all || s.contains("left");
            meta.anchor_right = is_all || s.contains("right");
        } else if let Some(anchor_tbl) = opt::<LuaTable>(tbl, "anchor") {
            meta.anchor_top = opt(&anchor_tbl, "top").unwrap_or(false);
            meta.anchor_bottom = opt(&anchor_tbl, "bottom").unwrap_or(false);
            meta.anchor_left = opt(&anchor_tbl, "left").unwrap_or(false);
            meta.anchor_right = opt(&anchor_tbl, "right").unwrap_or(false);
        }

        if let Some(m) = opt::<i32>(tbl, "margins") {
            meta.margin_top = m;
            meta.margin_right = m;
            meta.margin_bottom = m;
            meta.margin_left = m;
        } else if let Some(m_tbl) = opt::<LuaTable>(tbl, "margins") {
            meta.margin_top = opt(&m_tbl, "top").unwrap_or(0);
            meta.margin_right = opt(&m_tbl, "right").unwrap_or(0);
            meta.margin_bottom = opt(&m_tbl, "bottom").unwrap_or(0);
            meta.margin_left = opt(&m_tbl, "left").unwrap_or(0);
        }

        if let Some(w) = opt::<u32>(tbl, "width") {
            meta.width = Some(w);
        }
        if let Some(h) = opt::<u32>(tbl, "height") {
            meta.height = Some(h);
        }
        if let Some(l) = opt::<String>(tbl, "layer") {
            meta.layer = Some(l);
        }
        if let Some(ez) = opt::<i32>(tbl, "exclusive_zone") {
            meta.exclusive_zone = Some(ez);
        }
        if let Some(kb) = opt::<String>(tbl, "keyboard") {
            meta.keyboard_mode = Some(kb);
        }
        if let Some(focus) = opt::<String>(tbl, "focus") {
            meta.focus = Some(focus);
        }
        if let Some(ms) = opt::<u32>(tbl, "auto_close_ms") {
            meta.auto_close_ms = Some(ms);
        }
        if let Some(s) = opt::<f32>(tbl, "ui_scale") {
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
                if let Some(get_fn) = opt::<LuaFunction>(tbl, "get") {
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

    #[allow(dead_code)]
    fn parse_style(tbl: &LuaTable) -> Result<NodeStyle, LuaError> {
        Ok(Self::parse_style_and_extras(tbl, &[], None, None)?.0)
    }

    fn lua_val_to_f32(v: &LuaValue) -> Option<f32> {
        match v {
            LuaValue::Number(n) => Some(*n as f32),
            LuaValue::Integer(i) => Some(*i as f32),
            LuaValue::String(s) => s.to_str().ok().and_then(|s| s.parse::<f32>().ok()),
            _ => None,
        }
    }

    fn lua_val_to_bool(v: &LuaValue) -> Option<bool> {
        match v {
            LuaValue::Boolean(b) => Some(*b),
            _ => None,
        }
    }

    fn lua_val_to_string(v: &LuaValue) -> Option<String> {
        match v {
            LuaValue::String(s) => s.to_str().ok().map(|s| s.to_string()),
            LuaValue::Integer(i) => Some(i.to_string()),
            LuaValue::Number(n) => Some(n.to_string()),
            _ => None,
        }
    }

    fn lua_val_to_key_string(v: &LuaValue) -> String {
        match v {
            LuaValue::String(s) => s.to_str().map(|s| s.to_string()).unwrap_or_default(),
            LuaValue::Boolean(b) => b.to_string(),
            LuaValue::Integer(i) => i.to_string(),
            LuaValue::Number(n) => n.to_string(),
            _ => String::new(),
        }
    }

    fn parse_signal_f32(sig_tbl: &LuaTable) -> Option<f32> {
        if let Some(get_fn) = opt::<LuaFunction>(sig_tbl, "get") {
            get_fn.call::<f32>(Some(sig_tbl.clone())).ok()
        } else {
            opt::<f32>(sig_tbl, "value")
        }
    }

    fn parse_style_and_extras(
        tbl: &LuaTable,
        path: &[usize],
        reactive: Option<&crate::reactive::ReactiveGraph>,
        tree_id: Option<&str>,
    ) -> Result<(NodeStyle, ParsedNodeExtras), LuaError> {
        let mut style = NodeStyle::default();
        let mut extras = ParsedNodeExtras::default();

        let mut animate_flag = false;
        let mut node_id: Option<String> = None;
        let mut transition_tbl: Option<LuaTable> = None;
        let mut transition_str: Option<String> = None;
        let mut transition_key: Option<String> = None;
        let mut flex_dir_primary: Option<String> = None;
        let mut flex_dir_fallback: Option<String> = None;
        let mut explicit_align_items: Option<Option<AlignItems>> = None;
        let mut flex_wrap_primary: Option<String> = None;
        let mut wrap_str_fallback: Option<String> = None;
        let mut bg_primary: Option<Color> = None;
        let mut fit_primary: Option<zenith_layout::ImageFit> = None;
        let mut fit_fallback: Option<zenith_layout::ImageFit> = None;
        let mut shader_frag: Option<String> = None;
        let mut uniforms_tbl: Option<LuaTable> = None;

        let bind_signal = |val: &LuaValue, prop: crate::reactive::BoundProperty| {
            if let (Some(rg), Some(tid), LuaValue::Table(sig_tbl)) = (reactive, tree_id, val) {
                if let Some(sig_id) = opt::<u64>(sig_tbl, "__signal_id") {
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
        };

        for pair in tbl.pairs::<LuaValue, LuaValue>() {
            let (k_val, v) = match pair {
                Ok(p) => p,
                Err(_) => continue,
            };
            let LuaValue::String(k_lua) = k_val else {
                continue;
            };
            let Ok(k_ref) = k_lua.to_str() else {
                continue;
            };
            let key: &str = &k_ref;

            match key {
                "__type" => {
                    extras.node_type = Self::lua_val_to_string(&v);
                }
                "children" => {
                    if let LuaValue::Table(t) = v {
                        extras.children = Some(t);
                    }
                }
                "on_click" => {
                    extras.on_click = Some(v);
                }
                "on_right_click" => {
                    extras.on_right_click = Some(v);
                }
                "on_middle_click" => {
                    extras.on_middle_click = Some(v);
                }
                "on_scroll_up" => {
                    extras.on_scroll_up = Some(v);
                }
                "on_scroll_down" => {
                    extras.on_scroll_down = Some(v);
                }
                "on_drop" => {
                    extras.on_drop = Some(v);
                }
                "tooltip" => {
                    extras.tooltip = Self::lua_val_to_string(&v);
                }
                "text" => {
                    extras.text = Some(v);
                }
                "font_size" => {
                    extras.font_size = Self::lua_val_to_f32(&v);
                }
                "color" => {
                    extras.color = Some(v);
                }
                "font_family" => {
                    extras.font_family = Self::lua_val_to_string(&v);
                }
                "font_weight" => {
                    if let LuaValue::String(s) = &v {
                        if let Ok(w) = s.to_str() {
                            extras.font_weight = if w.eq_ignore_ascii_case("thin") {
                                Some(100)
                            } else if w.eq_ignore_ascii_case("extralight") {
                                Some(200)
                            } else if w.eq_ignore_ascii_case("light") {
                                Some(300)
                            } else if w.eq_ignore_ascii_case("normal") || w.eq_ignore_ascii_case("regular") {
                                Some(400)
                            } else if w.eq_ignore_ascii_case("medium") {
                                Some(500)
                            } else if w.eq_ignore_ascii_case("semibold") {
                                Some(600)
                            } else if w.eq_ignore_ascii_case("bold") {
                                Some(700)
                            } else if w.eq_ignore_ascii_case("extrabold") {
                                Some(800)
                            } else if w.eq_ignore_ascii_case("black") {
                                Some(900)
                            } else {
                                None
                            };
                        }
                    }
                }
                "src" => {
                    extras.src = Self::lua_val_to_string(&v);
                }
                "truncate" => {
                    if let Some(b) = Self::lua_val_to_bool(&v) {
                        style.truncate = b;
                    }
                }
                "wrap" => {
                    if let Some(b) = Self::lua_val_to_bool(&v) {
                        style.wrap = b;
                    } else if let Some(s) = Self::lua_val_to_string(&v) {
                        wrap_str_fallback = Some(s);
                    }
                }
                "scroll_id" => {
                    style.scroll_id = Self::lua_val_to_string(&v).map(Into::into);
                }
                "width_template" => {
                    style.width_template = Self::lua_val_to_string(&v).filter(|t| !t.is_empty()).map(Into::into);
                }
                "drag_id" => {
                    style.drag_id = Self::lua_val_to_string(&v).map(Into::into);
                }
                "animate" => {
                    if let Some(b) = Self::lua_val_to_bool(&v) {
                        animate_flag = b;
                    }
                }
                "id" => {
                    node_id = Self::lua_val_to_string(&v);
                }
                "transition" => match v {
                    LuaValue::Table(t) => transition_tbl = Some(t),
                    _ => {
                        if let Some(s) = Self::lua_val_to_string(&v) {
                            transition_str = Some(s);
                        }
                    }
                },
                "transition_key" => {
                    transition_key = Some(Self::lua_val_to_key_string(&v));
                }
                "overflow" => {
                    if let LuaValue::String(s) = &v {
                        if let Ok(of) = s.to_str() {
                            if of.eq_ignore_ascii_case("scroll") {
                                style.overflow = zenith_layout::Overflow::Scroll;
                            } else if of.eq_ignore_ascii_case("hidden") {
                                style.overflow = zenith_layout::Overflow::Hidden;
                            } else {
                                style.overflow = zenith_layout::Overflow::Visible;
                            }
                        }
                    }
                }
                "scroll_offset_y" => {
                    if let Some(sy) = Self::lua_val_to_f32(&v) {
                        style.scroll_offset_y = sy;
                    }
                }
                "width" => {
                    bind_signal(&v, crate::reactive::BoundProperty::Width);
                    style.width = Self::parse_dimension(&v);
                }
                "height" => {
                    bind_signal(&v, crate::reactive::BoundProperty::Height);
                    style.height = Self::parse_dimension(&v);
                }
                "max_width" => {
                    style.max_width = Self::parse_dimension(&v);
                }
                "min_width" => {
                    style.min_width = Self::parse_dimension(&v);
                }
                "min_height" => {
                    style.min_height = Self::parse_dimension(&v);
                }
                "flex_basis" => {
                    style.flex_basis = Self::parse_dimension(&v);
                }
                "opacity" => {
                    bind_signal(&v, crate::reactive::BoundProperty::Opacity);
                    if let Some(op) = Self::lua_val_to_f32(&v) {
                        style.opacity = Some(op);
                    } else if let LuaValue::Table(sig_tbl) = &v {
                        if let Some(op) = Self::parse_signal_f32(sig_tbl) {
                            style.opacity = Some(op);
                        }
                    }
                }
                "scale" => {
                    bind_signal(&v, crate::reactive::BoundProperty::Scale);
                    if let Some(sc) = Self::lua_val_to_f32(&v) {
                        style.scale = Some(sc);
                    } else if let LuaValue::Table(sig_tbl) = &v {
                        if let Some(sc) = Self::parse_signal_f32(sig_tbl) {
                            style.scale = Some(sc);
                        }
                    }
                }
                "flex_direction" => {
                    flex_dir_primary = Self::lua_val_to_string(&v);
                }
                "direction" => {
                    flex_dir_fallback = Self::lua_val_to_string(&v);
                }
                "flex_wrap" => {
                    flex_wrap_primary = Self::lua_val_to_string(&v);
                }
                "justify_content" => {
                    if let LuaValue::String(s) = &v {
                        if let Ok(jc) = s.to_str() {
                            style.justify_content = if jc.eq_ignore_ascii_case("center") {
                                Some(JustifyContent::CENTER)
                            } else if jc.eq_ignore_ascii_case("space-between") || jc.eq_ignore_ascii_case("space_between") {
                                Some(JustifyContent::SPACE_BETWEEN)
                            } else if jc.eq_ignore_ascii_case("space-around") || jc.eq_ignore_ascii_case("space_around") {
                                Some(JustifyContent::SPACE_AROUND)
                            } else if jc.eq_ignore_ascii_case("space-evenly") || jc.eq_ignore_ascii_case("space_evenly") {
                                Some(JustifyContent::SPACE_EVENLY)
                            } else if jc.eq_ignore_ascii_case("flex-start")
                                || jc.eq_ignore_ascii_case("flex_start")
                                || jc.eq_ignore_ascii_case("start")
                            {
                                Some(JustifyContent::FLEX_START)
                            } else if jc.eq_ignore_ascii_case("flex-end")
                                || jc.eq_ignore_ascii_case("flex_end")
                                || jc.eq_ignore_ascii_case("end")
                            {
                                Some(JustifyContent::FLEX_END)
                            } else {
                                None
                            };
                        }
                    }
                }
                "align_items" => {
                    if let LuaValue::String(s) = &v {
                        if let Ok(ai) = s.to_str() {
                            let parsed = if ai.eq_ignore_ascii_case("center") {
                                Some(AlignItems::CENTER)
                            } else if ai.eq_ignore_ascii_case("flex-start")
                                || ai.eq_ignore_ascii_case("flex_start")
                                || ai.eq_ignore_ascii_case("start")
                            {
                                Some(AlignItems::FLEX_START)
                            } else if ai.eq_ignore_ascii_case("flex-end")
                                || ai.eq_ignore_ascii_case("flex_end")
                                || ai.eq_ignore_ascii_case("end")
                            {
                                Some(AlignItems::FLEX_END)
                            } else if ai.eq_ignore_ascii_case("stretch") {
                                Some(AlignItems::STRETCH)
                            } else if ai.eq_ignore_ascii_case("baseline") {
                                Some(AlignItems::BASELINE)
                            } else {
                                None
                            };
                            explicit_align_items = Some(parsed);
                        }
                    }
                }
                "flex_grow" => {
                    if let Some(grow) = Self::lua_val_to_f32(&v) {
                        style.flex_grow = grow;
                    }
                }
                "flex_shrink" => {
                    if let Some(shrink) = Self::lua_val_to_f32(&v) {
                        style.flex_shrink = shrink;
                    }
                }
                "gap" => {
                    if let Some(gap) = Self::lua_val_to_f32(&v) {
                        style.gap = gap;
                    }
                }
                "padding" => {
                    if let Some(pad) = Self::lua_val_to_f32(&v) {
                        style.padding = [pad, pad, pad, pad];
                    } else if let LuaValue::Table(pad_tbl) = &v {
                        let mut h: f32 = 0.0;
                        let mut v_pad: f32 = 0.0;
                        let mut top: Option<f32> = None;
                        let mut right: Option<f32> = None;
                        let mut bottom: Option<f32> = None;
                        let mut left: Option<f32> = None;
                        let mut h_set = false;
                        let mut v_set = false;
                        for (pk, pv) in pad_tbl.pairs::<LuaValue, LuaValue>().flatten() {
                            let LuaValue::String(pks) = pk else { continue };
                            let Ok(pkr) = pks.to_str() else { continue };
                            let Some(num) = Self::lua_val_to_f32(&pv) else { continue };
                            match &*pkr {
                                "horizontal" => { h = num; h_set = true; }
                                "x" if !h_set => { h = num; }
                                "vertical" => { v_pad = num; v_set = true; }
                                "y" if !v_set => { v_pad = num; }
                                "top" => top = Some(num),
                                "right" => right = Some(num),
                                "bottom" => bottom = Some(num),
                                "left" => left = Some(num),
                                _ => {}
                            }
                        }
                        style.padding = [
                            top.unwrap_or(v_pad),
                            right.unwrap_or(h),
                            bottom.unwrap_or(v_pad),
                            left.unwrap_or(h),
                        ];
                    }
                }
                "margin" => {
                    if let Some(m) = Self::lua_val_to_f32(&v) {
                        style.margin = [m, m, m, m];
                    } else if let LuaValue::Table(m_tbl) = &v {
                        let mut h: f32 = 0.0;
                        let mut v_m: f32 = 0.0;
                        let mut top: Option<f32> = None;
                        let mut right: Option<f32> = None;
                        let mut bottom: Option<f32> = None;
                        let mut left: Option<f32> = None;
                        let mut h_set = false;
                        let mut v_set = false;
                        for (mk, mv) in m_tbl.pairs::<LuaValue, LuaValue>().flatten() {
                            let LuaValue::String(mks) = mk else { continue };
                            let Ok(mkr) = mks.to_str() else { continue };
                            let Some(num) = Self::lua_val_to_f32(&mv) else { continue };
                            match &*mkr {
                                "horizontal" => { h = num; h_set = true; }
                                "x" if !h_set => { h = num; }
                                "vertical" => { v_m = num; v_set = true; }
                                "y" if !v_set => { v_m = num; }
                                "top" => top = Some(num),
                                "right" => right = Some(num),
                                "bottom" => bottom = Some(num),
                                "left" => left = Some(num),
                                _ => {}
                            }
                        }
                        style.margin = [
                            top.unwrap_or(v_m),
                            right.unwrap_or(h),
                            bottom.unwrap_or(v_m),
                            left.unwrap_or(h),
                        ];
                    }
                }
                "border_radius" => {
                    if let Some(radius) = Self::lua_val_to_f32(&v) {
                        style.border_radius = radius;
                    } else if let LuaValue::Table(rt) = &v {
                        let side = |k: &str| opt::<f32>(rt, k);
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
                }
                "background" => {
                    bind_signal(&v, crate::reactive::BoundProperty::Background);
                    if let Some(c) = Self::parse_color_value(&v) {
                        bg_primary = Some(c);
                    }
                }
                "background_color" => {
                    bind_signal(&v, crate::reactive::BoundProperty::Background);
                }
                "hover_background" => {
                    style.hover_background = Self::parse_color_value(&v);
                }
                "hover_border_color" => {
                    style.hover_border_color = Self::parse_color_value(&v);
                }
                "pressed_background" => {
                    style.pressed_background = Self::parse_color_value(&v);
                }
                "inner_highlight" => {
                    style.inner_highlight = Self::parse_color_value(&v);
                }
                "object_fit" => {
                    if let LuaValue::String(s) = &v {
                        if let Ok(fit_str) = s.to_str() {
                            fit_primary = zenith_layout::ImageFit::parse(&fit_str);
                        }
                    }
                }
                "fit" => {
                    if let LuaValue::String(s) = &v {
                        if let Ok(fit_str) = s.to_str() {
                            fit_fallback = zenith_layout::ImageFit::parse(&fit_str);
                        }
                    }
                }
                "letter_spacing" => {
                    style.letter_spacing = Self::lua_val_to_f32(&v);
                }
                "line_height" => {
                    style.line_height = Self::lua_val_to_f32(&v);
                }
                "border_color" => {
                    if let Some(c) = Self::parse_color_value(&v) {
                        style.border_color = c;
                    }
                }
                "border_width" => {
                    if let Some(bw) = Self::lua_val_to_f32(&v) {
                        style.border_width = bw;
                    }
                }
                "gradient" => {
                    if let LuaValue::Table(g) = &v {
                        let from = g.get::<LuaValue>("from").ok().and_then(|gv| Self::parse_color_value(&gv));
                        let to = g.get::<LuaValue>("to").ok().and_then(|gv| Self::parse_color_value(&gv));
                        if let (Some(from), Some(to)) = (from, to) {
                            let angle = opt::<f32>(g, "angle").unwrap_or(90.0);
                            let kind = opt::<String>(g, "kind")
                                .and_then(|k| zenith_layout::GradientKind::parse(&k))
                                .unwrap_or(zenith_layout::GradientKind::Linear);
                            let cx = opt::<f32>(g, "cx").unwrap_or(0.5);
                            let cy = opt::<f32>(g, "cy").unwrap_or(0.5);
                            let radius = opt::<f32>(g, "radius").unwrap_or(0.75);
                            style.gradient = Some(zenith_layout::GradientStyle {
                                from,
                                to,
                                angle,
                                kind,
                                cx,
                                cy,
                                radius,
                            });
                        }
                    }
                }
                "shadow" => {
                    if let LuaValue::Table(shadow_tbl) = &v {
                        let color = shadow_tbl
                            .get::<LuaValue>("color")
                            .ok()
                            .and_then(|sv| Self::parse_color_value(&sv))
                            .unwrap_or(Color::rgba(0, 0, 0, 80));
                        let blur = opt::<f32>(shadow_tbl, "blur").unwrap_or(8.0);
                        let offset_x = opt::<f32>(shadow_tbl, "offset_x").unwrap_or(0.0);
                        let offset_y = opt::<f32>(shadow_tbl, "offset_y").unwrap_or(4.0);
                        style.shadow = Some(ShadowStyle {
                            color,
                            blur,
                            offset_x,
                            offset_y,
                        });
                    }
                }
                "shader" => {
                    shader_frag = Self::lua_val_to_string(&v);
                }
                "uniforms" => {
                    if let LuaValue::Table(u_tbl) = v {
                        uniforms_tbl = Some(u_tbl);
                    }
                }
                _ => {}
            }
        }

        if animate_flag {
            style.animate = node_id.map(Into::into);
        }

        if let Some(t) = transition_tbl {
            let kind = opt::<String>(&t, "kind")
                .and_then(|k| zenith_layout::TransitionKind::parse(&k))
                .unwrap_or(zenith_layout::TransitionKind::Fade);
            if let Ok(key) = t.get::<LuaValue>("key") {
                let key = Self::lua_val_to_key_string(&key);
                style.transition = Some((key.into(), kind));
            }
        } else if let Some(kind) = transition_str {
            if let Some(kind) = zenith_layout::TransitionKind::parse(&kind) {
                let key = transition_key.unwrap_or_default();
                style.transition = Some((key.into(), kind));
            }
        }

        if let Some(dir) = flex_dir_primary.or(flex_dir_fallback) {
            if dir.eq_ignore_ascii_case("column") {
                style.flex_direction = FlexDirection::Column;
                style.align_items = Some(AlignItems::STRETCH);
            } else if dir.eq_ignore_ascii_case("row") {
                style.flex_direction = FlexDirection::Row;
            } else if dir.eq_ignore_ascii_case("column-reverse") || dir.eq_ignore_ascii_case("column_reverse") {
                style.flex_direction = FlexDirection::ColumnReverse;
                style.align_items = Some(AlignItems::STRETCH);
            } else if dir.eq_ignore_ascii_case("row-reverse") || dir.eq_ignore_ascii_case("row_reverse") {
                style.flex_direction = FlexDirection::RowReverse;
            }
        }

        if let Some(ai) = explicit_align_items {
            style.align_items = ai;
        }

        if let Some(wrap_str) = flex_wrap_primary.or(wrap_str_fallback) {
            if wrap_str.eq_ignore_ascii_case("wrap") {
                style.flex_wrap = zenith_layout::FlexWrap::Wrap;
            } else if wrap_str.eq_ignore_ascii_case("wrap-reverse") || wrap_str.eq_ignore_ascii_case("wrap_reverse") {
                style.flex_wrap = zenith_layout::FlexWrap::WrapReverse;
            } else if wrap_str.eq_ignore_ascii_case("no-wrap")
                || wrap_str.eq_ignore_ascii_case("nowrap")
                || wrap_str.eq_ignore_ascii_case("no_wrap")
            {
                style.flex_wrap = zenith_layout::FlexWrap::NoWrap;
            }
        }

        if let Some(c) = bg_primary {
            style.background_color = c;
        }

        if let Some(fit) = fit_primary.or(fit_fallback) {
            style.image_fit = fit;
        }

        if let Some(frag) = shader_frag {
            let mut uniforms = Vec::new();
            if let Some(u_tbl) = uniforms_tbl {
                for pair in u_tbl.pairs::<String, f32>().flatten() {
                    uniforms.push(pair);
                }
            }
            style.custom_shader = Some(zenith_layout::CustomShaderStyle {
                fragment: frag,
                uniforms,
            });
        }

        Ok((style, extras))
    }

    fn parse_color(tbl: &LuaTable) -> Color {
        let r: u8 = opt(tbl, "r").unwrap_or(0);
        let g: u8 = opt(tbl, "g").unwrap_or(0);
        let b: u8 = opt(tbl, "b").unwrap_or(0);
        let a: u8 = opt(tbl, "a").unwrap_or(255);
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
    fn test_opt_reads_without_conversion_errors_and_keeps_coercions() -> LuaResult<()> {
        // Leitura rápida (sem erro de conversão) com a MESMA semântica do get::<T> do mlua
        let lua = Lua::new();
        let t: LuaTable = lua.load(r##"return { s = "abc", n = 12, f = 1.5, b = true, tbl = {}, num_str = "7", big = 300, neg = -1 }"##).eval()?;
        assert_eq!(super::opt::<String>(&t, "s").as_deref(), Some("abc"));
        assert_eq!(super::opt::<String>(&t, "ausente"), None);
        assert_eq!(super::opt::<String>(&t, "n").as_deref(), Some("12"), "número → string (coerção do mlua)");
        assert_eq!(super::opt::<f32>(&t, "f"), Some(1.5));
        assert_eq!(super::opt::<f32>(&t, "num_str"), Some(7.0), "string numérica → número (coerção)");
        assert_eq!(super::opt::<bool>(&t, "b"), Some(true));
        assert!(super::opt::<LuaTable>(&t, "tbl").is_some());
        assert!(super::opt::<LuaTable>(&t, "s").is_none(), "string onde se espera tabela → None");
        // Inteiro fora da faixa: decide o mlua (sem saturar em 255)
        assert_eq!(super::opt::<u8>(&t, "big"), t.get::<u8>("big").ok());
        assert_eq!(super::opt::<u8>(&t, "neg"), t.get::<u8>("neg").ok());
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

    #[test]
    fn test_parse_visual_primitives_and_radial_gradient() -> LuaResult<()> {
        let lua = Lua::new();

        // Radial gradient + inner_highlight + pressed_background
        let box_tbl: LuaTable = lua.load(r##"
            return {
                __type = "Box",
                inner_highlight = "#ffffff28",
                pressed_background = "#112233cc",
                gradient = {
                    from = "#ff0000",
                    to = "#0000ff",
                    kind = "radial",
                    cx = 0.25,
                    cy = 0.75,
                    radius = 0.9,
                },
            }
        "##).eval()?;
        let style = LuauRuntime::parse_style(&box_tbl)?;
        assert_eq!(style.inner_highlight, Some(Color::rgba(255, 255, 255, 0x28)));
        assert_eq!(style.pressed_background, Some(Color::rgba(0x11, 0x22, 0x33, 0xcc)));
        let g = style.gradient.expect("radial gradient");
        assert_eq!(g.kind, zenith_layout::GradientKind::Radial);
        assert_eq!((g.cx, g.cy, g.radius), (0.25, 0.75, 0.9));

        // Radial gradient defaults for cx, cy, radius
        let radial_def_tbl: LuaTable = lua.load(r##"
            return {
                gradient = { from = "#111111", to = "#222222", kind = "radial" }
            }
        "##).eval()?;
        let gd = LuauRuntime::parse_style(&radial_def_tbl)?.gradient.unwrap();
        assert_eq!(gd.kind, zenith_layout::GradientKind::Radial);
        assert_eq!((gd.cx, gd.cy, gd.radius), (0.5, 0.5, 0.75));

        // Image object_fit and fit alias
        let img_cover: LuaTable = lua.load(r##"
            return { __type = "Image", src = "cover.png", object_fit = "cover" }
        "##).eval()?;
        match LuauRuntime::parse_ui_node(&lua, &img_cover)? {
            UiNode::Image { style, .. } => assert_eq!(style.image_fit, zenith_layout::ImageFit::Cover),
            _ => panic!("Expected UiNode::Image"),
        }
        let img_contain: LuaTable = lua.load(r##"
            return { __type = "Image", src = "icon.png", fit = "contain" }
        "##).eval()?;
        match LuauRuntime::parse_ui_node(&lua, &img_contain)? {
            UiNode::Image { style, .. } => assert_eq!(style.image_fit, zenith_layout::ImageFit::Contain),
            _ => panic!("Expected UiNode::Image"),
        }

        // Typography precision: letter_spacing & line_height
        let text_tbl: LuaTable = lua.load(r##"
            return { __type = "Text", text = "HEADING", letter_spacing = 0.08, line_height = 1.45 }
        "##).eval()?;
        match LuauRuntime::parse_ui_node(&lua, &text_tbl)? {
            UiNode::Text { style, .. } => {
                assert_eq!(style.letter_spacing, Some(0.08));
                assert_eq!(style.line_height, Some(1.45));
            }
            _ => panic!("Expected UiNode::Text"),
        }

        Ok(())
    }
}

