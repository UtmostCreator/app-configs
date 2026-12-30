# TODO(niri-trial): pending test and removal, see T-0032.
{
  # Generic discovery baseline for an x86_64 laptop or a virtio rehearsal.
  # Review the destination's `nixos-generate-config --show-hardware-config
  # --no-filesystems` before installing. Disko owns the initrd LUKS device,
  # root mount and ESP. Add hardware-specific drivers here.
  boot.initrd.availableKernelModules = [
    "ahci"
    "nvme"
    "sd_mod"
    "uas"
    "usb_storage"
    "virtio_blk"
    "virtio_pci"
    "xhci_pci"
  ];
  # One image serves both laptops; each option acts only on its own CPU maker.
  hardware.cpu.amd.updateMicrocode = true;
  hardware.cpu.intel.updateMicrocode = true;
}
