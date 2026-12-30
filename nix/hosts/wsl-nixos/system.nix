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
  # Checked against /etc/nixos/configuration.nix on 2026-12-30. Never raise it.
  system.stateVersion = "26.05";

  # ops/system-setup.sh and ops/windows/bootstrap.ps1 refuse a system with this file.
  environment.etc."app-configs/wsl-nixos".text = "wsl-nixos\n";

  wsl.enable = true;
  # WSL has no text console. nixpkgs would start a login on tty1 all the same.
  services.getty.enable = false;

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
