#!/usr/bin/env bash
# TODO(niri-trial): pending test and removal, see T-0032.
# Makes a bootable Niri installer USB stick from this checkout, in one run:
# builds the installer image, adds this repository as a Git bundle, writes the
# image to the stick, compares every byte and prints what was written (T-0102).
#
#   bash ops/niri/write-usb.sh                    Btrfs installer, ask for the stick
#   bash ops/niri/write-usb.sh --storage ext4     the ext4 installer
#   bash ops/niri/write-usb.sh --device /dev/disk/by-id/usb-NAME
#
# Needs: a terminal, x86_64 Linux with Nix, sudo, and a clean checkout on main.
#   The bundle carries main, and the image installs exactly that revision.
# May change: one USB stick, which is ERASED; a private folder under
#   ~/.cache/app-configs/niri-usb with the image (several GB for each revision).
# Must stay true: only a writable whole disk on the USB bus is written, never a
#   disk with a mounted file system, swap or a holder, and never without the
#   word ERASE typed for the stick shown. The stick is checked again just
#   before the write.
# Success: the stick equals the image byte for byte; the summary appears only
#   then. A failed or interrupted write leaves a stick that may not boot: run
#   the command again. A second run is safe; it asks again.
# Undo: none. What was on the stick is gone.
set -euo pipefail

usage() { sed -n '2,/^set /{/^set /!p;}' "$0" | sed 's/^# \{0,1\}//'; }
fail() { printf 'FAIL  usb  %s\n%s\n' "$1" "${2:-Nothing was written.}" >&2; exit 1; }

storage=btrfs device=""
while (($#)); do
  case "$1" in
    --storage)
      [[ "${2:-}" == btrfs || "${2:-}" == ext4 ]] \
        || { printf 'write-usb: --storage needs btrfs or ext4 (try --help)\n' >&2; exit 2; }
      storage=$2; shift ;;
    --device)
      [[ "${2:-}" =~ ^/dev/disk/by-id/usb-[a-zA-Z0-9_.:+-]+$ && ! "${2:-}" =~ -part[0-9]+$ ]] \
        || { printf 'write-usb: --device needs a whole-disk link; example: /dev/disk/by-id/usb-NAME (try --help)\n' >&2; exit 2; }
      device=$2; shift ;;
    -h | --help) usage; exit 0 ;;
    *) printf 'write-usb: unknown argument: %s (try --help)\n' "$1" >&2; exit 2 ;;
  esac
  shift
done

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"
[[ -t 0 && -t 1 ]] || fail "run this in a terminal: it asks which stick to erase"
[[ "$(uname -s)-$(uname -m)" == Linux-x86_64 ]] || fail "the installer image is built on x86_64 Linux only"
for tool in git nix lsblk sudo sha256sum cmp dd findmnt; do
  command -v "$tool" >/dev/null 2>&1 || fail "$tool is missing"
done

# ── 1. The revision ─────────────────────────────────────────────────────────
revision="$(git rev-parse --verify HEAD)"
[[ "$revision" == "$(git rev-parse --verify refs/heads/main)" ]] \
  || fail "this checkout is not on main; the stick carries main" "required: git switch main. Nothing was written."
[[ -z "$(git status --porcelain)" ]] \
  || fail "the checkout has uncommitted changes, so the image would not match a revision" \
    "required: commit them or move them away, then run this again. Nothing was written."

case "$storage" in
  btrfs) image_attr=niri-btrfs-installer-iso system_attr=linux-niri-btrfs ;;
  ext4) image_attr=niri-installer-iso system_attr=linux-niri ;;
esac

# ── 2. The image ────────────────────────────────────────────────────────────
printf '== Build the %s installer for %s (several minutes on a first build)\n' "$storage" "${revision:0:12}"
base="$(nix build --no-update-lock-file --no-link --print-out-paths "./nix#$image_attr")" \
  || fail "the installer image did not build"
