#!/usr/bin/env python3
"""Servidor HTTP local/Tailnet para o Zenith Design Lab (Rodada 1).

Serve:
  - / e arquivos estaticos -> docs/design-lab/
  - /snapshots/dark/<nome>.png -> target/snapshots-v0.5.0-dark/<nome>.png
  - /snapshots/light/<nome>.png -> target/snapshots-v0.5.0-light/<nome>.png
  - /snapshots/quickshell/<nome>.png -> target/snapshots-quickshell/<nome>.png
  - /snapshots/craft-dark/<nome>.png -> target/snapshots-quickshell-craft-dark/<nome>.png
  - /snapshots/craft-light/<nome>.png -> target/snapshots-quickshell-craft-light/<nome>.png
  - GET  /api/snapshots -> listas categorizadas + compare_rows + craft_items
  - GET  /api/selections -> target/design-lab-selections.json (ou {})
  - POST /api/selections -> validacao (<=256 KB) + gravacao atomica JSON
"""

from __future__ import annotations

import argparse
import datetime as dt
import http.server
import json
import mimetypes
import os
import re
import sys
import tempfile
from pathlib import Path
from typing import Any
from urllib.parse import unquote, urlsplit

ROOT_DIR = Path(__file__).resolve().parent.parent
LAB_DIR = (ROOT_DIR / "docs" / "design-lab").resolve()
SNAP_DARK_DIR = (ROOT_DIR / "target" / "snapshots-v0.5.0-dark").resolve()
SNAP_LIGHT_DIR = (ROOT_DIR / "target" / "snapshots-v0.5.0-light").resolve()
SNAP_QS_DIR = (ROOT_DIR / "target" / "snapshots-quickshell").resolve()
SNAP_CRAFT_DARK_DIR = (ROOT_DIR / "target" / "snapshots-quickshell-craft-dark").resolve()
SNAP_CRAFT_LIGHT_DIR = (ROOT_DIR / "target" / "snapshots-quickshell-craft-light").resolve()
SELECTIONS_PATH = (ROOT_DIR / "target" / "design-lab-selections.json").resolve()

MAX_SELECTIONS_BYTES = 256 * 1024
VALID_PNG_RE = re.compile(r"^[A-Za-z0-9._-]+\.png$")

EXTRA_MIME_TYPES = {
    ".js": "application/javascript; charset=utf-8",
    ".mjs": "application/javascript; charset=utf-8",
    ".css": "text/css; charset=utf-8",
    ".html": "text/html; charset=utf-8",
    ".json": "application/json; charset=utf-8",
    ".svg": "image/svg+xml; charset=utf-8",
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".webp": "image/webp",
    ".woff2": "font/woff2",
    ".ico": "image/x-icon",
}

PILLAR_FILENAMES = {
    "bar_01_quickshell.png",
    "overlay_ControlCenter.png",
    "overlay_Launcher.png",
    "overlay_Settings.png",
}

DAILY_OVERLAY_STEMS = {
    "Audio",
    "Battery",
    "Bluetooth",
    "Calendar",
    "Clipboard",
    "ControlCenter",
    "Dock",
    "DynamicIsland",
    "Expose",
    "Launcher",
    "LockScreen",
    "Media",
    "Network",
    "Notifications",
    "OSD",
    "Power",
    "SystemMonitor",
    "Toast",
    "Utility",
    "Weather",
    "WindowLayout",
    "WorkspaceSwitcher",
}

CATEGORY_LABELS = {
    "pillars": "4 Pilares",
    "bars": "15 Presets de Barra",
    "daily": "Overlays Diários",
    "secondary": "Overlays Secundários",
    "settings": "Configurações",
}

