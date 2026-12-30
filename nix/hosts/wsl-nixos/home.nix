{ pkgs, ... }:
{
  # NixOS-WSL, the output of the wsl host profile (ADR-0097): the shared CLI/dev
  # modules, no GUI module, no Windows-side management. The system layer is
  # ops/system-setup.sh and nix/modules/nixos/wsl.nix.
  # Setup and checks: docs/platforms/wsl/setup.md, ops/wsl-check.sh.
  imports = [
    ../../modules/common
    ../../modules/home
  ];

  # From the pinned package set, as on Niri (ADR-0006). A copy in ~/.local/bin
  # that installed itself would run first and update itself every hour.
  home.packages = [
    pkgs.claude-code
    pkgs.codex
  ];

  # CLI-only host: no GPU driver hook.
  targets.genericLinux.gpu.enable = false;
}
