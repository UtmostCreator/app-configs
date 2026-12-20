# treefmt-nix configuration. Drives `nix fmt` (format the tree) and
# `nix flake check` (the `formatting` check fails if anything is unformatted).
#
# This configuration enables nixfmt. Shell formatting is handled separately.
{ ... }:
{
  # Use the flake's own marker so treefmt finds the project root.
  projectRootFile = "flake.nix";

  programs.nixfmt = {
    enable = true;
  };
}
