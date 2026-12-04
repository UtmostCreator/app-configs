# Candidate Btrfs layout of ADR-0051, for the disposable VM rehearsal only.
# No host imports it. It replaces only what sits inside the LUKS container of
# nix/hosts/linux-niri/layout.nix. The partitions, their labels, the ESP and
# the LUKS settings stay those of the host.
{ lib, ... }:
let
  mountOptions = [
    "compress=zstd:3"
    "noatime"
  ];
  subvolume = mountpoint: { inherit mountpoint mountOptions; };
in
{
  disko.devices.disk.main.content.partitions.root.content.content = lib.mkForce {
    type = "btrfs";
    subvolumes = {
      "@" = subvolume "/";
      "@home" = subvolume "/home";
      "@nix" = subvolume "/nix";
      "@var" = subvolume "/var";
      "@snapshots" = subvolume "/.snapshots";
    };
  };
}
