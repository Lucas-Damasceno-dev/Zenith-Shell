#!/usr/bin/env python3
"""Contratos estáticos anti-regressão para Nix/Home Manager, systemd, runner fast-test e docs."""

from __future__ import annotations

import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def read_text(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def extract_just_recipe(justfile_src: str, name: str) -> str:
    m = re.search(rf"^{re.escape(name)}:\n((?:    .*\n|\n)*)", justfile_src, re.M)
    assert m, f"Receita '{name}' não encontrada no justfile"
    return m.group(1)


class TestNixSystemdAndDocsContracts(unittest.TestCase):
    def test_home_manager_runtime_deps_and_path(self) -> None:
        hm = read_text("nix/home-manager.nix")

        m = re.search(r"runtimeDeps\s*=\s*with\s+pkgs;\s*\[(.*?)\];", hm, re.S)
        self.assertIsNotNone(m, "Bloco runtimeDeps = with pkgs; [...] ausente em nix/home-manager.nix")
        deps_no_comments = re.sub(r"#.*", "", m.group(1))
        tokens = set(deps_no_comments.split())

        expected_deps = {
            "wireplumber",
            "wl-clipboard",
            "cliphist",
            "grim",
            "slurp",
            "wf-recorder",
            "brightnessctl",
            "curl",
            "libnotify",
            "networkmanager",
            "udisks2",
            "xdg-utils",
            "coreutils",
            "procps",
            "bash",
            "fd",
            "glib",
        }
        missing = sorted(expected_deps - tokens)
        self.assertEqual(missing, [], f"Dependências ausentes em runtimeDeps: {missing}")
        self.assertNotIn(
            "hyprland",
            tokens,
            "hyprland não deve entrar em runtimeDeps (vem do compositor do sistema)",
        )

        expected_path = (
            '"PATH=${cfg.package}/bin:${lib.makeBinPath runtimeDeps}:'
            '/run/current-system/sw/bin:/etc/profiles/per-user/%u/bin"'
        )
        self.assertIn(
            expected_path,
            hm,
            "Service.Environment deve preservar PATH da sessão NixOS (/run/current-system/sw/bin e /etc/profiles/per-user/%u/bin)",
        )

    def test_systemd_unit_consistency(self) -> None:
        hm = read_text("nix/home-manager.nix")
        unit_shell = read_text("systemd/user/zenith-shell.service")
        unit_legacy = read_text("systemd/user/zenith.service")
        justfile_src = read_text("justfile")

        self.assertIn("systemd.user.services.zenith-shell", hm)

        for section in ("[Unit]", "[Service]", "[Install]"):
            self.assertIn(section, unit_shell)

        self.assertIn("ExecStart=%h/.local/bin/zenith daemon %h/.config/zenith/bar.luau", unit_shell)
        self.assertIn("ExecReload=%h/.local/bin/zenith reload", unit_shell)
        self.assertIn("WantedBy=graphical-session.target", unit_shell)

        install_sec = unit_shell.split("[Install]", 1)[1]
        self.assertIn("Alias=zenith.service", install_sec)

        self.assertIn("zenith-shell.service", unit_legacy)

        deploy_body = extract_just_recipe(justfile_src, "deploy")
        install_body = extract_just_recipe(justfile_src, "install")
        uninstall_body = extract_just_recipe(justfile_src, "uninstall")

        self.assertIn("systemctl --user restart zenith-shell.service", deploy_body)
        self.assertIn("systemctl --user is-active zenith-shell.service", deploy_body)

        self.assertIn("systemd/user/zenith-shell.service", install_body)
        self.assertNotIn("install -Dm644 systemd/user/zenith.service", install_body)
        self.assertIn("rm -f ~/.config/systemd/user/zenith.service", install_body)
        self.assertIn("enable --now zenith-shell.service zenith-cliphist.service", install_body)

        self.assertIn("zenith-shell.service", uninstall_body)
        self.assertIn("zenith.service", uninstall_body)
        self.assertIn("zenith-cliphist.service", uninstall_body)

    def test_fast_runner_wired_and_reports_all_failures(self) -> None:
        runner_path = ROOT / "scripts" / "run-fast-tests.py"
        self.assertTrue(runner_path.is_file(), "scripts/run-fast-tests.py ausente")
        self.assertTrue(os.access(runner_path, os.X_OK), "scripts/run-fast-tests.py deve ser executável")

        runner_src = runner_path.read_text(encoding="utf-8")
        self.assertTrue(runner_src.startswith("#!/usr/bin/env python3"))
        self.assertIn("ThreadPoolExecutor", runner_src)

        justfile_src = read_text("justfile")
        test_fast_body = extract_just_recipe(justfile_src, "test-fast")
        self.assertIn("python3 scripts/run-fast-tests.py", test_fast_body)

        flake_src = read_text("flake.nix")
        m = re.search(r"shell-static\s*=\s*pkgs\.runCommand\b.*?''(.*?)'';", flake_src, re.S)
        self.assertIsNotNone(m, "checks.shell-static não encontrado em flake.nix")
        shell_static_body = m.group(1)
        self.assertIn("python3 scripts/run-fast-tests.py", shell_static_body)
        for required_copy in ("scripts", "nix", "systemd", "README.md", "AGENTS.md", "justfile", "crates", "config", "tests"):
            self.assertIn(required_copy, shell_static_body)

        # Valida comportamento em erro num diretório temporário isolado: deve listar TODAS as falhas
        with tempfile.TemporaryDirectory() as tmp:
            tmp_root = Path(tmp)
            (tmp_root / "scripts").mkdir()
            (tmp_root / "tests").mkdir()
            (tmp_root / "scripts" / "run-fast-tests.py").write_text(runner_src, encoding="utf-8")
            (tmp_root / "tests" / "test_ok.py").write_text("print('ok')\n", encoding="utf-8")
            (tmp_root / "tests" / "test_fail_a.py").write_text(
                "raise RuntimeError('boom_alpha')\n", encoding="utf-8"
            )
            (tmp_root / "tests" / "test_fail_b.py").write_text(
                "raise AssertionError('boom_beta')\n", encoding="utf-8"
            )
            proc = subprocess.run(
                [sys.executable, str(tmp_root / "scripts" / "run-fast-tests.py")],
                cwd=tmp_root,
                capture_output=True,
                text=True,
            )
            self.assertNotEqual(proc.returncode, 0)
            combined = proc.stdout + proc.stderr
            self.assertIn("test_fail_a.py", combined)
            self.assertIn("boom_alpha", combined)
            self.assertIn("test_fail_b.py", combined)
            self.assertIn("boom_beta", combined)

    def test_readme_and_agents_no_drift(self) -> None:
        readme = read_text("README.md")
        agents = read_text("AGENTS.md")

        self.assertIn("15 formatos", readme.lower())
        self.assertIn("11 normativos", readme)
        self.assertIn("quickshell", readme)
        self.assertIn("4 experimentais", readme)
        self.assertIn("28 widgets", readme)
        self.assertIn("35+ overlays", readme)
        self.assertIn("zenith-shell/zenith-cliphist", readme)

        for stale in ("14 formatos", "14 Formatos", "10 normativos", "21 widgets", "25 overlays", "25+ overlays"):
            self.assertNotIn(stale, readme, f"Número defasado '{stale}' ainda presente em README.md")

        clima_line = next((ln for ln in agents.splitlines() if ln.startswith("- **Clima:**")), "")
        self.assertTrue(clima_line, "Linha '- **Clima:**' ausente em AGENTS.md")
        self.assertIn("Open-Meteo HTTPS", clima_line)
        self.assertIn("WMO", clima_line)
        self.assertIn("Feira de Santana", clima_line)
        self.assertIn("compatibilidade/testes", clima_line)
        self.assertNotIn("?format=j1", clima_line)


if __name__ == "__main__":
    unittest.main()
