# Storage of the experimental linux-niri-btrfs output (ADR-0051). Everything
# else is the linux-niri configuration.
{ lib, ... }:
{
  imports = [
    ./disk-common.nix
    (import ./layout-btrfs.nix (
      lib.mkDefault (throw "Map the verified linux-niri-btrfs installation disk by /dev/disk/by-id.")
    ))
  ];

  # The installer, the verifier and sys-update read this marker to choose
  # their storage checks and the flake output. ext4 systems carry none.
  environment.etc."app-configs/storage-profile".text = "btrfs\n";
}