shopt -s nullglob
isos=("$base"/iso/*.iso)
shopt -u nullglob
((${#isos[@]} == 1)) || fail "expected one image in $base/iso, found ${#isos[@]}"
system="$(nix eval --no-update-lock-file --raw "./nix#nixosConfigurations.$system_attr.config.system.build.toplevel.outPath")" \
  || fail "the system that the image installs could not be named"

kit="${XDG_CACHE_HOME:-$HOME/.cache}/app-configs/niri-usb/${revision:0:12}-$storage"
image="$kit/app-configs-usb.iso"
(umask 077; mkdir -p "$kit")
if ! (cd "$kit" && [[ -f SHA256SUMS ]] && sha256sum --quiet -c SHA256SUMS >/dev/null 2>&1); then
  printf '== Add this repository to the image\n'
  rm -f -- "$image" "$kit/SHA256SUMS" "$kit/app-configs.bundle"
  git bundle create -q "$kit/app-configs.bundle" refs/heads/main
  git bundle verify -q "$kit/app-configs.bundle" >/dev/null 2>&1 || fail "the Git bundle did not verify"
  printf '%s\n' "$revision" >"$kit/REVISION"
  xorriso="$(nix build --inputs-from ./nix --no-update-lock-file --no-link --print-out-paths 'nixpkgs#libisoburn^out')" \
    || fail "xorriso could not be built"
  "$xorriso/bin/xorriso" -indev "${isos[0]}" -outdev "$image" -compliance iso_9660_level=3 \
    -map "$kit/app-configs.bundle" /app-configs.bundle -map "$kit/REVISION" /APP-CONFIGS-REVISION \
    -boot_image any replay -commit -end >"$kit/xorriso.log" 2>&1 \
    || fail "the image could not be prepared; see $kit/xorriso.log"
  (cd "$kit" && sha256sum app-configs-usb.iso >SHA256SUMS)
fi
digest="$(cut -d' ' -f1 "$kit/SHA256SUMS")"
bytes="$(stat -c %s "$image")"

# ── 3. The stick ────────────────────────────────────────────────────────────
# identity NODE: "SIZE SERIAL" of a writable whole USB disk that nothing uses, else fails.
identity() {
  local node="$1" details type tran ro size serial part parts mounts holders
  details="$(lsblk -bdnro TYPE,TRAN,RO,SIZE,SERIAL "$node")" || return 1
  [[ $details != *$'\n'* ]] || return 1
  read -r type tran ro size serial <<<"$details" || return 1
  [[ "$type" == disk && "$tran" == usb && "$ro" == 0 && $size =~ ^[1-9][0-9]*$ && -n "$serial" ]] || return 1
  # A question that fails gives no answer; it must not count as "nothing uses it".
  parts="$(lsblk -nro KNAME "$node")" && [[ -n "$parts" ]] || return 1
  while read -r part; do
    mounts="$(lsblk -dnro MOUNTPOINTS "/dev/$part")" || return 1
    holders="$(ls -A "/sys/class/block/$part/holders")" || return 1
    [[ -z "$mounts" && -z "$holders" ]] || return 1
  done <<<"$parts"
  printf '%s %s\n' "$size" "$serial"
}
by_id() { # the whole-disk usb link of a node
  local link resolved
  for link in /dev/disk/by-id/usb-*; do
    [[ "$link" != *-part[0-9]* ]] || continue
    resolved="$(readlink -e "$link")" || continue
    [[ "$resolved" == "$1" ]] && { printf '%s\n' "$link"; return 0; }
  done
  return 1
}

if [[ -z "$device" ]]; then
  # A failing lsblk can print a partial list. Never offer a disk from it.
  inventory="$(lsblk -dnpro NAME,TRAN,TYPE)" || fail "no stick chosen"
  candidates=()
  while read -r node tran type; do
    [[ "$tran" == usb && "$type" == disk ]] && link="$(by_id "$node")" && candidates+=("$link")
  done <<<"$inventory"
  ((${#candidates[@]})) || fail "no USB stick found; plug one in and run this again"
  if ((${#candidates[@]} == 1)); then
    device="${candidates[0]}"
  else
    printf 'Several USB disks are connected:\n'
    for i in "${!candidates[@]}"; do
      printf '  %s) %s  %s\n' "$((i + 1))" "${candidates[i]}" \
        "$(lsblk -dno SIZE,MODEL "$(readlink -e "${candidates[i]}")")"
    done
    read -r -p 'Number of the stick to erase (Enter cancels): ' pick || pick=""
    if ! [[ "$pick" =~ ^[0-9]+$ ]] || ((pick < 1 || pick > ${#candidates[@]})); then fail "no stick chosen"; fi
    device="${candidates[pick - 1]}"
  fi
fi
[[ -L "$device" ]] && node="$(readlink -e "$device")" && [[ -b "$node" ]] || fail "$device is not a connected disk"
seen="$(identity "$node")" \
  || fail "$device is not a writable USB stick that nothing uses" \
    "required: unmount its file systems (udisksctl unmount -b PARTITION), then run this again. Nothing was written."
((${seen%% *} >= bytes)) || fail "the stick is smaller than the image ($((bytes / 1000000000)) GB)"

printf '\nThe stick to ERASE:\n'
lsblk -o NAME,SIZE,TYPE,FSTYPE,LABEL,MODEL,SERIAL "$node"
printf '  %s\n  image: %s  %s bytes\n  installs: revision %s (%s)\n' "$device" "${image##*/}" "$bytes" "${revision:0:12}" "$storage"
printf 'Everything on this stick is lost for good.\n'
read -r -p 'Type ERASE to write the image (Enter cancels): ' answer || answer=""
[[ "$answer" == ERASE ]] || fail "cancelled"

sudo -v || fail "sudo is needed to write to the stick"
# Again: the question can wait, and a stick can be swapped meanwhile.
if ! resolved="$(readlink -e "$device")" || [[ $resolved != "$node" ]] ||
   ! current="$(identity "$node")" || [[ $current != "$seen" ]]; then
  fail "the stick changed after you approved it"
fi
started="$(date +%s)"
partial="The stick may be partly written and may not boot. Run this again."
sudo dd if="$image" of="$node" bs=4M oflag=direct conv=fsync status=progress || fail "the write failed" "$partial"
sudo blockdev --flushbufs "$node" || fail "the stick could not be flushed" "$partial"
printf '== Compare the stick with the image\n'
sudo cmp --bytes="$bytes" -- "$image" "$node" || fail "the stick differs from the image" "$partial"

# ── 4. What was written (only after the comparison passed) ──────────────────
gib() { awk -v b="$1" 'BEGIN { printf "%.1f GiB", b / 1073741824 }'; }
printf '\nOK    written and compared: the stick equals the image\n'
printf '  Image        %s, %s bytes (%s)\n' "${image##*/}" "$bytes" "$(gib "$bytes")"
printf '  SHA-256      %s\n' "$digest"
printf '  Built from   revision %s\n' "$revision"
printf '  Installs     %s (%s)\n' "$system" "$storage"
printf '  Device       %s -> %s\n' "$device" "$node"
printf '               %s, serial %s\n' "$(lsblk -dno VENDOR,MODEL "$node" | tr -s ' ')" "${seen#* }"
printf '  Device size  %s GB (%s)\n' "$((${seen%% *} / 1000000000))" "$(gib "${seen%% *}")"
printf '  Time         %s, the write and comparison took %s s\n' "$(date '+%F %T %Z')" "$(($(date +%s) - started))"
printf 'Note the revision and the system path: the installer asks for them.\nYou can unplug the stick.\n'
