# What a computer gets when configuration.nix and `sys-setup` both have an opinion.
# Evaluates real NixOS modules and builds nothing. Prints one line per wrong value.
# The check system-setup-module in flake.nix.
{
  nixpkgs, # path of the pinned nixpkgs
  modules, # path of nix/modules/nixos
}:
let
  lib = import (nixpkgs + "/lib");
  base = {
    nixpkgs.hostPlatform = "x86_64-linux";
    boot.loader.grub.enable = false;
    fileSystems."/" = {
      device = "none";
      fsType = "tmpfs";
    };
    system.stateVersion = "25.11";
    users.users.alice.isNormalUser = true;
  };
  # As ops/system-setup.sh writes it; tests/bash/system-setup.bats compares the two.
  generated =
    { lib, ... }:
    {
      imports = [
        (modules + "/system-setup.nix")
        (modules + "/docker.nix")
        (modules + "/desktop-stability.nix")
      ];
      myConfig = lib.mapAttrsRecursive (_: lib.mkOverride 1100) {
        systemSetup = {
          user = "alice";
          timeZone = "Europe/London";
          trusted = false;
          tailscale = true;
          linger = true;
          wsl = false;
        };
        docker = {
          enable = true;
          user = "alice";
          rootless = false;
        };
        desktopStability = {
          enable = true;
          zram.enable = false;
        };
      };
    };
  system =
    module:
    (import (nixpkgs + "/nixos/lib/eval-config.nix") {
      system = null;
      modules = [
        base
        generated
        module
      ];
    }).config;
  values = c: {
    fish = c.programs.fish.enable;
    shell =
      let
        s = c.users.users.alice.shell;
      in
      if lib.isDerivation s then lib.getName s else baseNameOf s;
    linger = c.users.users.alice.linger;
    # Sorted and once each; "root" comes from NixOS.
    trusted = lib.naturalSort (lib.unique c.nix.settings.trusted-users);
    fsync = c.nix.settings.fsync-store-paths && c.nix.settings.fsync-metadata;
    gc = c.nix.gc.automatic;
    gcDates = c.nix.gc.dates;
    # ADR-0063: never an age limit.
    gcOptions = c.nix.gc.options;
    optimise = c.nix.optimise.automatic;
    zone = c.time.timeZone;
    tailscale = c.services.tailscale.enable;
    docker = c.virtualisation.docker.enable;
    rootless = c.virtualisation.docker.rootless.enable;
    dockerGroup = lib.elem "docker" c.users.users.alice.extraGroups;
    fwupd = c.services.fwupd.enable;
    # Only NixOS-WSL gets these.
    nixLd = c.programs.nix-ld.enable;
    tools = lib.all (t: lib.elem t (map lib.getName c.environment.systemPackages)) [
      "git"
      "curl"
    ];
    features = c.nix.settings.experimental-features or [ ];
    yours = c.myConfig.systemSetup.yours;
    # A build would stop on these.
    failed = map (a: a.message) (lib.filter (a: !a.assertion) c.assertions);
  };
  default = {
    fish = true;
    shell = "fish";
    linger = true;
    trusted = [ "root" ];
    fsync = true;
    gc = true;
    gcDates = [ "weekly" ];
    gcOptions = "";
    optimise = true;
    zone = "Europe/London";
    tailscale = true;
    docker = true;
    rootless = false;
    dockerGroup = true;
    fwupd = true;
    nixLd = false;
    tools = false;
    features = [ ];
    yours = [ ];
    failed = [ ];
  };
  cases = {
    "nothing set" = {
      module = { };
      want = { };
    };
    "the same values" = {
      module = {
        programs.fish.enable = true;
        nix.gc.automatic = true;
        nix.gc.dates = "weekly";
        services.tailscale.enable = true;
        virtualisation.docker.enable = true;
        myConfig.docker.enable = true;
        myConfig.desktopStability.enable = true;
        users.users.alice = {
          shell = "/run/current-system/sw/bin/fish";
          linger = true;
        };
      };
      want.shell = "fish";
    };
    "lib.mkDefault and lib.mkForce are your values too" = {
      module =
        { lib, ... }:
        {
          programs.fish.enable = lib.mkDefault false;
          nix.gc.automatic = lib.mkDefault false;
          virtualisation.docker.enable = lib.mkDefault false;
          services.fwupd.enable = lib.mkDefault false;
          services.smartd.enable = lib.mkDefault false;
          services.tailscale.enable = lib.mkForce false;
          time.timeZone = lib.mkForce "Asia/Tokyo";
        };
      want = {
        fish = false;
        shell = "bash-interactive";
        gc = false;
        optimise = false;
        docker = false;
        tailscale = false;
        fwupd = false;
        zone = "Asia/Tokyo";
        yours = [
          "programs.fish.enable"
          "nix.gc.automatic"
          "time.timeZone"
          "services.tailscale.enable"
          "virtualisation.docker.enable"
          "services.fwupd.enable"
          "services.smartd.enable"
        ];
      };
    };
    "only the date of the clean-up is yours" = {
      module.nix.gc.dates = "daily";
      want = {
        gcDates = [ "daily" ];
        yours = [ "nix.gc.dates" ];
      };
    };
    "turned off" = {
      module = {
        programs.fish.enable = false;
        nix.gc.automatic = false;
        services.tailscale.enable = false;
        virtualisation.docker.enable = false;
        services.fwupd.enable = false;
        services.smartd.enable = false;
        myConfig.desktopStability.zram.enable = true;
        zramSwap.enable = false;
        users.users.alice.linger = false;
        nix.settings.fsync-store-paths = false;
      };
      want = {
        fish = false;
        shell = "bash-interactive";
        gc = false;
        optimise = false;
        tailscale = false;
        docker = false;
        fwupd = false;
        linger = false;
        fsync = false;
        yours = [
          "programs.fish.enable"
          "nix.gc.automatic"
          "nix.settings.fsync-store-paths"
          "services.tailscale.enable"
          "users.users.alice.linger"
          "virtualisation.docker.enable"
          "services.fwupd.enable"
          "services.smartd.enable"
          "zramSwap.enable"
        ];
      };
    };
    "block form, a condition and another option" = {
      module =
        {
          config,
          lib,
          pkgs,
          ...
        }:
        {
          nix = {
            gc = {
              automatic = lib.mkIf true false;
              dates = "daily";
            };
            optimise.automatic = true;
          };
          services.tailscale = {
            enable = config.networking.hostName == "x";
          };
          users.users.alice.shell = pkgs.zsh;
          programs.zsh.enable = true;
        };
      want = {
        gc = false;
        gcDates = [ "daily" ];
        tailscale = false;
        shell = "zsh";
        yours = [
          "nix.gc.automatic"
          "nix.gc.dates"
          "nix.optimise.automatic"
          "services.tailscale.enable"
        ];
      };
    };
    "your trusted users stay, and nobody is added" = {
      module.nix.settings.trusted-users = [ "@admins" ];
      want.trusted = [
        "@admins"
        "root"
      ];
    };
    "trust on request joins your list" = {
      module = {
        myConfig.systemSetup.trusted = true;
        nix.settings.trusted-users = [ "@admins" ];
      };
      want.trusted = [
        "@admins"
        "alice"
        "root"
      ];
    };
    "only the clean-up or only the tidy-up is yours" = {
      module.nix.optimise.automatic = false;
      want = {
        optimise = false;
        yours = [ "nix.optimise.automatic" ];
      };
    };
    "comments and strings that look like settings" = {
      # programs.fish.enable = false;
      module.environment.etc.x.text = "/home/*/.cache /* nix.gc.automatic = false; # */";
      want = { };
    };
    "Home Manager's own fish and clean-up" = {
      module =
        { lib, ... }:
        {
          options.home-manager.users = lib.mkOption { type = lib.types.attrs; };
          config.home-manager.users.alice = {
            programs.fish.enable = false;
            nix.gc.automatic = false;
          };
        };
      want = { };
    };
    "options of ours, set by you" = {
      module.myConfig = {
        docker.enable = false;
        desktopStability.enable = false;
        systemSetup.tailscale = false;
      };
      want = {
        docker = false;
        dockerGroup = false;
        fwupd = false;
        tailscale = false;
      };
    };
    "the zone of the installer" = {
      module.time.timeZone = "America/New_York";
      want = { };
    };
    "a Docker option of ours" = {
      module.myConfig.docker.user = null;
      want.dockerGroup = false;
    };
    "rootless Docker" = {
      module.myConfig.docker.rootless = true;
      want = {
        docker = false;
        rootless = true;
        dockerGroup = false;
      };
    };
    "rootless Docker, and the normal one turned on" = {
      module = {
        myConfig.docker.rootless = true;
        virtualisation.docker.enable = true;
      };
      want.dockerGroup = false;
    };
    "forced, and through config" = {
      module =
        { lib, ... }:
        {
          config.programs.fish.enable = lib.mkForce false;
          config.nix.gc.options = "--max-freed 1G";
        };
      want = {
        fish = false;
        shell = "bash-interactive";
        gcOptions = "--max-freed 1G";
        yours = [ "programs.fish.enable" ];
      };
    };
    "NixOS-WSL" = {
      module.myConfig.systemSetup.wsl = true;
      want = {
        nixLd = true;
        tools = true;
        features = [
          "nix-command"
          "flakes"
        ];
      };
    };
    "NixOS-WSL with values of your own" = {
      module = {
        myConfig.systemSetup.wsl = true;
        programs.nix-ld.enable = false;
        nix.settings.experimental-features = [
          "nix-command"
          "flakes"
          "ca-derivations"
        ];
      };
      want = {
        tools = true;
        features = [
          "nix-command"
          "flakes"
          "ca-derivations"
        ];
        yours = [ "programs.nix-ld.enable" ];
      };
    };
    "a copied module imported twice" = {
      module.imports = [ (modules + "/docker.nix") ];
      want = { };
    };
  };
  # Two plain values of yours that differ: NixOS refuses, and so does sys-setup.
  two =
    a: b: value:
    (builtins.tryEval (
      builtins.toJSON (
        value (system {
          imports = [
            a
            b
          ];
        })
      )
    )).success;
  accepted =
    lib.optional (two { programs.fish.enable = true; } { programs.fish.enable = false; } (
      c: c.programs.fish.enable
    )) "programs.fish.enable"
    ++ lib.optional (two { nix.gc.dates = "daily"; } { nix.gc.dates = "monthly"; } (
      c: c.nix.gc.dates
    )) "nix.gc.dates";
  # What sys-setup asks, when nothing imports our file.
  notLoaded =
    (import (nixpkgs + "/nixos/lib/eval-config.nix") {
      system = null;
      modules = [ base ];
    }).config;
  show = lib.generators.toPretty { multiline = false; };
in
lib.concatStringsSep "\n" (
  map (o: "two different values of yours for ${o}: no error") accepted
  ++ lib.optional (notLoaded ? myConfig.systemSetup.yours) "no import: the module seems to be loaded"
  ++ lib.concatLists (
    lib.mapAttrsToList (
      name: case:
      let
        got = values (system case.module);
        want = default // case.want;
      in
      lib.concatMap (
        v: lib.optional (got.${v} != want.${v}) "${name}: ${v} is ${show got.${v}}, not ${show want.${v}}"
      ) (lib.attrNames want)
    ) cases
  )
)
