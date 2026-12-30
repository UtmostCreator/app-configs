#!/usr/bin/env bats
# bats file_tags=component:niri,niri-trial
# TODO(niri-trial): pending test and removal, see T-0032.
# ops/niri/setup.sh: the argument contract. The run itself needs a Niri laptop;
# docs/platforms/nixos/niri-first-boot-handoff.md records what was seen there.

setup() {
    SCRIPT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)/ops/niri/setup.sh"
}

@test "niri setup: --help names the command and changes nothing" {
    run bash "$SCRIPT" --help
    [ "$status" -eq 0 ]
    [[ "$output" == *"niri-setup"*"mise run niri:setup"* ]]
}

@test "niri setup: an unknown argument is refused before any step" {
    run bash "$SCRIPT" --yes
    [ "$status" -eq 2 ]
    [[ "$output" == *"unknown argument: --yes (try --help)"* ]]
}
