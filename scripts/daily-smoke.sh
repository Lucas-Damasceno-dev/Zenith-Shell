#!/usr/bin/env bash
# Smoke test de uso diário num compositor wlroots headless (sway), isolado da sessão atual:
# runtime dir, socket IPC, estado (storage.json) e barramento D-Bus de sessão próprios
# (o daemon de notificações não disputa o barramento real). Sem HYPRLAND_INSTANCE_SIGNATURE:
# nenhum dispatch chega ao Hyprland de verdade.
#
# Abre cada overlay pelo IPC, fotografa (grim), envia notificação real, consulta os serviços
# nativos via `zenith eval` e falha se o log tiver ERROR/panic ou se o daemon morrer.
#
# Uso: scripts/daily-smoke.sh [binário] [diretório de saída]
set -euo pipefail

BIN=$(realpath "${1:-target/release/zenith}")
OUT=$(realpath -m "${2:-target/smoke}")
ROOT=$(cd "$(dirname "$0")/.." && pwd)

[[ -x "$BIN" ]] || { echo "binário não encontrado: $BIN (rode: cargo build --release -p zenith-cli)" >&2; exit 1; }
for c in sway grim notify-send dbus-run-session; do
    command -v "$c" >/dev/null || { echo "$c ausente: nix shell nixpkgs#sway nixpkgs#grim nixpkgs#libnotify nixpkgs#dbus -c $0 $*" >&2; exit 1; }
done

# Ambiente isolado ANTES do barramento: serviços ativados por D-Bus (portal, kdeconnectd...) herdam
# o ambiente do dbus-daemon — sem isto eles se conectavam ao Hyprland/Wayland reais da sessão.
if [[ -z "${ZENITH_SMOKE_INNER:-}" ]]; then
    RUN_DIR=$(mktemp -d)
    chmod 700 "$RUN_DIR"
    export XDG_RUNTIME_DIR="$RUN_DIR" ZENITH_SMOKE_RUN_DIR="$RUN_DIR"
    unset WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE DISPLAY DBUS_SESSION_BUS_ADDRESS
    # stdio em arquivo: serviço ativado que sobreviva não prende o pipe de quem chamou
    ZENITH_SMOKE_INNER=1 dbus-run-session -- "$0" "$BIN" "$OUT" >"$RUN_DIR/smoke.out" 2>&1 </dev/null && rc=0 || rc=$?
    cat "$RUN_DIR/smoke.out"
    rm -rf "$RUN_DIR"
    exit $rc
fi

