#!/usr/bin/env bats
# bats file_tags=component:repo
# Tests for ops/compare-speed.sh (`mise run test:speed`), with a made-up hyperfine.

load ../lib/own-rm

setup() {
  REPO="$BATS_TEST_TMPDIR/repo"
  mkdir -p "$REPO/ops" "$BATS_TEST_TMPDIR/bin"
  cp "$BATS_TEST_DIRNAME/../../ops/compare-speed.sh" "$REPO/ops/"
  echo "echo linux-cli" >"$REPO/ops/detect-host.sh"
  echo old >"$REPO/ops/which"
  git -C "$REPO" init -q && git -C "$REPO" add -A
  git -C "$REPO" -c user.name=t -c user.email=t@example.invalid commit -qm init
  echo new >"$REPO/ops/which"
  export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

# fake_times OLD NEW: hyperfine reports these two times, in seconds, each time.
fake_times() {
  cat >"$BATS_TEST_TMPDIR/bin/hyperfine" <<STUB
#!/usr/bin/env bash
while (( \$# )); do [[ "\$1" != --export-json ]] || out="\$2"; last="\$1"; shift; done
printf '%s HOME=%s\n' "\$last" "\$HOME" >>"$BATS_TEST_TMPDIR/calls"
one() { printf '{"measurements":[{"time_wall_clock":{"value":9,"unit":"second"}},{"time_wall_clock":{"value":%s,"unit":"second"}}]}' "\$1"; }
first="\$(one $1)" second="\$(one $2)"
[[ "\$last" != *"/old/"* ]] || { swap="\$first"; first="\$second" second="\$swap"; }
printf '{"schema_version":2,"results":[%s,%s]}' "\$first" "\$second" >"\$out"
STUB
  chmod +x "$BATS_TEST_TMPDIR/bin/hyperfine"
}

@test "test:speed: 50% slower than the older revision -> named, exit 1" {
  fake_times 0.140 0.210
  run bash "$REPO/ops/compare-speed.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"SLOWER"*"140 ms"*"210 ms"*"sys-setup"* ]] || { echo "$output"; return 1; }
}

@test "test:speed: the same speed, or a few ms on a short command -> exit 0" {
  fake_times 0.140 0.150
  run bash "$REPO/ops/compare-speed.sh"
  [ "$status" -eq 0 ]
  fake_times 0.010 0.016
  run bash "$REPO/ops/compare-speed.sh"
  [ "$status" -eq 0 ]
}

@test "test:speed: runs with an empty HOME, and leaves the repository and no folder behind" {
  fake_times 0.1 0.1
  export TMPDIR="$BATS_TEST_TMPDIR/tmp"; mkdir "$TMPDIR"
  before="$(git -C "$REPO" status --porcelain; git -C "$REPO" worktree list)"
  run bash "$REPO/ops/compare-speed.sh" HEAD
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run grep -F "HOME=$HOME" "$BATS_TEST_TMPDIR/calls"
  [ "$status" -eq 1 ]
  [ "$(git -C "$REPO" status --porcelain; git -C "$REPO" worktree list)" = "$before" ]
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "test:speed: hyperfine is missing or fails, or the revision is unknown -> exit 2, not \"same speed\"" {
  fake_times 0.1 0.1
  run bash "$REPO/ops/compare-speed.sh" no-such-revision
  [ "$status" -eq 2 ]
  printf '#!/usr/bin/env bash\nexit 1\n' >"$BATS_TEST_TMPDIR/bin/hyperfine"
  run bash "$REPO/ops/compare-speed.sh"
  [ "$status" -eq 2 ]
  bare="$BATS_TEST_TMPDIR/bare"; mkdir "$bare"
  for tool in bash env git python3 dirname mktemp mkdir tar cat; do ln -s "$(command -v $tool)" "$bare/$tool"; done
  own_rm "$bare"
  run env PATH="$bare" bash "$REPO/ops/compare-speed.sh"
  [ "$status" -eq 2 ]
  [[ "$output" == *"hyperfine not found"* ]]
}

@test "test:speed: slower once, but not when measured again -> exit 0" {
  fake_times 0.140 0.210
  mv "$BATS_TEST_TMPDIR/bin/hyperfine" "$BATS_TEST_TMPDIR/slow"
  fake_times 0.140 0.140
  mv "$BATS_TEST_TMPDIR/bin/hyperfine" "$BATS_TEST_TMPDIR/same"
  # Every first measurement of a command is disturbed.
  printf '#!/usr/bin/env bash\nn=$(($(cat "%s/n" 2>/dev/null || echo 0) + 1)); echo $n >"%s/n"\n(( n %% 2 )) && exec bash "%s/slow" "$@"\nexec bash "%s/same" "$@"\n' \
    "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" >"$BATS_TEST_TMPDIR/bin/hyperfine"
  chmod +x "$BATS_TEST_TMPDIR/bin/hyperfine"
  run bash "$REPO/ops/compare-speed.sh"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" != *SLOWER* ]]
}
