# TODO(niri-trial): pending test and removal, see T-0032.
# Boot and swap settings that do not depend on the root filesystem.
{
  boot.loader.systemd-boot.enable = true;
  boot.loader.efi.canTouchEfiVariables = false;
  zramSwap.enable = true;
  systemd.sleep.settings.Sleep = {
    AllowHibernation = false;
    AllowHybridSleep = false;
    AllowSuspendThenHibernate = false;
  };
}
