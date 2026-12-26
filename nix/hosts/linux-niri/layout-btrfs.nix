# TODO(niri-trial): pending test and removal, see T-0032.
# Experimental Btrfs variant of layout.nix (ADR-0051): the same GPT, ESP and
# LUKS2 container, with one Btrfs filesystem inside. The partition labels and
# the mapper have names of their own, so neither profile's disk can be
# mistaken for the other's.
device:
let
  base = (import ./layout.nix device).disko.devices.disk.main;
  inherit (base.content) partitions;
  mountOptions = [
    "compress=zstd:3"
    "noatime"
  ];
  subvolume = mountpoint: { inherit mountpoint mountOptions; };
in
{
  disko.devices.disk.main = base // {
    content = base.content // {
      partitions = {
        esp = partitions.esp // {
          label = "linux-niri-btrfs-esp";
        };
        root = partitions.root // {
          label = "linux-niri-btrfs-luks";
          content = partitions.root.content // {
            name = "linux-niri-btrfs-root";
            content = {
              type = "btrfs";
              # The installer and the verifier check these five by name.
              subvolumes = {
                "@" = subvolume "/";
                "@home" = subvolume "/home";
                "@nix" = subvolume "/nix";
                "@var" = subvolume "/var";
                "@snapshots" = subvolume "/.snapshots";
              };
            };
          };
        };
      };
    };
  };
}
