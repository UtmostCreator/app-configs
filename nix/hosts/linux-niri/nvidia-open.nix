# TODO(niri-trial): pending test and removal, see T-0032.
{ config, lib, ... }:
let
  drivers = config.boot.kernelPackages.nvidiaPackages;
  held = "620.85.02";
in
{
  services.xserver.videoDrivers = [ "nvidia" ];
  hardware.graphics.enable = true;
  hardware.nvidia = {
    open = true;
    modesetting.enable = true;
    nvidiaSettings = false;
    # TEMPORARY: 620.85.02 has open reports of changed bits in files on a
    # hybrid laptop (NVIDIA/open-gpu-kernel-modules#1695). The reporters went
    # back to 620.73.04, so this entry stays there (ADR-0089). The hashes are
    # those of nixpkgs b723e5d671e9. The pin does not lift itself: a newer
    # driver is taken only after its review. Row in T-0081, "Temporary workarounds".
    package =
      lib.warnIf (drivers.stable.version != held)
        ''
          nvidia-open.nix: nixpkgs now has NVIDIA ${drivers.stable.version} as stable.
          Review the hold on ${held} (ADR-0089) and remove the 620.73.04 pin if it is fixed.
        ''
        (
          drivers.mkDriver {
            version = "620.73.04";
            sha256_64bit = "sha256-tfLi1dqENbMlOTBAFbib9+si/grsjNaQW3puip+bjxs=";
            sha256_aarch64 = "sha256-45QZFS3Hs9hN4tKRrfmripADVpZQqksB7pAEZaS+XkA=";
            openSha256 = "sha256-+GPU2bXC/QWZTt0eH3dTvI0bMAta1GCdU2WFI4E4LWE=";
            settingsSha256 = "sha256-Wrv0F7Eo9X/0Xv5DclI9aIe3FcRtbu9okQJuWBjL8es=";
            persistencedSha256 = "sha256-QOndl1q7veD5aB6AfEe0/K2QHR8+ftLsei/aQrUCN3Q=";
          }
        );
  };
  nixpkgs.config.allowUnfreePackages = [ "nvidia-x11" ];
}
