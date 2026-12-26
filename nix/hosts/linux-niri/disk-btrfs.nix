# TODO(niri-trial): pending test and removal, see T-0032.
# Storage of the experimental linux-niri-btrfs output (ADR-0051). Everything
# else is the linux-niri configuration.
{ lib, pkgs, ... }:
let
  btrfs = lib.getExe pkgs.btrfs-progs;
  # The native scrub record is root-only. Publish a single health result
  # without exposing that record or giving the verifier additional privileges.
  publishScrubResult = pkgs.writeShellScript "publish-btrfs-scrub-result" ''
    set -euo pipefail
    export LC_ALL=C
    uuid=$(${lib.getExe' pkgs.util-linux "findmnt"} -nro UUID -M "$1")
    [[ $uuid =~ ^[[:alnum:]-]+$ ]]
    state=unknown
    if [[ $SERVICE_RESULT != success ]]; then
      state=failed
    fi
    started=$RUNTIME_DIRECTORY/started
    native=$STATE_DIRECTORY/scrub.status.$uuid
    if [[ -f $started && $native -nt $started ]] && summary=$(${btrfs} scrub status "$1"); then
      if grep -Eq '^Status:[[:space:]]+(aborted|interrupted)$' <<< "$summary"; then
        state=interrupted
      elif grep -Eq '^Status:[[:space:]]+finished$' <<< "$summary"; then
        if [[ $SERVICE_RESULT == success ]] &&
           grep -Eq '^Error summary:[[:space:]]+no errors found$' <<< "$summary"; then
          state=clean
        elif grep -Eq '^Error summary:[[:space:]]+[^[:space:]]' <<< "$summary" &&
             ! grep -Eq '^Error summary:[[:space:]]+no errors found$' <<< "$summary"; then
          state=errors
        fi
      fi
    fi
    temp=$(mktemp "$STATE_DIRECTORY/.app-configs-scrub.XXXXXX")
    trap 'rm -f -- "$temp"' EXIT
    printf '%s %s\n' "$(date -u +%FT%TZ)" "$state" > "$temp"
    chmod 0644 "$temp"
    mv -fT -- "$temp" "$STATE_DIRECTORY/app-configs-scrub.$uuid"
  '';
in
{
  imports = [
    ./disk-common.nix
    (import ./layout-btrfs.nix (
      lib.mkDefault (throw "Map the verified linux-niri-btrfs installation disk by /dev/disk/by-id.")
    ))
  ];

  # The installer, the verifier and sys-update read this marker to choose
  # their storage checks and the flake output. ext4 systems carry none.
  environment.etc."app-configs/storage-profile".text = "btrfs\n";

  services.btrfs.autoScrub = {
    enable = true;
    fileSystems = [ "/" ];
    interval = "monthly";
  };
  systemd.services."btrfs-scrub@".serviceConfig = {
    # Keep NixOS's timer, safeguards and cancellation hook. -r prevents
    # corrective writes even when metadata has a second local copy.
    RuntimeDirectory = "app-configs-btrfs-scrub-%i";
    RuntimeDirectoryMode = "0700";
    ExecStartPre = "${lib.getExe' pkgs.coreutils "touch"} %t/app-configs-btrfs-scrub-%i/started";
    ExecStart = lib.mkForce "${btrfs} scrub start -B -r %f";
    ExecStopPost = "${publishScrubResult} %f";
  };

  # Snapper needs a Btrfs subvolume at /home/.snapshots. Reuse @snapshots
  # and keep its existing mount available to the installer and verifier.
  fileSystems."/home/.snapshots" = {
    device = "/.snapshots";
    fsType = "none";
    options = [
      "bind"
      "x-systemd.requires-mounts-for=/.snapshots"
    ];
  };
  systemd.tmpfiles.rules = [ "z /.snapshots 0700 root root -" ];
  systemd.services.snapperd.unitConfig.RequiresMountsFor = [ "/home/.snapshots" ];

  services.snapper = {
    snapshotInterval = "daily";
    persistentTimer = true;
    configs.home = {
      SUBVOLUME = "/home";
      TIMELINE_CREATE = true;
      TIMELINE_CLEANUP = true;
      TIMELINE_LIMIT_HOURLY = 0;
      TIMELINE_LIMIT_DAILY = 7;
      TIMELINE_LIMIT_WEEKLY = 4;
      TIMELINE_LIMIT_MONTHLY = 0;
      TIMELINE_LIMIT_YEARLY = 0;
    };
  };
}
