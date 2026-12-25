# The Kopia commands of T-0090 on a separate disk, with made-up data: backup, full
# check, restore, power cut, a disk that is pulled out, a full disk, damage, and
# recovery on another machine that has only the disk and the password.
# Run: mise run test:guests backup
{ pkgs }:
let
  node = {
    users.users.alice = {
      isNormalUser = true;
      uid = 1000;
    };
    environment.systemPackages = with pkgs; [
      kopia
      jq
      git
      sqlite
      exfatprogs
    ];
    virtualisation = {
      memorySize = 2048;
      cores = 4;
      diskSize = 8192;
      restrictNetwork = true;
    };
  };
in
pkgs.testers.runNixOSTest {
  name = "backup";
  nodes = {
    machine = {
      imports = [ node ];
      # vdb: ext4. vdc: exFAT, as many external disks have. vdd: a small one.
      virtualisation.emptyDiskImages = [
        3072
        3072
        256
      ];
    };
    # Never saw the original files.
    other = {
      imports = [ node ];
      virtualisation.emptyDiskImages = [ 3072 ];
    };
  };
  testScript = builtins.readFile ./backup-guest.py;
}