COMPARE_SPECS: list[tuple[str, str, str, str, str]] = [
    (
        "bar",
        "Barra (Preset Quickshell)",
        "qs_bar.png",
        "bar_01_quickshell.png",
        "Pílulas refinadas (bar/common), relógio ativo, mídia SVG e ring gauges de telemetria.",
    ),
    (
        "lockscreen",
        "LockScreen",
        "qs_lockscreen.png",
        "overlay_LockScreen.png",
        "Relógio editorial 84px, emblema Sextante 52px, pílula de clima e justify_content corrigido.",
    ),
    (
        "power",
        "Power Menu",
        "qs_power.png",
        "overlay_Power.png",
        "Modal centralizado com relógio hero, 6 anéis semânticos, keycaps SVG e confirmação em 2 cliques.",
    ),
    (
        "weather",
        "Weather (Clima)",
        "qs_weather.png",
        "overlay_Weather.png",
        "Amplitude térmica, sparkline horária SVG (Charts.sparkline) e barras de faixa para 3 dias.",
    ),
    (
        "media",
        "Media (MPRIS)",
        "qs_media.png",
        "overlay_Media.png",
        "Waveform seek bar SVG (1 nó), botão Play/Pause circular 40×40 e ações secundárias compactas.",
    ),
    (
        "calendar",
        "Calendar",
        "qs_calendar.png",
        "overlay_Calendar.png",
        "Hero editorial com 4 chips de contagem, badges Sem/Dia e aba dedicada de Notas.",
    ),
    (
        "audio",
        "Audio",
        "qs_audio.png",
        "overlay_Audio.png",
        "Abas Tudo/Saídas/Mixer com contagem de streams, destaque tonal e steppers finos -/+.",
    ),
    (
        "clipboard",
        "Clipboard",
        "qs_clipboard.png",
        "overlay_Clipboard.png",
        "Badges por categoria (CODE/COLOR/URL/TEXT) e swatch visual nativo para cores hex.",
    ),
    (
        "system_monitor",
        "System Monitor",
        "qs_system_monitor.png",
        "overlay_SystemMonitor.png",
        "Até 4 sparklines SVG suaves com área gradiente em linha (CPU, RAM, GPU, TEMP).",
    ),
    (
        "control_center",
        "Control Center",
        "qs_control_center.png",
        "overlay_ControlCenter.png",
        "Split-tiles Wi-Fi/Bluetooth com chevron de acesso rápido e steppers -/+ no slider de volume.",
    ),
    (
        "dynamic_island",
        "Dynamic Island",
        "qs_bar.png",
        "overlay_DynamicIsland.png",
        "Largura adaptativa por estado (idle 220px, alertas 216–308px, mídia 376px) e truncamento limpo.",
    ),
    (
        "settings",
        "Settings",
        "qs_settings.png",
        "overlay_Settings.png",
        "Sem alteração direta na feat/quickshell-craft — referência v0.5.0 preservada para comparação.",
    ),
]


def _safe_child(base: Path, rel_parts: str) -> Path | None:
    """Resolve um caminho relativo dentro de base, bloqueando traversal."""
    cleaned = unquote(rel_parts).lstrip("/")
    if not cleaned:
        return (base / "index.html").resolve()
    if "\x00" in cleaned or "\\" in cleaned:
        return None
    parts = cleaned.split("/")
    if any(p in ("", ".", "..") or p.startswith(".") for p in parts):
        return None
    candidate = (base / "/".join(parts)).resolve()
    try:
        candidate.relative_to(base)
    except ValueError:
        return None
    return candidate


def _list_pngs(directory: Path) -> list[str]:
    if not directory.is_dir():
        return []
    names: list[str] = []
    for entry in directory.iterdir():
        if entry.is_file() and VALID_PNG_RE.match(entry.name):
            names.append(entry.name)
    return sorted(names)


def _human_label(filename: str) -> str:
    stem = filename[:-4] if filename.endswith(".png") else filename
    m_bar = re.match(r"^bar_(\d+)_(.+)$", stem)
    if m_bar:
        num = m_bar.group(1)
        preset = m_bar.group(2).replace("_", " ").title()
        return f"Barra {num} · {preset}"
    if stem == "dock":
        return "Dock"
    if stem.startswith("overlay_Settings_"):
        sub = stem[len("overlay_Settings_"):].replace("_", " ")
        return f"Settings · {sub}"
    if stem.startswith("overlay_"):
        return stem[len("overlay_"):].replace("_", " ")
    return stem.replace("_", " ").title()


def _classify_snapshot(filename: str) -> str:
    if filename.startswith("bar_"):
        return "bars"
    if filename.startswith("settings_") or filename.startswith("overlay_Settings"):
        return "settings"
    if filename == "dock.png":
        return "daily"
    if filename.startswith("overlay_"):
        stem = filename[len("overlay_"):-4]
        if stem in DAILY_OVERLAY_STEMS:
            return "daily"
        return "secondary"
    return "secondary"


