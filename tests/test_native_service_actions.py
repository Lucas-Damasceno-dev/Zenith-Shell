#!/usr/bin/env python3
"""Guarda: a config Luau usa as ações nativas do engine (BlueZ, NetworkManager, PipeWire, MPRIS).

Nenhum overlay/widget volta a fazer `Zenith.spawn("bluetoothctl"|"nmcli"|"wpctl"|"pactl"|"playerctl")`
nem `cmd:playerctl ...`: o engine expõe `Zenith.Services.*` (crates/zenith-runtime/src/native_actions.rs)
e as ações `media:shuffle|loop|seek_forward|seek_back|volume_up|volume_down`.
"""

import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ZENITH = ROOT / "config" / "zenith"
CLIS = ("bluetoothctl", "nmcli", "wpctl", "pactl", "playerctl")
SPAWN_RE = re.compile(r'Zenith\.(?:spawn|exec)\("(%s)"' % "|".join(CLIS))
CMD_RE = re.compile(r'"cmd:(%s)\b' % "|".join(CLIS))
NATIVE = (
    "BluetoothScan", "BluetoothPair", "BluetoothRemove", "WifiDisconnect", "WifiForget", "WifiRescan",
    "WifiGetPassword", "ConnectHiddenWifi", "AudioSource", "SetSourceVolume", "ToggleSourceMute", "AudioStreams",
    "SetStreamVolume", "ToggleStreamMute", "MediaSeek", "HyprKeyword",
)


class TestNativeServiceActions(unittest.TestCase):
    def test_no_cli_shellouts_for_native_services(self):
        hits = []
        for f in sorted(ZENITH.rglob("*.luau")):
            for n, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
                if SPAWN_RE.search(line) or CMD_RE.search(line):
                    hits.append(f"{f.relative_to(ROOT)}:{n}: {line.strip()}")
        self.assertEqual(hits, [], "use Zenith.Services.* / media:* em vez de CLI:\n" + "\n".join(hits))

    def test_data_never_concatenated_into_shell_copy_open(self):
        """Texto/URL/classe de janela vão por copy:/open: (argv); `cmd:wl-copy ..`/`cmd:xdg-open ..` com dado = injeção."""
        bad = re.compile(r'"cmd:(wl-copy|xdg-open|killall)[^"]*"\s*\.\.')
        hits = []
        for f in sorted(ZENITH.rglob("*.luau")):
            for n, line in enumerate(f.read_text(encoding="utf-8").splitlines(), 1):
                if bad.search(line):
                    hits.append(f"{f.relative_to(ROOT)}:{n}: {line.strip()}")
        self.assertEqual(hits, [], "use copy:/open: ou Zenith.spawn(prog, {args}):\n" + "\n".join(hits))

    def test_native_actions_declared_and_registered(self):
        defs = (ZENITH / "zenith.d.luau").read_text(encoding="utf-8")
        rust = (ROOT / "crates" / "zenith-runtime" / "src" / "native_actions.rs").read_text(encoding="utf-8")
        for name in NATIVE:
            self.assertIn(f"        {name}: (", defs, f"{name} sem tipo em zenith.d.luau")
            self.assertIn(f'"{name}"', rust, f"{name} não registrado em native_actions.rs")

    def test_mutating_actions_are_inert_in_tests(self):
        """new_isolated() troca toda ação com efeito colateral por no-op (testes não tocam BlueZ/NM reais)."""
        rust = (ROOT / "crates" / "zenith-runtime" / "src" / "native_actions.rs").read_text(encoding="utf-8")
        block = rust.split("pub const MUTATING_ACTIONS", 1)[1].split("];", 1)[0]
        for name in NATIVE:
            if name in ("AudioSource", "AudioStreams"):
                continue  # leitura apenas
            self.assertIn(f'"{name}"', block, f"{name} precisa estar em MUTATING_ACTIONS")
        lib = (ROOT / "crates" / "zenith-runtime" / "src" / "lib.rs").read_text(encoding="utf-8")
        self.assertIn("native_actions::MUTATING_ACTIONS", lib)

    def test_game_mode_uses_keywords_not_dispatch(self):
        """animations/blur são opções de config: Zenith.dispatch("blur", ...) falha no Hyprland ("unknown dispatcher")."""
        cc = (ZENITH / "overlays" / "ControlCenter.luau").read_text(encoding="utf-8")
        self.assertIn('HyprKeyword("animations:enabled", enabled)', cc)
        self.assertIn('HyprKeyword("decoration:blur:enabled", enabled)', cc)
        self.assertNotRegex(cc, r'Zenith\.dispatch\("(animations|blur)"')

    def test_mpris_engine_commands(self):
        mpris = (ROOT / "crates" / "zenith-services" / "src" / "mpris.rs").read_text(encoding="utf-8")
        for cmd in ("shuffle", "loop", "volume_up", "seek_forward", "seek_back"):
            self.assertIn(f'"{cmd}"', mpris)

    def test_wifi_qr_uses_native_secret_lookup(self):
        """Network.luau QR code must use Zenith.Services.WifiGetPassword without nmcli."""
        net_luau = (ZENITH / "overlays" / "Network.luau").read_text(encoding="utf-8")
        self.assertIn('Common.service("WifiGetPassword", ssid)', net_luau)
        self.assertNotIn("nmcli", net_luau)
        rust_net = (ROOT / "crates" / "zenith-services" / "src" / "network.rs").read_text(encoding="utf-8")
        self.assertIn("pub fn wifi_get_password(", rust_net)
        self.assertIn("GetSecrets", rust_net)
        rust_act = (ROOT / "crates" / "zenith-runtime" / "src" / "native_actions.rs").read_text(encoding="utf-8")
        self.assertIn('"wifi_get_password"', rust_act)


if __name__ == "__main__":
    unittest.main()
