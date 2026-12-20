#!/usr/bin/env bash
# detect-os-disks.sh — read-only NVMe/SSD + OS detector for dual-boot setup.
#
# Scans block devices live and reports, per physical disk:
#   - partition markers suggesting Windows or Linux. These cannot establish
#     that an OS is installed or which partition contains its root.
#   - which physical disk uniquely backs the mounted root filesystem
#   - the partition layout that justifies each verdict
#
# Boot suggestions depend on the evidence available from mounted ESPs.
# Review the layout before changing myConfig.dualBoot.
#
# SAFETY: read-only. It never writes config, never runs efibootmgr/bootctl
# install, never mounts or modifies any partition. It reads lsblk and checks
# for the Windows boot loader on already mounted ESPs.
#
# Usage:
#   bash ops/detect-os-disks.sh             # human report + suggestion
#   AI_OUTPUT=json bash ops/detect-os-disks.sh   # machine-readable JSON
#
# Testing seams (default to live values; set only by tests/fixtures):
#   DETECT_OS_DISKS_LSBLK_JSON   — canned `lsblk -J ...` JSON instead of probing
#   DETECT_OS_DISKS_CURRENT_DISK — force the root disk name
#   DETECT_OS_DISKS_ESP_MOUNT    — expected Linux ESP mount (default /boot)
#
# Exit 0 for a completed scan or help, 1 for scan errors, 2 for usage errors.

set -uo pipefail

usage() {
  cat <<'USAGE'
Usage: bash ops/detect-os-disks.sh [-h|--help]
Read-only disk and OS scan for the dual-boot snippet (AI_OUTPUT=json for JSON); takes no other arguments.
USAGE
}
case "$#:${1:-}" in
  0:) ;;
  1:-h | 1:--help) usage; exit 0 ;;
  *) printf 'detect-os-disks: unknown argument(s): %s\n' "$*" >&2; usage >&2; exit 2 ;;
esac

AI_OUTPUT="${AI_OUTPUT:-plain}"

have() { command -v "$1" >/dev/null 2>&1; }

# jq is always required. lsblk is required only when no canned JSON is provided.
if ! have jq; then
    printf 'error: required tool missing: %s\n' "jq" >&2
    exit 1
fi
if [[ -z "${DETECT_OS_DISKS_LSBLK_JSON:-}" ]] && ! have lsblk; then
    printf 'error: required tool missing: %s\n' "lsblk" >&2
    exit 1
fi

# Single lsblk JSON snapshot drives the whole analysis (or a canned fixture).
if [[ -n "${DETECT_OS_DISKS_LSBLK_JSON:-}" ]]; then
    lsblk_json="$DETECT_OS_DISKS_LSBLK_JSON"
else
    lsblk_json="$(lsblk -J -o NAME,SIZE,TYPE,FSTYPE,PARTTYPENAME,PARTLABEL,MOUNTPOINT,MOUNTPOINTS,UUID)" || exit 1
fi

