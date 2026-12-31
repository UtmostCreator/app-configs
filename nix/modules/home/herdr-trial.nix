# Kept by the owner since 2026-12-31, on personal computers only (ADR-0053).
# The command keeps its trial name until it is renamed.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  herdr = lib.getExe pkgs.herdr;
  # Herdr replaces a bad value with its default, so a bad file stops the build.
  configFile = pkgs.runCommand "herdr-trial.toml" { } ''
    HOME=$TMPDIR HERDR_CONFIG_PATH=${./herdr-trial.toml} ${herdr} config check
    cp ${./herdr-trial.toml} $out
  '';
  trial = pkgs.writeShellApplication {
    name = "herdr-trial";
    text = ''
      export HERDR_CONFIG_PATH=${configFile}
      # An inherited socket from another Herdr session must not redirect trial commands.
      unset HERDR_SOCKET_PATH
      command=(${herdr} --session app-configs-trial)

      case "$*" in
        "")
          # Herdr leaves its server running after detach. The scope holds the
          # original server and all its panes together until that server stops.
          exec ${lib.getExe' pkgs.systemd "systemd-run"} --user --scope --quiet \
            --slice=app-terminals.slice --description="Herdr trial" \
            --property=MemoryHigh=40% --property=MemoryMax=50% --property=MemorySwapMax=12% \
            --expand-environment=no -- "''${command[@]}"
          ;;
        check) exec "''${command[@]}" config check ;;
        status) exec "''${command[@]}" status server --json ;;
        stop) exec "''${command[@]}" server stop ;;
        *) printf '%s\n' 'Usage: herdr-trial [check|status|stop]' >&2; exit 64 ;;
      esac
    '';
  };
in
lib.mkIf (config.myConfig.profile == "personal") {
  home.packages = [ trial ];
  xdg.desktopEntries.herdr-trial = {
    name = "Herdr Trial";
    genericName = "Terminal Workspace";
    exec = "${lib.getExe pkgs.ghostty} --gtk-single-instance=false -e ${lib.getExe trial}";
    icon = "com.mitchellh.ghostty";
    categories = [
      "Development"
      "System"
    ];
  };
}
