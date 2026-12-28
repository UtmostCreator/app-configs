# treefmt-nix configuration. Drives `nix fmt` (format the tree) and
# `nix flake check` (the `formatting` check fails if anything is unformatted).
#
# This configuration enables nixfmt and deadnix. `nix fmt` therefore also removes
# unused names, and the `formatting` check fails while one is left. deadnix alone
# reports success for a file it cannot parse; nixfmt fails on it.
# Shell formatting is handled separately.
{ ... }:
{
  # Use the flake's own marker so treefmt finds the project root.
  projectRootFile = "flake.nix";

  programs.nixfmt = {
    enable = true;
  };
  programs.deadnix.enable = true;
}
