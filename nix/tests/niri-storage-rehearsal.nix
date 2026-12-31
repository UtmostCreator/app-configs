# TODO(niri-trial): pending test and removal, see T-0032.
# Rehearse one storage profile of linux-niri on a blank encrypted disk:
# format with Disko, verify and release the target with the installer's own
# functions, install, cold boot through UEFI and LUKS, run the shipped
# storage verifier, select a rollback with the shipped maintenance command,
# change and restore the boot generation and rescue offline. The Btrfs
# profile (ADR-0051) also restores a file from a snapshot and detects a
# corrupted block. Not part of this test: the live ISO and its interactive
# stages and the NVIDIA boot entry.
{
  host,
  vars,
  benchmark ? false,
}:
let
  inherit (host) pkgs;
  inherit (pkgs) lib;
  storage = if host.config.environment.etc ? "app-configs/storage-profile" then "btrfs" else "ext4";
  mapper = lib.head (lib.attrNames host.config.boot.initrd.luks.devices);
  installed =
    revision:
    host.extendModules {
      modules = [
        (
          { modulesPath, ... }:
          {
            imports = [ (modulesPath + "/testing/test-instrumentation.nix") ];
            # The host's nvidia-open entry needs the NVIDIA installer and says
            # nothing about the filesystem. One other generation is enough to
            # prove a generation change.
            specialisation = lib.mkForce {
              no-greeter.configuration.services.greetd.enable = lib.mkForce false;
            };
            system.configurationRevision = lib.mkForce revision;
            boot.loader.timeout = 1;
            # The test harness sets 7. Kernel device messages can scroll the
            # disk unlock prompt off the screen before the driver sees it.
            boot.consoleLogLevel = lib.mkForce 4;
            # filefrag, to find the block the corruption subtest overwrites.
            environment.systemPackages = [
              pkgs.e2fsprogs
            ]
            ++ lib.optionals benchmark (
              with pkgs;
              [
                docker-buildx
                esbuild
                fio
                nodejs_22
                pnpm
                php84
                php84.packages.composer
                phpunit
                postgresql
                python3
                qemu_kvm
                time
              ]
              ++ lib.optional (storage == "btrfs") compsize
            );
            environment.etc."app-configs/storage-benchmark.py" = lib.mkIf benchmark {
              source = ./niri-storage-benchmark.py;
            };
            virtualisation.docker = lib.mkIf benchmark {
              enable = true;
              storageDriver = "overlay2";
            };
          }
        )
      ];
    };
  # sys-readiness requires a full revision before it checks the failed generation.
  initial = installed (
    if storage == "btrfs" && !benchmark then builtins.hashString "sha1" "vm-test" else "vm-test"
  );
  system = initial.config.system.build.toplevel;
  staged = (installed "vm-staged").extendModules {
    # Keep the login readiness check active. Disabling greetd skips the check
    # and the broken generation would be blessed on its first start.
    modules = [
      { services.greetd.settings.default_session.command = lib.mkForce "${pkgs.coreutils}/bin/false"; }
    ];
  };
  candidate = if benchmark then system else staged.config.system.build.toplevel;
  # The guest exercises the real Git flake, Nix, nixos-rebuild and EFI paths
  # with an offline, prebuilt closure, independent of network substituters.
  updateFlake = pkgs.writeText "niri-rehearsal-update-flake.nix" ''
    {
      outputs = { self }: {
        nixosConfigurations.linux-niri-btrfs.config.system.build = {
          toplevel = builtins.appendContext "${candidate}" {
            "${candidate}".path = true;
          };
          nixos-rebuild = builtins.appendContext "${staged.config.system.build.nixos-rebuild}" {
            "${staged.config.system.build.nixos-rebuild}".path = true;
          };
        };
      };
    }
  '';
  # Only the installer gets a passphrase file. The installed initrd must prompt.
  disk = initial.extendModules {
    modules = [
      {
        disko.devices.disk.main = {
          device = lib.mkForce "/dev/disk/by-id/virtio-root";
          content.partitions.root.content.passwordFile = "/run/test-passphrase";
        };
      }
    ];
  };
  common.virtualisation = {
    diskImage = "./linux-niri-${storage}.qcow2";
    diskSize = 48 * 1024;
    memorySize = 4096;
    cores = 4;
    useDefaultFilesystems = false;
    vlans = lib.mkIf benchmark [ ];
    qemu.networkingOptions = lib.mkIf benchmark (lib.mkForce [ "-nic none" ]);
  };
