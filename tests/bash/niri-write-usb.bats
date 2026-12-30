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
