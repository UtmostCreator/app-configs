{
  config,
  lib,
  pkgs,
  ...
}:
# Keeps the claude-remote-control@<project> servers running, so this machine
# stays selectable in the Claude app's Code tab. The template unit itself is
# hand-installed in ~/.config/systemd/user (see ai-cli-updates.nix for its
# drop-ins); this module only watches it.
#
# Regression (2026-11-24): a Home Manager switch restarted the changed
# app-terminals.slice, which stopped every service inside it. Restart=always
# does not undo a deliberate stop, so the servers stayed down for days. The
# slice now keeps running across switches (X-SwitchMethod in
# terminal-memory-limits.nix); this watchdog is the second layer for any
# other stop.
#
# Logic lives in scripts/claude-remote-control-watchdog.sh, tested by
# tests/bash/claude-remote-control-watchdog.bats. Track it with:
#   systemctl --user list-timers claude-remote-control-watchdog.timer
#   journalctl --user -u claude-remote-control-watchdog.service
let
  home = config.home.homeDirectory;
  watchdog = pkgs.writeShellScriptBin "claude-remote-control-watchdog" ''
    export PATH=${
      lib.makeBinPath [
        pkgs.coreutils
        pkgs.libnotify
        pkgs.systemd
      ]
    }:$PATH
    exec ${pkgs.bash}/bin/bash ${pkgs.writeText "claude-remote-control-watchdog.sh" (builtins.readFile ./scripts/claude-remote-control-watchdog.sh)} "$@"
  '';
in
lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
  home.packages = [ watchdog ];

  systemd.user.services.claude-remote-control-watchdog = {
    Unit = {
      Description = "Start Claude Remote Control servers that are down";
      ConditionPathIsDirectory = "${home}/.config/systemd/user/claude-remote-control.target.wants";
    };
    Service = {
      Type = "oneshot";
      ExecStart = "${watchdog}/bin/claude-remote-control-watchdog --notify";
    };
  };

  # A calendar timer, not OnUnitActiveSec: monotonic timers here stopped
  # rescheduling after a reload (see ai-cli-updates.nix).
  systemd.user.timers.claude-remote-control-watchdog = {
    Unit.Description = "Check Claude Remote Control servers every 5 minutes";
    Timer = {
      OnCalendar = "*:0/5";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };

  # Recover straight after a switch instead of waiting up to 5 minutes. Never
  # fails the activation: a failed start is reported and the timer retries.
  home.activation.claudeRemoteControlWatchdog = lib.hm.dag.entryAfter [ "reloadSystemd" ] ''
    if [ -d "${home}/.config/systemd/user/claude-remote-control.target.wants" ]; then
      run ${watchdog}/bin/claude-remote-control-watchdog || true
    fi
  '';
}
