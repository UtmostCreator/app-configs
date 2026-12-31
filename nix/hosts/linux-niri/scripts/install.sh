#!/usr/bin/env bash
# TODO(niri-trial): pending test and removal, see T-0032.
# Install the reviewed linux-niri generation from the project live USB.
# Fresh external USB target by default. Root/ESP inspection and rescue use the runbook.
#
# --internal (owner, 2026-12-30, after a laptop installation that this script refused):
#   Needs: the same live medium, and a writable NVMe or SATA whole disk.
#   May change: that one disk, which is ERASED with what is on it. Other disks
#     may stay connected; they are listed and never opened or written.
#   Must stay true: the target is not the live medium, is idle (no mount, swap
#     or holder), keeps its identity from selection to the last write, and is
#     erased only after its device name is typed for the disk shown.
#   Success: as without --internal. A failure after the confirmation leaves the
#     target erased or partly prepared; a new run with --internal erases it again.
#   --revision and --system are optional here: the medium names both, and the
#     confirmation shows them.
usage() {
  printf '%s\n' 'Usage: bash ops/niri/install.sh [--scan]' \
    '       bash ops/niri/install.sh --install --target BY_ID --revision FULL_SHA --system STORE_PATH' \
    '       bash ops/niri/install.sh --install --internal --target BY_ID [--revision FULL_SHA --system STORE_PATH]'
}

# Storage identity of the ext4 profile. select_storage replaces it when the
# system closure names the experimental Btrfs profile (ADR-0051).
storage=ext4 flake_output=linux-niri
mapper=linux-niri-root esp_label=linux-niri-esp luks_label=linux-niri-luks

message() {
  printf '%s  %s\n' "$1" "$2"
  printf '%s elapsed=%ss stage=%s %s %s\n' "$(date -u +%FT%TZ)" "$SECONDS" "$phase" "$1" "$2" >> "$log"
}

stage() {
  phase=$1
  stage_events+=( "$(date -u +%FT%TZ) elapsed=${SECONDS}s stage=$phase started" )
  message INFO "[$1] $2"
  if [[ ${target_mounted:-false} == true ]]; then save_log; fi
}

# Call only for noninteractive, non-secret commands. Preserve both exits even
# when errexit is active or a logger fails after the child succeeds.
run_logged() {
  local label=$1
  shift
  local -a result
  local summary_rc=0
  if [[ -n ${persisted_log:-} ]]; then
    verify_mounts || return 1
    if "$@" 2>&1 | tee -a "$log" | sudo -n tee -a -- "$persisted_log" >/dev/null; then
      result=( "${PIPESTATUS[@]}" )
    else
      result=( "${PIPESTATUS[@]}" )
    fi
  elif "$@" 2>&1 | tee -a "$log" >/dev/null; then
    result=( "${PIPESTATUS[@]}" )
  else
    result=( "${PIPESTATUS[@]}" )
  fi
  message INFO "$label command_exit=${result[0]} logger_exit=${result[1]} target_logger_exit=${result[2]:-unused}" ||
    { summary_rc=1; printf 'FAIL  Could not save step status to the live log.\n' >&2; }
  if (( result[0] != 0 )); then return "${result[0]}"; fi
  if (( result[1] != 0 )); then return "${result[1]}"; fi
  if (( ${result[2]:-0} != 0 )); then return "${result[2]}"; fi
  return "$summary_rc"
}

save_log() {
  verify_mounts || return 1
  if [[ -z $persisted_log ]]; then
    sudo -n install -d -m 0700 /mnt/var/log/app-configs || return 1
    persisted_log=$(sudo -n mktemp /mnt/var/log/app-configs/install-XXXXXXXX.log) || return 1
  fi
  local snapshot
  snapshot=$(sudo -n mktemp /mnt/var/log/app-configs/.checkpoint-XXXXXXXX) || return 1
  sudo -n install -m 0600 -- "$log" "$snapshot" &&
    sudo -n mv -fT -- "$snapshot" "$persisted_log"
}

