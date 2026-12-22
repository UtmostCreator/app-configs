{ lib, config, ... }:
{
  # Install groups that only a desktop has. Imported by gui.nix, so a host
  # without a desktop has no such option and the installer does not ask.
  # On by default until a stronger replacement is chosen (ADR-0079).
  options.myConfig.groups.dualPane = lib.mkOption {
    type = lib.types.bool;
    default = config.myConfig.guiGroupDefaults.dualPane;
    defaultText = lib.literalMD "the local selection's value, else the profile file's value";
    description = "Dual-pane file manager: doublecmd on Linux (nix/modules/home/gui.nix), the nimble-commander cask on macOS (nix/modules/darwin/homebrew.nix).";
  };
}
