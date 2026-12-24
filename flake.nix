{
  description = "Zenith-Shell (Engine Base v3) — Wayland Desktop Shell Framework in Rust + Luau";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs, ... }:
    let
      supportedSystems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs supportedSystems;
      # Versão única: workspace.package.version do Cargo.toml
      version = (nixpkgs.lib.importTOML ./Cargo.toml).workspace.package.version;
      runtimeLibsFor = pkgs: with pkgs; [
        wayland
        libxkbcommon
        vulkan-loader
        libGL
        dbus
        pipewire
        fontconfig
        freetype
      ];
    in
    {
      packages = forAllSystems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        rec {
          zenith-shell = pkgs.rustPlatform.buildRustPackage {
            pname = "zenith-shell";
            inherit version;
            src = ./.;

            cargoLock = {
              lockFile = ./Cargo.lock;
            };

            cargoBuildFlags = [ "-p" "zenith-cli" ];
            # Testes no perfil test (opt-level 2) em vez de release com LTO fat: mesmo código
            # verificado, sem recompilar o grafo inteiro com LTO só para o checkPhase.
            checkType = "debug";

            nativeBuildInputs = with pkgs; [
              pkg-config
            ];

            buildInputs = runtimeLibsFor pkgs;

            FONTCONFIG_FILE = pkgs.makeFontsConf {
              fontDirectories = [ pkgs.dejavu_fonts ];
            };

            nativeCheckInputs = with pkgs; [
              dejavu_fonts
              fontconfig
            ];

            postInstall = ''
              mkdir -p $out/share/zenith
              cp -r config/zenith/* $out/share/zenith/
              ln -sf $out/bin/zenith $out/bin/zenith-cli
            '';

            meta = with pkgs.lib; {
              description = "Zenith Desktop Shell (Engine Base v3) — Wayland Desktop Shell Framework in Rust + Luau";
              homepage = "https://github.com/Lucas-Damasceno-dev/Zenith-Shell";
              license = licenses.mit;
              platforms = platforms.linux;
              mainProgram = "zenith";
            };
          };

          default = zenith-shell;
        }
      );

      # `nix flake check`: build + testes do pacote, type-check Luau strict e asserts estáticos da shell
      checks = forAllSystems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          zenith-shell = self.packages.${system}.zenith-shell;
          luau-strict = pkgs.runCommand "zenith-luau-strict" { nativeBuildInputs = [ pkgs.luau-lsp ]; } ''
            cd ${./config/zenith}
            luau-lsp analyze --definitions=@zenith=zenith.d.luau $(find . -name '*.luau' ! -name zenith.d.luau)
            touch $out
          '';
          shell-static = pkgs.runCommand "zenith-shell-static" { nativeBuildInputs = [ (pkgs.python3.withPackages (ps: [ ps.pyyaml ])) ]; } ''
            cp -r ${./.}/tests ${./.}/config ${./.}/scripts ${./.}/nix ${./.}/systemd ${./.}/crates ${./.}/packaging ${./.}/.github ${./.}/docs ${./.}/Cargo.toml ${./.}/justfile ${./.}/flake.nix ${./.}/README.md ${./.}/AGENTS.md . && chmod -R u+w .
            python3 scripts/run-fast-tests.py
            touch $out
          '';
        }
      );

      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixpkgs-fmt);

      devShells = forAllSystems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          runtimeLibs = runtimeLibsFor pkgs;
        in
        {
          default = pkgs.mkShell {
            nativeBuildInputs = with pkgs; [
              cargo
              rustc
              rustfmt
              clippy
              rust-analyzer
              pkg-config
              just
              luau
              luau-lsp
              python3
              sccache
              patchelf
            ];
            buildInputs = runtimeLibs;
            LD_LIBRARY_PATH = pkgs.lib.makeLibraryPath runtimeLibs;
            # Cache de compilação compartilhado entre worktrees (agy-delegate): deps do registry
            # têm o mesmo caminho em todo worktree, então só os crates do workspace recompilam.
            RUSTC_WRAPPER = "sccache";
            # libEGL/libvulkan são carregados via dlopen: o `just deploy` grava este caminho no RUNPATH
            # do binário release (o serviço roda fora da devShell, sem LD_LIBRARY_PATH).
            ZENITH_GL_RPATH = pkgs.lib.makeLibraryPath [ pkgs.libGL pkgs.vulkan-loader ];
          };
        }
      );

      homeManagerModules.default = import ./nix/home-manager.nix { inherit self; };
      homeManagerModules.zenith-shell = self.homeManagerModules.default;
    };
}
