#!/usr/bin/env bats
# bats file_tags=component:repo
# Tests for ops/test-guests.sh (`mise run test:guests`), with a made-up nix whose
# "guest" is a small script. The guests themselves are nix/tests/home-acceptance.*.

setup() {
  T="$BATS_TEST_TMPDIR"
  mkdir -p "$T/bin" "$T/driver/bin"
  printf '#!/usr/bin/env bash\necho "nix $*" >>"%s/calls"\n[[ -z "${NIX_FAIL:-}" ]] || { echo "error: no such output" >&2; exit 1; }\necho "%s/driver"\n' "$T" "$T" >"$T/bin/nix"
  printf '#!/usr/bin/env bash\nwhile [[ "$1" != -- ]]; do shift; done; shift; exec "$@"\n' >"$T/bin/heavy-run"
  guest 'echo "RESULT ok    install"; [[ -d "$XDG_RUNTIME_DIR" ]]'
  chmod +x "$T/bin/"*
  export PATH="$T/bin:$PATH" TEST_GUESTS_TMP="$T/g" XDG_STATE_HOME="$T/state"
}

guest() { printf '#!/usr/bin/env bash\n%s\n' "$1" >"$T/driver/bin/nixos-test-driver"; chmod +x "$T/driver/bin/nixos-test-driver"; }
guests() { run bash "$BATS_TEST_DIRNAME/../../ops/test-guests.sh" "$@"; }

@test "test-guests: all guests pass -> exit 0, each result and log is named, nothing is left behind" {
  guests
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  local part
  for part in update interruption recovery system system-recovery backup; do
    grep -qxF "PASS  $part" <<<"$output"
    [ -s "$XDG_STATE_HOME/app-configs/guest-tests/$part.log" ]
  done
  [[ "$output" == *"RESULT ok    install"* ]]
  [ -z "$(ls -d "$T"/g* 2>/dev/null)" ]
}

@test "test-guests: a scenario fails -> exit 1, with its reason" {
  guest 'echo "RESULT FAIL  rollback"; echo "tool is 2, not 1"; exit 1'
  guests update
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  update"* && "$output" == *"tool is 2, not 1"* ]]
  [[ "$output" != *"interruption"* ]]
}

@test "test-guests: a guest that does not finish is stopped and is no pass" {
  guest 'sleep 20'
  TEST_GUESTS_LIMIT=0.2 guests update
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  update"*"stopped after 0.2 s"* ]]
}

@test "test-guests: the guest cannot be built, or its name is unknown -> exit 2, no guest runs" {
  NIX_FAIL=1 guests
  [ "$status" -eq 2 ]
  [[ "$output" == *"no such output"* && "$output" != *"PASS"* ]]
  : >"$T/calls"
  guests updat
  [ "$status" -eq 2 ]
  [ ! -s "$T/calls" ]
}
