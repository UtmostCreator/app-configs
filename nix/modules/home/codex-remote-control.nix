{
  config,
  lib,
  pkgs,
  ...
}:
# Codex remote control: keep the app-server daemon running and say when this
# machine needs pairing. Logic lives in scripts/codex-remote-control-check.sh,
# tested by tests/bash/codex-remote-control-check.bats.
#
#   codex-remote-control.service  oneshot check. It reads the daemon's own
#     records (remoteControlEnabled, pid with boot id and start time, control
#     socket) and does nothing when the daemon is healthy or turned off. Only
#     a down daemon gets `codex remote-control start --json`; pairing state is
#     refreshed that way at most every 6 hours. KillMode=process keeps a
#     forked daemon alive after the oneshot exits, inside this unit's cgroup,
#     so closing or OOM-killing a terminal does not take remote control down.
#     Notifies once when the status stops being "connected". Memory caps and
#     the slice come from ai-cli-updates.nix and gui.nix drop-ins.
#   codex-remote-control.timer    every 10 minutes. A calendar timer: the
#     hand-made OnUnitActiveSec timer it replaces (every 2 minutes, always
#     calling `start`) is the kind that stopped rescheduling after a reload.
#   activation step               after every switch (first setup included):
#     start the service now, then run `codex remote-control pair` when not
#     connected and someone is at the terminal, else print that command.
#
# Track it with:
#   systemctl --user list-timers codex-remote-control.timer
#   journalctl --user -u codex-remote-control.service
#   cat ~/.local/state/codex-remote-control/status
let
  home = config.home.homeDirectory;
  codexBin = "${home}/.local/bin/codex";
  check = pkgs.writeShellScriptBin "codex-remote-control-check" ''
    export PATH=${home}/.local/bin:${
      lib.makeBinPath [
        pkgs.coreutils
        pkgs.gawk
        pkgs.gnused
        pkgs.jq
        pkgs.libnotify
        pkgs.systemd
      ]
    }:$PATH
    export CODEX_BIN=${codexBin}
    exec ${pkgs.bash}/bin/bash ${pkgs.writeText "codex-remote-control-check.sh" (builtins.readFile ./scripts/codex-remote-control-check.sh)} "$@"
  '';

  # The units used to be hand-made files in ~/.config/systemd/user. Let Home
  # Manager replace them instead of aborting activation on "file in the way".
  takeOver =
    lib.genAttrs
      [
        "systemd/user/codex-remote-control.service"
        "systemd/user/codex-remote-control.timer"
        "systemd/user/default.target.wants/codex-remote-control.service"
        "systemd/user/timers.target.wants/codex-remote-control.timer"
      ]
      (_: {
        force = true;
      });
in
lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
  home.packages = [ check ];

  systemd.user.services.codex-remote-control = {
    Unit = {
      Description = "Ensure the Codex app-server daemon is running with remote control";
      Wants = [ "network-online.target" ];
      After = [ "network-online.target" ];
      ConditionPathExists = codexBin;
    };
    Service = {
      Type = "oneshot";
      KillMode = "process";
      ExecStart = "${check}/bin/codex-remote-control-check --notify";
      TimeoutStartSec = "2min";
      StandardInput = "null";
    };
    Install.WantedBy = [ "default.target" ];
  };

  systemd.user.timers.codex-remote-control = {
    Unit.Description = "Check the Codex remote-control daemon every 10 minutes";
    Timer = {
      OnCalendar = "*:0/10";
      AccuracySec = "15s";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };

  xdg.configFile = takeOver;

  home.activation.codexRemoteControl = lib.hm.dag.entryAfter [ "reloadSystemd" ] ''
    if [ -x "${codexBin}" ] && [ -z "''${DRY_RUN:-}" ]; then
      ${check}/bin/codex-remote-control-check --setup || true
    fi
  '';
}