def _build_snapshots_payload() -> dict[str, Any]:
    dark_files = _list_pngs(SNAP_DARK_DIR)
    light_files = _list_pngs(SNAP_LIGHT_DIR)
    dark_set = set(dark_files)
    light_set = set(light_files)
    all_files = sorted(dark_set | light_set)

    grouped: dict[str, list[str]] = {k: [] for k in CATEGORY_LABELS}
    items: list[dict[str, Any]] = []

    for name in all_files:
        cat = _classify_snapshot(name)
        is_pillar = name in PILLAR_FILENAMES
        if is_pillar:
            grouped["pillars"].append(name)
        grouped[cat].append(name)
        items.append(
            {
                "name": name,
                "label": _human_label(name),
                "category": cat,
                "category_label": CATEGORY_LABELS[cat],
                "is_pillar": is_pillar,
                "has_dark": name in dark_set,
                "has_light": name in light_set,
            }
        )

    qs_files = _list_pngs(SNAP_QS_DIR)
    qs_set = set(qs_files)
    qs_to_zenith = {
        "qs_bar.png": "bar_01_quickshell.png",
        "qs_launcher.png": "overlay_Launcher.png",
        "qs_control_center.png": "overlay_ControlCenter.png",
        "qs_settings.png": "overlay_Settings.png",
        "qs_audio.png": "overlay_Audio.png",
        "qs_network.png": "overlay_Network.png",
        "qs_media.png": "overlay_Media.png",
        "qs_calendar.png": "overlay_Calendar.png",
        "qs_weather.png": "overlay_Weather.png",
        "qs_notifications.png": "overlay_Notifications.png",
        "qs_battery.png": "overlay_Battery.png",
        "qs_system_monitor.png": "overlay_SystemMonitor.png",
        "qs_usb.png": "overlay_USB.png",
        "qs_clipboard.png": "overlay_Clipboard.png",
        "qs_power.png": "overlay_Power.png",
        "qs_wallpaper.png": "overlay_Wallpaper.png",
        "qs_utility.png": "overlay_Utility.png",
        "qs_cheatsheet.png": "overlay_CheatSheet.png",
        "qs_workspaces.png": "overlay_WorkspaceSwitcher.png",
        "qs_expose.png": "overlay_Expose.png",
        "qs_phone.png": "overlay_Phone.png",
        "qs_error_log.png": "overlay_ErrorLog.png",
        "qs_window_layout.png": "overlay_WindowLayout.png",
        "qs_ai_chat.png": "overlay_AiChat.png",
        "qs_translator.png": "overlay_Translator.png",
        "qs_scratchpad.png": "overlay_Scratchpad.png",
        "qs_dynamic_island.png": "overlay_DynamicIsland.png",
        "qs_osd.png": "overlay_OSD.png",
        "qs_lockscreen.png": "overlay_LockScreen.png",
    }
    qs_items = [
        {
            "name": name,
            "label": name.removeprefix("qs_").removesuffix(".png").replace("_", " ").title(),
            "url": f"/snapshots/quickshell/{name}",
            "zenith_match": qs_to_zenith.get(name),
            "category_label": "Quickshell (Sua Ref.)",
        }
        for name in qs_files
    ]

    craft_dark_files = _list_pngs(SNAP_CRAFT_DARK_DIR)
    craft_light_files = _list_pngs(SNAP_CRAFT_LIGHT_DIR)
    craft_dark_set = set(craft_dark_files)
    craft_light_set = set(craft_light_files)
    craft_all_files = sorted(craft_dark_set | craft_light_set)

    craft_items: list[dict[str, Any]] = []
    for name in craft_all_files:
        cat = _classify_snapshot(name)
        is_pillar = name in PILLAR_FILENAMES
        craft_items.append(
            {
                "name": name,
                "label": _human_label(name),
                "category": cat,
                "category_label": CATEGORY_LABELS[cat],
                "is_pillar": is_pillar,
                "has_dark": name in craft_dark_set,
                "has_light": name in craft_light_set,
                "dark_url": f"/snapshots/craft-dark/{name}" if name in craft_dark_set else None,
                "light_url": f"/snapshots/craft-light/{name}" if name in craft_light_set else None,
            }
        )

    compare_rows: list[dict[str, Any]] = []
    for row_id, title, qs_file, zenith_file, summary in COMPARE_SPECS:
        compare_rows.append(
            {
                "id": row_id,
                "title": title,
                "summary": summary,
                "qs_file": qs_file,
                "zenith_file": zenith_file,
                "qs_url": f"/snapshots/quickshell/{qs_file}" if qs_file in qs_set else None,
                "v050_dark_url": f"/snapshots/dark/{zenith_file}" if zenith_file in dark_set else None,
                "v050_light_url": f"/snapshots/light/{zenith_file}" if zenith_file in light_set else None,
                "craft_dark_url": f"/snapshots/craft-dark/{zenith_file}" if zenith_file in craft_dark_set else None,
                "craft_light_url": f"/snapshots/craft-light/{zenith_file}" if zenith_file in craft_light_set else None,
            }
        )

    return {
        "dark": dark_files,
        "light": light_files,
        "dark_count": len(dark_files),
        "light_count": len(light_files),
        "total_unique": len(all_files),
        "categories": grouped,
        "category_labels": CATEGORY_LABELS,
        "items": items,
        "quickshell": qs_files,
        "quickshell_count": len(qs_files),
        "quickshell_items": qs_items,
        "craft_counts": {
            "dark": len(craft_dark_files),
            "light": len(craft_light_files),
            "total": len(craft_dark_files) + len(craft_light_files),
        },
        "craft_items": craft_items,
        "compare_rows": compare_rows,
    }


