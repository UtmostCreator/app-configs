#!/usr/bin/env bats
# bats file_tags=component:system
# Tests for ops/detect-os-disks.sh — the read-only NVMe/OS detector.
#
# Inject lsblk JSON and a scratch ESP mount path. Most cases pin the current
# disk. Root traversal tests derive it from the fixture.
#
# Run:  bash ops/run-bats.sh tests/bash/detect-os-disks.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="$REPO_ROOT/ops/detect-os-disks.sh"
    export DETECT_OS_DISKS_ESP_MOUNT="$BATS_TEST_TMPDIR/linux-esp"
    unset AI_OUTPUT
    [ -f "$SCRIPT" ]
}

# --- Fixtures -------------------------------------------------------------

# Windows on nvme0n1 (EFI + MSR + NTFS), Linux on nvme1n1 (EFI + ext4 + swap).
fixture_separate_disks() {
    cat <<'JSON'
{"blockdevices":[
  {"name":"nvme0n1","size":"953.9G","type":"disk","children":[
    {"name":"nvme0n1p1","size":"200M","type":"part","fstype":"vfat","parttypename":"EFI System"},
    {"name":"nvme0n1p2","size":"16M","type":"part","fstype":null,"parttypename":"Microsoft reserved"},
    {"name":"nvme0n1p3","size":"952.9G","type":"part","fstype":"ntfs","parttypename":"Microsoft basic data"}
  ]},
  {"name":"nvme1n1","size":"931.5G","type":"disk","children":[
    {"name":"nvme1n1p1","size":"1G","type":"part","fstype":"vfat","parttypename":"EFI System","mountpoint":"/boot"},
    {"name":"nvme1n1p2","size":"896.9G","type":"part","fstype":"ext4","parttypename":"Linux filesystem","mountpoint":"/"},
    {"name":"nvme1n1p3","size":"33.6G","type":"part","fstype":"swap","parttypename":"Linux swap"}
  ]}
]}
JSON
}

# Windows + Linux share ONE disk (single ESP, roomy 1G), no second disk.
fixture_shared_disk() {
    cat <<'JSON'
{"blockdevices":[
  {"name":"nvme0n1","size":"953.9G","type":"disk","children":[
    {"name":"nvme0n1p1","size":"1G","type":"part","fstype":"vfat","parttypename":"EFI System","mountpoint":"/boot"},
    {"name":"nvme0n1p2","size":"16M","type":"part","fstype":null,"parttypename":"Microsoft reserved"},
    {"name":"nvme0n1p3","size":"400G","type":"part","fstype":"ntfs","parttypename":"Microsoft basic data"},
    {"name":"nvme0n1p4","size":"500G","type":"part","fstype":"ext4","parttypename":"Linux filesystem","mountpoint":"/"}
  ]}
]}
JSON
}

# Shared disk but the ESP is a tiny factory 100M (xbootldr hint expected).
fixture_shared_small_esp() {
    cat <<'JSON'
{"blockdevices":[
  {"name":"nvme0n1","size":"953.9G","type":"disk","children":[
    {"name":"nvme0n1p1","size":"100M","type":"part","fstype":"vfat","parttypename":"EFI System","mountpoint":"/boot"},
    {"name":"nvme0n1p2","size":"16M","type":"part","fstype":null,"parttypename":"Microsoft reserved"},
    {"name":"nvme0n1p3","size":"400G","type":"part","fstype":"ntfs","parttypename":"Microsoft basic data"},
    {"name":"nvme0n1p4","size":"500G","type":"part","fstype":"ext4","parttypename":"Linux filesystem","mountpoint":"/"}
  ]}
]}
JSON
}

# Linux only, no Windows anywhere.
fixture_no_windows() {
    cat <<'JSON'
{"blockdevices":[
  {"name":"nvme0n1","size":"931.5G","type":"disk","children":[
    {"name":"nvme0n1p1","size":"1G","type":"part","fstype":"vfat","parttypename":"EFI System","mountpoint":"/boot"},
    {"name":"nvme0n1p2","size":"900G","type":"part","fstype":"ext4","parttypename":"Linux filesystem","mountpoint":"/"}
  ]}
]}
JSON
}

run_json() { # $1 = fixture json, $2 = current disk
    DETECT_OS_DISKS_LSBLK_JSON="$1" \
        DETECT_OS_DISKS_CURRENT_DISK="$2" \
        AI_OUTPUT=json run bash "$SCRIPT"
}

