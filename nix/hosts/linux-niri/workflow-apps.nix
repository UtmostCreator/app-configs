# TODO(niri-trial): pending test and removal, see T-0032.
# Desktop apps of the Niri laptop, by profile (T-0082). home.nix holds the ones
# that both profiles had first. Another laptop sets myConfig.profile = "work".
# Nothing here starts by itself or signs in to an account.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.myConfig) groups profile;
in
{
  imports = [ ../../modules/home/gui-groups.nix ];

  myConfig.profile = lib.mkDefault "personal";

  xdg.configFile."niri/personal-apps.kdl" = lib.mkIf (profile == "personal") {
    text = ''
      binds {
          Alt+Shift+R hotkey-overlay-title="Telegram: focus or open" { spawn "vicinae-toggle-app" "org.telegram.desktop" "--" "Telegram"; }
          Alt+Shift+D hotkey-overlay-title="Vesktop: focus or open" { spawn "vicinae-toggle-app" "vesktop" "--" "vesktop"; }
      }
    '';
  };

  home.packages =
    (with pkgs; [
      beekeeper-studio # MySQL, MariaDB, PostgreSQL and SQLite (ADR-0024)
      czkawka # duplicate files
      firefox
      obs-studio # screen recording
      qdirstat # disk usage
      satty # marks up a screenshot that Niri saved (ADR-0057)
      thunar # folder window; lists external drives and mounts them (ADR-0079)
      xh # HTTP requests by hand; keep curl for scripts
    ])
    ++ lib.optional groups.dualPane pkgs.doublecmd # files, archives, SFTP
    # The same split as modules/home/gui.nix and dev.nix.
    ++ lib.optionals (profile == "personal") (
      with pkgs;
      [
        localsend # sends; to receive, port 53317 must be open
        opencode
        scrcpy # shows and controls an Android phone; android-studio is in home.nix
        vesktop # Discord
      ]
    )
    ++ lib.optionals (profile == "work") [ pkgs.bruno ];
}
