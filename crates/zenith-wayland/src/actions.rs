//! Execução das strings de ação do engine (popup:, media:, cmd:, launch:, dispatch:...).

use super::*;

impl WaylandApp {
    /// Execute an action string (e.g. popup:toggle:audio, dispatch:workspace:1, cmd:...)
    pub fn execute_action(&mut self, action: &str) {
        info!("Executing click action: {}", action);
        if let Some(id) = action.strip_prefix("popup:toggle:") {
            self.toggle_popup(id);
        } else if action == "popup:close" || action == "close" || action == "action:close" {
            self.close_popup();
        } else if action == "lock" || action == "system:lock" {
            self.lock_session();
        } else if action == "lock:unlock" {
            if !self.runtime.is_locked_out() && self.pam_auth_rx.is_none() {
                let pwd = self.runtime.take_lock_password();
                self.start_pam_auth(&pwd);
            }
        } else if action == "bar:toggle_autohide" {
            let next = !self.bar_autohide;
            let _ = self.runtime.storage.set("bar.autoHide", serde_json::Value::Bool(next));
            self.bar_autohide = next;
            let _ = self.update_bar_visibility();
            let _ = self.request_redraw();
        } else if action == "dock:toggle_autohide" {
            let next = !self.dock_autohide;
            let _ = self.runtime.storage.set("dock.autoHide", serde_json::Value::Bool(next));
            self.dock_autohide = next;
            let _ = self.update_dock_visibility();
            let _ = self.request_redraw();
        } else if action == "bar:toggle_compact" {
            let cur = self.runtime.storage.get("bar.styling_scope.compact_mode").and_then(|v| v.as_bool()).unwrap_or(false);
            let _ = self.runtime.storage.set("bar.styling_scope.compact_mode", serde_json::Value::Bool(!cur));
            let _ = self.update_bar_visibility();
            let _ = self.request_redraw();
        } else if let Some(id) = action.strip_prefix("popup:open:") {
            let _ = self.open_popup(id);
        } else if action == "search:clear" {
            self.runtime.set_search_query("");
            self.runtime.set_selected_index(1);
            self.runtime.set_input_text("launcher_search_input", "");
            if let Some(ref p) = self.popup {
                let id = p.id.clone();
                let _ = self.reload_popup(&id);
                let _ = self.draw_popup();
            }
        } else if action == "settings:sync" {
            let _ = self.runtime.storage.sync_to_config();
            self.reload_active_trees();
        } else if action == "reload" {
            self.reload_active_trees();
        } else if action == "settings:reset_defaults" {
            let _ = self.runtime.storage.clear();
            let _ = self.runtime.storage.sync_to_config();
            let _ = self.runtime.storage.reload_from_config();
            self.reload_active_trees();
        } else if let Some(reason) = action.strip_prefix("idle:inhibit:") {
            let _ = self.inhibit_idle(reason);
        } else if action == "idle:inhibit" {
            let _ = self.inhibit_idle("manual");
        } else if let Some(reason) = action.strip_prefix("idle:uninhibit:") {
            let _ = self.uninhibit_idle(reason);
        } else if action == "idle:uninhibit" {
            let _ = self.uninhibit_idle("manual");
        } else if let Some(reason) = action.strip_prefix("idle:toggle_inhibit:") {
            if self.idle_manager.active_inhibitors.contains(reason) {
                let _ = self.uninhibit_idle(reason);
            } else {
                let _ = self.inhibit_idle(reason);
            }
        } else {
            // Dismiss popup on outside actions, except audio tweaks, media controls, dock, settings, and notification actions
            if self.popup.is_some()
                && self.popup.as_ref().map(|p| !p.id.eq_ignore_ascii_case("lock") && !p.id.eq_ignore_ascii_case("lockscreen") && p.id != "dock" && !p.id.eq_ignore_ascii_case("settings") && !p.id.eq_ignore_ascii_case("screenframe") && !p.id.eq_ignore_ascii_case("frame")).unwrap_or(true)
                && !action.starts_with("cmd:wpctl")
                && !action.starts_with("media:")
                && !action.starts_with("notification:")
                && !action.starts_with("clipboard:delete:")
                && !action.starts_with("audio:")
                && !action.starts_with("settings:")
                && !action.starts_with("storage:")
                && !action.starts_with("idle:")
                && !action.starts_with("window:toggle_minimize:")
                && !action.starts_with("expose:")
                && !action.starts_with("bluetooth:")
                && !action.starts_with("wifi:")
                && !action.starts_with("power:profile:")
                && !action.starts_with("brightness:")
                && !action.starts_with("dispatch:closewindow:")
            {
                self.close_popup();
            }
            if let Err(e) = self.runtime.trigger_click(action) {
                error!("Error executing on_click action: {}", e);
            }
            // Ações pedidas pelo callback via `Zenith.action` (ex.: abrir o DockMenu a partir do Dock)
            for requested in self.runtime.take_requested_actions() {
                self.execute_action(&requested);
            }
            if self.runtime.check_close_requested() {
                self.close_popup();
            }
            self.sync_autohide_settings();
            let _ = self.reload_bar();
            let _ = self.update_bar_visibility();
            let _ = self.update_dock_visibility();
            if let Some(ref p) = self.popup {
                let id = p.id.clone();
                let _ = self.reload_popup(&id);
                let _ = self.draw_popup();
            }
            if self.dock.is_some() {
                let _ = self.reload_dock();
            }
            self.runtime.mark_tree_dirty("bar");
            let _ = self.draw();
            let _ = self.request_redraw();
        }
    }
}
