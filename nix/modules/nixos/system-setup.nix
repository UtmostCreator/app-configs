# nix/modules/nixos/system-setup.nix
#
# The system settings of `sys-setup` (ops/system-setup.sh), which copies this file
# next to /etc/nixos/configuration.nix. It imports nothing from the repository.
#
# `ours` is weaker than a value in configuration.nix, also one with lib.mkDefault, and
# stronger than the default of an option. Two exceptions:
#   - Lists that Nix joins (trusted-users, systemPackages) get our entries added.
#   - The time zone needs lib.mkForce in configuration.nix, see below.

{
  config,
  lib,
  pkgs,
  ...
}:

let
  ours = lib.mkOverride 1100;
  cfg = config.myConfig.systemSetup;
  # The modules next to this one; without them nothing is switched on.
  docker = config.myConfig.docker or { enable = false; };
  stability = config.myConfig.desktopStability or { enable = false; };
in
{
  options.myConfig.systemSetup = {
    user = lib.mkOption {
      type = lib.types.str;
      description = "The user that gets fish and lingering.";
    };
    trusted = lib.mkEnableOption ''
      the user in trusted-users of Nix. That is equal to root without a password.
      Nothing in this repository needs it; see docs/platforms/nixos/rebuild.md'';
    timeZone = lib.mkOption {
      type = lib.types.str;
      description = "The time zone of this computer.";
    };
    tailscale = lib.mkEnableOption "Tailscale, private remote access to services that listen on this computer only";
    linger = lib.mkEnableOption "user services after logout and before the first login";
    wsl = lib.mkEnableOption "what a bare NixOS-WSL lacks before Home Manager exists";
    yours = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      internal = true;
      description = ''
        The settings where another value than ours is active. sys-setup reads it
        before the switch: an answer proves that the system loads this module.
      '';
    };
  };

  config = lib.mkMerge [
    {
      programs.fish.enable = ours true;
      # Without fish in the system, a fish login shell would lock the user out.
      # 900: NixOS itself sets the shell of a normal user with lib.mkDefault.
      users.users.${cfg.user}.shell = lib.mkIf config.programs.fish.enable (lib.mkOverride 900 pkgs.fish);

      # After a power cut, a new store path is complete or not there. Nix waits for
      # the disk before it records one (T-0096).
      nix.settings.fsync-store-paths = ours true;
      nix.settings.fsync-metadata = ours true;

      # Removes only store files that nothing refers to. No age limit: that would
      # delete the versions for a rollback (ADR-0063).
      nix.gc.automatic = ours true;
      nix.gc.dates = ours "weekly";
      nix.optimise.automatic = ours config.nix.gc.automatic;

      # Stronger than a plain value: the installer writes a zone into configuration.nix,
      # and that one would win. `SYSTEM_TIMEZONE=Area/City sys-setup --apply` changes it.
      time.timeZone = lib.mkOverride 90 cfg.timeZone;

      myConfig.systemSetup.yours =
        lib.optional (!config.programs.fish.enable) "programs.fish.enable"
        ++ lib.optional (!config.nix.gc.automatic) "nix.gc.automatic"
        ++ lib.optional (lib.toList config.nix.gc.dates != [ "weekly" ]) "nix.gc.dates"
        ++ lib.optional (config.nix.optimise.automatic != config.nix.gc.automatic) "nix.optimise.automatic"
        ++ lib.optional (config.nix.settings.fsync-store-paths != true) "nix.settings.fsync-store-paths"
        ++ lib.optional (config.nix.settings.fsync-metadata != true) "nix.settings.fsync-metadata"
        ++ lib.optional (config.time.timeZone != cfg.timeZone) "time.timeZone"
        ++ lib.optional (cfg.tailscale && !config.services.tailscale.enable) "services.tailscale.enable"
        ++ lib.optional (
          cfg.linger && config.users.users.${cfg.user}.linger != true
        ) "users.users.${cfg.user}.linger"
        ++ lib.optional (cfg.wsl && !config.programs.nix-ld.enable) "programs.nix-ld.enable"
        ++ lib.optional (
          docker.enable && !docker.rootless && !config.virtualisation.docker.enable
        ) "virtualisation.docker.enable"
        ++ lib.optional (stability.enable && !config.services.fwupd.enable) "services.fwupd.enable"
        ++ lib.optional (stability.enable && !config.services.smartd.enable) "services.smartd.enable"
        ++ lib.optional (
          stability.enable && stability.zram.enable && !config.zramSwap.enable
        ) "zramSwap.enable";
    }
    # Normal priority: Nix joins the lists, so yours keeps its users.
    (lib.mkIf cfg.trusted { nix.settings.trusted-users = [ cfg.user ]; })
    (lib.mkIf cfg.linger { users.users.${cfg.user}.linger = ours true; })
    (lib.mkIf cfg.tailscale { services.tailscale.enable = ours true; })
    (lib.mkIf cfg.wsl {
      # Lets prebuilt programs (the claude and codex CLIs) run.
      programs.nix-ld.enable = ours true;
      # For ops/install.sh, ops/doctor.sh and sys-update.
      environment.systemPackages = [
        pkgs.git
        pkgs.curl
      ];
      nix.settings.experimental-features = ours [
        "nix-command"
        "flakes"
      ];
    })
  ];
}
