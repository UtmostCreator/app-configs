# Rehearse the candidate Btrfs layout of ADR-0051 on a blank encrypted disk:
# format with Disko, install, cold boot through UEFI and LUKS, change and
# restore the boot generation, rescue offline, restore a file from a
# snapshot and detect a corrupted block. Evidence for the ADR only: the
# linux-niri host keeps its ext4 layout, and the installer script, the ISO
# and the NVIDIA boot entry are not part of this test.
{ host, vars }:
let
  inherit (host) pkgs;
  installed = host.extendModules {
    modules = [
      ./niri-btrfs-layout.nix
      (
        { lib, modulesPath, ... }:
        {
          imports = [ (modulesPath + "/testing/test-instrumentation.nix") ];
          # The host's nvidia-open entry needs the NVIDIA installer and says
          # nothing about the filesystem. One other generation is enough to
          # prove a generation change.
          specialisation = lib.mkForce {
            no-greeter.configuration.services.greetd.enable = lib.mkForce false;
          };
          system.configurationRevision = lib.mkForce "vm-test";
          boot.loader.timeout = 1;
          # filefrag, to find the block the corruption subtest overwrites.
          environment.systemPackages = [ pkgs.e2fsprogs ];
        }
      )
    ];
  };
  system = installed.config.system.build.toplevel;
  # Only the installer gets a passphrase file. The installed initrd must prompt.
  disk = installed.extendModules {
    modules = [
      {
        disko.devices.disk.main = {
          device = pkgs.lib.mkForce "/dev/disk/by-id/virtio-root";
          content.partitions.root.content.passwordFile = "/run/test-passphrase";
        };
      }
    ];
  };
  prepare = pkgs.lib.getExe disk.config.system.build.formatMount;
  mountExisting = pkgs.lib.getExe disk.config.system.build.mount;
  common.virtualisation = {
    diskImage = "./linux-niri-btrfs.qcow2";
    diskSize = 48 * 1024;
    memorySize = 4096;
    cores = 4;
    useDefaultFilesystems = false;
  };
in
pkgs.testers.runNixOSTest {
  name = "linux-niri-btrfs-rehearsal";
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
      additionalPaths = [ system ];
    };
    boot.supportedFilesystems = [ "btrfs" ];
    nix.enable = true;
    nix.settings.substituters = pkgs.lib.mkForce [ ];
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
        device = "/dev/mapper/linux-niri-root";
        fsType = "btrfs";
      };
    };
  };

  testScript = ''
    ${builtins.readFile ./niri-btrfs-rehearsal.py}
    run_btrfs_rehearsal(
        installer,
        target,
        user="${vars.username}",
        system="${system}",
        prepare="${prepare}",
        mount_existing="${mountExisting}",
        cryptsetup="${pkgs.cryptsetup}/bin/cryptsetup",
    )
  '';
}
