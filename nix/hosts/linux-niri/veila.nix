# TODO(niri-trial): opt-in locker and suspend gate for T-0032.
{
  config,
  lib,
  pkgs,
  vars,
  ...
}:
let
  cfg = config.myConfig.veilaTrial;
  lockBeforeSleep = pkgs.writeShellApplication {
    name = "niri-lock-before-sleep";
    runtimeInputs = [
      pkgs.jq
      pkgs.systemd
    ];
    text = ''
      sessions=$(loginctl list-sessions --json=short)
      seated=$(jq -er '[.[] | select((.seat // "") != "") | [.session, .user] | @tsv] | join("\n")' <<< "$sessions")
      session_user=
      while IFS=$'\t' read -r session user; do
        [[ -n "$session" ]] || continue
        type=$(loginctl show-session "$session" --property=Type --value)
        case "$type" in
          tty|unspecified) continue ;;
          wayland)
            if [[ -n "$session_user" || "$user" != ${lib.escapeShellArg vars.username} ]]; then
              echo "Cannot identify one Niri session to lock before suspend" >&2
              exit 1
            fi
            session_user=$user
            ;;
          *)
            echo "Cannot verify locking for session type $type" >&2
            exit 1
            ;;
        esac
      done <<< "$seated"
      [[ -n "$session_user" ]] || exit 0

      manager="$session_user@.host"
      systemctl --user --machine="$manager" is-active --quiet niri.service
      exec systemd-run --user --machine="$manager" ${lib.escapeShellArgs cfg.requestArgs}
    '';
  };
in
{
  options.myConfig.veilaTrial = {
    enable = lib.mkEnableOption "the Veila lock screen trial";
    theme = lib.mkOption {
      type = lib.types.enum [
        "highland-twilight"
        "mocha-gradient"
      ];
      default = "highland-twilight";
      description = "Background theme for the Veila trial.";
    };
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./veila-package.nix { };
      description = "Package for the Niri Veila trial.";
    };
    requestArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      internal = true;
      readOnly = true;
      default = [
        "--quiet"
        "--collect"
        "--slice=session.slice"
        "--service-type=forking"
        "--property=ExitType=cgroup"
        "--property=TimeoutStartSec=15s"
        "${cfg.package}/bin/veila"
        "lock"
        "--daemonize"
        "--wait-ready"
        "--config=/etc/veila/config.toml"
      ];
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
    environment.etc = {
      "veila/config.toml".text = ''
        theme = "${cfg.theme}"
        ${builtins.readFile ./veila/config.toml}
      '';
      "veila/themes/highland-twilight.toml".source = ./veila/highland-twilight.toml;
      "veila/themes/mocha-gradient.toml".source = ./veila/mocha-gradient.toml;
      "veila/highland-twilight.webp".source = ./veila/highland-twilight.webp;
    };
    security.pam.services.veila = { };

    # The user manager owns the locker. The sleep unit waits for its readiness.
    systemd.services =
      lib.genAttrs
        [
          "systemd-suspend"
          "systemd-hibernate"
          "systemd-hybrid-sleep"
          "systemd-suspend-then-hibernate"
        ]
        (_: {
          serviceConfig.ExecStartPre = [
            "${pkgs.coreutils}/bin/timeout 25s ${lib.getExe lockBeforeSleep}"
          ];
        });
  };
}
