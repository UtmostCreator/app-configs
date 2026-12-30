# The NixOS-WSL system. Its Home Manager profile is home.nix, applied apart from it.
# Modelled on mitchellh/nixos-config machines/wsl.nix. The values are those of the WSL computer on 2026-12-30.
{ vars, ... }:
{
  imports = [
    ../../modules/nixos/system-setup.nix
    ../../modules/nixos/docker.nix
    ../../modules/nixos/wsl.nix
  ];

  nixpkgs.hostPlatform = "x86_64-linux";
  networking.hostName = "nixos";
  # The release of the image that was imported (2605.7.2). Never raise it.
  # Compare it with /etc/nixos/configuration.nix before the first activation.
  system.stateVersion = "26.05";

  wsl.enable = true;
  # Git and commit signing use the keys in the SSH agent of Windows.
  wsl.ssh-agent.enable = true;

  # sudo asks for no password, which is the default of NixOS-WSL.
  myConfig.systemSetup = {
    user = vars.username;
    timeZone = "Europe/London";
    linger = false;
    wsl = true;
  };
}
