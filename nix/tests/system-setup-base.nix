# The computer of system-setup-guest.nix: what the machine starts with, and what
# /etc/nixos/configuration.nix in it imports, so that a rebuild keeps it reachable.
{
  lib,
  modulesPath,
  pkgs,
  ...
}:
{
  imports = [
    (modulesPath + "/virtualisation/qemu-vm.nix")
    (modulesPath + "/testing/test-instrumentation.nix")
  ];
  users.users.alice = {
    isNormalUser = true;
    uid = 1000;
    extraGroups = [ "wheel" ];
  };
  security.sudo.wheelNeedsPassword = false;
  # Never trusted by Nix.
  users.users.bob = {
    isNormalUser = true;
    uid = 1001;
  };
  documentation.enable = false;
  boot.loader.grub.enable = false;
  system.switch.enable = true;
  networking.hostName = "machine";
  nix = {
    enable = true;
    settings.substituters = lib.mkForce [ ];
    settings.experimental-features = [
      "nix-command"
      "flakes"
    ];
    nixPath = [
      # As a string: a path would be copied to a new name in the store with every rebuild.
      "nixpkgs=${toString pkgs.path}"
      "nixos-config=/etc/nixos/configuration.nix"
    ];
  };
  environment.systemPackages = [
    pkgs.git
    pkgs.strace
  ];
  virtualisation = {
    memorySize = 4096;
    cores = 4;
    diskSize = 8192;
    # Outside the build sandbox, QEMU would let the guest use the host's network.
    restrictNetwork = true;
    writableStore = true;
    # On the disk, as on a real computer: in memory, a power cut would lose it.
    writableStoreUseTmpfs = false;
  };
}
