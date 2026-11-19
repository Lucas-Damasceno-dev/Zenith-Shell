#!/usr/bin/env python3
"""Regression tests for Daily Driver G1-G5 upgrades and Hyprland standalone scripts."""

import os
import subprocess
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH_DIR = ROOT / "config" / "zenith"
HYPR_DIR = ROOT / "config" / "hypr"


class TestDailyDriverG1G5(unittest.TestCase):
    def test_wallpaper_resolves_home_hypr_script_first(self):
        wp = (ZENITH_DIR / "overlays" / "Wallpaper.luau").read_text(encoding="utf-8")
        self.assertIn("/.config/hypr/scripts/random-wallpaper.sh", wp)
        idx_hypr = wp.index("/.config/hypr/scripts/random-wallpaper.sh")
        # Candidato NixOS derivado do usuário da sessão (sem nome fixo)
        idx_nixos = wp.index('"/etc/nixos/home/" .. tostring(')
        self.assertNotIn("/etc/nixos/home/lucas", wp)
        self.assertLess(
            idx_hypr,
            idx_nixos,
            "Wallpaper.luau resolve_script_path must check ~/.config/hypr/scripts/random-wallpaper.sh before /etc/nixos fallback",
        )
        self.assertIn("floating-yazi", wp)

    def test_tui_foot_yazi_stack_and_no_hardcoded_kitty_or_dolphin_exec(self):
        dock = (ZENITH_DIR / "overlays" / "Dock.luau").read_text(encoding="utf-8")
        launcher = (ZENITH_DIR / "overlays" / "Launcher.luau").read_text(encoding="utf-8")
        dock_menu = (ZENITH_DIR / "overlays" / "DockMenu.luau").read_text(encoding="utf-8")
        hypr_conf = (HYPR_DIR / "hyprland.conf").read_text(encoding="utf-8")

        self.assertIn("foot --app-id floating-yazi -e yazi", dock)
        self.assertIn("foot --app-id floating-yazi -e yazi", launcher)
        self.assertIn("floating-yazi", dock_menu)
        self.assertIn("$fileManager = foot --app-id floating-yazi -e yazi", hypr_conf)
        self.assertNotIn('exec = "nautilus"', dock)
        self.assertNotIn('exec = "nautilus"', launcher)

        for luau_file in ZENITH_DIR.rglob("*.luau"):
            if luau_file.name == "zenith.d.luau":
                continue
            src = luau_file.read_text(encoding="utf-8")
            for forbidden in ("cmd:kitty", "launch:kitty", "cmd:dolphin", "launch:dolphin", '"kitty"', '"dolphin"'):
                # Allow icon map keys like `kitty = "..."` or `dolphin = "..."`, forbid execution commands
                if forbidden in ('"kitty"', '"dolphin"'):
                    continue
                self.assertNotIn(forbidden, src, f"{forbidden} found in {luau_file}")

    def test_hypr_addendum_scripts_executable_and_self_test(self):
        import tempfile
        scripts = [
            HYPR_DIR / "scripts" / "imv_action.sh",
            HYPR_DIR / "scripts" / "scratchpad_agy.sh",
            HYPR_DIR / "scripts" / "scratchpad_opencode.sh",
        ]
        with tempfile.TemporaryDirectory() as stub_dir:
            for bin_name in ("hyprctl", "foot", "jq", "wl-copy", "notify-send", "file"):
                stub = Path(stub_dir) / bin_name
                stub.write_text("#!/usr/bin/env bash\nexit 0\n", encoding="utf-8")
                stub.chmod(0o755)
            env = os.environ.copy()
            env["PATH"] = f"{stub_dir}:{env.get('PATH', '')}"
            for s in scripts:
                self.assertTrue(s.is_file(), f"Missing {s}")
                self.assertTrue(os.access(s, os.X_OK), f"{s} must be executable (+x)")
                res = subprocess.run([str(s), "--self-test"], env=env, capture_output=True, text=True, check=False)
                self.assertEqual(res.returncode, 0, f"{s.name} --self-test failed: {res.stdout} {res.stderr}")
                self.assertEqual(res.stdout.strip(), "ok")

        imv = scripts[0].read_text(encoding="utf-8")
        self.assertIn('foot --app-id=floating-yazi -e yazi "$target_file"', imv)
        self.assertNotIn("thunar --select", imv)

        agy = scripts[1].read_text(encoding="utf-8")
        self.assertIn('hl.dsp.workspace.toggle_special', agy)

        oc = scripts[2].read_text(encoding="utf-8")
        self.assertIn('hl.dsp.workspace.toggle_special', oc)
        self.assertIn('foot --app-id "$class_name" --title "OpenCode Scratchpad" opencode', oc)
        self.assertNotIn(" agy ", oc)


if __name__ == "__main__":
    unittest.main()
