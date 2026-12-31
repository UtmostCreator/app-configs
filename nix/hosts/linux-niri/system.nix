# TODO(niri-trial): pending test and removal, see T-0032.
{
  config,
  inputs,
  lib,
  pkgs,
  self,
  vars,
  ...
}:
{
  imports = [
    inputs.home-manager.nixosModules.home-manager
    ./first-login.nix
    ./maintenance.nix
    ./boot-recovery.nix
    ./veila.nix
    ../../modules/nixos/docker.nix
    ../../modules/nixos/timezone.nix
  ];

  nixpkgs = {
    hostPlatform = "x86_64-linux";
    overlays = [ (import ../../overlays) ];
    config.allowUnfreePredicate =
      package:
      builtins.elem (lib.getName package) [
        "android-studio"
        "brave"
        "claude-code"
        "obsidian"
        "vscode"
      ];
  };

  specialisation.nvidia-open.configuration = import ./nvidia-open.nix;

  networking.hostName = "linux-niri";
  networking.networkmanager.enable = true;
  hardware.enableRedistributableFirmware = true;
  hardware.bluetooth.enable = true;
  # This laptop may lose power at 5%. Hybrid sleep is disabled.
  services.upower = {
    enable = true;
    usePercentageForPolicy = true;
    percentageLow = 20;
    percentageCritical = 10;
    percentageAction = 6;
    criticalPowerAction = "PowerOff";
  };
  services.power-profiles-daemon.enable = true;
  services.udisks2.enable = true;
  services.gvfs.enable = true;

  # What the owner uses every day (T-0101 step 3b, T-0082). The stability
  # module comes with maintenance.nix: firmware discovery and drive health.
  myConfig.docker.enable = true;
  # Containers run outside the user's app.slice, so its ceiling does not hold
  # them (T-0064). Proposed numbers, not started on the laptop yet.
  virtualisation.docker.daemon.settings.cgroup-parent = "docker.slice";
  systemd.slices.docker.sliceConfig = {
    MemoryHigh = "50%";
    MemoryMax = "60%";
  };
  myConfig.desktopStability.enable = true;
  services.tailscale.enable = true;
  # Key remapping (ADR-0027, owner 2026-12-31). The file maps nothing yet. The
  # service reads every keystroke as its own system user and cannot start
  # programs: this package is built without command support.
  services.kanata = {
    enable = true;
    keyboards.laptop = {
      extraDefCfg = "process-unmapped-keys yes";
      config = builtins.readFile ./kanata.kbd;
    };
  };
  fonts.packages = [ pkgs.nerd-fonts.jetbrains-mono ];
  environment.etc."app-configs/linux-niri".text = "linux-niri\n";

  # Recovery rehearsals deliberately disable greetd. The default login
  # path is checked separately by the niri-config flake check.
  assertions = [
    {
      assertion =
        !config.services.desktopManager.gnome.enable && !config.services.displayManager.gdm.enable;
      message = "The Niri host uses greetd. Disable GNOME and GDM on this host.";
    }
    {
      assertion = !config.programs.niri.useNautilus;
      message = "The Niri host excludes Nautilus. Set programs.niri.useNautilus to false.";
    }
  ];

  programs.niri = {
    enable = true;
    useNautilus = false;
  };
  # Git clients launched outside a shell use the same login keyring.
  programs.ssh.hosts."github.com" = {
    order = 100;
    IdentityAgent = "/run/user/%i/gcr/ssh";
    ForwardAgent = false;
  };
  services.greetd = {
    enable = true;
    useTextGreeter = true;
    settings.default_session.command = "${pkgs.tuigreet}/bin/tuigreet --remember --asterisks --time --cmd ${config.programs.niri.package}/bin/niri-session";
  };

  # VS Code, Obsidian and Brave draw on Wayland themselves instead of through
  # xwayland-satellite. Remove this line if they flicker on NVIDIA.
  environment.sessionVariables.NIXOS_OZONE_WL = "1";

  security.soteria.enable = true;
  # The polkit agent is part of the session, not a workload in the capped
  # app.slice (see home.nix).
  systemd.user.services.polkit-soteria.serviceConfig.Slice = "session.slice";
  security.rtkit.enable = true;
  services.pipewire = {
    enable = true;
    alsa.enable = true;
    pulse.enable = true;
  };
  xdg.portal.config.niri."org.freedesktop.impl.portal.ScreenCast" = "gnome";

  # The installer sets the password interactively in the target root.
  users.users.${vars.username} = {
    isNormalUser = true;
    extraGroups = [
      "wheel"
      "networkmanager"
    ];
  };
  environment.systemPackages = with pkgs; [
    claude-code
    codex
    git
    pciutils
    usbutils
    smartmontools
    nvme-cli
    jq
    xwayland-satellite
  ];

  home-manager = {
    useGlobalPkgs = true;
    useUserPackages = true;
    extraSpecialArgs = { inherit inputs; };
    sharedModules = [
      {
        # Warn-only (ADR-0069): one sample a minute, a notification under pressure.
        myConfig.memoryPressureMonitor = lib.mkIf config.zramSwap.enable {
          enable = lib.mkDefault true;
          expectedSwap = lib.mkDefault "present";
          swapDevices = lib.mkDefault [ "/dev/zram0" ];
        };
      }
    ];
    users.${vars.username} = import ./home.nix;
  };

  # Weekly, as on the GNOME desktop: removes only store paths that nothing
  # refers to. No age limit, so it never deletes a generation (ADR-0063).
  nix.gc = {
    automatic = true;
    dates = "weekly";
  };
  # A build gives way to the desktop: CPU and disk only when nothing else
  # wants them. The owner chose this on 2026-12-30. Not measured.
  nix.daemonCPUSchedPolicy = "idle";
  nix.daemonIOSchedClass = "idle";
  # After a power cut a new store path is complete or not there. The owner
  # approved this for system-setup.nix (T-0096, S07), which Niri does not use.
  nix.settings.fsync-store-paths = true;
  nix.settings.fsync-metadata = true;
  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
  ];
  # Enforce the GNOME boundary on indirect runtime dependencies too.
  system.forbiddenDependenciesRegexes = [
    "/[a-z0-9]+-gdm-[0-9]"
    "/[a-z0-9]+-gnome-session-[0-9]"
    "/[a-z0-9]+-gnome-shell-[0-9]"
    "/[a-z0-9]+-gnome-shell-extension"
    "/[a-z0-9]+-nautilus-[0-9]"
  ];
  system.configurationRevision = self.rev or self.dirtyRev or "dirty";
  system.stateVersion = "26.11";
}
