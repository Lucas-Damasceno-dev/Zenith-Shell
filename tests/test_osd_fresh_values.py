#!/usr/bin/env python3
"""OSD mostra o valor real no 1º frame.

As teclas de volume/brilho mudam o estado FORA da shell (bind do Hyprland: `wpctl set-volume ... &&
zenith open OSD`). O snapshot de áudio tem cache de 3 s: sem atualização síncrona ao abrir o OSD, ele
mostrava a porcentagem anterior ("travada"). A atualização em segundo plano precisa notificar a UI.
"""
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


class TestOsdFreshValues(unittest.TestCase):
    def test_open_osd_refreshes_audio_and_brightness(self):
        osd = (ROOT / "crates/zenith-wayland/src/osd.rs").read_text(encoding="utf-8")
        body = osd[osd.index("pub fn open_osd"):]
        body = body[: body.index("self.destroy_osd_immediately();")]
        self.assertIn("SystemService::refresh_audio_now()", body)
        self.assertIn("BrightnessService::invalidate_cache()", body)

    def test_background_audio_refresh_notifies_on_change(self):
        lib = (ROOT / "crates/zenith-services/src/lib.rs").read_text(encoding="utf-8")
        self.assertIn("pub fn refresh_audio_now()", lib)
        snap = lib[lib.index("pub fn audio_snapshot()"):]
        snap = snap[: snap.index("\n    }\n")]
        self.assertIn("crate::AudioService::notify_change()", snap)


if __name__ == "__main__":
    unittest.main()
