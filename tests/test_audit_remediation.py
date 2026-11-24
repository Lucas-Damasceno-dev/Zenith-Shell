#!/usr/bin/env python3
"""
Anti-regression suite for full repository audit remediations:
1. Tick reactivity in bar/widgets.luau (`tick:pomodoro`, `tick:20s`, `tick:30s`) + periodic poll in zenith-cli.
2. Pomodoro volatile keys isolated from undo history (`core/store.luau`) and persistent overrides (`storage.rs`).
3. `Zenith.action(...)` drained in `WaylandApp::poll_async_tasks` (async/timer completion path).
4. Zero scattered `unsafe { libc::getuid() }` outside `zenith-core`; zero `Command::new("which")` in `brightness.rs`;
   internal `NotificationService::notify` in `network.rs` instead of external `notify-send`.
5. Native Rust catalog services (`ScanWallpapers`, `RecentFiles`, `RecentProjects`, `TrashCount`,
   `DominantColor`, `HyprKeybinds`) wired in `zenith-services`, `zenith-runtime`, `zenith.d.luau` and Luau consumers.
6. Modularization of `crates/zenith-runtime/src/lib.rs` via `services_bindings.rs` (< 1800 lines) and GLES gradient support.
"""

import pathlib
import re
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent


class TestAuditRemediation(unittest.TestCase):
    def test_periodic_widget_signatures_and_pomodoro_isolation(self):
        widgets = (ROOT / "config/zenith/bar/widgets.luau").read_text(encoding="utf-8")
        for token in ('"tick:pomodoro"', '"tick:20s"', '"tick:30s"'):
            self.assertIn(token, widgets)

        store_luau = (ROOT / "config/zenith/core/store.luau").read_text(encoding="utf-8")
        self.assertIn("POMODORO_RUNTIME_KEYS", store_luau)

        storage_rs = (ROOT / "crates/zenith-runtime/src/storage.rs").read_text(encoding="utf-8")
        self.assertIn('"services.pomodoro.running"', storage_rs)
        self.assertIn('"services.pomodoro.target_end_at"', storage_rs)

        pomo_luau = (ROOT / "config/zenith/core/pomodoro.luau").read_text(encoding="utf-8")
        # Must not persist remaining on every tick before reaching 0
        self.assertNotIn('if new_rem ~= remaining then', pomo_luau)

    def test_async_action_drain_and_periodic_tick(self):
        wl_lib = (ROOT / "crates/zenith-wayland/src/lib.rs").read_text(encoding="utf-8")
        m = re.search(r"pub fn poll_async_tasks\(.*?\n    \}", wl_lib, re.DOTALL)
        self.assertIsNotNone(m)
        self.assertIn("take_requested_actions()", m.group(0))

        cli_main = (ROOT / "crates/zenith-cli/src/main.rs").read_text(encoding="utf-8")
        self.assertIn("periodic_poll", cli_main)

    def test_zero_scattered_getuid_which_and_network_notify_send(self):
        for rs in (ROOT / "crates").rglob("*.rs"):
            if rs.parts[1] == "zenith-core" or "test" in rs.name:
                continue
            prod = rs.read_text(encoding="utf-8").split("#[cfg(test)]")[0]
            self.assertNotIn("libc::getuid()", prod, f"Scattered libc::getuid() found in {rs}")

        bri = (ROOT / "crates/zenith-services/src/brightness.rs").read_text(encoding="utf-8")
        self.assertNotIn('Command::new("which")', bri)
        self.assertIn('command_in_path("hyprsunset")', bri)

        net = (ROOT / "crates/zenith-services/src/network.rs").read_text(encoding="utf-8").split("#[cfg(test)]")[0]
        self.assertNotIn('Command::new("notify-send")', net)
        self.assertIn("NotificationService::notify(", net)

    def test_native_catalog_services_and_luau_fast_paths(self):
        self.assertTrue((ROOT / "crates/zenith-services/src/fs_catalog.rs").is_file())
        native_rs = (ROOT / "crates/zenith-runtime/src/native_actions.rs").read_text(encoding="utf-8")
        defs = (ROOT / "config/zenith/zenith.d.luau").read_text(encoding="utf-8")
        for svc in ("ScanWallpapers", "RecentFiles", "RecentProjects", "TrashCount", "DominantColor", "HyprKeybinds"):
            self.assertIn(f'"{svc}"', native_rs)
            self.assertIn(f"{svc}:", defs)

        for rel, expected in [
            ("config/zenith/overlays/Wallpaper.luau", "ScanWallpapers"),
            ("config/zenith/settings/pages/wallpaper.luau", "ScanWallpapers"),
            ("config/zenith/launcher/recent.luau", "RecentFiles"),
            ("config/zenith/launcher/recent.luau", "RecentProjects"),
            ("config/zenith/overlays/Dock.luau", "TrashCount"),
            ("config/zenith/overlays/Media.luau", "DominantColor"),
            ("config/zenith/overlays/CheatSheet.luau", "HyprKeybinds"),
        ]:
            txt = (ROOT / rel).read_text(encoding="utf-8")
            self.assertIn(expected, txt, f"{rel} must use native service {expected}")

    def test_runtime_modularization_and_gles_gradients(self):
        rt_lib = (ROOT / "crates/zenith-runtime/src/lib.rs").read_text(encoding="utf-8").splitlines()
        self.assertLess(len(rt_lib), 1850, "zenith-runtime/src/lib.rs should stay modularized below 1850 lines")
        self.assertTrue((ROOT / "crates/zenith-runtime/src/services_bindings.rs").is_file())

        prims = (ROOT / "crates/zenith-render/src/primitives.rs").read_text(encoding="utf-8")
        self.assertIn("pub fn with_gradient(", prims)
        gles = (ROOT / "crates/zenith-render/src/gles.rs").read_text(encoding="utf-8")
        self.assertIn("resolve_default_font", gles)


if __name__ == "__main__":
    unittest.main()
