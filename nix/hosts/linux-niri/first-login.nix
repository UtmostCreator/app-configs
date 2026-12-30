# TODO(niri-trial): pending test and removal, see T-0032.
{
  pkgs,
  vars,
  ...
}:
let
  verifier = pkgs.writeShellScriptBin "app-configs-verify-first-boot" ''
    exec ${pkgs.bash}/bin/bash ${./scripts/verify-first-boot.sh} "$@"
  '';
  firstLogin = pkgs.writeShellScriptBin "app-configs-first-login" ''
    export PATH=/run/current-system/sw/bin:/etc/profiles/per-user/${vars.username}/bin:"$HOME/.nix-profile/bin:$PATH"
    exec ${pkgs.bash}/bin/bash ${./scripts/first-login.sh}
  '';
in
{
  # Tailscale and Docker ask for network-online.target. Without network the
  # wait failed after 60 seconds and left the system degraded, so the verifier
  # and sys-readiness failed (T-0082). Both connect when the network comes.
  systemd.services.NetworkManager-wait-online.enable = false;

  environment.systemPackages = [
    verifier
    firstLogin
    # With the system and not in a profile of the user, so that an update and
    # a rollback cover them (T-0106). Not in home.packages: the validator keeps
    # these three out of Home Manager for the hosts that install them by hand.
    pkgs.chezmoi
    pkgs.lefthook
    pkgs.mise
  ];
  systemd.user.services.app-configs-first-login = {
    description = "Prepare the installed user's offline workspace and verification report";
    unitConfig.ConditionUser = vars.username;
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${firstLogin}/bin/app-configs-first-login";
      UMask = "0077";
      TimeoutStartSec = "5min";
    };
  };
  systemd.user.timers.app-configs-first-login = {
    description = "Check the Niri installation after user login";
    wantedBy = [ "timers.target" ];
    unitConfig.ConditionUser = vars.username;
    timerConfig = {
      OnStartupSec = "30s";
      AccuracySec = "1s";
    };
  };
}
