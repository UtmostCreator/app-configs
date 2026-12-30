{
  description = "Personal dev environment for macOS, Linux desktop, Linux CLI, and WSL2";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    # TEMPORARY: last nixpkgs rev before patchelf 0.15.2 -> 0.19.2, which breaks
    # uncached builds that patch prebuilt binaries (semgrep-core aborts, the
    # OpenClaw node runtime segfaults). Only the packages named in
    # nix/overlays/default.nix and profileOverlays below come from here.
    nixpkgs-last-good.url = "github:NixOS/nixpkgs/f20cd90e28fe0403873f473b29e42662cd86e8c4";

    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    disko = {
      url = "github:nix-community/disko/v1.13.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    nix-darwin = {
      url = "github:LnL7/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # The WSL modules for nixosConfigurations.wsl-nixos. A fixed release: an older
    # one (2605.7.2) does not evaluate with our nixpkgs.
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL/2611.7.3";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Vicinae launcher flake — we consume ONLY its Home-Manager module
    # (programs.vicinae) used by linux-desktop and integrated linux-niri
    # (nix/modules/home/vicinae.nix). The Vicinae BINARY comes from nixpkgs
    # (pkgs.vicinae) so it can use a matching NixOS cache entry. We do not rely
    # on the upstream flake's build or its Cachix cache. We still avoid
    # `inputs.nixpkgs.follows = "nixpkgs"` here, matching Vicinae's documented
    # guidance and keeping the door open to the upstream build later.
    # See https://docs.vicinae.com/nixos.
    vicinae.url = "github:vicinaehq/vicinae";

    # Community Vicinae extensions, installed declaratively via
    # programs.vicinae.extensions (e.g. vscode-recents). Light packages, so we
    # follow nixpkgs here for consistency with the rest of the flake.
    vicinae-extensions = {
      url = "github:vicinaehq/extensions";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # OpenClaw gateway (Telegram bot) — we consume its Home-Manager module
    # (programs.openclaw) and overlay (pkgs.openclaw, pkgs.openclawRuntimePlugins)
    # for the linux-desktop host (nix/modules/home/openclaw.nix). The overlay
    # builds against our nixpkgs, so follow it instead of locking a second copy.
    nix-openclaw = {
      url = "github:openclaw/nix-openclaw";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };

    # Local install selection (T-0042). The committed default is the empty
    # file nix/selection/selection.toml, which means "no selection". Scripts
    # that find ~/.config/app-configs/selection/selection.toml pass
    # `--override-input selection path:<dir>`; the override implies
    # --no-write-lock-file, so this lock node never changes. Read only by
    # nix/modules/home/profile.nix via builtins.fromTOML.
    selection = {
      url = "path:./selection";
      flake = false;
    };
  };

  outputs =
    inputs@{
      self,
      nixpkgs,
      home-manager,
      nix-darwin,
      treefmt-nix,
      ...
    }:
    let
      vars = import ./vars/default.nix;
      mkHome = import ./lib/mkhome.nix { inherit inputs; };

      # Formatter config (treefmt-nix), evaluated per supported system so
      # `nix fmt` and `nix flake check` work on both Linux and macOS hosts.
      formatterSystems = [
        "x86_64-linux"
        "aarch64-darwin"
      ];
      forAllSystems = nixpkgs.lib.genAttrs formatterSystems;
      treefmtEval = forAllSystems (
        system: treefmt-nix.lib.evalModule nixpkgs.legacyPackages.${system} ./treefmt.nix
      );

      bootstrapPackages =
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        {
          inherit (pkgs) chezmoi mise lefthook;
          home-manager = home-manager.packages.${system}.default;
        };

      # Per-profile extra overlays. nix-openclaw's overlay adds top-level
      # attrs (openclaw, qmd, ...), so only the profile that uses it gets it.
      # TEMPORARY: the OpenClaw stack is built from nixpkgs-last-good (see the
      # input) and only the attrs the HM module reads are re-exported. Swap
      # back to `[ inputs.nix-openclaw.overlays.default ]` once
      # `nix build ./nix#homeConfigurations.linux-desktop.activationPackage`
      # builds with it on current nixpkgs.
      openclawFromLastGood =
        _final: prev:
        let
          pinned = import inputs.nixpkgs-last-good {
            inherit (prev.stdenv.hostPlatform) system;
            overlays = [ inputs.nix-openclaw.overlays.default ];
          };
        in
        {
          inherit (pinned)
            openclaw
            openclaw-gateway
            openclawPackages
            openclawRuntimePlugins
            ;
        };
      profileOverlays = {
        linux-desktop = [ openclawFromLastGood ];
      };

      mkProfile =
        name:
        let
          profile = vars.profiles.${name};
        in
        mkHome {
          inherit (profile) system homeDirectory stateVersion;
          username = vars.username;
          modules = [ (./hosts + "/${name}/home.nix") ];
          overlays = profileOverlays.${name} or [ ];
        };

      # TODO(niri-trial): pending test and removal, see T-0032.
      # The linux-niri system on one of its storage layouts.
      mkNiriHost =
        storage:
        nixpkgs.lib.nixosSystem {
          specialArgs = { inherit inputs self vars; };
          modules = [
            ./hosts/linux-niri/system.nix
            { myConfig.veilaTrial.enable = true; }
            inputs.disko.nixosModules.disko
            storage
            ./hosts/linux-niri/hardware.nix
          ];
        };
      # TODO(niri-trial): pending test and removal, see T-0032.
      mkNiriInstaller =
        host:
        let
          btrfs = host.config.environment.etc ? "app-configs/storage-profile";
          preparation = host.extendModules {
            modules = [
              {
                disko.devices.disk.main.device = nixpkgs.lib.mkForce "/dev/disk/by-id/app-configs-install-target";
              }
            ];
          };
        in
        nixpkgs.lib.nixosSystem {
          specialArgs = {
            installTools = self.packages.x86_64-linux;
            targetSystem = host.config.system.build.toplevel;
          };
          modules = [
            ./hosts/linux-niri/installer-iso.nix
            (nixpkgs.lib.mkIf btrfs {
              environment.etc."app-configs/linux-niri-prepare".source =
                nixpkgs.lib.getExe preparation.config.system.build.formatMount;
              environment.etc."app-configs/linux-niri-mount".source =
                nixpkgs.lib.getExe preparation.config.system.build.mount;
            })
          ];
        };
    in
    {
      # `nix fmt` formats the tree.
      formatter = forAllSystems (system: treefmtEval.${system}.config.build.wrapper);

      # CHECK LEVELS (what each command proves, cheapest first):
      #   1. EVALUATION, any host: `nix flake check ./nix --all-systems --no-build`
      #      evaluates every system's checks, so a module broken for another
      #      platform fails here, but nothing is built and no remote builder is
      #      needed. The home-*/darwin-* checks below are writeText sentinels
      #      over a drvPath: tiny per-system derivations that this level never
      #      builds.
      #   2. NATIVE CHECK BUILD: plain `nix flake check ./nix` builds only the
      #      current system's checks, including formatting, the sentinels and
      #      Niri config validation on x86_64-linux. Building a
      #      sentinel does NOT build the host closure; it only proves the
      #      configuration evaluates.
      #   3. REAL BUILD: `nix build --no-link
      #      ./nix#homeConfigurations.<profile>.activationPackage` builds the
      #      closure. CI does this for linux-cli and wsl-nixos; sys-update builds
      #      the real host. Darwin closures need a darwin builder.
      checks = forAllSystems (
        system:
        {
          python-refactor = import ./tests/python-refactor.nix nixpkgs.legacyPackages.${system};
          formatting = treefmtEval.${system}.config.build.check self;
        }
        // nixpkgs.lib.mapAttrs' (
          name: _profile:
          nixpkgs.lib.nameValuePair "home-${name}" (
            # Evaluation-level check only (see CHECK LEVELS above): forces
            # evaluation of the profile without building its closure. The
            # sentinel is itself a per-system derivation, so building it for
            # another system (no --no-build) needs a builder for that system.
            nixpkgs.legacyPackages.${system}.writeText "home-${name}-evaluation" (
              builtins.unsafeDiscardStringContext self.homeConfigurations.${name}.activationPackage.drvPath
            )
          )
        ) (nixpkgs.lib.filterAttrs (_: profile: profile.system == system) vars.profiles)
        // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") (
          import ./tests/linux-config.nix {
            inherit self;
            inherit (vars) username;
            pkgs = nixpkgs.legacyPackages.${system};
          }
        )
        // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
          # What a computer gets when configuration.nix and `sys-setup` differ.
          system-setup-module =
            let
              wrong = import ./tests/system-setup-module.nix {
                inherit nixpkgs;
                modules = ./modules/nixos;
              };
            in
            assert nixpkgs.lib.assertMsg (wrong == "") wrong;
            nixpkgs.legacyPackages.${system}.writeText "system-setup-module" "";
          # TODO(niri-trial): pending test and removal, see T-0032.
          niri-config =
            let
              host = self.nixosConfigurations.linux-niri;
              cfg = host.config;
              home = cfg.home-manager.users.${vars.username};
              validated = host.pkgs.runCommand "linux-niri-config" { } ''
                ${cfg.programs.niri.package}/bin/niri validate -c ${home.xdg.configFile."niri/config.kdl".source}
                touch "$out"
              '';
            in
            assert cfg.programs.niri.enable && cfg.services.greetd.enable;
            # Force host assertions even when building only this check.
            builtins.seq cfg.system.build.toplevel validated;
          # The Kopia behaviour ADR-0086 relies on, with the version the laptop
          # installs. Small dummy data; it runs in seconds.
          kopia-behaviour =
            let
              pkgs = nixpkgs.legacyPackages.${system};
            in
            pkgs.runCommand "kopia-behaviour"
              {
                nativeBuildInputs = [
                  pkgs.jq
                  pkgs.kopia
                ];
              }
              ''
                mkdir work
                bash ${./tests/kopia-behaviour.sh} "$PWD/work"
                touch "$out"
              '';
        }
        // nixpkgs.lib.optionalAttrs (system == vars.profiles.macos.system) {
          darwin-macos = nixpkgs.legacyPackages.${system}.writeText "darwin-macos-evaluation" (
            builtins.unsafeDiscardStringContext self.darwinConfigurations.macos.system.drvPath
          );
        }
      );

      # Pinned nix-darwin CLI (from the nix-darwin input) so bootstrap can run
      # it before darwin-rebuild is installed:
      #   sudo nix run <repo>/nix#darwin-rebuild -- switch --flake <repo>/nix#macos
      packages.aarch64-darwin.darwin-rebuild =
        nix-darwin.packages.${vars.profiles.macos.system}.darwin-rebuild;

      packages.x86_64-linux.ci-python = nixpkgs.legacyPackages.x86_64-linux.python3.withPackages (ps: [
        ps.pytest
      ]);
      packages.x86_64-linux.chezmoi = (bootstrapPackages "x86_64-linux").chezmoi;
      packages.x86_64-linux.mise = (bootstrapPackages "x86_64-linux").mise;
      packages.x86_64-linux.lefthook = (bootstrapPackages "x86_64-linux").lefthook;
      packages.x86_64-linux.home-manager = (bootstrapPackages "x86_64-linux").home-manager;

      packages.aarch64-darwin.chezmoi = (bootstrapPackages "aarch64-darwin").chezmoi;
      packages.aarch64-darwin.mise = (bootstrapPackages "aarch64-darwin").mise;
      packages.aarch64-darwin.lefthook = (bootstrapPackages "aarch64-darwin").lefthook;
      packages.aarch64-darwin.home-manager = (bootstrapPackages "aarch64-darwin").home-manager;

      packages.x86_64-linux.disko = inputs.disko.packages.x86_64-linux.disko;

      # TODO(niri-trial): pending test and removal, see T-0032.
      packages.x86_64-linux.niri-installer-iso =
        (mkNiriInstaller self.nixosConfigurations.linux-niri).config.system.build.isoImage;
      # TODO(niri-trial): pending test and removal, see T-0032.
      packages.x86_64-linux.niri-btrfs-installer-iso =
        (mkNiriInstaller self.nixosConfigurations.linux-niri-btrfs).config.system.build.isoImage;

      # The install-time device can change when moving an SSD from USB to
      # internal storage. Both the installer and the host import this layout.
      diskoConfigurations =
        nixpkgs.lib.mapAttrs
          (
            _: layout:
            { targetDisk, ... }:
            assert nixpkgs.lib.assertMsg (
              builtins.match "/dev/disk/by-id/[A-Za-z0-9][A-Za-z0-9._:+-]*" targetDisk != null
              && builtins.match ".*-part[0-9]+" targetDisk == null
            ) "Pass the verified whole-disk by-id path using --argstr targetDisk.";
            import layout targetDisk
          )
          {
            # TODO(niri-trial): pending test and removal, see T-0032.
            linux-niri = ./hosts/linux-niri/layout.nix;
            linux-niri-btrfs = ./hosts/linux-niri/layout-btrfs.nix;
          };

      # TODO(niri-trial): pending test and removal, see T-0032.
      packages.x86_64-linux.niri-install-test = import ./tests/niri-install.nix {
        host = self.nixosConfigurations.linux-niri;
        inherit vars;
      };

      # Each storage profile on a blank encrypted disk in a VM, driven through
      # the installer's functions, the shipped verifier and sys-update
      # rollback. The Btrfs run is the evidence for ADR-0051. Under
      # legacyPackages so that `nix flake check` in ops/update-all.sh does not
      # evaluate two more systems each (ADR-0054);
      # `nix build ./nix#niri-ext4-rehearsal-test.driver` still finds them.
      legacyPackages.x86_64-linux = {
        # TODO(niri-trial): pending test and removal, see T-0032.
        niri-ext4-benchmark-test = import ./tests/niri-storage-rehearsal.nix {
          host = self.nixosConfigurations.linux-niri;
          inherit vars;
          benchmark = true;
        };
        # TODO(niri-trial): pending test and removal, see T-0032.
        niri-btrfs-benchmark-test = import ./tests/niri-storage-rehearsal.nix {
          host = self.nixosConfigurations.linux-niri-btrfs;
          inherit vars;
          benchmark = true;
        };
        # TODO(niri-trial): pending test and removal, see T-0032.
        niri-btrfs-install-test = import ./tests/niri-install.nix {
          host = self.nixosConfigurations.linux-niri-btrfs;
          iso = self.packages.x86_64-linux.niri-btrfs-installer-iso;
          inherit vars;
        };
        # Real install, update, power cut and rollback of the Home Manager setup;
        # run them with `mise run test:guests`.
        home-acceptance-update-test = import ./tests/home-acceptance.nix {
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
          inherit inputs;
          part = "update";
        };
        home-acceptance-interruption-test = import ./tests/home-acceptance.nix {
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
          inherit inputs;
          part = "interruption";
        };
        home-acceptance-recovery-test = import ./tests/home-acceptance.nix {
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
          inherit inputs;
          part = "recovery";
        };
        # `sys-setup --apply` in a NixOS machine.
        home-acceptance-system-test = import ./tests/system-setup-guest.nix {
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
          inherit inputs;
          part = "system";
        };
        home-acceptance-system-recovery-test = import ./tests/system-setup-guest.nix {
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
          inherit inputs;
          part = "system-recovery";
        };
        # Backup and recovery with Kopia, on made-up data.
        home-acceptance-backup-test = import ./tests/backup-guest.nix {
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
        };
        # TODO(niri-trial): pending test and removal, see T-0032.
        niri-ext4-rehearsal-test = import ./tests/niri-storage-rehearsal.nix {
          host = self.nixosConfigurations.linux-niri;
          inherit vars;
        };
        # TODO(niri-trial): pending test and removal, see T-0032.
        niri-btrfs-rehearsal-test = import ./tests/niri-storage-rehearsal.nix {
          host = self.nixosConfigurations.linux-niri-btrfs;
          inherit vars;
        };
      };

      # TODO(niri-trial): pending test and removal, see T-0032.
      packages.x86_64-linux.niri-workflow-apps =
        let
          inherit (self.nixosConfigurations.linux-niri) pkgs;
        in
        pkgs.linkFarmFromDrvs "niri-workflow-apps" (import ./hosts/linux-niri/workflow-apps.nix pkgs);

      homeConfigurations = {
        # TODO(gnome-removal): goes when the owner approves it, see T-0101 (first decide whether another Linux desktop stays supported).
        linux-desktop = mkProfile "linux-desktop";
        linux-cli = mkProfile "linux-cli";
        wsl-nixos = mkProfile "wsl-nixos";
        # macOS standalone HM still exposed for hosts not running nix-darwin.
        macos = mkProfile "macos";
      };

      # TODO(niri-trial): pending test and removal, see T-0032.
      # TODO(gnome-removal): goes when the owner approves it, see T-0101.
      # niri pilot (PC 2), build-only: GNOME default, niri as a second session.
      # `nix flake check` evaluates it. See nix/hosts/linux-desktop-pilot.
      nixosConfigurations.linux-desktop-pilot = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit self vars; };
        modules = [ ./hosts/linux-desktop-pilot/system.nix ];
      };

      # TODO(niri-trial): pending test and removal, see T-0032.
      nixosConfigurations.linux-niri = mkNiriHost ./hosts/linux-niri/disk.nix;
      # TODO(niri-trial): pending test and removal, see T-0032.
      # Experimental (ADR-0051): the same system on the Btrfs layout. VM
      # evidence only; no installed machine uses it.
      nixosConfigurations.linux-niri-btrfs = mkNiriHost ./hosts/linux-niri/disk-btrfs.nix;

      # Not on a computer yet: the trial and the move are in
      # docs/work/active/T-0029-nixos-system-ownership/wsl-plan.md.
      nixosConfigurations.wsl-nixos = nixpkgs.lib.nixosSystem {
        specialArgs = { inherit inputs self vars; };
        modules = [
          inputs.nixos-wsl.nixosModules.default
          ./hosts/wsl-nixos/system.nix
        ];
      };

      packages.x86_64-linux.install-claude =
        (import nixpkgs {
          system = "x86_64-linux";
          config.allowUnfreePredicate = pkg: nixpkgs.lib.getName pkg == "claude-code";
        }).claude-code;
      # TODO(niri-trial): pending test and removal, see T-0032.
      packages.x86_64-linux.niri-session-vm-test = import ./tests/niri-session.nix {
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
        inherit inputs self vars;
      };
      # TODO(niri-trial): pending test and removal, see T-0032.
      packages.x86_64-linux.niri-boot-fallback-vm-test = import ./tests/niri-boot-fallback.nix {
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
      };
      # TODO(niri-trial): pending test and removal, see T-0032.
      packages.x86_64-linux.niri-workload-isolation-vm-test = import ./tests/niri-workload-isolation.nix {
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
        inherit inputs self vars;
      };
      # TODO(niri-trial): pending test and removal, see T-0032.
      # Only the driver: this test needs a GPU, which the build sandbox lacks.
      packages.x86_64-linux.niri-graphical-vm-driver =
        (import ./tests/niri-graphical.nix {
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
          inherit inputs self vars;
        }).driver;

      # TODO(niri-trial): lock and suspend acceptance for T-0032.
      packages.x86_64-linux.niri-veila-vm-driver =
        (import ./tests/niri-graphical.nix {
          pkgs = nixpkgs.legacyPackages.x86_64-linux;
          inherit inputs self vars;
          veilaTrial = true;
        }).driver;

      # TODO(niri-trial): pending test and removal, see T-0032.
      # VM smoke test for the pilot: boots it in QEMU (GDM, GNOME default,
      # niri login). Built on demand, not by `nix flake check`:
      #   nix build --no-link -L "git+file://$PWD?dir=nix#packages.x86_64-linux.pilot-vm-test"
      # TODO(gnome-removal): goes when the owner approves it, see T-0101.
      packages.x86_64-linux.pilot-vm-test = import ./tests/pilot-vm.nix {
        pkgs = nixpkgs.legacyPackages.x86_64-linux;
        inherit self vars;
      };

      darwinConfigurations.macos = nix-darwin.lib.darwinSystem {
        system = vars.profiles.macos.system;
        specialArgs = { inherit inputs vars; };
        modules = [
          ./hosts/macos/darwin.nix
          home-manager.darwinModules.home-manager
          {
            nixpkgs.config.allowUnfree = true;
            nixpkgs.overlays = [ (import ./overlays { inherit inputs; }) ];
            system.primaryUser = vars.username;
            home-manager.useGlobalPkgs = true;
            home-manager.useUserPackages = true;
            home-manager.extraSpecialArgs = {
              inherit inputs;
              username = vars.username;
            };
            home-manager.users.${vars.username} = {
              imports = [ ./hosts/macos/home.nix ];
              home = {
                username = vars.username;
                inherit (vars.profiles.macos) homeDirectory stateVersion;
              };
            };
          }
        ];
      };
    };
}
