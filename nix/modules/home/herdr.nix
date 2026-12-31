{
  config,
  lib,
  pkgs,
  ...
}:
let
  herdrExe = lib.getExe pkgs.herdr;
  # Herdr replaces a bad value with its default, so a bad file stops the build.
  configFile = pkgs.runCommand "herdr.toml" { } ''
    HOME=$TMPDIR HERDR_CONFIG_PATH=${./herdr.toml} ${herdrExe} config check
    cp ${./herdr.toml} $out
  '';
  launcher = pkgs.writeShellApplication {
    name = "herdr";
    text = ''
      export HERDR_CONFIG_PATH=${configFile}
      # An inherited socket must not redirect commands to another session.
      unset HERDR_SOCKET_PATH
      # Keep the original session ID so existing panes and layouts stay accessible.
      command=(${herdrExe} --session app-configs-trial)

      case "$*" in
        "")
          # Herdr leaves its server running after detach. The scope holds the
          # original server and all its panes together until that server stops.
          exec ${lib.getExe' pkgs.systemd "systemd-run"} --user --scope --quiet \
            --slice=app-terminals.slice --description="Herdr" \
            --property=OOMPolicy=continue \
            --expand-environment=no -- "''${command[@]}"
          ;;
        check) exec "''${command[@]}" config check ;;
        status) exec "''${command[@]}" status server --json ;;
        stop) exec "''${command[@]}" server stop ;;
        *) printf '%s\n' 'Usage: herdr [check|status|stop]' >&2; exit 64 ;;
      esac
    '';
  };
in
lib.mkIf (config.myConfig.profile == "personal") {
  home.packages = [ launcher ];
  xdg.desktopEntries.herdr = {
    name = "Herdr";
    genericName = "Terminal Workspace";
    exec = "${lib.getExe pkgs.ghostty} --gtk-single-instance=false -e ${lib.getExe launcher}";
    icon = "com.mitchellh.ghostty";
    categories = [
      "Development"
      "System"
    ];
  };
}
