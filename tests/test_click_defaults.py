"""Cliques padrão dos widgets abrem os painéis nativos e nunca disparam ação destrutiva."""
import json
import pathlib
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent / "config" / "zenith"


def main() -> int:
    cfg = json.loads((ROOT / "config.json").read_text(encoding="utf-8"))
    assert cfg["bar"]["volume"]["click_action"] == "popup:toggle:Audio"
    assert cfg["bar"]["telemetry"]["click_action"] == "popup:toggle:SystemMonitor"
    assert 'Store.get("bar.volume.click_action", "popup:toggle:Audio")' in (ROOT / "bar/volume.luau").read_text()
    assert '"popup:toggle:SystemMonitor"' in (ROOT / "settings/pages/telemetry.luau").read_text()
    for name, bad in (("power", "systemctl suspend"), ("window", "killactive")):
        src = (ROOT / f"bar/{name}.luau").read_text()
        assert bad not in src, f"bar/{name}.luau: clique dispara '{bad}' sem confirmação"
    print("test_click_defaults: ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
