#!/usr/bin/env bash
# Mede a memória real do daemon (VmRSS, VmHWM e PSS) num compositor wlroots headless (sway),
# isolado da sessão atual: runtime dir, socket IPC e estado (storage.json) temporários.
#
# Uso: scripts/measure-rss.sh [binário] [segundos de aquecimento]
#   WLR_RENDERER=pixman (padrão, caminho SHM) | gles2 (EGL/GLES no render node)
set -euo pipefail

BIN=${1:-target/release/zenith}
SETTLE=${2:-5}
ROOT=$(cd "$(dirname "$0")/.." && pwd)

[[ -x "$BIN" ]] || { echo "binário não encontrado: $BIN (rode: cargo build --release -p zenith-cli)" >&2; exit 1; }
command -v sway >/dev/null || { echo "sway ausente: nix shell nixpkgs#sway -c $0 $*" >&2; exit 1; }

RUN_DIR=$(mktemp -d)
cleanup() {
    [[ -n "${ZPID:-}" ]] && kill "$ZPID" 2>/dev/null || true
    [[ -n "${SPID:-}" ]] && kill "$SPID" 2>/dev/null || true
    rm -rf "$RUN_DIR"
}
trap cleanup EXIT
chmod 700 "$RUN_DIR"

export XDG_RUNTIME_DIR="$RUN_DIR"
export WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=${WLR_RENDERER:-pixman}
unset WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE DISPLAY

printf 'output HEADLESS-1 resolution 1920x1080\n' > "$RUN_DIR/sway.conf"
sway -c "$RUN_DIR/sway.conf" >"$RUN_DIR/sway.log" 2>&1 &
SPID=$!
for _ in $(seq 50); do
    sock=$(find "$RUN_DIR" -maxdepth 1 -name 'wayland-*' ! -name '*.lock' -print -quit)
    [[ -n "$sock" ]] && break
    sleep 0.1
done
[[ -n "${sock:-}" ]] || { echo "sway headless não iniciou:" >&2; cat "$RUN_DIR/sway.log" >&2; exit 1; }

WAYLAND_DISPLAY=$(basename "$sock") \
ZENITH_SOCKET_PATH="$RUN_DIR/zenith.sock" \
XDG_STATE_HOME="$RUN_DIR/state" \
RUST_LOG=${RUST_LOG:-info} \
    "$BIN" daemon "$ROOT/config/zenith/bar.luau" >"$RUN_DIR/zenith.log" 2>&1 &
ZPID=$!
sleep "$SETTLE"
kill -0 "$ZPID" 2>/dev/null || { echo "daemon saiu:" >&2; cat "$RUN_DIR/zenith.log" >&2; exit 1; }

rss=$(awk '/^VmRSS/{print $2}' "/proc/$ZPID/status")
hwm=$(awk '/^VmHWM/{print $2}' "/proc/$ZPID/status")
pss=$(awk '/^Pss:/{print $2}' "/proc/$ZPID/smaps_rollup")
pipeline=$(grep -qiE 'OpenGL ES 3.0 hardware acceleration initialized' "$RUN_DIR/zenith.log" && echo gles || echo shm)
LC_ALL=C awk -v r="$rss" -v h="$hwm" -v p="$pss" -v w="$WLR_RENDERER" -v g="$pipeline" \
    'BEGIN { printf "compositor=%s pipeline=%s VmRSS=%.1fMB VmHWM=%.1fMB PSS=%.1fMB\n", w, g, r/1024, h/1024, p/1024 }'
