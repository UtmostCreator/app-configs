{
  inputs,
  lib,
  pkgs,
  ...
}:
{
  imports = [
    ../../modules/common
    ../../modules/home
    ../../modules/home/gui.nix
    ../../modules/home/default-apps.nix
    ../../modules/home/qmd-gpu.nix
    # TODO(gnome-removal): goes when the owner approves it, see T-0101 (two imports).
    ../../modules/home/gnome-extensions.nix
    ../../modules/home/gnome-keybindings.nix
    ../../modules/home/herdr.nix
    # Vicinae launcher via its official Home-Manager module (programs.vicinae),
    # plus our config + declarative extensions (nix/modules/home/vicinae.nix).
    inputs.vicinae.homeManagerModules.default
    ../../modules/home/vicinae.nix
    # OpenClaw Telegram gateway via the official nix-openclaw HM module. Its
    # overlay (pkgs.openclaw) is added for this profile in flake.nix, not via
    # nixpkgs.overlays, which would re-import nixpkgs without allowUnfree.
    # Secrets stay in ~/.secrets/openclaw/.
    inputs.nix-openclaw.homeManagerModules.openclaw
    ../../modules/home/openclaw.nix
  ];

  # TODO(gnome-removal): goes when the owner approves it, see T-0101 (down to the dconf settings).
  # Render the launcher as a layer surface on GNOME Wayland.
  programs.vicinae.systemd.environment.USE_LAYER_SHELL = "1";

  # Put new desktop app processes in sibling scopes under the existing app budget.
  programs.vicinae.settings.providers.applications.preferences.launchPrefix =
    "${lib.getExe' pkgs.systemd "systemd-run"} --user --scope --slice=app.slice --quiet --expand-environment=no --";

  dconf.settings."org/gnome/nautilus/preferences".show-hidden-files = true;

  # Bound GNOME's index to document and media roots. Vicinae indexes project source.
  dconf.settings."org/freedesktop/tracker/miner/files" = {
    index-recursive-directories = [
      "&DESKTOP"
      "&DOCUMENTS"
      "&DOWNLOAD"
      "&MUSIC"
      "&PICTURES"
      "&VIDEOS"
    ];
    index-single-directories = lib.hm.gvariant.mkEmptyArray lib.hm.gvariant.type.string;
  };

  # Personal machine: pull in personal-only GUI apps (Vesktop, Telegram,
  # syncthing) declared in gui.nix behind `config.myConfig.profile == "personal"`.
  # See nix/modules/home/profile.nix for the option.
  myConfig.profile = "personal";

  # Warn-only trial for seven days (T-0069, ADR-0069): one sample a minute, private
  # evidence, a notification under memory pressure. It never stops or changes anything.
  myConfig.memoryPressureMonitor = {
    enable = true;
    expectedSwap = "present"; # the swap partition of this computer
  };
}
