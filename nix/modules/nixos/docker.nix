# nix/modules/nixos/docker.nix
#
# Declarative Docker daemon (engine) for NixOS hosts.
#
# Home Manager ships the CLI. Import this NixOS module and enable
# myConfig.docker.enable to configure the rootful or rootless daemon.
#
# For rootful Docker, myConfig.docker.user selects the docker group member.
# ops/system-setup.sh copies this module standalone, so tests/bash/nix-identity.bats
# checks the literal username default against nix/vars/default.nix.

{ config, lib, ... }:

let
  cfg = config.myConfig.docker;
in
{
  options.myConfig.docker = {
    enable = lib.mkEnableOption "the Docker daemon (system service) and docker group membership";

    user = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "utmostcreator";
      example = "alice";
      description = ''
        User added to the "docker" group so it can talk to the daemon socket
        without sudo. Defaults to this repo's username (kept in sync with
        nix/vars/default.nix by tests/bash/nix-identity.bats).
        Set to null to skip group management (e.g. when a host declares
        users.users.<name>.extraGroups elsewhere).
      '';
    };

    rootless = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Run the Docker daemon rootless instead of as root. When true, the
        system-wide (root) socket is disabled and each user gets their own
        daemon. Leave false for the conventional root daemon that
        `systemctl start docker` manages.
      '';
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        virtualisation.docker = {
          # 1100: a value in the host's own configuration wins without a conflict.
          enable = lib.mkOverride 1100 (!cfg.rootless);

          # Never next to the normal daemon, which the host may have turned on itself.
          rootless = lib.mkIf (cfg.rootless && !config.virtualisation.docker.enable) {
            enable = true;
            setSocketVariable = true;
          };
        };
      }

      (lib.mkIf (cfg.user != null && !cfg.rootless) {
        users.users.${cfg.user}.extraGroups = [ "docker" ];
      })
    ]
  );
}