run_plain() { # $1 = fixture json, $2 = current disk
    DETECT_OS_DISKS_LSBLK_JSON="$(jq --arg m "$DETECT_OS_DISKS_ESP_MOUNT"         '(.blockdevices[].children[] | select(.mountpoint == "/boot")).mountpoint = $m' <<< "$1")" \
        DETECT_OS_DISKS_CURRENT_DISK="$2" \
        run bash "$SCRIPT"
}

# --- JSON-mode classification --------------------------------------------

@test "separate disks: linux/windows verdicts + windows_on_separate_disk true" {
    run_json "$(fixture_separate_disks)" "nvme1n1"
    [ "$status" -eq 0 ]
    [ "$(echo "$output" | jq -r '.linux_disk')" = "nvme1n1" ]
    [ "$(echo "$output" | jq -r '.windows_disk')" = "nvme0n1" ]
    [ "$(echo "$output" | jq -r '.windows_on_separate_disk')" = "true" ]
    [ "$(echo "$output" | jq -r '.current_disk')" = "nvme1n1" ]
    [ "$(echo "$output" | jq -r '.disks[] | select(.name=="nvme0n1") | .os')" = "windows" ]
    [ "$(echo "$output" | jq -r '.disks[] | select(.name=="nvme1n1") | .os')" = "linux" ]
}

@test "shared disk: single disk is both, windows_on_separate_disk false" {
    run_json "$(fixture_shared_disk)" "nvme0n1"
    [ "$status" -eq 0 ]
    [ "$(echo "$output" | jq -r '.windows_on_separate_disk')" = "false" ]
    # Disk has both ntfs and ext4; classifier prioritises windows markers.
    [ "$(echo "$output" | jq -r '.disks[] | select(.name=="nvme0n1") | .os')" = "windows" ]
    [ "$(echo "$output" | jq -r '.disks[] | select(.name=="nvme0n1") | .has_linux')" = "true" ]
}

@test "no windows: windows_disk empty, linux detected" {
    run_json "$(fixture_no_windows)" "nvme0n1"
    [ "$status" -eq 0 ]
    [ "$(echo "$output" | jq -r '.windows_disk')" = "" ]
    [ "$(echo "$output" | jq -r '.linux_disk')" = "nvme0n1" ]
    [ "$(echo "$output" | jq -r '.windows_on_separate_disk')" = "false" ]
}

# --- Plain-mode suggestion text ------------------------------------------

@test "separate disks with verified ESPs: suggests windowsOnSeparateDisk = true" {
    local windows_esp="$BATS_TEST_TMPDIR/windows-esp"
    mkdir -p "$DETECT_OS_DISKS_ESP_MOUNT" "$windows_esp/EFI/Microsoft/Boot"
    touch "$windows_esp/EFI/Microsoft/Boot/bootmgfw.efi"
    run_plain "$(fixture_separate_disks | jq --arg m "$windows_esp"         '.blockdevices[0].children[0].mountpoint = $m')" "nvme1n1"
    [ "$status" -eq 0 ]
    [[ "$output" == *"windowsOnSeparateDisk = true"* ]]
    [[ "$output" == *"map -c"* ]]
    [[ "$output" == *"[current root disk]"* ]]
}

@test "no windows: suggests plain enable, no separate-disk block" {
    run_plain "$(fixture_no_windows)" "nvme0n1"
    [ "$status" -eq 0 ]
    [[ "$output" == *"No Windows install detected"* ]]
    [[ "$output" == *"myConfig.dualBoot.enable = true;"* ]]
    [[ "$output" != *"windowsOnSeparateDisk = true"* ]]
}

@test "shared small ESP: emits XBOOTLDR hint" {
    mkdir -p "$DETECT_OS_DISKS_ESP_MOUNT/EFI/Microsoft/Boot"
    touch "$DETECT_OS_DISKS_ESP_MOUNT/EFI/Microsoft/Boot/bootmgfw.efi"
    run_plain "$(fixture_shared_small_esp)" "nvme0n1"
    [ "$status" -eq 0 ]
    [[ "$output" == *"XBOOTLDR"* ]]
}

@test "shared roomy ESP: no XBOOTLDR hint" {
    mkdir -p "$DETECT_OS_DISKS_ESP_MOUNT/EFI/Microsoft/Boot"
    touch "$DETECT_OS_DISKS_ESP_MOUNT/EFI/Microsoft/Boot/bootmgfw.efi"
    run_plain "$(fixture_shared_disk)" "nvme0n1"
    [ "$status" -eq 0 ]
    [[ "$output" == *"EFI layout      : shared-esp"* ]]
    [[ "$output" != *"XBOOTLDR"* ]]
}

