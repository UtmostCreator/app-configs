{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.myConfig.memoryPressureMonitor;
  monitor = pkgs.writeShellApplication {
    name = "memory-pressure-monitor";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.libnotify
      pkgs.python3
      pkgs.systemd
    ];
    text = ''
      monitor_program=${./scripts/memory-pressure-monitor.py}
      set -- ${
        lib.escapeShellArgs (
          [
            "--swap"
            cfg.expectedSwap
            "--unit-dir"
            "${config.xdg.configHome}/systemd/user"
          ]
          ++ lib.concatMap (device: [
            "--swap-device"
            device
          ]) cfg.swapDevices
        )
      } "$@"
      ${builtins.readFile ./scripts/memory-pressure-monitor.sh}
    '';
  };
in
{
  options.myConfig.memoryPressureMonitor = {
    enable = lib.mkEnableOption "the Linux warn-only memory pressure monitor";
    expectedSwap = lib.mkOption {
      type = lib.types.enum [
        "unknown"
        "present"
        "absent"
      ];
      default = "unknown";
      description = "Host swap policy. Present requires active swap, and absent declares an intentionally swap-free host.";
    };
    swapDevices = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Expected active swap devices or files. Device aliases are resolved against the kernel's active entries. An absent swap policy ignores this list.";
    };
  };

  config = lib.mkIf (pkgs.stdenv.hostPlatform.isLinux && cfg.enable) {
    systemd.user.services.memory-pressure-monitor = {
      Unit.Description = "Sample Linux memory pressure and report anomalies";
      Service = {
        Type = "oneshot";
        ExecStart = "${monitor}/bin/memory-pressure-monitor";
        TimeoutStartSec = "45s";
        UMask = "0077";
        NoNewPrivileges = true;
      };
    };

    systemd.user.timers.memory-pressure-monitor = {
      Unit.Description = "Sample memory pressure once a minute";
      Timer = {
        OnStartupSec = "1min";
        OnUnitActiveSec = "1min";
        AccuracySec = "1s";
      };
      Install.WantedBy = [ "timers.target" ];
    };
  };
}
