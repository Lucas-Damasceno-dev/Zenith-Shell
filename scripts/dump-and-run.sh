#!/usr/bin/env bash
set -eo pipefail
shopt -s globstar nullglob

TARGET_DIR="/tmp/zenith-context"

# 1. Compilar release
echo "==> Compilando release via nix develop..."
nix develop --command cargo build --release

# 2. Recriar diretório de contexto
rm -rf "$TARGET_DIR"
mkdir -p "$TARGET_DIR"
echo "==> Gerando arquivos de contexto em $TARGET_DIR/..."

# 3. Exportar slices de código
tail -n +1 Cargo.toml flake.nix justfile nix/*.nix crates/*/Cargo.toml PKGBUILD systemd/**/*.service bin/* > "$TARGET_DIR/01-build-system.txt"
tail -n +1 crates/zenith-core/src/**/*.rs crates/zenith-layout/src/**/*.rs > "$TARGET_DIR/02-core-layout.txt"
tail -n +1 crates/zenith-render/src/**/*.rs > "$TARGET_DIR/03-render.txt"
tail -n +1 crates/zenith-runtime/src/**/*.rs > "$TARGET_DIR/04-runtime.txt"
tail -n +1 crates/zenith-services/src/**/*.rs > "$TARGET_DIR/05-services.txt"
tail -n +1 crates/zenith-wayland/src/**/*.rs > "$TARGET_DIR/06-wayland.txt"
tail -n +1 crates/zenith-cli/src/**/*.rs > "$TARGET_DIR/07-cli.txt"
tail -n +1 config/zenith/**/*.luau config/zenith/*.{luau,json,md} config/hypr/*.conf > "$TARGET_DIR/08-config-zenith.txt"
tail -n +1 tests/**/*.rs > "$TARGET_DIR/09-integration-tests.txt"

echo "==> Arquivos gerados:"
wc -l "$TARGET_DIR"/*.txt

if [[ "${1:-}" == "--dump-only" ]]; then
  echo "==> Modo --dump-only: concluído sem iniciar binário."
  exit 0
fi

# 4. Finalizar instâncias existentes e iniciar binário release
echo "==> Reiniciando zenith..."
pkill -x zenith 2>/dev/null || killall -q zenith-cli 2>/dev/null || true
exec ./target/release/zenith "$@"