in
pkgs.testers.runNixOSTest {
  name = "linux-niri-${storage}-${if benchmark then "benchmark" else "rehearsal"}";
  enableOCR = true;

  nodes.installer = {
    imports = [ common ];
    virtualisation = {
      emptyDiskImages = [ 2048 ];
      fileSystems."/" = {
        device = "/dev/vdb";
        fsType = "ext4";
        autoFormat = true;
      };
      writableStore = true;
      additionalPaths = [ system ] ++ lib.optional (storage == "btrfs" && !benchmark) updateFlake;
    };
    boot.supportedFilesystems = [ storage ];
    nix.enable = true;
    nix.settings.substituters = lib.mkForce [ ];
    environment.systemPackages = [
      pkgs.cryptsetup
      pkgs.nixos-install
      pkgs.nixos-enter
    ];
  };
  nodes.target = {
    imports = [ common ];
    virtualisation = {
      useBootLoader = true;
      useEFIBoot = true;
      efi.keepVariables = false;
      mountHostNixStore = false;
      # The VM runner requires a root declaration to build its launch
      # command. UEFI boots the installed system's on-disk configuration.
      fileSystems."/" = {
        device = "/dev/mapper/${mapper}";
        fsType = storage;
      };
    };
  };

  testScript = ''
    ${builtins.readFile ./niri-storage-rehearsal.py}

    ${builtins.readFile ./niri-btrfs-checks.py}
    run_storage_rehearsal(
        installer,
        target,
        storage="${storage}",
        mapper="${mapper}",
        user="${vars.username}",
        benchmark=${if benchmark then "True" else "False"},
        bench_bash="${lib.optionalString benchmark (lib.getExe pkgs.bash)}",
        system="${system}",
        update_flake="${lib.optionalString (storage == "btrfs") (toString updateFlake)}",
        candidate="${lib.optionalString (storage == "btrfs") (toString candidate)}",
        prepare="${lib.getExe disk.config.system.build.formatMount}",
        mount_existing="${lib.getExe disk.config.system.build.mount}",
        cryptsetup="${pkgs.cryptsetup}/bin/cryptsetup",
        install_script="${../hosts/linux-niri/scripts/install.sh}",
    )
  ''
  + lib.optionalString (!benchmark) ''

    with subtest("a destroyed LUKS header is restored from its saved copy (T-0080)"):
        luks = "/dev/disk/by-partlabel/${lib.removeSuffix "root" mapper}luks"
        header = "/root/luks-header.img"
        unlock = f"echo -n {PASSPHRASE} | cryptsetup open --test-passphrase --key-file - {luks}"
        target.shutdown()
        installer.start()
        installer.wait_for_unit("multi-user.target")
        installer.succeed(unlock)
        installer.succeed(f"cryptsetup luksHeaderBackup {luks} --header-backup-file {header}")
        # The saved file is as long as the header area, so no data is overwritten.
        installer.succeed(f"dd if=/dev/zero of={luks} bs=$(stat -c %s {header}) count=1 conv=fsync")
        installer.fail(f"cryptsetup isLuks {luks}")
        installer.fail(unlock)
        installer.succeed(f"cryptsetup --batch-mode luksHeaderRestore {luks} --header-backup-file {header}")
        installer.succeed(unlock)
        installer.shutdown()
        target.start()
        target.wait_for_text("[Pp]assphrase", timeout=120)
        target.send_chars(PASSPHRASE + "\n")
        target.wait_for_unit("multi-user.target")
        target.succeed("test $(readlink -f /run/booted-system) = ${system}")
  '';
}