rm -rf "$OUT" && mkdir -p "$OUT"
RUN_DIR="$ZENITH_SMOKE_RUN_DIR"
cleanup() {
    [[ -n "${ZPID:-}" ]] && kill "$ZPID" 2>/dev/null || true
    [[ -n "${SPID:-}" ]] && kill "$SPID" 2>/dev/null || true
    # Encerra o que o barramento isolado ativou (kdeconnectd, portais): mesmo DBUS_SESSION_BUS_ADDRESS
    for e in /proc/[0-9]*/environ; do
        pid=${e#/proc/}; pid=${pid%/environ}
        [[ "$pid" == "$$" ]] && continue
        grep -qzx "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" "$e" 2>/dev/null && kill "$pid" 2>/dev/null || true
    done
    cp -f "$RUN_DIR/zenith.log" "$OUT/zenith.log" 2>/dev/null || true
}
trap cleanup EXIT

export WLR_BACKENDS=headless WLR_LIBINPUT_NO_DEVICES=1 WLR_RENDERER=${WLR_RENDERER:-pixman}

printf 'output HEADLESS-1 resolution 1366x768\n' > "$RUN_DIR/sway.conf"
sway -c "$RUN_DIR/sway.conf" >"$RUN_DIR/sway.log" 2>&1 &
SPID=$!
for _ in $(seq 50); do
    sock=$(find "$RUN_DIR" -maxdepth 1 -name 'wayland-*' ! -name '*.lock' -print -quit)
    [[ -n "$sock" ]] && break
    sleep 0.1
done
[[ -n "${sock:-}" ]] || { echo "sway headless não iniciou:" >&2; cat "$RUN_DIR/sway.log" >&2; exit 1; }
export WAYLAND_DISPLAY=$(basename "$sock")
export ZENITH_SOCKET_PATH="$RUN_DIR/zenith.sock" XDG_STATE_HOME="$RUN_DIR/state"

RUST_LOG=${RUST_LOG:-info} "$BIN" daemon "$ROOT/config/zenith/bar.luau" >"$RUN_DIR/zenith.log" 2>&1 &
ZPID=$!
for _ in $(seq 50); do [[ -S "$ZENITH_SOCKET_PATH" ]] && break; sleep 0.1; done
sleep 2

fail=0
alive() { kill -0 "$ZPID" 2>/dev/null || { echo "FALHA: daemon morreu ($1)"; tail -30 "$RUN_DIR/zenith.log"; exit 1; }; }
z() { "$BIN" "$@" 2>&1; }
check() { # check <rótulo> <código Luau que retorna string "ok" ou motivo>
    local r; r=$(z eval "$2" | tail -1)
    if [[ "$r" == *ok* ]]; then echo "ok    $1"; else echo "FALHA $1: $r"; fail=1; fi
}

alive "boot"
grim "$OUT/00-bar.png"

# 1. Cada overlay abre, desenha e fecha sem derrubar o daemon
for f in "$ROOT"/config/zenith/overlays/*.luau; do
    name=$(basename "$f" .luau)
    case "$name" in LockScreen) continue ;; esac   # bloqueio testado à parte (exige PAM para sair)
    z open "$name" >/dev/null
    sleep 0.7
    alive "open $name"
    echo "$name $(awk '/^VmRSS/{print $2}' "/proc/$ZPID/status")" >>"$OUT/rss-per-overlay.txt"
    grim "$OUT/ovl-$name.png" 2>/dev/null || true
    z close >/dev/null
    sleep 0.2
done
echo "ok    $(ls "$OUT"/ovl-*.png | wc -l) overlays abertos e fotografados"

# 2. Notificação real pelo D-Bus: daemon recebe, lista e mostra toast
notify-send -a smoke "Zenith smoke" "notificação de teste"
sleep 1
grim "$OUT/10-toast.png"
check "notificação recebida" 'local n = Zenith.Services.Notifications(); for _, x in ipairs(n) do if x.summary == "Zenith smoke" then return "ok" end end; return "não listada (" .. #n .. ")"'

# 3. Serviços nativos (M34) expostos e com tipos certos
check "AudioSource"  'local s = Zenith.Services.AudioSource(); return if type(s.volume) == "number" and type(s.muted) == "boolean" then "ok" else "tipos"'
check "AudioStreams" 'return if type(Zenith.Services.AudioStreams()) == "table" then "ok" else "tipo"'
check "BluetoothScan promessa" 'local p = Zenith.Services.BluetoothScan(1); return if type(p) == "table" and p.andThen then "ok" else "sem Promise"'
check "WifiRescan promessa" 'local p = Zenith.Services.WifiRescan(); return if type(p) == "table" and p.andThen then "ok" else "sem Promise"'
check "HyprKeyword fora do Hyprland" 'return if Zenith.Services.HyprKeyword("animations:enabled", "true") == false then "ok" else "devia falhar sem Hyprland"'
check "Store ida e volta" 'Zenith.Storage.set("ephemeral:smoke", 42); return if Zenith.Storage.get("ephemeral:smoke") == 42 then "ok" else "storage"'

# 4. Launcher: busca filtra e Enter não derruba
z open Launcher >/dev/null; sleep 0.5
check "Launcher busca" 'local r = Zenith.Services.Launcher("foot", 5); return if type(r) == "table" then "ok" else "tipo"'
grim "$OUT/20-launcher.png"; z close >/dev/null; alive "launcher"

# 5. Recarga a quente da barra
z reload >/dev/null; sleep 1; alive "reload"

# 6. CPU ociosa: 10 s sem interação (só o tick de 1 s da barra deveria acordar o daemon)
ticks() { awk '{print $14 + $15}' "/proc/$ZPID/stat"; }
hz=$(getconf CLK_TCK); t0=$(ticks); sleep 10; t1=$(ticks)
echo "info  CPU ociosa: $(awk -v d=$((t1 - t0)) -v hz="$hz" 'BEGIN { printf "%.1f%%", d * 100 / (hz * 10) }') em 10 s"

# 7. Log: nenhum ERROR/panic
if grep -nE "ERROR|panicked|stack traceback" "$RUN_DIR/zenith.log" >"$OUT/errors.txt"; then
    echo "FALHA log com erros ($(wc -l <"$OUT/errors.txt")):"; sed -E 's/\x1b\[[0-9;]*m//g' "$OUT/errors.txt" | head -20; fail=1
else
    echo "ok    log sem ERROR/panic"
fi
rss=$(awk '/^VmRSS/{print $2}' "/proc/$ZPID/status")
echo "info  VmRSS=$((rss / 1024))MB  capturas em $OUT"
exit $fail
