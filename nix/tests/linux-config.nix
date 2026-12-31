# Evaluate the declarations here. The guest tests exercise the running system.
{
  self,
  pkgs,
  username,
}:
let
  inherit (pkgs) lib;
  niri = self.nixosConfigurations.linux-niri;
  dropIn = home: home.xdg.configFile."systemd/user/app.slice.d/50-memory-limit.conf".text;
  desktop = dropIn self.homeConfigurations.linux-desktop.config;
  lines = lib.splitString "\n" desktop;
  settings = name: builtins.filter (lib.hasPrefix "${name}=") lines;

  audit =
    name:
    let
      user = self.homeConfigurations.${name}.config.systemd.user;
      timer = user.timers.repo-audit;
      service = user.services.repo-audit.Service;
      script = lib.head service.ExecStart;
      paths = builtins.filter (lib.hasPrefix "PATH=") service.Environment;
    in
    assert timer.Install.WantedBy == [ "timers.target" ];
    assert timer.Timer.Persistent;
    assert builtins.match "(Mon|Tue|Wed|Thu|Fri|Sat|Sun) .+" timer.Timer.OnCalendar != null;
    assert service.Type == "oneshot" && service.ExecStart == [ script ];
    assert lib.hasPrefix "/nix/store/" script;
    assert builtins.length paths == 1;
    ''
      (
        echo "Checking ${name}"
        test -x ${lib.escapeShellArg script}
        export ${lib.escapeShellArg (lib.head paths)}
        for tool in chezmoi nix systemctl notify-send; do
          type -P "$tool" || { echo "Missing $tool in ${name}" >&2; exit 1; }
        done
      )
    '';

  # Model the stock WSL module's options and its competing default user.
  wslWith =
    module:
    (lib.evalModules {
      modules = [
        {
          config._module.args.pkgs = pkgs;
          options.wsl.defaultUser = lib.mkOption { type = lib.types.str; };
          options.wsl.extraBin = lib.mkOption {
            type = lib.types.listOf (
              lib.types.submodule (
                { config, ... }: {
                  options.src = lib.mkOption { type = lib.types.str; };
                  options.name = lib.mkOption {
                    type = lib.types.str;
                    default = baseNameOf config.src;
                  };
                  options.copy = lib.mkOption {
                    type = lib.types.bool;
                    default = false;
                  };
                }
              )
            );
            default = [ ];
          };
        }
        { wsl.defaultUser = "nixos"; }
        module
      ];
    }).config.wsl;
  wsl = wslWith ../modules/nixos/wsl.nix;
  plain = wslWith { wsl.defaultUser = username; };

  # TODO(niri-trial): pending test and removal, see T-0032.
  device = "/dev/disk/by-id/ata-MODEL_fixture";
  valid = niri.options.myConfig.desktopStability.smartDevice.type.check;
  withPolicy =
    policy:
    (niri.extendModules {
      modules = [ { myConfig.desktopStability = policy; } ];
    }).config;
  # One named drive and nothing else, although this host watches all drives.
  selected = withPolicy {
    enable = lib.mkForce false;
    smartDevice = device;
  };
  single = selected.services.smartd;
  enabled = (withPolicy { enable = true; }).services;
in
{
  # These control compatibility with existing data across updates (T-0097).
  state-versions =
    let
      btrfs = self.nixosConfigurations.linux-niri-btrfs.config;
    in
    assert niri.config.system.stateVersion == "26.11";
    assert niri.config.home-manager.users.${username}.home.stateVersion == "26.11";
    assert btrfs.system.stateVersion == "26.11";
    assert btrfs.home-manager.users.${username}.home.stateVersion == "26.11";
    assert self.nixosConfigurations.wsl-nixos.config.system.stateVersion == "26.05";
    assert self.homeConfigurations.wsl-nixos.config.home.stateVersion == "24.11";
    pkgs.writeText "state-versions" "";

  repo-audit = pkgs.runCommand "repo-audit-check" { } (
    lib.concatMapStringsSep "\n" audit [
      "linux-desktop"
      "linux-cli"
      "wsl-nixos"
    ]
    + "touch $out"
  );

  app-slice-memory-limit =
    assert builtins.head lines == "[Slice]";
    assert settings "MemoryMax" == [ "MemoryMax=90%" ];
    assert builtins.length (settings "MemorySwapMax") == 1;
    assert
      builtins.match "MemorySwapMax=0*[0-9]{1,2}%" (builtins.head (settings "MemorySwapMax")) != null;
    assert dropIn self.homeConfigurations.linux-cli.config == desktop;
    assert dropIn self.homeConfigurations.wsl-nixos.config == desktop;
    assert dropIn niri.config.home-manager.users.${username} == desktop;
    pkgs.writeText "app-slice-memory-limit" "";

  nixos-wsl-module =
    assert !(builtins.tryEval plain.defaultUser).success;
    assert wsl.defaultUser == username;
    # wsl-mnt-guard.service needs /bin/true or activation fails with 203/EXEC.
    assert map (entry: entry.name) wsl.extraBin == [ "true" ];
    assert (builtins.head wsl.extraBin).src == "${pkgs.coreutils}/bin/true";
    # ops/system-setup.sh and ops/windows/bootstrap.ps1 look for this file.
    assert self.nixosConfigurations.wsl-nixos.config.environment.etc ? "app-configs/wsl-nixos";
    pkgs.writeText "nixos-wsl-module" "";

  niri-smart-monitoring =
    # The owner wants both on this laptop since 2026-12-30 (T-0082).
    assert niri.config.services.smartd.enable && niri.config.services.fwupd.enable;
    # Store files survive a power cut (T-0096, S07); system-setup.nix sets it elsewhere.
    assert niri.config.nix.settings.fsync-store-paths && niri.config.nix.settings.fsync-metadata;
    assert niri.config.services.journald.settings.Journal.Storage == "persistent";
    assert valid device;
    assert
      !builtins.any valid [
        "/dev/sda"
        (device + "-part1")
        "/dev/disk/by-id/../sda"
      ];
    assert single.enable && !single.autodetect && !selected.services.fwupd.enable;
    assert map (disk: disk.device) single.devices == [ device ];
    assert lib.hasInfix "-R 192" (builtins.head single.devices).options;
    assert selected.systemd.services.smartd.serviceConfig.StateDirectoryMode == "0700";
    assert builtins.elem "/var/lib/smartmontools/smartd." single.extraOptions;
    assert enabled.smartd.enable && enabled.smartd.autodetect && enabled.fwupd.enable;
    assert enabled.smartd.devices == [ ];
    assert
      enabled.smartd.extraOptions == [
        "-q"
        "nodev0"
      ];
    pkgs.writeText "niri-smart-monitoring" "";
}
