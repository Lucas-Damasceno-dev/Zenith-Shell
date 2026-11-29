# Zenith Desktop Shell (Engine Base v3) — Developer Workflow
set shell := ["bash", "-c"]
cargo_bin := `if pkg-config --exists wayland-client >/dev/null 2>&1; then echo "cargo"; else echo "nix develop --command cargo"; fi`

# Default recipe: display available commands
default:
    @just --list

# Start the Zenith shell daemon
run config="config/zenith/bar.luau":
    cargo run -p zenith-cli -- daemon {{config}}

# Start the daemon with verbose debug tracing
dev config="config/zenith/bar.luau":
    RUST_LOG=zenith=debug,zenith_core=debug,zenith_wayland=debug cargo run -p zenith-cli -- daemon {{config}}

# Trigger sub-10ms instant hot-reload via UNIX socket
reload:
    {{cargo_bin}} run -q -p zenith-cli -- reload

# Toggle an overlay widget (Launcher, Settings, ScreenFrame)
toggle popup="Launcher":
    {{cargo_bin}} run -q -p zenith-cli -- toggle {{popup}}

# Open an overlay widget
open popup="Launcher":
    {{cargo_bin}} run -q -p zenith-cli -- open {{popup}}

# Dismiss current overlay
close:
    {{cargo_bin}} run -q -p zenith-cli -- close

# Inspect live daemon metrics (VmRSS, Luau Heap, Window state)
inspect:
    {{cargo_bin}} run -q -p zenith-cli -- inspect

# Single Compiler Gatekeeper: serialized cargo check via file lock to avoid lock contention
gate-check:
    flock -w 120 /tmp/zenith_cargo.lock {{cargo_bin}} check --workspace

# Single Compiler Gatekeeper: serialized cargo test via file lock
gate-test:
    flock -w 180 /tmp/zenith_cargo.lock {{cargo_bin}} test --workspace

# Single Compiler Gatekeeper: run headless off-screen test suites
gate-headless:
    flock -w 180 /tmp/zenith_cargo.lock {{cargo_bin}} test -p zenith-tests --test headless_suites -- --nocapture

# Single Compiler Gatekeeper: run hot-reload latency benchmarks (< 10ms SLA)
gate-bench:
    flock -w 180 /tmp/zenith_cargo.lock {{cargo_bin}} test -p zenith-tests --test bench_hot_reload -- --nocapture

# Single Compiler Gatekeeper: run VmRSS stability tests (< 15MB SLA)
gate-memory:
    flock -w 180 /tmp/zenith_cargo.lock {{cargo_bin}} test -p zenith-tests --test memory_vmrss -- --nocapture

# Type-check estrito de toda a shell Luau contra as definições do engine (zenith.d.luau)
# Sem luau-lsp no PATH usa `nix shell nixpkgs#luau-lsp` (~0,7 s com cache; não avalia o flake do repo)
luau-check:
    cd config/zenith && files=$(find . -name '*.luau' ! -name zenith.d.luau) && if command -v luau-lsp >/dev/null; then luau-lsp analyze --definitions=@zenith=zenith.d.luau $files; else nix shell nixpkgs#luau-lsp -c luau-lsp analyze --definitions=@zenith=zenith.d.luau $files; fi

# Lint Rust sem warnings (mesmo gate do CI)
lint:
    {{cargo_bin}} clippy --workspace --all-targets -- -D warnings

# Pipeline do CI: lint + testes Rust + type-check Luau + asserts estáticos
ci: lint test luau-check test-fast

# Fast-path for UI/Luau agents: static assertions without triggering Cargo locks
test-fast:
    python3 scripts/run-fast-tests.py

# Gate de worker (agy-delegate) para mudanças só em Luau: segundos, sem nix develop nem cargo
gate: luau-check test-fast

# Gate de worker para mudanças em Rust: só o crate alterado; Luau do próprio worktree (não do ~/.config/zenith)
gate-rust crate:
    ZENITH_CONFIG_DIR=$PWD/config/zenith nix develop --command cargo test -p {{crate}}

# Isolated per-agent fast-check: 100% parallel with zero lock contention
agent-check agent crate="":
    CARGO_TARGET_DIR=target/agents/{{agent}} {{cargo_bin}} check {{ if crate != "" { "-p " + crate } else { "" } }}

# Check cargo workspace without building binaries
check:
    {{cargo_bin}} check --workspace

# Run all workspace unit tests
test:
    {{cargo_bin}} test --workspace

