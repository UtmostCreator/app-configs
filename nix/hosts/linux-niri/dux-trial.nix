# TODO(niri-trial): pending test and removal, see T-0032.
{ pkgs }:
let
  settings = pkgs.writeText "dux-trial-settings.json" (
    builtins.toJSON {
      loginctlLockIntegration = false;
      customPowerActionLock = ''${pkgs.systemd}/bin/loginctl lock-session "$XDG_SESSION_ID"'';
      # The Niri profile delegates idle locking and display power to swayidle.
      acLockTimeout = 0;
      batteryLockTimeout = 0;
      acMonitorTimeout = 0;
      batteryMonitorTimeout = 0;
      acPostLockMonitorTimeout = 0;
      batteryPostLockMonitorTimeout = 0;
      lockScreenPowerOffMonitorsOnLock = false;
      # Sleep belongs to swayidle and logind too. These keys as in
      # gvolpe/nix-config, home/programs/dux/settings.json at 79cd1758.
      acSuspendTimeout = 0;
      batterySuspendTimeout = 0;
      lockBeforeSuspend = false;
      lockAtStartup = false;
      fadeToLockEnabled = false;
      syncModeWithPortal = false;
      dockConfigs = [
        {
          id = "dock";
          name = "Dock";
          enabled = true;
          position = 1; # Bottom in Dux 2.1.2.
          mode = "compact";
          autoHide = true;
          magnification = true;
        }
      ];
      barConfigs = [
        {
          id = "default";
          name = "Taskbar";
          enabled = true;
          position = 0; # Top in Dux 2.1.2.
          screenPreferences = [ "all" ];
          leftWidgets = [
            "workspaceSwitcher"
            "runningApps"
          ];
          centerWidgets = [ ];
          rightWidgets = [
            "systemTray"
            "notificationButton"
            "controlCenterButton"
            "memUsage"
            "cpuUsage"
            "cpuTemp"
            "network_speed_monitor"
            "battery"
            "clock"
          ];
        }
      ];
    }
  );
  clipboard = pkgs.writeText "dux-trial-clsettings.json" (builtins.toJSON { disabled = true; });
  dockPins = pkgs.writeText "dux-trial-session.json" (
    builtins.toJSON {
      configVersion = 7;
      terminalOverride = "ghostty";
      # Follow the order in docs/platforms/windows/taskbar-pins.yaml for apps available on Niri.
      dockPins.dock = [
        "yazi"
        "code"
        "com.mitchellh.ghostty"
        "brave-browser"
        "org.keepassxc.KeePassXC"
      ];
    }
  );
  session = pkgs.writeShellApplication {
    name = "niri-dux-trial-session";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.dux-shell
      pkgs.quickshell
    ];
    text = ''
      umask 077
      export HOME="''${RUNTIME_DIRECTORY:?Run via niri-dux-trial}"
      export XDG_CONFIG_HOME="$HOME/config" XDG_CACHE_HOME="$HOME/cache"
      export XDG_DATA_HOME="$HOME/data" XDG_STATE_HOME="$HOME/state"
      export DMS_DISABLE_POLKIT=1 DMS_DISABLE_MATUGEN=1 GSETTINGS_BACKEND=memory
      mkdir -p "$XDG_CONFIG_HOME/dms" "$XDG_CONFIG_HOME/niri" "$XDG_CACHE_HOME" "$XDG_DATA_HOME" "$XDG_STATE_HOME/dms"
      # Dux runs niri validate with this temporary XDG_CONFIG_HOME.
      install -m 600 ${./config.kdl} "$XDG_CONFIG_HOME/niri/config.kdl"
      install -m 600 ${settings} "$XDG_CONFIG_HOME/dms/settings.json"
      install -m 600 ${clipboard} "$XDG_CONFIG_HOME/dms/clsettings.json"
      install -m 600 ${dockPins} "$XDG_STATE_HOME/dms/session.json"
      exec dms run
    '';
  };
in
pkgs.writeShellApplication {
  name = "niri-dux-trial";
  runtimeInputs = [ pkgs.systemd ];
  text = ''
    case "''${1:-}" in
      --version) exec ${pkgs.dux-shell}/bin/dms version ;;
      -h|--help) printf '%s\n' 'Usage: niri-dux-trial [--version]' 'Stop: systemctl --user stop niri-dux-trial.service'; exit 0 ;;
      "") ;;
      *) printf '%s\n' 'Usage: niri-dux-trial [--version]' >&2; exit 2 ;;
    esac

    if [[ ''${XDG_CURRENT_DESKTOP:-} != niri || ! -S ''${NIRI_SOCKET:-} ||
          -z ''${WAYLAND_DISPLAY:-} || -z ''${XDG_SESSION_ID:-} ]]; then
      printf '%s\n' 'Start the trial from a terminal inside the installed Niri session.' >&2
      exit 1
    fi
    notification_owner=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus \
      org.freedesktop.DBus NameHasOwner s org.freedesktop.Notifications)
    if [[ $notification_owner != 'b false' ]]; then
      printf '%s\n' 'The session already has a notification provider.' >&2
      exit 1
    fi

    exec systemd-run --user --collect --unit=niri-dux-trial --property=Type=exec \
      --property=RuntimeDirectory=niri-dux-trial --property=RuntimeDirectoryMode=0700 \
      --setenv="PATH=$PATH" --setenv="XDG_SESSION_ID=$XDG_SESSION_ID" \
      --setenv="WAYLAND_DISPLAY=$WAYLAND_DISPLAY" --setenv="NIRI_SOCKET=$NIRI_SOCKET" \
      --setenv=XDG_CURRENT_DESKTOP=niri --setenv=XDG_SESSION_TYPE=wayland \
      --setenv="XDG_DATA_DIRS=''${XDG_DATA_HOME:-$HOME/.local/share}:''${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" \
      ${session}/bin/niri-dux-trial-session
  '';
}
