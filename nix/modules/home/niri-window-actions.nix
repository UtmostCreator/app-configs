{ lib, pkgs, ... }:
let
  # The window helpers of gui.nix, installed for the Niri host (T-0031). gui.nix
  # stays the GNOME packaging: it inlines the GNOME backend and is imported only
  # by linux-desktop. Here the same helper bodies get the Niri backend instead,
  # inlined the same way (backend file first, then window-backend.sh, which skips
  # sourcing a backend that is already defined) after the wrapper's tool setup,
  # so an installed helper stays one file and sources nothing at run time.
  # WINDOW_BACKEND is exported ahead of it because window-backend.sh reads it
  # when it is sourced. Tested by tests/bash/niri-window-actions-wiring.bats.
  #
  # Packaged: vicinae-toggle-app and vscode-recent-projects, which need only
  # wb_list and wb_focus, and vicinae-resize, which on niri hands the window
  # id and the percentages to the compositor (wb_resize_percent) in place of
  # the absolute geometry niri has not. Not packaged: vicinae-focus-tracker.
  # It polls to write a state file that only the GNOME path reads; niri keeps
  # the focus order itself (wb_list is most recently focused first), so no
  # service and no polling is needed here.
  #
  # To start an application that is not running, vicinae-toggle-app has niri
  # spawn the command given after `--` (wb_launch), so it gets a scope of its
  # own, app-niri-<command>-<pid>.scope, not a place inside vicinae.service.
  # A binding therefore passes the command: <app_id> [wm_class] -- <command>.
  #
  # nix/hosts/linux-niri/config.kdl binds the application keys, Alt+E and
  # Alt+Shift+F to them (owner decision, 2026-12-04). Not verified on hardware.
  windowBackend = ''
    export WINDOW_BACKEND=niri
  ''
  + builtins.readFile ./scripts/window-backend-niri.sh
  + builtins.readFile ./scripts/window-backend.sh;
in
{
  home.packages = [
    (pkgs.writeShellScriptBin "vicinae-toggle-app" (
      ''
        export PATH=${
          lib.makeBinPath [
            pkgs.niri
            pkgs.jq
            pkgs.coreutils
            pkgs.gnused
            pkgs.gnugrep
          ]
        }:$PATH
      ''
      + windowBackend
      + builtins.readFile ./scripts/vicinae-toggle-app.sh
    ))
    (pkgs.writeShellScriptBin "vscode-recent-projects" (
      ''
        export PATH=${lib.makeBinPath [ pkgs.niri ]}:$PATH
        VRP_PYTHON3=${pkgs.python3}/bin/python3
        VRP_CODE=${pkgs.vscode}/bin/code
        VRP_BASENAME=${pkgs.coreutils}/bin/basename
        VRP_JQ=${pkgs.jq}/bin/jq
      ''
      + windowBackend
      + builtins.readFile ./scripts/vscode-recent-projects.sh
    ))
    (pkgs.writeShellScriptBin "vicinae-resize" (
      ''
        export PATH=${
          lib.makeBinPath [
            pkgs.niri
            pkgs.jq
          ]
        }:$PATH
      ''
      + windowBackend
      + builtins.readFile ./scripts/vicinae-resize.sh
    ))
  ];
}