# lsblk repeats a shared mapper device under its parents. Only report a
# current disk when exactly one physical tree contains the mounted root.
current_disk="${DETECT_OS_DISKS_CURRENT_DISK:-}"
if [[ -z "$current_disk" ]]; then
    current_disk="$(jq -r '
      [.blockdevices[] | select(.type == "disk")
       | select(any(.. | objects; .mountpoint == "/" or ((.mountpoints // []) | index("/") != null)))
       | .name] | unique | if length == 1 then .[0] else "" end
    ' <<< "$lsblk_json")" || exit 1
fi

# Per-disk classification done in jq so plain + json modes share one source.
#   windows  : has an "EFI System" part AND a "Microsoft reserved" part AND a
#              Windows fs (ntfs/BitLocker). Either marker alone is not proof:
#              an NTFS data partition or a stray MSR exists on non-Windows disks.
#   linux    : has an "EFI System" part AND a linux filesystem (ext*/btrfs/xfs/f2fs),
#              including one nested in LUKS/LVM, or a LUKS/LVM part typed Linux
#   esp_only : has an EFI System part but no clear OS markers
#   data     : no EFI System part
analysis="$(printf '%s' "$lsblk_json" | jq --arg cur "$current_disk" '
  def is_linux_fs($f): ($f != null) and ($f | test("^(ext[234]|btrfs|xfs|f2fs)$"));
  # A partition counts as Linux when it, or anything nested under it (an
  # unlocked LUKS mapping, an LVM logical volume), carries a Linux filesystem,
  # or when it is a (possibly locked) LUKS / LVM container typed as Linux.
  def is_linux_part:
    ([.. | objects | select(has("fstype")) | .fstype] | any(is_linux_fs(.)))
    or ((.fstype == "crypto_LUKS" or .fstype == "LVM2_member")
        and ((.parttypename // "") | test("^Linux")));
  # Windows filesystems; BitLocker hides NTFS but is still a Windows volume.
  # NOTE: the `has_ntfs` field below therefore ALSO covers BitLocker volumes.
  # Known miss: a Windows install with ESP + NTFS but no "Microsoft reserved"
  # partition (e.g. one converted with MBR2GPT) is reported as not-Windows.
  def is_windows_fs($f): ($f == "ntfs") or ($f == "BitLocker");
  [ .blockdevices[]
    | select(.type == "disk")
    | . as $d
    | ($d.children // []) as $parts
    | {
        name: $d.name,
        size: $d.size,
        current: ($d.name == $cur),
        has_esp:    ($parts | any(.parttypename == "EFI System")),
        has_msr:    ($parts | any(.parttypename == "Microsoft reserved")),
        has_ntfs:   ($parts | any(is_windows_fs(.fstype))),
        has_linux:  ($parts | any(is_linux_part)),
        has_swap:   ($parts | any(.fstype == "swap")),
        esp:        [ $parts[] | select(.parttypename == "EFI System")
                       | {name, size, uuid, mountpoint} ],
        parts:      [ $parts[] | {name, size, fstype, parttypename, mountpoint} ]
      }
    | .os = (
        if (.has_esp and .has_msr and .has_ntfs) then "windows"
        elif (.has_esp and .has_linux) then "linux"
        elif .has_esp then "esp-only"
        else "data" end)
  ]
')" || exit 1

# Prefer the current root disk when it has Linux markers, even if the disk
# classifier labels it Windows because it also has Windows markers.
linux_disk="$(jq -r '
  ([.[] | select(.has_linux and .current)] | .[0].name)
  // ([.[] | select(.os=="linux")] | .[0].name)
  // ([.[] | select(.os=="windows" and .has_linux)] | .[0].name) // ""' <<< "$analysis")"
windows_disk="$(jq -r '[.[] | select(.os=="windows")] | .[0].name // ""' <<< "$analysis")"
windows_separate=false
if [[ -n "$windows_disk" && -n "$linux_disk" && "$windows_disk" != "$linux_disk" ]]; then
    windows_separate=true
fi

# The disk layout alone cannot identify which ESP contains Windows Boot Manager.
# Verify the loader only on mounted ESPs, without changing their mount state.
efi_layout=unknown
linux_esp_mount="${DETECT_OS_DISKS_ESP_MOUNT:-/boot}"
linux_esp_size="$(jq -r --arg d "$linux_disk" --arg m "$linux_esp_mount" '
  [.[] | select(.name==$d) | .esp[] | select(.mountpoint==$m)]
  | if length == 1 then .[0].size else "" end' <<< "$analysis")"
if [[ -n "$windows_disk" && -n "$linux_esp_size" ]]; then
    if [[ -f "$linux_esp_mount/EFI/Microsoft/Boot/bootmgfw.efi" ]]; then
        efi_layout=shared-esp
    elif [[ -r "$linux_esp_mount" && -x "$linux_esp_mount" ]]; then
        while IFS= read -r mountpoint; do
            if [[ -f "$mountpoint/EFI/Microsoft/Boot/bootmgfw.efi" ]]; then
                efi_layout=separate-esps
                break
            fi
        done < <(jq -r --arg d "$windows_disk" --arg m "$linux_esp_mount" '
          .[] | select(.name==$d) | .esp[] | .mountpoint | select(. != null and . != $m)
        ' <<< "$analysis")
    fi
fi

if [[ "$AI_OUTPUT" == "json" ]]; then
    printf '%s' "$analysis" | jq \
        --arg current "$current_disk" \
        --arg linux_disk "$linux_disk" \
        --arg windows_disk "$windows_disk" \
        --argjson windows_separate "$windows_separate" \
        --arg efi_layout "$efi_layout" \
        '{
      schema: "detect-os-disks/v1",
      current_disk: $current,
      linux_disk: $linux_disk,
      windows_disk: $windows_disk,
      windows_on_separate_disk: $windows_separate,
      efi_layout: $efi_layout,
      disks: .
    }'
    exit 0
fi

# ---- human-readable report ----
printf '== Disk / OS scan (read-only) ==\n\n'
printf '%s' "$analysis" | jq -r '
  .[] |
  "Disk \(.name)  (\(.size))\(if .current then "   [current root disk]" else "" end)\n" +
  "  verdict: \(.os | ascii_upcase)\n" +
  ( [ .parts[]
      | "    - \(.name)  \(.size)  \(.fstype // "—")  \(.parttypename // "")\(if .mountpoint then "  mounted:\(.mountpoint)" else "" end)" ]
    | join("\n") ) + "\n"
'

printf '\n== Summary ==\n'
printf '  Current OS disk : %s\n' "${current_disk:-unknown}"
printf '  Linux (NixOS)   : %s\n' "${linux_disk:-none detected}"
printf '  Windows         : %s\n' "${windows_disk:-none detected}"
if [[ -n "$linux_disk" && -n "$windows_disk" ]]; then
    if [[ "$windows_separate" == true ]]; then
        printf '  Disk layout     : separate disks\n'
    else
        printf '  Disk layout     : same disk\n'
    fi
fi
printf '  EFI layout      : %s\n' "$efi_layout"

printf '\n== Suggested nix/modules/nixos/dual-boot.nix config ==\n'
printf '  (advisory only — review before applying to /etc/nixos)\n\n'
if [[ -z "$windows_disk" ]]; then
    cat <<'EOF'
  # No Windows install detected. Dual-boot is optional; you can leave the
  # module disabled, or enable it for a clean single-OS systemd-boot menu:
  myConfig.dualBoot.enable = true;
EOF
elif [[ "$windows_separate" == true && "$efi_layout" == separate-esps ]]; then
    cat <<EOF
  # Windows is on a SEPARATE disk ($windows_disk) from Linux ($linux_disk).
  # systemd-boot cannot load it directly; enable the EDK2-shell chainload path,
  # then discover windowsDeviceHandle (see module docs: reboot into the
  # "EDK2 UEFI Shell" menu entry and run \`map -c\`).
  myConfig.dualBoot = {
    enable = true;
    windowsOnSeparateDisk = true;
    # windowsDeviceHandle = "HD0c1";  # REQUIRED: discover via \`map -c\`
  };
EOF
elif [[ "$efi_layout" == shared-esp ]]; then
    cat <<EOF
  # Windows Boot Manager is present on the mounted Linux ESP.
  myConfig.dualBoot.enable = true;
EOF
    case "$linux_esp_size" in
    *M)
        n="${linux_esp_size%M}"
        n="${n%.*}"
        if [[ "$n" =~ ^[0-9]+$ && "$n" -lt 300 ]]; then
            printf '  # NOTE: Linux ESP is small (%s). If sharing it with Windows is\n' "$linux_esp_size"
            printf '  # tight, consider an XBOOTLDR partition (see module xbootldrMountPoint).\n'
        fi
        ;;
    esac
else
    printf '  Verify the Windows boot loader and EFI partition layout before configuring dual boot.\n'
fi
printf '\n  Reminder: this script changes nothing. Apply config yourself via\n'
# Backticks below are literal text shown to the user, not command substitution.
# shellcheck disable=SC2016
printf '  /etc/nixos + `nixos-rebuild`, and set UEFI boot order with efibootmgr.\n'
