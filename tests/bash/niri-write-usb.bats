#!/usr/bin/env bats
# bats file_tags=component:niri,niri-trial
# TODO(niri-trial): pending test and removal, see T-0032.
# ops/niri/write-usb.sh: what it refuses before it builds or writes anything.
# The write itself erases a stick; T-0102 records what was seen on a real one.

setup() {
    SCRIPT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)/ops/niri/write-usb.sh"
}

@test "write-usb: --help says that the stick is erased" {
    run bash "$SCRIPT" --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"ERASED"* ]]
}

@test "write-usb: an unknown argument, storage or device form is refused" {
    for args in "--yes" "--storage zfs" "--device /dev/sda" "--device /dev/disk/by-id/usb-X-part1" "--device /dev/disk/by-id/nvme-X"; do
        # shellcheck disable=SC2086 # the words of one case
        run bash "$SCRIPT" $args
        [ "$status" -eq 2 ] || { echo "$args: $status"; return 1; }
        [[ "$output" == *"(try --help)"* ]]
    done
}

@test "write-usb: without a terminal nothing is built or written" {
    run bash "$SCRIPT" </dev/null
    [ "$status" -eq 1 ]
    [[ "$output" == *"run this in a terminal"* ]]
    [[ "$output" == *"Nothing was written."* ]]
}

# The check of the stick alone, with an lsblk whose answers each case sets.
stick_check() { # MODE
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  cat >"$BATS_TEST_TMPDIR/bin/lsblk" <<'STUB'
#!/usr/bin/env bash
case "$*" in
  *TYPE,TRAN,RO,SIZE,SERIAL*) echo "disk usb 0 64000000000 SER1" ;;
  *MOUNTPOINTS*) [[ "$MODE" != mounts-fail ]] || exit 1; [[ "$MODE" != mounted ]] || echo /mnt ;;
  *KNAME*) [[ "$MODE" != children-fail ]] || exit 1; echo "$PART" ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/lsblk"
  { echo 'set -euo pipefail'; sed -n '/^identity() {/,/^}/p' "$SCRIPT"; echo 'identity /dev/stick || exit 9'; } >"$BATS_TEST_TMPDIR/check.sh"
  local part=""
  for part in /sys/class/block/*; do [[ -d "$part/holders" && -z "$(ls -A "$part/holders")" ]] && break; done
  [[ -d "$part/holders" ]] || skip "no block device without a holder on this computer"
  part="${part##*/}"
  [[ "$1" != holders-fail ]] || part=no-such-device
  MODE="$1" PART="$part" PATH="$BATS_TEST_TMPDIR/bin:$PATH" run bash "$BATS_TEST_TMPDIR/check.sh"
}

@test "write-usb: a stick that nothing uses is accepted; a mounted one, or a check that fails, is refused" {
  stick_check free
  [ "$status" -eq 0 ] || { echo "free: $status $output"; return 1; }
  [ "$output" = "64000000000 SER1" ]
  local mode
  for mode in mounted mounts-fail children-fail holders-fail; do
    stick_check "$mode"
    [ "$status" -eq 9 ] || { echo "$mode: $status $output"; return 1; }
  done
}
