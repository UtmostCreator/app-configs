# TODO(niri-trial): pending test and removal, see T-0032.
# The desktop shell: bar, dock, notifications and tray (ADR-0013). It starts
# with every Niri session, from the unit that the Dux package ships.
# Lock, idle, sleep, clipboard history and polkit keep their own programs.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  # An application gets a scope of its own in app.slice, so it does not stop
  # when Dux restarts. Dux names the scope after the application.
  launch = "systemd-run --user --scope --collect --quiet --slice=app.slice --";
  terminal = pkgs.writeShellApplication {
    name = "dux-terminal";
    text = ''exec ${launch} ghostty "$@"'';
  };
  # Only the first start uses this. Pins and the wallpaper changed later stay.
  firstSession = pkgs.writeText "dux-session.json" (
    builtins.toJSON {
      configVersion = 7;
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
in
{
  home.packages = [
    pkgs.dux-shell
    pkgs.quickshell # Dux starts it by name, from PATH.
    pkgs.libnotify # Dux calls notify-send for the critical battery warning.
    # Without this theme Dux finds no application icon at all: GTK names
    # Adwaita, and Qt does not go on to hicolor when that is missing.
    pkgs.adwaita-icon-theme
  ];

  systemd.user.packages = [ pkgs.dux-shell ];
  xdg.configFile = {
    "systemd/user/graphical-session.target.wants/dms.service".source =
      "${pkgs.dux-shell}/lib/systemd/user/dms.service";
    # session.slice, as swayidle in home.nix: a workload that reaches the
    # app.slice ceiling must not take the bar with it.
    "systemd/user/dms.service.d/50-app-configs.conf".text = ''
      [Service]
      Slice=session.slice
      Environment=DMS_DISABLE_POLKIT=1
      Environment=DMS_DISABLE_MATUGEN=1
      Environment=TERMINAL=${lib.getExe terminal}
    '';
    "dms/clsettings.json".text = builtins.toJSON { disabled = true; };
    # Read-only on purpose: change it here, not in the settings window of Dux.
    "dms/settings.json".text = builtins.toJSON {
      launchPrefix = launch;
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
      clockFormat = "24h"; # Every time that Dux shows.
      batteryNotifyLow = true; # At 20%. The warning at 10% is on by default.
      dockConfigs = [
        {
          id = "dock";
          name = "Dock";
          enabled = true;
          position = 1; # Bottom in Dux 2.1.2.
          mode = "compact";
          autoHide = true;
          magnification = true;
          # One icon for each application, as on Windows 11: a right click
          # lists its windows, each with a close button, and "Close All".
          groupByApp = true;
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
            {
              id = "runningApps";
              enabled = true;
              runningAppsGroupByApp = true;
            }
          ];
          centerWidgets = [ ];
          # From what you rarely look at to what you look at often.
          rightWidgets = [
            "systemTray"
            # Dux 2.2.1 leaves the old CPU, memory and network widgets blank.
            {
              id = "sysmon";
              enabled = true;
              popout = "processes";
              metrics = [
                {
                  device = "cpu";
                  vals = [
                    "usage"
                    "temp"
                  ];
                }
                {
                  device = "memory";
                  vals = [ "used" ];
                }
                {
                  device = "net";
                  vals = [
                    "down"
                    "up"
                  ];
                }
              ];
            }
            # Without an icon of its own this button is a gear. The icon for
            # screen sharing stays on: it takes the place of the gear.
            {
              id = "controlCenterButton";
              enabled = true;
              showNetworkIcon = false;
              showVpnIcon = false;
              showBluetoothIcon = false;
              showAudioIcon = false;
            }
            "notificationButton"
            "battery"
            "clock"
          ];
        }
      ];
    };
  };

  home.activation.seedDuxSession = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    session=${lib.escapeShellArg "${config.xdg.stateHome}/dms/session.json"}
    if [[ ! -e "$session" && ! -L "$session" ]]; then
      run install -D -m 600 ${firstSession} "$session"
    fi
  '';
}