fail() {
  local status=$1 reason=$2
  trap - ERR INT TERM
  set +e
  message FAIL "$reason (exit $status)" >&2
  message INFO "Disk preparation: $preparation. System copy: $copy_state. First boot: unverified." >&2
  if [[ $preparation != unstarted ]]; then
    message ACTION 'Inspect the existing target from the live USB. Never repeat formatting for recovery.' >&2
  fi
  if [[ $target_mounted == true ]]; then
    if save_log; then printf 'Target log: %s\n' "$persisted_log" >&2
    else printf 'WARN  Could not persist the log to the verified target.\n' >&2; fi
  fi
  printf 'Private live log: %s (export before powering off).\n' "$log" >&2
  exit "$status"
}

require() {
  local reason=$1
  shift
  "$@" || fail 1 "$reason"
}

media_disk() {
  local source node
  source=$(findmnt -rn -M /iso -t iso9660 -o SOURCE) || return 1
  [[ -b "$source" ]] || return 1
  node=$(lsblk -snrpo NAME,TYPE "$source" | awk '$2 == "disk" {print $1}') || return 1
  [[ -b "$node" ]] || return 1
  printf '%s\n' "$node"
}

preflight() {
  require 'expected x86_64' test "$(uname -m)" = x86_64
  require 'boot the installer in 64-bit UEFI mode' test "$(cat /sys/firmware/efi/fw_platform_size)" = 64
  installer=$(media_disk)
  revision=$(cat /iso/APP-CONFIGS-REVISION)
  system=$(cat /etc/app-configs/linux-niri-toplevel)
  [[ "$revision" =~ ^[a-f0-9]{40}$ && "$system" =~ ^/nix/store/[a-z0-9]+-nixos-system-linux-niri-[a-zA-Z0-9._-]+$ ]]
  require 'recorded system closure is missing' test -x "$system/bin/switch-to-configuration"
  require 'recorded system names an unknown storage profile' select_storage
  require 'live bundle does not match the revision marker' test \
    "$(git bundle list-heads /iso/app-configs.bundle refs/heads/main)" = "$revision refs/heads/main"
  printf 'revision=%s\nsystem=%s\ninstaller=%s\nstorage=%s\n' "$revision" "$system" "$installer" "$storage" >> "$log"
  printf 'NixOS Installer · linux-niri\nx86_64 · UEFI · %s\n' "${system##*-linux-niri-}"
  message PASS 'System and live media verified.'
}

# The closure to install names its own profile; ext4 closures carry no marker.
select_storage() {
  local marker=$system/etc/app-configs/storage-profile
  if [[ ! -e $marker && ! -L $marker ]]; then return 0; fi
  [[ $(cat "$marker") == btrfs ]] || return 1
  storage=btrfs flake_output=linux-niri-btrfs
  mapper=linux-niri-btrfs-root esp_label=linux-niri-btrfs-esp luks_label=linux-niri-btrfs-luks
}

# One line per expected mount: mount point, filesystem, device, subvolume.
target_mounts() {
  local pair
  if [[ $storage == btrfs ]]; then
    for pair in :@ /home:@home /nix:@nix /var:@var /.snapshots:@snapshots; do
      printf '/mnt%s btrfs /dev/mapper/%s %s\n' "${pair%%:*}" "$mapper" "${pair##*:}"
    done
  else
    printf '/mnt ext4 /dev/mapper/%s -\n' "$mapper"
  fi
  printf '/mnt/boot vfat /dev/disk/by-partlabel/%s -\n' "$esp_label"
}

inventory() {
  lsblk -e7 -o NAME,TYPE,SIZE,MODEL,TRAN,FSTYPE,MOUNTPOINTS
  printf 'Use the physical label and a whole-disk link in /dev/disk/by-id/.\n'
}

disk_identity() {
  local resolved
  resolved=$(readlink -e "$target") || return 1
  [[ -b "$resolved" ]] || return 1
  lsblk -bdnro MAJ:MIN,SIZE,TYPE,TRAN,RO,SERIAL,WWN "$resolved"
}