# PNGs da barra (todos os presets) e de cada overlay com a paleta ativa, para revisão visual
# (dados de serviço fixos: nada da sessão real aparece). Ex.: just snapshots /tmp/zenith-snap
snapshots dir="target/snapshots":
    # Mesma fonte do daemon (appearance.fontUI do config.json; o teste não lê a config)
    ZENITH_FONT="${ZENITH_FONT:-$(python3 -c 'import json; print(json.load(open("config/zenith/config.json"))["appearance"].get("fontUI", "Inter"))')}" ZENITH_SNAPSHOT_DIR={{dir}} {{cargo_bin}} test -q -p zenith-tests --test visual_snapshots -- --ignored --nocapture

# Run IPC socket integration tests
test-ipc:
    {{cargo_bin}} test -p zenith-tests --test ipc_hot_reload -- --nocapture

# Benchmark Luau hot-reload sub-10ms latency
bench-reload:
    {{cargo_bin}} test -p zenith-tests --test bench_hot_reload -- --nocapture

# Run VmRSS memory leak and stability diagnostics
test-memory:
    {{cargo_bin}} test -p zenith-tests --test memory_vmrss -- --nocapture

# Memória real do daemon release num sway headless isolado (VmRSS/PSS; não toca a sessão atual)
measure-rss settle="5":
    {{cargo_bin}} build --release -p zenith-cli
    nix shell nixpkgs#sway -c ./scripts/measure-rss.sh target/release/zenith {{settle}}

# Smoke de uso diário: sway headless + D-Bus isolados, abre todo overlay, notificação real, serviços nativos
smoke:
    {{cargo_bin}} build --release -p zenith-cli
    nix shell nixpkgs#sway nixpkgs#grim nixpkgs#libnotify nixpkgs#dbus -c ./scripts/daily-smoke.sh target/release/zenith target/smoke

# Run entire QA test suite via nix develop
qa:
    nix develop --command cargo test --workspace -- --nocapture

# Desktop real: o zenith-shell.service roda ~/.local/bin/zenith -> target/release/zenith.
# Deploy rápido (perfil release-dev, LTO thin, codegen-units 16): ~1-2 min
deploy:
    {{cargo_bin}} build --profile release-dev -p zenith-cli
    nix develop --command sh -c 'b=target/release-dev/zenith; readelf -d "$b" | grep -q "$ZENITH_GL_RPATH" || { cp "$b" "$b.tmp" && patchelf --add-rpath "$ZENITH_GL_RPATH" "$b.tmp" && mv -f "$b.tmp" "$b"; }'
    mkdir -p target/release
    cp target/release-dev/zenith target/release/zenith.tmp && mv -f target/release/zenith.tmp target/release/zenith
    systemctl --user restart zenith-shell.service
    systemctl --user is-active zenith-shell.service

# Deploy release completo (perfil release com LTO fat, codegen-units 1): ~11 min
deploy-release:
    {{cargo_bin}} build --release -p zenith-cli
    nix develop --command sh -c 'b=target/release/zenith; readelf -d "$b" | grep -q "$ZENITH_GL_RPATH" || { cp "$b" "$b.tmp" && patchelf --add-rpath "$ZENITH_GL_RPATH" "$b.tmp" && mv -f "$b.tmp" "$b"; }'
    systemctl --user restart zenith-shell.service
    systemctl --user is-active zenith-shell.service

# Instalação manual (fora do Home Manager): binário em ~/.local/bin + units systemd do usuário
install:
    {{cargo_bin}} install --locked --path crates/zenith-cli --root ~/.local
    -systemctl --user disable --now zenith.service
    rm -f ~/.config/systemd/user/zenith.service
    install -Dm644 systemd/user/zenith-shell.service ~/.config/systemd/user/zenith-shell.service
    install -Dm644 systemd/user/zenith-cliphist.service ~/.config/systemd/user/zenith-cliphist.service
    systemctl --user daemon-reload
    systemctl --user enable --now zenith-shell.service zenith-cliphist.service

# Remove a instalação manual (binário e units)
uninstall:
    -systemctl --user disable --now zenith-shell.service zenith.service zenith-cliphist.service
    rm -f ~/.local/bin/zenith ~/.config/systemd/user/zenith-shell.service ~/.config/systemd/user/zenith.service ~/.config/systemd/user/zenith-cliphist.service
    systemctl --user daemon-reload

# Build optimized release binary
build:
    {{cargo_bin}} build --release -p zenith-cli

# Package and build via Nix Flake
nix-build:
    nix build .#zenith-shell

# Format codebase
fmt:
    cargo fmt --all

# Export project context slices to /tmp/zenith-context
dump-context:
    ./scripts/dump-and-run.sh --dump-only

# Rebuild release, export context slices, and run zenith
dump-and-run *args:
    ./scripts/dump-and-run.sh {{args}}
