{ self, ... }:
{ config, pkgs, lib, ... }:

with lib;

let
  cfg = config.programs.zenith-shell;
  system = pkgs.stdenv.hostPlatform.system;

  zenith-pkg = (self.packages.${system}.zenith-shell or pkgs.zenith-shell);

  # Ferramentas chamadas pelo engine. Hyprland NÃO entra aqui: vem do compositor do sistema
  # (programs.hyprland no NixOS) — instalar outra cópia em home.packages divergia de versão.
  runtimeDeps = with pkgs; [
    wireplumber # wpctl (volume/mute)
    wl-clipboard
    cliphist
    grim
    slurp
    wf-recorder
    brightnessctl
    curl # WeatherService (Open-Meteo HTTPS)
    libnotify # notify-send
    networkmanager # nmcli
    udisks2 # udisksctl
    xdg-utils # xdg-open
    coreutils
    procps # pkill
    bash
    fd
    glib # gio
  ];
in
{
  options.programs.zenith-shell = {
    enable = mkEnableOption "Zenith-Shell (Engine Base v3) — Wayland Desktop Shell in Rust + Luau";

    package = mkOption {
      type = types.package;
      default = zenith-pkg;
      description = "Zenith shell package to install";
    };

    devPath = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "/home/lucas/Documents/03_Desenvolvimento/code/projects/personal/portfolio/desktop/Zenith-Shell/config/zenith";
      description = "Absolute path to local mutable Zenith repository config directory for sub-10ms hot-reload via mkOutOfStoreSymlink.";
    };

    configDir = mkOption {
      type = types.nullOr types.path;
      default = ../config/zenith;
      description = "Path to Zenith declarative Luau configurations";
    };

    enableLiveSymlink = mkOption {
      type = types.bool;
      default = true;
      description = "Symlink config directly into ~/.config/zenith for sub-10ms live iteration without rebuilding";
    };

    enableSystemd = mkOption {
      type = types.bool;
      default = true;
      description = "Enable systemd user service for Zenith Shell";
    };

    enableClipboardHistory = mkOption {
      type = types.bool;
      default = true;
      description = "Serviço systemd do histórico de clipboard (wl-paste --watch cliphist store) usado pelo overlay Clipboard";
    };
  };

  config = mkIf cfg.enable {
    home.packages = [ cfg.package ] ++ runtimeDeps;

    xdg.configFile."zenith" = mkIf (cfg.devPath != null || cfg.configDir != null) {
      source =
        if cfg.enableLiveSymlink && cfg.devPath != null then
          config.lib.file.mkOutOfStoreSymlink cfg.devPath
        else if cfg.configDir != null then
          cfg.configDir
        else
          "${cfg.package}/share/zenith";
      recursive = !(cfg.enableLiveSymlink && cfg.devPath != null);
    };

    systemd.user.services.zenith-shell = mkIf cfg.enableSystemd {
      Unit = {
        Description = "Zenith Desktop Shell (Engine Base v3)";
        After = [ "graphical-session.target" "hyprland-session.target" ];
        PartOf = [ "graphical-session.target" ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };
      Service = {
        Type = "simple";
        ExecStart = "${cfg.package}/bin/zenith daemon ${config.home.homeDirectory}/.config/zenith/bar.luau";
        ExecReload = "${cfg.package}/bin/zenith reload";
        Restart = "on-failure";
        RestartSec = 2;
        Slice = "session.slice";
        # Margem sobre o RSS real medido (scripts/measure-rss.sh); MemoryHigh aciona reclaim antes do kill.
        MemoryMax = "256M";
        MemoryHigh = "192M";
        CPUWeight = 200;
        Environment = [
          "PATH=${cfg.package}/bin:${lib.makeBinPath runtimeDeps}:/run/current-system/sw/bin:/etc/profiles/per-user/%u/bin"
          "ZENITH_CONFIG_DIR=${config.home.homeDirectory}/.config/zenith"
          "MALLOC_ARENA_MAX=2"
        ];
      };
      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };

    systemd.user.services.zenith-cliphist = mkIf cfg.enableClipboardHistory {
      Unit = {
        Description = "Zenith-Shell Clipboard History Watcher";
        After = [ "graphical-session.target" ];
        PartOf = [ "graphical-session.target" ];
        ConditionEnvironment = "WAYLAND_DISPLAY";
      };
      Service = {
        Type = "simple";
        ExecStart = "${pkgs.bash}/bin/bash -c '${pkgs.wl-clipboard}/bin/wl-paste --type text --watch ${pkgs.cliphist}/bin/cliphist store & ${pkgs.wl-clipboard}/bin/wl-paste --type image --watch ${pkgs.cliphist}/bin/cliphist store & wait'";
        Restart = "on-failure";
        RestartSec = 3;
      };
      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };
  };
}