# --- Safety / contract ----------------------------------------------------

@test "detect-os-disks: source text -> names no mount, mkfs, efibootmgr, bootctl install or nixos-rebuild call" {
    # Look for selected boot commands after excluding comment, printf, cat <<
    # and echo lines. This heuristic does not inspect execution.
    code="$(grep -vE '^[[:space:]]*#' "$SCRIPT" \
        | grep -vE "printf|cat <<|echo ")"
    if echo "$code" | grep -Eq '(^|[;&|[:space:]])(efibootmgr|mkfs|nixos-rebuild)([[:space:]]|$)'; then echo 'assertion failed: expected no match' >&2; return 1; fi
    if echo "$code" | grep -Eq 'bootctl[[:space:]]+(install|update)'; then echo 'assertion failed: expected no match' >&2; return 1; fi
    ! echo "$code" | grep -Eq '(^|[;&|[:space:]])mount[[:space:]]'
}

@test "detect-os-disks: lsblk fails -> exit 1 and no report, not an empty disk list" {
    mkdir "$BATS_TEST_TMPDIR/bin"
    printf '#!/bin/sh\necho "lsblk: failed to access sysfs directory" >&2\nexit 1\n' >"$BATS_TEST_TMPDIR/bin/lsblk"
    chmod +x "$BATS_TEST_TMPDIR/bin/lsblk"
    unset DETECT_OS_DISKS_LSBLK_JSON
    PATH="$BATS_TEST_TMPDIR/bin:$PATH" run bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [ "$output" = "lsblk: failed to access sysfs directory" ]
}

@test "missing jq dependency fails cleanly" {
    # Shim PATH that keeps coreutils available but hides jq, so the jq check
    # trips first with a clean message rather than a 'command not found' crash.
    shimdir="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$shimdir"
    for t in bash printf grep basename readlink cat; do
        p="$(command -v "$t" 2>/dev/null)" && ln -sf "$p" "$shimdir/$t"
    done
    DETECT_OS_DISKS_LSBLK_JSON="$(fixture_no_windows)" \
        PATH="$shimdir" run bash "$SCRIPT"
    [ "$status" -eq 1 ]
    [[ "$output" == *"required tool missing: jq"* ]]
}

# --- T-0024: false positives / negatives ----------------------------------

@test "ESP + NTFS data partition only (no MSR) is not a Windows install" {
    local fx='{"blockdevices":[
      {"name":"sda","size":"500G","type":"disk","children":[
        {"name":"sda1","size":"1G","type":"part","fstype":"vfat","parttypename":"EFI System","mountpoint":"/boot"},
        {"name":"sda2","size":"200G","type":"part","fstype":"ext4","parttypename":"Linux filesystem","mountpoint":"/"},
        {"name":"sda3","size":"299G","type":"part","fstype":"ntfs","parttypename":"Microsoft basic data"}
      ]}]}'
    run_json "$fx" "sda"
    [ "$status" -eq 0 ]
    [ "$(echo "$output" | jq -r '.windows_disk')" = "" ]
    [ "$(echo "$output" | jq -r '.disks[0].os')" = "linux" ]
}

@test "ESP + MSR without any Windows filesystem is not a Windows install" {
    local fx='{"blockdevices":[
      {"name":"sda","size":"500G","type":"disk","children":[
        {"name":"sda1","size":"1G","type":"part","fstype":"vfat","parttypename":"EFI System"},
        {"name":"sda2","size":"16M","type":"part","fstype":null,"parttypename":"Microsoft reserved"}
      ]}]}'
    run_json "$fx" "sda"
    [ "$status" -eq 0 ]
    [ "$(echo "$output" | jq -r '.disks[0].os')" = "esp-only" ]
    [ "$(echo "$output" | jq -r '.windows_disk')" = "" ]
}

@test "BitLocker-encrypted Windows (ESP + MSR + BitLocker) is still Windows" {
    local fx='{"blockdevices":[
      {"name":"sda","size":"500G","type":"disk","children":[
        {"name":"sda1","size":"1G","type":"part","fstype":"vfat","parttypename":"EFI System"},
        {"name":"sda2","size":"16M","type":"part","fstype":null,"parttypename":"Microsoft reserved"},
        {"name":"sda3","size":"400G","type":"part","fstype":"BitLocker","parttypename":"Microsoft basic data"}
      ]}]}'
    run_json "$fx" "sdb"
    [ "$(echo "$output" | jq -r '.disks[0].os')" = "windows" ]
}

