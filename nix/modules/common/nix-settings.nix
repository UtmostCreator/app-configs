{
  pkgs,
  lib,
  config,
  ...
}:
let
  cfg = config.myConfig;
in
{
  options.myConfig.nixClientAutoOptimise = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Write auto-optimise-store into the user's nix.conf. It is a restricted
      setting: the daemon ignores it, with a warning on every nix command,
      unless the user is in trusted-users. Off by default for that reason;
      set it to true only on a host whose daemon trusts this user, or set it
      in /etc/nix/nix.conf instead.
    '';
  };

  options.myConfig.nixSystemManaged = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      The host's own Nix installation owns the package and nix.conf
      (Determinate Nix on macOS). Home Manager then leaves nix.package null
      and writes no user nix.conf (it needs a non-null nix.package to
      generate one). Every other host leaves this false: Home Manager writes
      the user nix.conf with extra-experimental-features, which is harmless
      where the system already enables flakes (NixOS) and needed elsewhere.
      Home Manager never puts nix.package on PATH, so it cannot shadow the
      system Nix. Daemon settings (trusted-users, auto-optimise-store) belong
      in /etc/nix/nix.conf.
    '';
  };

  config.nix = lib.mkMerge [
    (lib.mkIf (!cfg.nixSystemManaged) {
      package = lib.mkDefault pkgs.nix;

      settings = {
        # extra-* appends to the system nix.conf value instead of replacing it.
        extra-experimental-features = [
          "nix-command"
          "flakes"
        ];
      }
      // lib.optionalAttrs cfg.nixClientAutoOptimise {
        auto-optimise-store = true;
      };
    })

    {
      # Scheduled garbage collection by a systemd user timer (activation only
      # installs the timer; it does not run GC). It removes only store paths that
      # nothing refers to. There is no age limit, so no timer deletes a
      # rollback generation (ADR-0063); ops/cleanup.sh --gc does that on request.
      #
      # Linux only: on macOS GC belongs to Determinate Nix.
      gc = {
        automatic = !pkgs.stdenv.hostPlatform.isDarwin;
        dates = "weekly";
      };
    }
  ];
}
