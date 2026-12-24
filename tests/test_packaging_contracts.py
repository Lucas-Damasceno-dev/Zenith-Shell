#!/usr/bin/env python3
"""Contratos estáticos de empacotamento Arch/AUR, workflow de release e versão v0.5.0."""

from __future__ import annotations

import re
import unittest
from pathlib import Path

try:
    import yaml  # type: ignore[import-not-found]
except ImportError:
    yaml = None

ROOT = Path(__file__).resolve().parent.parent


def read_text(rel: str) -> str:
    return (ROOT / rel).read_text(encoding="utf-8")


def cargo_workspace_version() -> str:
    cargo_toml = read_text("Cargo.toml")
    m = re.search(
        r"^\[workspace\.package\]\s*(?:.*?\n)*?version\s*=\s*\"([^\"]+)\"",
        cargo_toml,
        re.M,
    )
    assert m, "version ausente em [workspace.package] de Cargo.toml"
    return m.group(1)


class TestPackagingContracts(unittest.TestCase):
    def test_cargo_version_matches_pkgbuild(self) -> None:
        cargo_ver = cargo_workspace_version()
        pkgbuild = read_text("packaging/aur/PKGBUILD")

        m = re.search(r"^pkgver=([^\s]+)$", pkgbuild, re.M)
        self.assertIsNotNone(m, "pkgver ausente em packaging/aur/PKGBUILD")
        self.assertEqual(
            m.group(1),
            cargo_ver,
            f"pkgver ({m.group(1)}) diverge de Cargo.toml ({cargo_ver})",
        )
        self.assertEqual(cargo_ver, "0.5.0", "Versão do workspace deve ser 0.5.0")

    def test_pkgbuild_required_fields_and_layout(self) -> None:
        pkgbuild = read_text("packaging/aur/PKGBUILD")
        for needle in (
            "pkgname=zenith-shell",
            "pkgrel=1",
            "arch=('x86_64' 'aarch64')",
            "license=('MIT')",
            'url="https://github.com/Lucas-Damasceno-dev/Zenith-Shell"',
            "depends=(",
            "'wayland'",
            "'libxkbcommon'",
            "'mesa'",
            "'dbus'",
            "'fontconfig'",
            "'freetype2'",
            "makedepends=(",
            "'cargo'",
            "'pkgconf'",
            "optdepends=(",
            "'hyprland:",
            "'niri:",
            "'sway:",
            "'wireplumber:",
            "'cliphist:",
            "'wl-clipboard:",
            "'matugen:",
            "'grim:",
            "'slurp:",
            "'swappy:",
            "cargo build --release --locked -p zenith-cli",
            "/usr/bin/zenith",
            "/usr/share/zenith-shell/config/zenith",
            "/usr/lib/systemd/user/zenith-shell.service",
            "/usr/lib/systemd/user/zenith-cliphist.service",
            "/usr/share/licenses/${pkgname}/LICENSE",
        ):
            self.assertIn(needle, pkgbuild, f"Campo/caminho ausente em packaging/aur/PKGBUILD: {needle}")

    def test_pkgbuild_git_required_fields_and_layout(self) -> None:
        pkgbuild_git = read_text("packaging/aur/PKGBUILD-git")
        for needle in (
            "pkgname=zenith-shell-git",
            "provides=('zenith-shell')",
            "conflicts=('zenith-shell')",
            "pkgver()",
            "git describe",
            "cargo build --release --locked -p zenith-cli",
            "/usr/bin/zenith",
            "/usr/share/zenith-shell/config/zenith",
            "/usr/lib/systemd/user/zenith-shell.service",
            "/usr/lib/systemd/user/zenith-cliphist.service",
            "/usr/share/licenses/${pkgname}/LICENSE",
        ):
            self.assertIn(
                needle,
                pkgbuild_git,
                f"Campo/caminho ausente em packaging/aur/PKGBUILD-git: {needle}",
            )

    def test_release_workflow_yaml_and_contract(self) -> None:
        raw = read_text(".github/workflows/release.yml")
        if yaml is not None:
            data = yaml.safe_load(raw)
            self.assertIsInstance(data, dict, "release.yml deve ser um objeto YAML válido")
            # PyYAML (YAML 1.1) converte a chave `on:` para booleano True
            triggers = data.get("on") if "on" in data else data.get(True)
            self.assertIsInstance(triggers, dict, "Bloco `on:` ausente em release.yml")
            push_cfg = triggers.get("push")
            self.assertIsInstance(push_cfg, dict, "Trigger push ausente em release.yml")
            tags = push_cfg.get("tags") or []
            self.assertIn("v*", tags, "Trigger push.tags deve incluir 'v*'")
            self.assertIn("workflow_dispatch", triggers, "Trigger workflow_dispatch ausente em release.yml")
            perms = data.get("permissions") or {}
            self.assertEqual(perms.get("contents"), "write", "permissions.contents deve ser 'write'")
        else:
            # Fallback stdlib-only (ex.: NixOS python3 sem PyYAML)
            self.assertNotIn("\t", raw, "release.yml não deve conter tabs YAML")
            self.assertRegex(raw, r"(?m)^on:\s*$")
            self.assertRegex(raw, r"(?m)^\s+push:\s*$")
            self.assertRegex(raw, r"tags:\s*\n\s*-\s*['\"]?v\*['\"]?|tags:\s*\[['\"]v\*['\"]\]")
            self.assertIn("workflow_dispatch:", raw)
            self.assertRegex(raw, r"(?m)^permissions:\s*\n\s+contents:\s*write\b")

        self.assertIn("zenith-shell-${TAG}-linux-x86_64.tar.gz", raw)
        self.assertIn("bin/zenith", raw)
        self.assertIn("share/zenith-shell/config/zenith", raw)
        self.assertIn("systemd/user", raw)
        self.assertIn("LICENSE", raw)
        self.assertIn("README.md", raw)
        self.assertIn("SHA256SUMS", raw)
        self.assertIn("sha256sum", raw)
        self.assertIn("gh release", raw)

    def test_docs_synced_with_v05_metrics_and_packaging(self) -> None:
        readme = read_text("README.md")
        agents = read_text("AGENTS.md")
        shell_readme = read_text("config/zenith/README.md")

        for name, text in (
            ("README.md", readme),
            ("AGENTS.md", agents),
            ("config/zenith/README.md", shell_readme),
        ):
            self.assertIn("v0.5.0", text, f"v0.5.0 ausente em {name}")
            self.assertIn("31.5 MB", text, f"VmRSS 31.5 MB ausente em {name}")
            self.assertIn("24.3 MB", text, f"PSS 24.3 MB ausente em {name}")
            self.assertIn("0.6%", text, f"CPU ociosa 0.6% ausente em {name}")
            self.assertIn("packaging/aur/PKGBUILD", text, f"Referência ao PKGBUILD ausente em {name}")
            self.assertIn("CompositorService::dispatch", text, f"CompositorService::dispatch ausente em {name}")
            self.assertIn("bar/kdeconnect.luau", text, f"Backoff kdeconnect ausente em {name}")
            self.assertIn("FNV-1a", text, f"Cache FNV-1a ausente em {name}")
            self.assertIn("UDisks2", text, f"UDisks2 ausente em {name}")
            self.assertIn("EmptyTrash", text, f"EmptyTrash ausente em {name}")
            self.assertIn("CalendarEvents", text, f"CalendarEvents ausente em {name}")
            self.assertIn("Translator", text, f"Translator copy: ausente em {name}")
            self.assertIn("37 overlays", text, f"Cobertura 37 overlays ausente em {name}")


if __name__ == "__main__":
    unittest.main()