@test "LUKS-encrypted Linux root (ext4 nested under crypto_LUKS) is detected" {
    # Keep the pre-fix findmnt path deterministic when reproducing the bug.
    mkdir "$BATS_TEST_TMPDIR/bin"
    printf '#!/usr/bin/env bash\nprintf "/dev/dm-0\\n"\n' > "$BATS_TEST_TMPDIR/bin/findmnt"
    chmod +x "$BATS_TEST_TMPDIR/bin/findmnt"
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
    local fx='{"blockdevices":[
      {"name":"nvme0n1","size":"931.5G","type":"disk","children":[
        {"name":"nvme0n1p1","size":"1G","type":"part","fstype":"vfat","parttypename":"EFI System","mountpoint":"/boot"},
        {"name":"nvme0n1p2","size":"900G","type":"part","fstype":"crypto_LUKS","parttypename":"Linux filesystem","children":[
          {"name":"cryptroot","size":"900G","type":"crypt","fstype":"ext4","mountpoint":"/"}
        ]}
      ]}]}'
    run_json "$fx" ""
    [ "$(jq -r '.current_disk' <<< "$output")" = "nvme0n1" ]
    [ "$(echo "$output" | jq -r '.linux_disk')" = "nvme0n1" ]
    [ "$(echo "$output" | jq -r '.disks[0].os')" = "linux" ]

    # The same root mapping can appear under multiple parent disks.
    run_json "$(jq '.blockdevices += [(.blockdevices[0] | .name = "nvme1n1")]' <<< "$fx")" ""
    [ "$(jq -r '.current_disk' <<< "$output")" = "" ]
}

@test "LVM Linux root (LVM2_member with nested lv) is detected" {
    local fx='{"blockdevices":[
      {"name":"sda","size":"500G","type":"disk","children":[
        {"name":"sda1","size":"1G","type":"part","fstype":"vfat","parttypename":"EFI System","mountpoint":"/boot"},
        {"name":"sda2","size":"499G","type":"part","fstype":"LVM2_member","parttypename":"Linux LVM","children":[
          {"name":"vg-root","size":"499G","type":"lvm","fstype":"btrfs","mountpoint":"/"}
        ]}
      ]}]}'
    run_json "$fx" "sda"
    [ "$(echo "$output" | jq -r '.disks[0].os')" = "linux" ]
}

@test "locked LUKS partition typed as Linux next to an ESP counts as Linux" {
    local fx='{"blockdevices":[
      {"name":"sda","size":"500G","type":"disk","children":[
        {"name":"sda1","size":"1G","type":"part","fstype":"vfat","parttypename":"EFI System"},
        {"name":"sda2","size":"499G","type":"part","fstype":"crypto_LUKS","parttypename":"Linux filesystem"}
      ]}]}'
    run_json "$fx" "sda"
    [ "$(echo "$output" | jq -r '.disks[0].os')" = "linux" ]
}

@test "two ESPs on one disk leave the EFI layout unknown" {
    fx="$(fixture_shared_disk | jq '.blockdevices[0].children +=
      [{name:"nvme0n1p5",size:"200M",type:"part",fstype:"vfat",parttypename:"EFI System"}]')"
    run_json "$fx" nvme0n1
    [ "$status" -eq 0 ]
    [ "$(jq -r '.efi_layout' <<< "$output")" = unknown ]
    run_plain "$fx" nvme0n1
    [ "$status" -eq 0 ]
    [[ "$output" != *'myConfig.dualBoot.enable = true;'* ]]
}

@test "mounted separate ESPs on the same disk are reported without a snippet" {
    local windows_esp="$BATS_TEST_TMPDIR/windows-esp"
    mkdir -p "$DETECT_OS_DISKS_ESP_MOUNT" "$windows_esp/EFI/Microsoft/Boot"
    touch "$windows_esp/EFI/Microsoft/Boot/bootmgfw.efi"
    fx="$(fixture_shared_disk | jq --arg m "$windows_esp" '.blockdevices[0].children +=
      [{name:"nvme0n1p5",size:"200M",type:"part",fstype:"vfat",parttypename:"EFI System",mountpoint:$m}]')"
    run_plain "$fx" nvme0n1
    [ "$status" -eq 0 ]
    [[ "$output" == *"EFI layout      : separate-esps"* ]]
    [[ "$output" != *'myConfig.dualBoot.enable = true;'* ]]
}