def _read_selections() -> dict[str, Any]:
    if not SELECTIONS_PATH.is_file():
        return {}
    try:
        raw = SELECTIONS_PATH.read_text(encoding="utf-8")
        data = json.loads(raw)
        return data if isinstance(data, dict) else {}
    except (OSError, json.JSONDecodeError):
        return {}


def _write_selections_atomic(payload: dict[str, Any]) -> str:
    SELECTIONS_PATH.parent.mkdir(parents=True, exist_ok=True)
    saved_at = dt.datetime.now(dt.timezone.utc).isoformat(timespec="seconds").replace("+00:00", "Z")
    stored = dict(payload)
    stored["saved_at"] = saved_at
    encoded = (json.dumps(stored, ensure_ascii=False, indent=2) + "\n").encode("utf-8")

    fd, tmp_name = tempfile.mkstemp(
        prefix=".design-lab-selections-",
        suffix=".tmp",
        dir=str(SELECTIONS_PATH.parent),
    )
    try:
        with os.fdopen(fd, "wb") as fh:
            fh.write(encoded)
            fh.flush()
            os.fsync(fh.fileno())
        os.replace(tmp_name, SELECTIONS_PATH)
    except Exception:
        try:
            os.unlink(tmp_name)
        except OSError:
            pass
        raise
    return saved_at


def _guess_mime(path: Path) -> str:
    suffix = path.suffix.lower()
    if suffix in EXTRA_MIME_TYPES:
        return EXTRA_MIME_TYPES[suffix]
    guessed, _ = mimetypes.guess_type(str(path))
    return guessed or "application/octet-stream"


