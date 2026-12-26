# TODO(niri-trial): pending test and removal, see T-0032.
{ lib, ... }:
{
  # Normal system evaluations only need GPT labels and the LUKS mapper.
  # Disko's format script has no usable target until the installer maps one.
  imports = [
    ./disk-common.nix
    (import ./layout.nix (
      lib.mkDefault (throw "Map the verified linux-niri installation disk by /dev/disk/by-id.")
    ))
  ];
}
