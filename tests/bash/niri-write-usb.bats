#!/usr/bin/env bats
# bats file_tags=component:niri,niri-trial,risk:critical
# TODO(niri-trial): pending test and removal, see T-0032.
# ops/niri/write-usb.sh: refusals and the final comparison report.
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
  *KNAME*) [[ "$MODE" != children-fail ]] || exit 1; printf '%s\n' stick stick1 ;;
  *) exit 2 ;;
esac
STUB
  cat >"$BATS_TEST_TMPDIR/bin/ls" <<'STUB'
#!/usr/bin/env bash
case "$*" in
  "-A /sys/class/block/stick/holders") exit 0 ;;
  "-A /sys/class/block/stick1/holders")
    [[ "$MODE" != holders-fail ]] || exit 1
    [[ "$MODE" != held ]] || echo dm-0 ;;
  *) exit 2 ;;
esac
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/"{lsblk,ls}
  { echo 'set -euo pipefail'; sed -n '/^identity() {/,/^}/p' "$SCRIPT"; echo 'identity /dev/stick || exit 9'; } >"$BATS_TEST_TMPDIR/check.sh"
  MODE="$1" PATH="$BATS_TEST_TMPDIR/bin:$PATH" run bash "$BATS_TEST_TMPDIR/check.sh"
}

@test "write-usb: a stick that nothing uses is accepted; a mounted one, or a check that fails, is refused" {
  stick_check free
  [ "$status" -eq 0 ] || { echo "free: $status $output"; return 1; }
  [ "$output" = "64000000000 SER1" ]
  local mode
  for mode in mounted held mounts-fail children-fail holders-fail; do
    stick_check "$mode"
    [ "$status" -eq 9 ] || { echo "$mode: $status $output"; return 1; }
  done
}

@test "write-usb: only a successful write, flush and byte comparison allow the success summary" {
  local report="$BATS_TEST_TMPDIR/report.sh" mode
  {
    echo 'set -euo pipefail'
    sed -n '/^fail() {/p' "$SCRIPT"
    cat <<'FIXTURE'
image="$BATS_TEST_TMPDIR/image.iso"
node="$BATS_TEST_TMPDIR/stick"
bytes=4 digest=test-digest revision=test-revision system=test-system storage=btrfs
device=test-device seen="64000000000 test-serial" started=$(date +%s)
printf abcd >"$image"
# A failed rewrite can leave matching bytes from a previous run.
cp "$image" "$node"
lsblk() { echo 'Test Model'; }
sudo() {
  case "$1" in
    dd)
      [[ "$mode" != write ]] || return 1
      [[ "$mode" != interrupted ]] || return 130
      if [[ "$mode" == mismatch ]]; then printf abcX >"$node"; fi ;;
    blockdev) [[ "$mode" != flush ]] ;;
    cmp) shift; command cmp "$@" ;;
    *) exit 99 ;;
  esac
}
FIXTURE
    sed -n '/^partial=/,$p' "$SCRIPT"
  } >"$report"

  for mode in write interrupted flush mismatch success; do
    mode="$mode" run bash "$report"
    if [[ "$mode" == success ]]; then
      [ "$status" -eq 0 ]
      [[ "$output" == *"written and compared"* && "$output" == *"test-revision"* ]]
      [[ "$output" == *"test-system"* && "$output" == *"test-serial"* ]]
      [[ "$output" == *"image.iso, 4 bytes"* && "$output" == *"test-digest"* ]]
    else
      [ "$status" -eq 1 ]
      [[ "$output" == *"partly written"* ]]
      [[ "$output" != *"written and compared"* && "$output" != *"test-revision"* ]]
      [[ "$output" != *"unplug"* ]]
    fi
  done
}