class DesignLabHandler(http.server.BaseHTTPRequestHandler):
    server_version = "ZenithDesignLab/1.0"

    def log_message(self, fmt: str, *args: Any) -> None:
        sys.stderr.write(f"[design-lab] {self.address_string()} - {fmt % args}\n")

    def _send_json(self, status: int, data: Any) -> None:
        body = json.dumps(data, ensure_ascii=False).encode("utf-8")
        self.send_response(status)
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.send_header("Cache-Control", "no-store")
        self.end_headers()
        self.wfile.write(body)

    def _send_file(self, path: Path, cache_control: str = "no-cache") -> None:
        try:
            data = path.read_bytes()
        except OSError:
            self._send_json(404, {"error": "arquivo nao encontrado"})
            return
        self.send_response(200)
        self.send_header("Content-Type", _guess_mime(path))
        self.send_header("Content-Length", str(len(data)))
        self.send_header("Cache-Control", cache_control)
        self.send_header("X-Content-Type-Options", "nosniff")
        self.end_headers()
        self.wfile.write(data)

    def _serve_snapshot(self, mode: str, filename: str) -> None:
        decoded = unquote(filename)
        if not decoded or decoded != Path(decoded).name or not VALID_PNG_RE.match(decoded):
            self._send_json(400, {"error": "nome de snapshot invalido"})
            return
        if mode == "dark":
            base_dir = SNAP_DARK_DIR
        elif mode == "light":
            base_dir = SNAP_LIGHT_DIR
        elif mode == "craft-dark":
            base_dir = SNAP_CRAFT_DARK_DIR
        elif mode == "craft-light":
            base_dir = SNAP_CRAFT_LIGHT_DIR
        else:
            base_dir = SNAP_QS_DIR
        target = (base_dir / decoded).resolve()
        try:
            target.relative_to(base_dir)
        except ValueError:
            self._send_json(403, {"error": "acesso negado"})
            return
        if not target.is_file():
            self._send_json(404, {"error": "snapshot nao encontrado"})
            return
        self._send_file(target, cache_control="public, max-age=60")

    def do_GET(self) -> None:
        parsed = urlsplit(self.path)
        req_path = parsed.path

        if req_path == "/api/snapshots":
            self._send_json(200, _build_snapshots_payload())
            return

        if req_path == "/api/selections":
            self._send_json(200, _read_selections())
            return

        if req_path.startswith("/snapshots/dark/"):
            self._serve_snapshot("dark", req_path[len("/snapshots/dark/"):])
            return

        if req_path.startswith("/snapshots/light/"):
            self._serve_snapshot("light", req_path[len("/snapshots/light/"):])
            return

        if req_path.startswith("/snapshots/craft-dark/"):
            self._serve_snapshot("craft-dark", req_path[len("/snapshots/craft-dark/"):])
            return

        if req_path.startswith("/snapshots/craft-light/"):
            self._serve_snapshot("craft-light", req_path[len("/snapshots/craft-light/"):])
            return

        if req_path.startswith("/snapshots/quickshell/"):
            self._serve_snapshot("quickshell", req_path[len("/snapshots/quickshell/"):])
            return

        if req_path == "/" or req_path == "/index.html":
            index_file = (LAB_DIR / "index.html").resolve()
            if not index_file.is_file():
                self._send_json(404, {"error": "index.html ausente"})
                return
            self._send_file(index_file)
            return

        static_path = _safe_child(LAB_DIR, req_path)
        if static_path is None:
            self._send_json(403, {"error": "caminho invalido"})
            return
        if not static_path.is_file():
            self._send_json(404, {"error": "recurso nao encontrado"})
            return
        self._send_file(static_path)

    def do_POST(self) -> None:
        parsed = urlsplit(self.path)
        if parsed.path != "/api/selections":
            self._send_json(404, {"error": "endpoint desconhecido"})
            return

        content_length_raw = self.headers.get("Content-Length")
        if content_length_raw is not None:
            try:
                content_length = int(content_length_raw)
            except ValueError:
                self._send_json(400, {"error": "Content-Length invalido"})
                return
            if content_length < 0:
                self._send_json(400, {"error": "Content-Length invalido"})
                return
            if content_length > MAX_SELECTIONS_BYTES:
                self._send_json(413, {"error": "payload excede 256 KB"})
                return
            raw_bytes = self.rfile.read(content_length)
        else:
            raw_bytes = self.rfile.read(MAX_SELECTIONS_BYTES + 1)
            if len(raw_bytes) > MAX_SELECTIONS_BYTES:
                self._send_json(413, {"error": "payload excede 256 KB"})
                return

        if not raw_bytes:
            self._send_json(400, {"error": "body vazio"})
            return

        try:
            payload = json.loads(raw_bytes.decode("utf-8"))
        except (UnicodeDecodeError, json.JSONDecodeError):
            self._send_json(400, {"error": "JSON invalido"})
            return

        if not isinstance(payload, dict):
            self._send_json(400, {"error": "payload deve ser um objeto JSON"})
            return

        try:
            saved_at = _write_selections_atomic(payload)
        except OSError as exc:
            self._send_json(500, {"error": f"falha ao salvar: {exc}"})
            return

        self._send_json(200, {"ok": True, "saved_at": saved_at})


class ReusableThreadingHTTPServer(http.server.ThreadingHTTPServer):
    allow_reuse_address = True
    daemon_threads = True


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Servidor do Zenith Design Lab (Rodada 1).")
    parser.add_argument("--host", default="100.119.89.27", help="Host/IP de bind (default: 100.119.89.27)")
    parser.add_argument("--port", type=int, default=8765, help="Porta HTTP (default: 8765)")
    args = parser.parse_args(argv)

    server = ReusableThreadingHTTPServer((args.host, args.port), DesignLabHandler)
    actual_host, actual_port = server.server_address[:2]
    print(f"Zenith Design Lab em http://{actual_host}:{actual_port}/", flush=True)
    print(f"  Static: {LAB_DIR}", flush=True)
    print(f"  Dark snapshots:  {len(_list_pngs(SNAP_DARK_DIR))} em {SNAP_DARK_DIR}", flush=True)
    print(f"  Light snapshots: {len(_list_pngs(SNAP_LIGHT_DIR))} em {SNAP_LIGHT_DIR}", flush=True)
    print(f"  Quickshell refs: {len(_list_pngs(SNAP_QS_DIR))} em {SNAP_QS_DIR}", flush=True)
    print(f"  Craft dark:      {len(_list_pngs(SNAP_CRAFT_DARK_DIR))} em {SNAP_CRAFT_DARK_DIR}", flush=True)
    print(f"  Craft light:     {len(_list_pngs(SNAP_CRAFT_LIGHT_DIR))} em {SNAP_CRAFT_LIGHT_DIR}", flush=True)
    print(f"  Selections file: {SELECTIONS_PATH}", flush=True)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nEncerrando servidor...", flush=True)
    finally:
        server.server_close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
