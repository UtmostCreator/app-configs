#!/usr/bin/env bats
# bats file_tags=component:repo
# Tests for ops/plant-faults.py, with a made-up sandbox: a stub for bwrap.

setup() {
  TOOL="$BATS_TEST_DIRNAME/../../ops/plant-faults.py"
  REPO="$BATS_TEST_TMPDIR/repo"; OUT="$BATS_TEST_TMPDIR/out"
  mkdir -p "$REPO/ops" "$REPO/tests/bash" "$BATS_TEST_TMPDIR/bin"
  printf '%s\n' '#!/usr/bin/env bash' '# exit 5 in a comment' 'if [[ "$1" == a ]]; then' '  exit 3' 'fi' 'LATER=1' 'cat <<TEXT' 'exit 7' 'TEXT' >"$REPO/ops/demo.sh"
  : >"$REPO/tests/bash/demo.bats"
  : >"$REPO/tests/planted-faults.tsv"
  git -C "$REPO" init -q && git -C "$REPO" add -A
  git -C "$REPO" -c user.name=t -c user.email=t@example.invalid commit -qm init
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH" TMPDIR="$BATS_TEST_TMPDIR/tmp"
  mkdir "$TMPDIR"
  # Notices a changed exit code and a changed comparison, not the flag.
  sandbox 'grep -q "exit 3" ops/demo.sh || { echo "not ok 1 refuses a"; bad=1; }
grep -q "== a" ops/demo.sh || { echo "not ok 2 compares # in 5 ms"; bad=1; }
exit "${bad:-0}"'
}

# sandbox BODY: the "tests", run in the copy of the repository.
sandbox() {
  printf '#!/usr/bin/env bash\nwhile [[ "$1" != --chdir ]]; do shift; done; cd "$2"\n%s\n' "$1" >"$BATS_TEST_TMPDIR/bin/bwrap"
  chmod +x "$BATS_TEST_TMPDIR/bin/bwrap"
}

plant() { run python3 -I "$TOOL" --repo "$REPO" --out "$OUT" "$@"; }
result() { jq -r "$1" "$OUT"/*.json; }

@test "plant-faults: found faults name their tests, a missed one is listed, comments and here-documents are left alone" {
  plant run ops/demo.sh --tests tests/bash/demo.bats
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(result '[.faults[] | .new] | sort | join("|")')" = 'LATER=0|exit 0|if [[ "$1" != a ]]; then' ]
  [ "$(result '.faults[] | select(.kind == "exit code") | .class + ":" + .tests[0]')" = "detected:refuses a" ]
  [ "$(result '.faults[] | select(.kind == "flag") | .class')" = undetected ]
  [ "$(result '.matrix["compares"] | length')" = 1 ]
  [[ "$output" == *"undetected"*"ops/demo.sh:6"*"LATER=0"* ]]
  [ -z "$(git -C "$REPO" status --porcelain)$(ls -A "$TMPDIR")" ]
}

@test "plant-faults: the unchanged code does not pass -> exit 2, nothing is planted" {
  sandbox 'echo "not ok 1 broken already"; exit 1'
  plant run ops/demo.sh --tests tests/bash/demo.bats
  [ "$status" -eq 2 ]
  [[ "$output" == *"broken already"* ]]
  [ ! -e "$OUT" ]
}

@test "plant-faults: a run that fails without naming a test, or hangs, is inconclusive, not detected" {
  sandbox 'grep -q "exit 3" ops/demo.sh || { echo "bwrap: no memory"; exit 1; }
grep -q "== a" ops/demo.sh || exit 124'
  plant run ops/demo.sh --tests tests/bash/demo.bats
  [ "$status" -eq 0 ]
  [ "$(result '[.faults[] | select(.class == "inconclusive")] | length')" = 2 ]
  [ "$(result '.faults[] | select(.kind == "exit code") | .reason')" = "bwrap: no memory" ]
}

@test "plant-faults: the same seed plants the same faults, and another count is a prefix of them" {
  for n in 1 2 3 4 5 6 7 8 9; do echo "exit $n; # $n" >>"$REPO/ops/demo.sh"; done
  git -C "$REPO" -c user.name=t -c user.email=t@example.invalid commit -qam more
  plant list ops/demo.sh --seed 7 --count 2; two="$output"
  plant list ops/demo.sh --seed 7 --count 4
  [ "$(head -n 2 <<<"$output")" = "$(head -n 2 <<<"$two")" ]
  four="$output"
  plant list ops/demo.sh --seed 8 --count 4
  [ "$output" != "$four" ]
}

@test "plant-faults: a fault that a person recorded as equivalent is not run; a record without a reason is refused" {
  plant list ops/demo.sh
  id="$(awk '/LATER/ { print $1 }' <<<"$output")"
  printf '%s\tequivalent\tnothing reads LATER\n' "$id" >"$REPO/tests/planted-faults.tsv"
  plant run ops/demo.sh --tests tests/bash/demo.bats
  [ "$status" -eq 0 ]
  [ "$(result '.faults[] | select(.kind == "flag") | .class + ": " + .reason')" = "equivalent: nothing reads LATER" ]
  printf '%s\tequivalent\t\n' "$id" >"$REPO/tests/planted-faults.tsv"
  plant run ops/demo.sh --tests tests/bash/demo.bats
  [ "$status" -eq 2 ]
}

@test "plant-faults: compare names what is newly missed and newly found, though the lines moved" {
  plant run ops/demo.sh --tests tests/bash/demo.bats
  mv "$OUT"/*.json "$BATS_TEST_TMPDIR/old.json"
  sed -i '2i # one more line' "$REPO/ops/demo.sh"
  sandbox 'grep -q "LATER=1" ops/demo.sh || { echo "not ok 1 later"; exit 1; }'
  plant run ops/demo.sh --tests tests/bash/demo.bats
  plant compare "$BATS_TEST_TMPDIR/old.json" "$OUT"/*.json
  [ "$status" -eq 0 ]
  [[ "$output" == *"no longer detected"*"exit 3"* && "$output" == *"now detected"*"LATER=1"* ]] || { echo "$output"; return 1; }
}

@test "plant-faults: when the time is up, what was measured is saved and the rest is counted as not run" {
  plant run ops/demo.sh --tests tests/bash/demo.bats --time 0
  [ "$status" -eq 0 ]
  [ "$(result '.faults | length')" = 0 ]
  [ "$(result '.not_run')" = 3 ]
  [[ "$output" == *"3 not run"* ]]
}