disk_idle() {
  local listing node kind parent holders mounted
  # Only the erase path needs the checked nodes after this function returns.
  if [[ -n ${2:-} ]]; then
    local -n checked=$2
  else
    local -a checked
  fi
  checked=()
  listing=$(lsblk -nr -o KNAME,TYPE,PKNAME "$1") || return 1
  while read -r node kind parent; do
    if (( ${#checked[@]} == 0 )); then
      [[ $kind == disk && /dev/$node == "$1" && -z $parent ]] || return 1
    else
      [[ $kind == part && $parent == "${checked[0]}" && $node != */* && $node != . && $node != .. ]] || return 1
    fi
    holders=$(ls -A "/sys/class/block/$node/holders") || return 1
    mounted=$(lsblk -dnro MOUNTPOINTS "/dev/$node") || return 1
    [[ -z "$holders" && -z "$mounted" ]] || return 1
    checked+=("$node")
  done <<< "$listing"
}

select_disk() {
  local wwn serial
  [[ "$target" =~ ^/dev/disk/by-id/[a-zA-Z0-9_.:+-]+$ && ! "$target" =~ -part[0-9]+$ && -L $target ]] ||
    fail 1 'target must be a persistent whole-disk by-id link'
  disk=$(readlink -e "$target")
  require 'the live installer cannot be selected' test "$disk" != "$installer"
  if [[ ${internal:-false} == true ]]; then
    [[ $(lsblk -dnro TYPE "$disk") == disk && $(lsblk -dnro TRAN "$disk") =~ ^(nvme|sata)$ &&
       $(lsblk -dnro RO "$disk") == 0 ]] ||
      fail 1 'with --internal only a writable NVMe or SATA disk is supported'
  else
    [[ $(lsblk -dnro TYPE "$disk") == disk && $(lsblk -dnro TRAN "$disk") == usb && $(lsblk -dnro RO "$disk") == 0 ]] ||
      fail 1 'only a writable external USB disk is supported'
  fi
  wwn=$(lsblk -dnro WWN "$disk")
  serial=$(lsblk -dnro SERIAL "$disk")
  [[ "$wwn" =~ ^0x[[:xdigit:]]{6,}$ || "$serial" =~ ^[[:alnum:]_.-]{5,}$ ]] ||
    fail 1 'target lacks a stable WWN or serial'
  selected_identity=$(disk_identity)
  [[ -n $selected_identity ]]
  printf 'target=%s identity=%s\n' "$target" "$selected_identity" >> "$log"
}

blank_target() {
  local types signatures
  types=$(lsblk -nr -o TYPE "$disk") || return 1
  [[ $types == disk ]] || return 1
  signatures=$(sudo -n wipefs --noheadings --output TYPE -- "$target") || return 1
  [[ -z $signatures ]]
}

guard_isolation() {
  local disks allowed current_media active_swap swap
  current_media=$(media_disk) || return 1
  [[ "$current_media" == "$installer" ]] || return 1
  [[ "$(readlink -e "$target")" == "$disk" ]] || return 1
  [[ "$(disk_identity)" == "$selected_identity" ]] || return 1
  disks=$(lsblk -dnrpo NAME,TYPE |
    awk '$2 == "disk" && $1 !~ /^\/dev\/zram[0-9]+$/ {print $1}' | sort) || return 1
  allowed=$(printf '%s\n' "$disk" "$installer" | sort) || return 1
  if [[ ${internal:-false} == true ]]; then
    # Other disks may stay connected. Both of ours must still be there.
    [[ "$disk" != "$installer" ]] || return 1
    grep -Fxq -- "$disk" <<< "$disks" || return 1
    grep -Fxq -- "$installer" <<< "$disks" || return 1
  else
    [[ "$disks" == "$allowed" ]] || return 1
  fi
  active_swap=$(swapon --noheadings --raw --show=NAME) || return 1
  while IFS= read -r swap; do
    [[ -z $swap || $swap =~ ^/dev/zram[0-9]+$ ]] || return 1
  done <<< "$active_swap"
}

# The Niri partition names may exist only on the target that is about to be erased.
own_labels() {
  local label node parent
  for label in "$esp_label" "$luks_label"; do
    [[ -e /dev/disk/by-partlabel/$label || -L /dev/disk/by-partlabel/$label ]] || continue
    node=$(readlink -e "/dev/disk/by-partlabel/$label") || return 1
    parent=$(lsblk -dnro PKNAME "$node") || return 1
    [[ -n $parent && "/dev/$parent" == "$disk" ]] || return 1
  done
}

guard_fresh_target() {
  local mounts contents
  guard_isolation || return 1
  disk_idle "$disk" "$@" || return 1
  if [[ ${erase_pending:-false} == true ]]; then
    own_labels || return 1
  else
    blank_target || return 1
    [[ ! -e /dev/disk/by-partlabel/$esp_label && ! -e /dev/disk/by-partlabel/$luks_label ]] || return 1
  fi
  [[ ! -L /mnt && ! -e /dev/mapper/$mapper ]] || return 1
  mounts=$(findmnt -rn -o TARGET) || return 1
  if grep -Eq '^/mnt(/|$)' <<< "$mounts"; then return 1; fi
  if [[ -e /mnt ]]; then
    [[ -d /mnt ]] || return 1
    contents=$(ls -A /mnt) || return 1
    [[ -z $contents ]] || return 1
  fi
}

validate_deployment() {
  local checkout=$scratch/checkout flake preview device_assignment
  git clone -q -b main /iso/app-configs.bundle "$checkout" >> "$log" 2>&1
  test "$(git -C "$checkout" rev-parse HEAD)" = "$revision"
  test -f "$checkout/ops/niri/verify-first-boot.sh"
  account=$(timeout 60 nix eval --offline --raw -f "$checkout/nix/vars/default.nix" username 2>> "$log")
  [[ "$account" =~ ^[a-z_][a-z0-9_-]*$ && "$account" != root ]]
  if [[ $storage == btrfs ]]; then
    # The Btrfs ISO carries the Disko script built from the same locked
    # layout as the deployed closure. Resolve it before any disk writes.
    prepare=$(readlink -e /etc/app-configs/linux-niri-prepare) || return 1
    device_assignment='  device=/dev/disk/by-id/app-configs-install-target'
  else
    flake="git+file://$checkout?dir=nix&rev=$revision"
    preview=$(timeout 600 nix run --max-jobs 1 --cores 2 --no-update-lock-file "$flake#disko" -- \
      --dry-run --mode format,mount --flake "$flake#$flake_output" --argstr targetDisk "$target" 2>> "$log")
    printf '%s\n' "$preview" >> "$log"
    prepare=${preview##*$'\n'}
    device_assignment="  device=$target"
  fi
  [[ "$prepare" == /nix/store/*-disko-format-mount/bin/disko-format-mount && -x "$prepare" ]] || return 1
  bash -n "$prepare" && grep -Fxq "$device_assignment" "$prepare"
}

explain_credentials() {
  printf '%s\n' \
    'Choose two different secrets before continuing.' \
    '  LUKS passphrase: unlocks the encrypted SSD before NixOS starts.' \
    '  Login password: signs in to NixOS after unlock and authorizes sudo.' \
    'Save both in a password manager you can open on another device.' \
    'Choose a long LUKS passphrase you can type at the boot screen.' \
    'Enter each secret only when its password prompt appears.'
}

confirm_erase() {
  local answer
  require 'isolate all other drives and ensure the target is idle and fresh' guard_fresh_target
  explain_credentials
  if [[ ${internal:-false} == true ]]; then
    message WARN 'The selected disk is ERASED, with every partition and file on it. This cannot be undone.'
    printf 'On it now:\n'
    lsblk -o NAME,SIZE,FSTYPE,LABEL "$disk"
    printf 'These disks stay connected and are not touched:\n'
    lsblk -dnpo NAME,SIZE,MODEL | awk -v target="$disk" -v live="$installer" \
      '$1 != target && $1 != live && $1 !~ /zram/ { print "  " $0 }'
  else
    message WARN 'Disko will partition and format the selected blank disk.'
  fi
  printf '%s · %s\n' "$(lsblk -dno MODEL "$disk")" "$(lsblk -dno SIZE "$disk")"
  printf '%s · serial %s · WWN %s\n' "$disk" "$(lsblk -dno SERIAL "$disk")" "$(lsblk -dno WWN "$disk")"
  printf 'Deployment %s installs %s\n' "${revision:0:12}" "${system:-}"
  printf 'Compare deployment %s with your reviewed record.\n' "${revision:0:12}"
  printf 'Target: %s\n' "$target"
  if [[ ${internal:-false} == true ]]; then
    read -r -p "To erase, type the device name shown above, $disk (Enter cancels): " answer ||
      fail 2 'operator cancelled'
    [[ $answer == "$disk" ]] || fail 2 'operator cancelled or target did not match'
    return 0
  fi
  read -r -p 'To erase, retype the entire displayed by-id path (Enter cancels): ' answer ||
    fail 2 'operator cancelled'
  [[ $answer == "$target" ]] || fail 2 'operator cancelled or target did not match'
}

# --internal only: remove what is on the approved target, so that the same
# blank-disk checks as for a fresh disk hold before Disko runs.
erase_target() {
  local node
  local -a nodes=()
  # Erase only the nodes checked by the final guard. A second lsblk can
  # return a partial list on failure or see a different device.
  require 'disk identity, mounts or isolation changed' guard_fresh_target nodes
  preparation='attempted; changes unknown'
  for node in "${nodes[@]:1}"; do
    run_logged "Erase /dev/$node" sudo -n wipefs --all --quiet -- "/dev/$node" ||
      fail 1 'a partition of the target could not be erased'
  done
  run_logged "Erase $disk" sudo -n wipefs --all --quiet -- "$disk" || fail 1 'the target could not be erased'
  # wipefs leaves the backup partition table at the end of the disk, and a
  # partitioning tool can bring the old partitions back from it.
  local sectors
  sectors=$(sudo -n blockdev --getsz "$disk") || fail 1 'the size of the target could not be read'
  if ! [[ $sectors =~ ^[0-9]+$ ]] || (( sectors <= 16384 )); then
    fail 1 'the size of the target could not be read'
  fi
  run_logged 'Clear the first partition table' \
    sudo -n dd if=/dev/zero of="$disk" bs=512 count=8192 conv=fsync status=none ||
    fail 1 'the partition tables of the target could not be cleared'
  run_logged 'Clear the backup partition table' \
    sudo -n dd if=/dev/zero of="$disk" bs=512 seek=$(( sectors - 8192 )) count=8192 conv=fsync status=none ||
    fail 1 'the partition tables of the target could not be cleared'
  run_logged 'Read the partition table again' sudo -n blockdev --rereadpt "$disk" ||
    fail 1 'the erased partition table could not be read again'
  run_logged 'Settle device names' sudo -n udevadm settle ||
    fail 1 'the device names did not settle after the erase'
  erase_pending=false
  message INFO 'The target is erased.'
}

prepare_disk() {
  require 'disk identity, signatures, mounts or isolation changed' guard_fresh_target
  preparation='attempted; changes unknown'

  message INFO 'Enter and repeat the LUKS passphrase that unlocks the SSD at boot.'
  # Keep all interactive Disko output, including prompts, outside the log.
  local disko_status=0
  local -a disk_args=()
  [[ $storage != btrfs ]] || disk_args=("$target" "$disk")
  sudo -n bash -c '
    exec 9>/dev/null
    export BASH_XTRACEFD=9
    if (( $# == 3 )); then
      # Bind the prebuilt Disko layout to the selected disk only while it
      # runs. Fail if anything already holds the reserved device alias.
      [[ -b $2 && $(readlink -e -- "$2") == "$3" ]] || exit 1
      device_link=/dev/disk/by-id/app-configs-install-target
      ln -sT -- "$2" "$device_link" || exit 1
      trap "rm -f -- \"\$device_link\"" EXIT
      trap "exit 130" INT
      trap "exit 143" TERM
      # The live log stays private, while the new subvolume roots need
      # ordinary traversal permissions for nixos-install and the account.
      umask 022
      timeout --foreground --kill-after=30s 15m bash "$1"
    else
      exec timeout --foreground 15m bash "$1"
    fi
  ' bash "$prepare" "${disk_args[@]}" || disko_status=$?
  message INFO "Disko command_exit=$disko_status"
  if (( disko_status != 0 )); then
    message WARN 'Disko stopped before the login-password stage.'
    message INFO 'Use lsblk -f to see whether the root partition shows crypto_LUKS.'
    fail "$disko_status" 'disk preparation did not complete'
  fi
  require 'target mounts do not trace to the target SSD' verify_mounts
  preparation=verified
  target_mounted=true
  save_log
}

verify_mounts() {
  local mount expected subvolume source actual path fstype options
  while read -r mount fstype expected subvolume; do
    [[ "$(findmnt -nro FSTYPE -M "$mount")" == "$fstype" ]] || return 1
    options=$(findmnt -nro OPTIONS -M "$mount") || return 1
    [[ ,$options, == *,rw,* && ,$options, != *,ro,* && ,$options, != *,emergency_ro,* ]] || return 1
    if [[ $subvolume == - ]]; then
      source=$(findmnt -nro SOURCE -M "$mount") || return 1
    else
      # A subvolume mount reports "device[/subvolume]". Check the two apart.
      source=$(findmnt -nro SOURCE --nofsroot -M "$mount") || return 1
      [[ "$(findmnt -nro FSROOT -M "$mount")" == "/$subvolume" ]] || return 1
    fi
    actual=$(readlink -e "$expected") || return 1
    [[ "$(readlink -e "$source")" == "$actual" ]] || return 1
    path=$(lsblk -snrpo NAME,TYPE "$actual" | awk '$2 == "disk" {print $1}') || return 1
    [[ "$path" == "$disk" && "$(disk_identity)" == "$selected_identity" ]] || return 1
  done < <(target_mounts)
}

mapper_open() { [[ -e /dev/mapper/$mapper ]]; }

# Flush and unmount every profile mount, deepest first. Close the mapper only
# once nothing is left below /mnt.
release_target() {
  local mount remaining
  local -a mounts
  mapfile -t mounts < <(target_mounts | awk '{print $1}' | LC_ALL=C sort -r)
  for mount in "${mounts[@]}"; do sudo -n sync -f "$mount" || return 1; done
  for mount in "${mounts[@]}"; do sudo -n umount "$mount" || return 1; done
  remaining=$(findmnt -rn -o TARGET) || return 1
  if grep -Eq '^/mnt(/|$)' <<< "$remaining"; then return 1; fi
  target_mounted=false
  sudo -n cryptsetup close "$mapper" || return 1
  ! mapper_open
}

install_system() {
  require 'disk isolation changed before system installation' guard_isolation
  message INFO "Copying NixOS. Details: $log"
  require 'target mount identity or health changed' verify_mounts
  copy_state=attempted
  run_logged system-copy sudo -n timeout --foreground 90m nixos-install \
    --no-root-passwd --no-channel-copy --root /mnt --system "$system"
  copy_state=completed
  message PASS 'System copy completed.'
  save_log
}

configure_account() {
  message INFO "Set the login password for $account. Use it to sign in or run sudo."
  local password_rc=0
  sudo -n timeout --foreground 15m nixos-enter --root /mnt -c "passwd $account" || password_rc=$?
  message INFO "Account enrolment command_exit=$password_rc"
  (( password_rc == 0 )) || fail "$password_rc" 'account enrolment failed'
  sudo -n nixos-enter --root /mnt -c "passwd -S $account" | awk '$2 == "P" { valid=1 } END { exit !valid }'
  sudo -n install -d -m 0755 /mnt/var/lib/app-configs
  sudo -n install -m 0644 /iso/app-configs.bundle /mnt/var/lib/app-configs/install.bundle
  printf '%s\n' "$revision" | sudo -n install -m 0644 /dev/stdin /mnt/var/lib/app-configs/install-revision
  sudo -n install -m 0644 /dev/stdin /mnt/var/lib/app-configs/seed-home.sh <<'SEED'
set -euo pipefail
test "$(id -u)" -ne 0
[[ "$HOME" = /* && "$HOME" != / && -d "$HOME" && ! -L "$HOME" ]]
cd "$HOME"
folders=(Projects Documents Downloads Pictures Pictures/Screenshots Scratch Scratch/{temp,logs,benchmarks,reports,screenshots} Archive Archive/{projects,snapshots,imports})
for dir in "${folders[@]}"; do
  test ! -L "$dir"
  [[ ! -e "$dir" || -d "$dir" ]]
done
test ! -e Projects/app-configs && test ! -L Projects/app-configs
for dir in "${folders[@]}"; do
  [[ -d "$dir" ]] || mkdir -m 0700 -- "$dir"
done
git clone -b main /var/lib/app-configs/install.bundle Projects/app-configs
git -C Projects/app-configs remote set-url origin https://github.com/UtmostCreator/app-configs.git
SEED
  run_logged seed-home sudo -n timeout --foreground 10m nixos-enter --root /mnt \
    -c "su - $account -c 'bash /var/lib/app-configs/seed-home.sh'"
  sudo -n unlink /mnt/var/lib/app-configs/seed-home.sh
}

verify_installation() {
  local installed checkout installed_revision wwn stable_id
  require 'disk isolation changed before verification' guard_isolation
  require 'target mounts do not trace to the target SSD' verify_mounts
  installed=$(sudo -n nixos-enter --root /mnt -c 'readlink -f /nix/var/nix/profiles/system')
  require 'installed system profile mismatch' test "$installed" = "$system"
  require 'portable EFI fallback missing' sudo -n test -s /mnt/boot/EFI/BOOT/BOOTX64.EFI
  checkout=$(sudo -n nixos-enter --root /mnt -c "su - $account -c 'git -C ~/Projects/app-configs rev-parse HEAD'")
  require 'installed checkout mismatch' test "$checkout" = "$revision"
  installed_revision=$(sudo -n cat /mnt/var/lib/app-configs/install-revision)
  require 'installed deployment record mismatch' test "$installed_revision" = "$revision"
  # Prefer a drive WWN that resolves to the verified disk across transports.
  stable_id=${target##*/}
  wwn=$(lsblk -dnro WWN "$disk")
  if [[ $wwn =~ ^0x[[:xdigit:]]+$ && $(readlink -e "/dev/disk/by-id/wwn-$wwn") == "$disk" ]]; then
    stable_id="wwn-$wwn"
  fi
  printf '%s\n' "$stable_id" | sudo -n install -m 0644 /dev/stdin /mnt/var/lib/app-configs/install-disk-id
  printf '%s\n' "$system" | sudo -n install -m 0644 /dev/stdin /mnt/var/lib/app-configs/install-system
  message PASS 'System profile, EFI fallback, account and repository verified.'
  stage_events+=( "$(date -u +%FT%TZ) elapsed=${SECONDS}s stage=07/08 verified" )
  stage 08/08 'Flush and release target'
  # Only the live system can observe the final unmount and mapper closure.
  printf '%s\n' "${stage_events[@]}" |
    sudo -n install -m 0644 /dev/stdin /mnt/var/lib/app-configs/install-stages
  require 'the target did not unmount cleanly; inspect it before powering off' release_target
}

main() {
  set -Eeuo pipefail
  export LC_ALL=C
  umask 077
  local -a stage_events=()
  local mode=scan mode_arg='' expected_revision='' expected_system='' internal=false erase_pending=false
  local target='' disk='' installer='' revision='' system='' account='' prepare='' selected_identity=''
  local scratch log phase=01/08 preparation=unstarted copy_state=unstarted target_mounted=false persisted_log=''
  while (( $# )); do
    case "$1" in
      --install|--scan)
        [[ -z $mode_arg ]] || { usage >&2; return 2; }
        mode_arg=$1; mode=${1#--} ;;
      --target|--revision|--system)
        (( $# >= 2 )) && [[ -n $2 && $2 != --* ]] || { usage >&2; return 2; }
        case "$1" in
          --target) target=$2 ;; --revision) expected_revision=$2 ;; --system) expected_system=$2 ;;
        esac
        shift ;;
      --internal) internal=true erase_pending=true ;;
      --help|-h) usage; return 0 ;;
      *) usage >&2; return 2 ;;
    esac
    shift
  done
  if [[ $internal == true && $mode != install ]]; then usage >&2; return 2; fi
  if [[ $mode == install ]]; then
    if [[ $internal == true && -z $expected_revision && -z $expected_system ]]; then
      [[ -n $target ]] || { usage >&2; return 2; }
    else
      [[ -n $target && $expected_revision =~ ^[0-9a-f]{40}$ && $expected_system == /nix/store/* ]] ||
        { usage >&2; return 2; }
    fi
    [[ -t 0 && $EUID != 0 ]] || { echo 'Install from the interactive console as the ordinary live user.' >&2; return 2; }
  elif [[ -n $target || -n $expected_revision || -n $expected_system ]]; then
    usage >&2; return 2
  fi

  if [[ ${IN_DISKO_TEST+x} || ${DETECT_OS_DISKS_CURRENT_DISK+x} || ${DETECT_OS_DISKS_LSBLK_JSON+x} ]]; then
    echo 'Fixture overrides are forbidden in the live installer.' >&2
    return 2
  fi
  scratch=$(mktemp -d /tmp/niri-install.XXXXXXXX)
  log=$scratch/install.log
  : > "$log"
  printf 'Private live log: %s\n' "$log"
  trap 'fail "$?" "command failed at line $LINENO"' ERR
  trap 'fail 130 "interrupted by Ctrl+C"' INT
  trap 'fail 143 "terminated"' TERM
  stage 01/08 'System preflight'
  preflight
  stage 02/08 'Disk selection'
  inventory
  if [[ $mode == scan ]]; then
    message PASS 'Scan complete.'
    trap - ERR INT TERM
    return
  fi
  # With --internal both may be left out: the verified medium names them.
  require 'reviewed revision mismatch' test "${expected_revision:-$revision}" = "$revision"
  require 'reviewed system path mismatch' test "${expected_system:-$system}" = "$system"
  exec 8>"/run/user/$(id -u)/niri-disk-install.lock"
  require 'another installer holds the lock' flock -n 8
  select_disk
  sudo -v
  if [[ $internal == true ]]; then
    require 'expected an idle internal target; unmount it and close its encryption first' guard_fresh_target
  else
    require 'expected only the installer and an idle blank USB target' guard_fresh_target
  fi
  stage 03/08 'Deployment verification'
  validate_deployment
  stage 04/08 'Destructive confirmation'
  confirm_erase
  stage 05/08 'Disk preparation'
  [[ $internal != true ]] || erase_target
  prepare_disk
  stage 06/08 'System installation'
  install_system
  stage 07/08 'Account and bootloader verification'
  require 'target changed before account enrolment' verify_mounts
  configure_account
  verify_installation
  message PASS 'Target unmounted and encryption mapping closed.'
  printf 'Installed log: %s\n' "${persisted_log#/mnt}"
  printf 'Run sudo poweroff, remove the installer and boot the SSD to verify first login.\n'
  printf 'After the first login, open a terminal and run: niri-setup\n'
  trap - ERR INT TERM
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  main "$@"
fi
