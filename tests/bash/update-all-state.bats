#!/usr/bin/env bats
# bats file_tags=component:update,risk:critical
#
# ops/update-all.sh --apply: the run lock, run records, the profile path, phases and restore on exit.
# The fixture and shared helpers are in tests/lib/update-all-fixture.bash.

bats_require_minimum_version 1.5.0
load ../lib/update-all-fixture.bash

# lock_is_free: the next update can start. lock.d matters too: the kernel frees
# the flock when a process ends, but lock.d stays until somebody removes it.
lock_is_free() { flock -n 9 9<"$SYS_UPDATE_STATE_DIR/lock" && [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]; }

# ── T-0010 lock, run id, metadata, pruning ──────────────────────────────────

# A fixed UTC timestamp, so two runs in "the same second" are reproducible.
freeze_date() {
  local real_date; real_date="$(command -v date)"
  cat > "$STUBS/date" <<STUB
#!/usr/bin/env bash
if [[ "\$1" == -u && "\$2" == +%Y%m%dT%H%M%SZ ]]; then echo 20260101T000000Z; exit 0; fi
exec "$real_date" "\$@"
STUB
  chmod +x "$STUBS/date"
}

@test "S01: a running update holds the flock lock: exit 5 and no rm hint" {
  hold_flock
  run_update
  [ "$status" -eq 5 ]
  [[ "$output" == *"another sys-update"* ]]
  no_rm_hint "$output"
  # Who holds it: with its start time and command, before any advice to stop it.
  if command -v fuser >/dev/null || command -v lsof >/dev/null; then
    [[ "$output" == *"held by:"*"pid "*", started "*"check it again right before: ps -p <pid> -o lstart=,command="* ]]
  fi
  [[ "$output" != *"kill that process"* ]]
  [ -f "$SYS_UPDATE_STATE_DIR/lock" ]
  run grep -c 'nix flake update' "$STUB_LOG"; [ "$output" = 0 ]
  [ ! -s "$STUB_LOG" ]
  [ "$(commits)" -eq 1 ]
}

@test "a second sys-update is refused while one runs, in flock and mkdir modes" {
  export STUB_SECOND_UPDATE=1 FAIL_FLAKE_UPDATE=1
  for mode in 0 1; do
    export SYS_UPDATE_FORCE_MKDIR_LOCK="$mode"
    : >"$BATS_TEST_TMPDIR/second-update"
    run_update
    [ "$status" -eq 1 ]
    grep -q 'another sys-update' "$BATS_TEST_TMPDIR/second-update"
    [ "$(tail -n1 "$BATS_TEST_TMPDIR/second-update")" = 5 ]
    [ ! -d "$SYS_UPDATE_STATE_DIR/lock.d" ]
  done
}

@test "the default lock mode respects a fallback holder" {
  mkdir -p "$SYS_UPDATE_STATE_DIR/lock.d"
  printf '1 foreign-run\n' > "$SYS_UPDATE_STATE_DIR/lock.d/owner"
  run_update
  [ "$status" -eq 5 ]
  [ "$(cat "$SYS_UPDATE_STATE_DIR/lock.d/owner")" = "1 foreign-run" ]
  [ ! -s "$STUB_LOG" ]
}

@test "an update succeeds after a failed one, without any clean-up by hand" {
  FAIL_HOST_BUILD=1 run_update
  [ "$status" -eq 1 ]
  run_update
  [ "$status" -eq 0 ]
  [ "$(commits)" -eq 2 ]
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
}

# bats test_tags=default-run
@test "S02: a successful run leaves the lock file in place and free" {
  default_run
  [ "$status" -eq 0 ]
  [ -f "$SYS_UPDATE_STATE_DIR/lock" ]
  lock_is_free
}

@test "S03: mkdir mode refuses a live foreign owner and prints the removal command" {
  export SYS_UPDATE_FORCE_MKDIR_LOCK=1
  sleep 60 3>&- & HOLDER=$!
  mkdir -p "$SYS_UPDATE_STATE_DIR/lock.d"
  printf '%s %s\n' "$HOLDER" "20260101T000000Z-$HOLDER" > "$SYS_UPDATE_STATE_DIR/lock.d/owner"
  run_update
  [ "$status" -eq 5 ]
  [[ "$output" == *"$HOLDER"* ]]
  [[ "$output" == *"pid $HOLDER, started "*"sleep 60"* ]]
  [[ "$output" == *"rm -rf"*"lock.d"* ]]
  [[ "$output" == *"reused"* ]]
  [ -d "$SYS_UPDATE_STATE_DIR/lock.d" ]
  run grep -c 'nix flake update' "$STUB_LOG"; [ "$output" = 0 ]
}

@test "S04: an owner-less lock directory counts as held" {
  export SYS_UPDATE_FORCE_MKDIR_LOCK=1
  mkdir -p "$SYS_UPDATE_STATE_DIR/lock.d"
  run_update
  [ "$status" -eq 5 ]
  [[ "$output" == *"rm -rf"*"lock.d"* ]]
  [ -d "$SYS_UPDATE_STATE_DIR/lock.d" ]
}

@test "S05: only the owner removes a mkdir lock" {
  export SYS_UPDATE_FORCE_MKDIR_LOCK=1
  # a refused run must not remove someone else's lock
  mkdir -p "$SYS_UPDATE_STATE_DIR/lock.d"
  printf '1 other-run\n' > "$SYS_UPDATE_STATE_DIR/lock.d/owner"
  run_update
  [ "$status" -eq 5 ]
  [ "$(cat "$SYS_UPDATE_STATE_DIR/lock.d/owner")" = "1 other-run" ]
  rm -rf "$SYS_UPDATE_STATE_DIR/lock.d"
  # the owner removes its own lock after success and after failure
  run_update
  [ "$status" -eq 0 ]
  [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]
  reset_repo
  FAIL_HOST_BUILD=1 run_update
  [ "$status" -eq 1 ]
  [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]
}

# macOS has no flock: a lock left behind there needs a removal by hand.
@test "sys-update: stopped right after it took the mkdir lock -> the lock is free" {
  export SYS_UPDATE_FORCE_MKDIR_LOCK=1
  cat > "$STUBS/mv" <<'STUB'
#!/usr/bin/env bash
PATH="${PATH//$(dirname "$0"):/}" command mv "$@" || exit
[[ "${*: -1}" != */lock.d/owner ]] || kill -TERM "$PPID"
STUB
  chmod +x "$STUBS/mv"
  run_update
  [ "$status" -eq 143 ]
  [ -d "$SYS_UPDATE_STATE_DIR" ]
  [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]
}

@test "S05: the mkdir lock owner file names this process and run id" {
  export SYS_UPDATE_FORCE_MKDIR_LOCK=1
  cat > "$STUBS/mise" <<'STUB'
#!/usr/bin/env bash
cat "$SYS_UPDATE_STATE_DIR/lock.d/owner" >> "$STUB_LOG"
exit 0
STUB
  run_update
  [ "$status" -eq 0 ]
  # A run id ends with the number of the process that made it.
  local id; id="$(meta_value run_id)"
  grep -qx "${id##*-} $id" "$STUB_LOG"
}

@test "report mode takes no lock and says so when an update is running" {
  hold_flock
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"update is running"* ]]
}

@test "S06: a metadata write failure stops the run before anything changes" {
  mkdir -p "$SYS_UPDATE_STATE_DIR/runs"
  chmod 555 "$SYS_UPDATE_STATE_DIR/runs"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"metadata"* ]]
  run grep -c 'nix flake update' "$STUB_LOG"; [ "$output" = 0 ]
  # Stopped at the first record that failed: no generation is pinned after it.
  run grep -c '^nix-store' "$STUB_LOG"; [ "$output" = 0 ]
}

@test "S07: two runs in the same second get distinct run ids, and last-run is replaced, not rewritten" {
  freeze_date
  run_update
  [ "$status" -eq 0 ]
  # A second name for the same file: it changes only if the pointer is written into.
  local first; first="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  ln "$SYS_UPDATE_STATE_DIR/last-run" "$BATS_TEST_TMPDIR/first-pointer"
  reset_repo
  run_update
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/first-pointer")" = "$first" ]
  [ "$(cat "$SYS_UPDATE_STATE_DIR/last-run")" != "$first" ]
  [ "$(ls "$SYS_UPDATE_STATE_DIR"/runs/*.log | wc -l)" -eq 2 ]
  [ "$(ls "$SYS_UPDATE_STATE_DIR"/runs/*.meta | wc -l)" -eq 2 ]
  for m in "$SYS_UPDATE_STATE_DIR"/runs/*.meta; do
    [[ "$(sed -n 's/^run_id=//p' "$m")" =~ ^20260101T000000Z-[0-9]+$ ]]
  done
}

@test "S08: a failed last-run pointer write stops before the update" {
  mkdir -p "$SYS_UPDATE_STATE_DIR/last-run"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"last-run"* ]]
  run grep -c 'nix flake update' "$STUB_LOG"; [ "$output" = 0 ]
}

@test "S08: a failed snapshot leaves the previous last-run pointer alone" {
  run_update
  [ "$status" -eq 0 ]
  before="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  reset_repo
  export CHEZMOI_MANAGED_FAIL=1
  run_update
  [ "$status" -eq 1 ]
  [ "$(cat "$SYS_UPDATE_STATE_DIR/last-run")" = "$before" ]
}

# bats test_tags=default-run
@test "S09: the last-run record is complete and carries the run status" {
  default_run
  [ "$status" -eq 0 ]
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  [ -f "$meta" ]
  [ -z "$(ls "$SYS_UPDATE_STATE_DIR" | grep 'last-run.tmp' || true)" ]
  for key in run_id repo host hm_profile hm_path_before hm_gen_before lock_was_clean flake_lock_backup snapshot_dir; do
    grep -q "^$key=." "$meta"
  done
  [ "$(sed -n 's/^hm_gen_before=//p' "$meta")" = 1 ]
  [ "$(sed -n 's/^hm_profile=//p' "$meta")" = "$HOME/.local/state/nix/profiles/home-manager" ]
  [ "$(sed -n 's/^lock_was_clean=//p' "$meta")" = 1 ]
  grep -q '^status=started$' "$meta"
  [ "$(sed -n 's/^status=//p' "$meta" | tail -1)" = done ]
  [ "$(sed -n 's/^exit_code=//p' "$meta" | tail -1)" = 0 ]
}

@test "S45: pruning removes the oldest runs' files and keeps the newest" {
  export SYS_UPDATE_KEEP_RUNS=2
  runs="$SYS_UPDATE_STATE_DIR/runs"
  mkdir -p "$runs"
  for d in 20250101 20250102 20250103 20250104; do
    id="${d}T000000Z-1"
    for ext in log meta flake.lock brave.json; do : > "$runs/$id.$ext"; done
    mkdir -p "$SYS_UPDATE_STATE_DIR/gcroots/$id"
  done
  run_update
  [ "$status" -eq 0 ]
  for d in 20250101 20250102 20250103; do
    [ -z "$(ls "$runs" | grep "^${d}T" || true)" ]
    [ ! -e "$SYS_UPDATE_STATE_DIR/gcroots/${d}T000000Z-1" ]
  done
  [ -e "$runs/20250104T000000Z-1.meta" ]
  [ -d "$SYS_UPDATE_STATE_DIR/gcroots/20250104T000000Z-1" ]
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  [ -f "$meta" ]
}

@test "S45: pruning never removes the run that last-run points at" {
  export SYS_UPDATE_KEEP_RUNS=1
  # A record from the future (the clock was set back) sorts before this run, so
  # only the check for its own record keeps this run.
  mkdir -p "$SYS_UPDATE_STATE_DIR/runs"
  touch "$SYS_UPDATE_STATE_DIR/runs/29990101T000000Z-1.meta" "$SYS_UPDATE_STATE_DIR/runs/29990101T000000Z-1.log"
  run_update
  [ "$status" -eq 0 ]
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  [ -f "$meta" ]
  [ -f "${meta%.meta}.log" ]
  [ -L "$SYS_UPDATE_STATE_DIR/gcroots/$(meta_value run_id)/hm" ]
}

@test "S48: a step sees no inherited lock descriptor while the lock is held" {
  cat > "$STUBS/nix" <<'STUB'
#!/usr/bin/env bash
if [[ "$*" == "flake update"* ]]; then
  out="$BATS_TEST_TMPDIR/step.out"
  : > "$out"
  [[ -e /proc/$$/fd/9 ]] && echo fd9-open >> "$out"
  for fd in /proc/$$/fd/*; do
    [[ "$(readlink -f "$fd" 2>/dev/null)" == "$SYS_UPDATE_STATE_DIR/lock" ]] && echo "lock-fd-inherited $fd" >> "$out"
  done
  if [ ! -f "$SYS_UPDATE_STATE_DIR/lock" ]; then echo lock-missing >> "$out"
  elif flock -n 9 9<"$SYS_UPDATE_STATE_DIR/lock"; then echo lock-free >> "$out"; else echo lock-held >> "$out"; fi
  echo "reexec=${SYS_UPDATE_REEXEC-unset} runid=${SYS_UPDATE_RUN_ID-unset} pulled=${SYS_UPDATE_PULLED_FROM-unset}" >> "$out"
  exit 1
fi
exit 0
STUB
  run env SYS_UPDATE_REEXEC=1 SYS_UPDATE_RUN_ID=zzz SYS_UPDATE_PULLED_FROM=abc \
    PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup --skip-verify
  [ "$status" -eq 1 ]
  grep -q '^lock-held$' "$BATS_TEST_TMPDIR/step.out"
  run grep -E 'fd9-open|lock-fd-inherited' "$BATS_TEST_TMPDIR/step.out"
  [ "$status" -eq 1 ]
  grep -q 'reexec=unset runid=unset pulled=unset' "$BATS_TEST_TMPDIR/step.out"
}

@test "sys-update (S48): SIGTERM -> exit 143 is recorded, the lock is free and the private copy is gone" {
  export STUB_TERM_AFTER_UPDATE=1
  run_update
  [ "$status" -eq 143 ]
  lock_is_free
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  [ "$(sed -n 's/^exit_code=//p' "$meta" | tail -1)" = 143 ]
  # It came while the pins were updated in the private copy: that copy is gone
  # and the repository never changed.
  local stage; stage="$(sed -n 's|^nix flake update --flake \(.*\)/nix$|\1|p' "$STUB_LOG")"
  [ -n "$stage" ]; [ "$stage" != "$FAKE" ]; [ ! -e "$stage" ]
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
}

@test "G-03: SIGHUP exits 129 and records a non-zero exit code" {
  export STUB_HUP_AFTER_UPDATE=1
  run_update
  [ "$status" -eq 129 ]
  lock_is_free
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  [ "$(sed -n 's/^exit_code=//p' "$meta" | tail -1)" = 129 ]
}

@test "G-04: a flake.lock backup failure stops before PREPARE and leaves no last-run pointer" {
  # A cp that refuses to write the flake.lock backup; everything else is real.
  cat > "$STUBS/cp" <<'STUB'
#!/usr/bin/env bash
for a in "$@"; do [[ "$a" == *.flake.lock ]] && { echo "cp: cannot write $a" >&2; exit 1; }; done
PATH="${PATH//$(dirname "$0"):/}"; exec cp "$@"
STUB
  chmod +x "$STUBS/cp"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"backup failed"* ]]
  [ ! -e "$SYS_UPDATE_STATE_DIR/last-run" ]
  run grep -c 'nix flake update' "$STUB_LOG"; [ "$output" = 0 ]
}

@test "G-09: a failed nix flake update stops the run and leaves the lock uncommitted" {
  export FAIL_FLAKE_UPDATE=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"nix flake update failed"* ]]
  [[ "$output" == *"cannot update inputs"* ]]
  [ "$(commits)" -eq 1 ]
  ! grep -q 'home-manager switch\|chezmoi apply' "$STUB_LOG"
}

@test "S48: the progress ticker does not keep the lock after SIGINT on a terminal" {
  script --version 2>/dev/null | grep -q util-linux || skip "util-linux script required"
  env --default-signal=INT true 2>/dev/null || skip "env signal reset unavailable"
  export STUB_INT_AFTER_UPDATE=1
  cmd="$(printf 'bash %q --apply --yes --no-cleanup --skip-verify; rc=$?; if flock -n 9 9<%q; then echo LOCK_FREE; else echo LOCK_HELD; fi; echo "rc=$rc"' \
    "$FAKE/ops/update-all.sh" "$SYS_UPDATE_STATE_DIR/lock")"
  # bats -j runs tests as background jobs, which start with SIGINT ignored,
  # and bash can neither trap nor reset a signal ignored at startup. Restore
  # the default disposition so the trap under test can see the interrupt.
  # script(1) runs the command with $SHELL; pin bash so a login fish (which
  # rewrites PATH and drops the stubs) is never in between.
  run env SHELL="$(command -v bash)" \
    script -qec "env --default-signal=INT bash -c $(printf '%q' "$cmd")" /dev/null
  [[ "$output" == *"LOCK_FREE"* ]]
  [[ "$output" == *"rc=130"* ]]
  lock_is_free
}

# ── T-0010 host, profile path, PREPARE gaps, lefthook ───────────────────────

# A Home Manager profile directory at <root>/nix/profiles, generation <n>.
make_profile_dir() {
  local dir="$1" gen="$2"
  mkdir -p "$dir"
  ln -s "$GEN_DIR" "$dir/home-manager-$gen-link"
  ln -s "home-manager-$gen-link" "$dir/home-manager"
}

@test "S12: the Home Manager profile follows XDG_STATE_HOME" {
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/xdg"
  export STUB_PROFILE_DIR="$XDG_STATE_HOME/nix/profiles"
  make_profile_dir "$STUB_PROFILE_DIR" 7
  run_update
  [ "$status" -eq 0 ]
  [ "$(meta_value hm_profile)" = "$XDG_STATE_HOME/nix/profiles/home-manager" ]
  [ "$(meta_value hm_gen_before)" = 7 ]
}

@test "S12: without an XDG profile directory the per-user Nix profile directory is used" {
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/no-such-xdg"
  user="${USER:-$(id -un)}"
  export STUB_PROFILE_DIR="$NIX_STATE_DIR/profiles/per-user/$user"
  make_profile_dir "$STUB_PROFILE_DIR" 5
  run_update
  [ "$status" -eq 0 ]
  [ "$(meta_value hm_profile)" = "$STUB_PROFILE_DIR/home-manager" ]
  [ "$(meta_value hm_gen_before)" = 5 ]
}

@test "S12: no profile directory at all stops an apply before anything changes" {
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/no-such-xdg"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"home-manager profile"* ]]
  [[ "$output" == *"stopped before"* ]]
  run grep -c 'nix flake update' "$STUB_LOG"; [ "$output" = 0 ]
}

@test "S12: no profile directory is only a warning in report mode" {
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/no-such-xdg"
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"home-manager profile"* ]]
}

@test "S13: an empty second build result stops before dotfiles or the switch" {
  export STUB_HM_OUT_EMPTY=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not resolve the built closure"* ]]
  run grep -c '^chezmoi apply\|^home-manager switch' "$STUB_LOG"; [ "$output" = 0 ]
}

@test "S14: a failing second build stops before dotfiles or the switch" {
  export FAIL_PRINT_OUT=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not resolve the built closure"* ]]
  run grep -c '^chezmoi apply\|^home-manager switch' "$STUB_LOG"; [ "$output" = 0 ]
}

@test "S14: a second build result that is not a directory stops the update" {
  export STUB_HM_OUT="$BATS_TEST_TMPDIR/does-not-exist"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not resolve the built closure"* ]]
  run grep -c '^chezmoi apply\|^home-manager switch' "$STUB_LOG"; [ "$output" = 0 ]
}

@test "S15: a chezmoi status failure is not read as 'no conflicts'" {
  export CHEZMOI_STATUS_FAIL=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"chezmoi status"* ]]
  [[ "$output" == *"stopped before"* ]]
  run grep -c 'nix flake update' "$STUB_LOG"; [ "$output" = 0 ]
}

@test "S15: a chezmoi status failure is a warning in report mode" {
  export CHEZMOI_STATUS_FAIL=1
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"chezmoi status"* ]]
}

@test "S17: a failed Brave updater records no release hash and leaves the repository file alone" {
  prepare_brave_lock
  original="$(git -C "$FAKE" hash-object nix/packages/brave/release.json)"
  FAIL_BRAVE_UPDATE=1 run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not verify the latest official release"* ]]
  # the updater works on a private copy: a failure never reaches the repository
  [ -z "$(meta_value brave_release_hash_written)" ]
  [ "$(git -C "$FAKE" hash-object nix/packages/brave/release.json)" = "$original" ]
}

@test "S17: the Brave release hash is recorded when the file is written" {
  prepare_brave_lock
  original="$(git -C "$FAKE" hash-object nix/packages/brave/release.json)"
  run_update
  [ "$status" -eq 0 ]
  [ "$(meta_value brave_release_hash_written)" = "$(git -C "$FAKE" hash-object nix/packages/brave/release.json)" ]
  [ "$(meta_value brave_release_hash_written)" != "$original" ]
}

@test "S46: the git hooks are installed in a repository path containing a quote and a space" {
  cat > "$STUBS/lefthook" <<'STUB'
#!/usr/bin/env bash
printf 'lefthook %s\n' "$*" >> "$STUB_LOG"
exit 0
STUB
  cp "$REPO_ROOT/ops/install-git-hooks.sh" "$FAKE/ops/install-git-hooks.sh"
  printf 'pre-commit:\n  commands: {}\n' > "$FAKE/.lefthook.yml"
  git -C "$FAKE" add -A && git -C "$FAKE" -c user.email=t@t -c user.name=t commit -q -m real-installer
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"git hooks"*"synced"* ]]
  # The real installer ran in the fixture repository: an absolute hooksPath
  # under its git dir, and --check agrees.
  [ "$(git -C "$FAKE" config --local core.hooksPath)" = "$(git -C "$FAKE" rev-parse --path-format=absolute --git-common-dir)/app-configs-hooks" ]
  run bash "$FAKE/ops/install-git-hooks.sh" --check
  [ "$status" -eq 0 ]
  # The hooks were installed BEFORE the flake.lock commit, so that commit ran
  # through the guard and reached lefthook.
  grep -q '^lefthook run pre-commit --no-stage-fixed --no-auto-install$' "$STUB_LOG"
  # lefthook itself is never asked to install or uninstall hooks.
  run grep -E '^lefthook (un)?install' "$STUB_LOG"
  [ "$status" -eq 1 ]
}

@test "S46b: a failing git hook check is a warning that says how to repair it" {
  printf '#!/usr/bin/env bash\n[ "${1:-}" = --check ] && exit 1\nexit 0\n' > "$FAKE/ops/install-git-hooks.sh"
  git -C "$FAKE" add -A && git -C "$FAKE" -c user.email=t@t -c user.name=t commit -q -m hooks-stub
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"git hook install or check failed (run: bash ops/install-git-hooks.sh)"* ]]
}

@test "sys-update: the commit of the new pins is refused -> a warning, the pins stay, and the record says commit-failed" {
  mkdir -p "$FAKE/.git/hooks"
  printf '#!/bin/sh\nexit 1\n' > "$FAKE/.git/hooks/pre-commit"
  chmod +x "$FAKE/.git/hooks/pre-commit"
  run_update
  [ "$status" -eq 0 ]
  [ "$(commits)" -eq 1 ]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  [ "$(statuses)" = "started prepared activating activated verify-skipped commit-failed done" ]
  [[ "$output" == *"WARN  flake.lock"*"commit failed; the new lock is left uncommitted"* ]]
}

# bats test_tags=default-run
@test "S51: an empty Home Manager package set counts as zero packages, not one" {
  default_run
  [ "$status" -eq 0 ]
  [[ "$output" == *"0 Home Manager packages recorded"* ]]
}

# ── T-0010 Gate B: phases, EXIT restore, profile-target check (T3) ──────────

# bats test_tags=default-run
@test "S20: a successful update records every phase, in order" {
  default_run
  [ "$status" -eq 0 ]
  [ "$(statuses)" = "started prepared activating activated verify-skipped committed done" ]
}

@test "S18: a switch that leaves the profile elsewhere fails, even with --skip-verify" {
  export STUB_HM_NO_RELINK=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not point at the built closure"* ]]
  [ "$(commits)" -eq 1 ]
  [ "$(statuses | awk '{print $NF}')" = "failed:activate" ]
}

@test "S19: a failed switch that moved the profile says so" {
  failing_home_manager
  export STUB_FAIL_HM_RELINK=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"the profile moved"* ]]
  [[ "$output" == *"sys-update rollback"* ]]
}

@test "sys-update (S02, S09, S21): a failure while preparing -> the pins are as they were, the failure is recorded and the run lock is free" {
  export FAIL_HOST_BUILD=1
  run_update
  [ "$status" -eq 1 ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
  [ "$(statuses | awk '{print $NF}')" = "failed:prepare" ]
  [ "$(meta_value exit_code)" = 1 ]
  [ -f "$SYS_UPDATE_STATE_DIR/lock" ]
  lock_is_free
}

@test "sys-update (S16, S21, S23): a failure while activating -> old pins back, new ones kept as a .failed copy, rollback named" {
  failing_home_manager
  run_update
  [ "$status" -eq 1 ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
  [ "$(statuses | awk '{print $NF}')" = "failed:activate" ]
  [[ "$output" == *"Roll back with: sys-update rollback"* ]]
  # The copy is outside the repository, and it is what this run recorded as its own.
  local failed; failed="$(meta_value flake_lock_backup).failed"
  [[ "$failed" == "$SYS_UPDATE_STATE_DIR"/* ]]
  grep -q '"rev":"new"' "$failed"
  [ "$(meta_value flake_lock_hash_written)" = "$(git hash-object "$failed")" ]
}

@test "S22: a lock somebody else changed during the run is kept, not overwritten" {
  failing_home_manager
  export STUB_TOUCH_LOCK=1
  run_update
  [ "$status" -eq 1 ]
  grep -q '"rev":"foreign"' "$FAKE/nix/flake.lock"
  [[ "$output" == *"left in place"* ]]
}

# The update is stopped right after the new lock file is in the repository and
# before its hash is recorded: the shortest moment that a restore has to cover.
interrupt_after_lock_write() {
  cat > "$STUBS/mv" <<'STUB'
#!/usr/bin/env bash
PATH="${PATH//$(dirname "$0"):/}" command mv "$@" || exit
if [[ "${*: -1}" == */nix/flake.lock && ! -e "$BATS_TEST_TMPDIR/interrupted" ]]; then
  touch "$BATS_TEST_TMPDIR/interrupted"
  kill -TERM "$PPID"
fi
STUB
  chmod +x "$STUBS/mv"
}

@test "sys-update (S49): an interrupt right after the new lock is written -> a lock that was clean is restored" {
  interrupt_after_lock_write
  run_update
  [ "$status" -eq 143 ]
  [ -e "$BATS_TEST_TMPDIR/interrupted" ]
  [ -z "$(meta_value flake_lock_hash_written)" ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  grep -q '"rev":"new"' "$(meta_value flake_lock_backup).failed"
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
}

@test "sys-update (S50): an interrupt right after the new lock replaced local edits -> the new lock stays and the copy with the edits is named" {
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"mine"}}}}\n' > "$FAKE/nix/flake.lock"
  interrupt_after_lock_write
  run_update --allow-dirty
  [ "$status" -eq 143 ]
  [ -e "$BATS_TEST_TMPDIR/interrupted" ]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  local backup; backup="$(meta_value flake_lock_backup)"
  grep -q '"rev":"mine"' "$backup"
  [[ "$output" == *"had local edits before the update"*"left in place (previous content: ~${backup#"$HOME"})"* ]]
}

@test "sys-update: stopped while the new lock is copied into the repository -> no leftover file blocks the next update" {
  cat > "$STUBS/cp" <<'STUB'
#!/usr/bin/env bash
PATH="${PATH//$(dirname "$0"):/}" command cp "$@" || exit
[[ "${*: -1}" != */nix/flake.lock.tmp.* ]] || kill -TERM "$PPID"
STUB
  chmod +x "$STUBS/cp"
  run_update
  [ "$status" -eq 143 ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  [ -z "$(git -C "$FAKE" status --porcelain --untracked-files=all)" ] || { git -C "$FAKE" status --short; return 1; }
}

@test "a failed snapshot is recorded as failed:snapshot" {
  export CHEZMOI_MANAGED_FAIL=1
  run_update
  [ "$status" -eq 1 ]
  meta="$(ls "$SYS_UPDATE_STATE_DIR"/runs/*.meta | head -1)"
  [ "$(sed -n 's/^status=//p' "$meta" | tail -1)" = "failed:snapshot" ]
}

@test "maintenance runs after the lock is committed, so a failing one cannot block it" {
  cat > "$STUBS/mise" <<'STUB'
#!/usr/bin/env bash
printf 'mise %s\n' "$*" >> "$STUB_LOG"
if [[ "$1" == upgrade ]]; then
  git -C "$FAKE_REPO" rev-list --count HEAD > "$BATS_TEST_TMPDIR/mise.commits"
  exit 1
fi
exit 0
STUB
  chmod +x "$STUBS/mise"
  export FAKE_REPO="$FAKE"
  run_update
  [ "$status" -eq 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/mise.commits")" -eq 2 ]
  [ "$(commits)" -eq 2 ]
  [ "$(statuses)" = "started prepared activating activated verify-skipped committed done" ]
}

@test "sys-update preview: no update is running -> it does not say that one is" {
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Report only"* ]]
  [[ "$output" != *"update is running"* ]]
}

# With `sys-update | head`, exit 0 would read as a finished run.
@test "sys-update preview: the reader of its output stops early -> exit 141, not success" {
  env --default-signal=PIPE true 2>/dev/null || skip "env signal reset unavailable"
  run env --default-signal=PIPE PATH="$STUBS:$PATH" bash -c 'bash "$1" 2>/dev/null | { read -r _; }; exit "${PIPESTATUS[0]}"' _ "$FAKE/ops/update-all.sh"
  [ "$status" -eq 141 ]
}

# In a guest, a power cut in the switch left the snapshot, the run record and the
# saved lock empty, and the last commit damaged: none of it was on the disk yet.
@test "sys-update: everything is written to the disk before the first change, before the switch and before the commit" {
  # run= says whether the rollback pointer exists yet; after it come the paths.
  printf '#!/usr/bin/env bash\nrun=n; [ ! -f "$SYS_UPDATE_STATE_DIR/last-run" ] || run=y\necho "sync commits=$(git -C "$FAKE" rev-list --count HEAD) pins=$(grep -Eo "old|new" "$FAKE/nix/flake.lock") run=$run $*" >>"$STUB_LOG"\n' > "$STUBS/sync"
  chmod +x "$STUBS/sync"; export FAKE
  run_update
  [ "$status" -eq 0 ]
  run bash -c 'grep -oE "^(sync .*|chezmoi apply|home-manager switch)" "$1" | uniq' _ "$STUB_LOG"
  local paths="-f $HOME $SYS_UPDATE_STATE_DIR $FAKE"
  [ ! -e /nix/store ] || paths+=" /nix/store"
  [[ "$output" == *"sync commits=1 pins=old run=y $paths"$'\n'"chezmoi apply"$'\n'"sync commits=1 pins="*$'\n'"home-manager switch"$'\n'"sync commits=1 "*$'\n'"sync commits=2 "* ]] || { echo "$output"; return 1; }
}

# The tools of nix profile and mise are upgraded after the commit.
@test "sys-update: the last thing written to the disk is the finished run" {
  printf '#!/usr/bin/env bash\ntail -qn 1 "$SYS_UPDATE_STATE_DIR"/runs/*.meta >"$FAKE.synced"\n' > "$STUBS/sync"
  chmod +x "$STUBS/sync"; export FAKE
  run_update
  [ "$status" -eq 0 ]
  [ "$(cat "$FAKE.synced")" = status=done ]
}

@test "sys-update: files cannot be written to the disk -> a warning, and the update goes on" {
  printf '#!/usr/bin/env bash\nexit 1\n' > "$STUBS/sync"; chmod +x "$STUBS/sync"
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"WARN"*"not yet on the disk"* ]] || { echo "$output"; return 1; }
}

# After a power cut the owner file is empty. No program outlives a restart, and
# the boot id says without a clock that there was one.
@test "sys-update: the lock was made before this start of the computer -> it is taken over, also without an owner" {
  [ -r /proc/sys/kernel/random/boot_id ] || skip "only Linux has a boot id"
  mkdir -p "$SYS_UPDATE_STATE_DIR/lock.d"
  : > "$SYS_UPDATE_STATE_DIR/lock.d/owner"
  : > "$SYS_UPDATE_STATE_DIR/lock.d/boot-11111111-2222-3333-4444-555555555555"
  run_update
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]
}

@test "sys-update: a lock without an owner, made since the start or at an unknown time -> refused and left alone" {
  local mark
  for mark in "boot-$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)" unknown; do
    mkdir -p "$SYS_UPDATE_STATE_DIR/lock.d"
    : > "$SYS_UPDATE_STATE_DIR/lock.d/owner"
    [ "$mark" = unknown ] || : > "$SYS_UPDATE_STATE_DIR/lock.d/$mark"
    # An old date is no proof: a clock can jump.
    touch -t 200101010000 "$SYS_UPDATE_STATE_DIR/lock.d"
    run_update
    [ "$status" -eq 5 ] || { echo "$mark: $output"; return 1; }
    [ -e "$SYS_UPDATE_STATE_DIR/lock.d/owner" ]
    rm -r "$SYS_UPDATE_STATE_DIR/lock.d"
  done
}

# By default Git does not wait for the disk with new objects: in a guest, a power
# cut left the last commit empty and the repository unusable.
log_fsync() {
  local hook="$FAKE/.git/hooks/post-commit"
  mkdir -p "${hook%/*}"
  printf '#!/bin/sh\necho "commit fsync=$(git config core.fsync)" >>"$STUB_LOG"\n' >"$hook"; chmod +x "$hook"
}

@test "sys-update: Git waits for the disk with the commit of the update" {
  log_fsync
  run_update
  [ "$status" -eq 0 ]
  [ "$(grep '^commit fsync' "$STUB_LOG")" = "commit fsync=added,reference" ]
}

# The activation makes a new profile and its list of programs active. When a power
# cut left that list empty, neither a rollback nor an update could repair it.
@test "sys-update: during the switch Nix waits for the disk" {
  trust true
  run_update
  [ "$status" -eq 0 ]
  grep -A1 '^switch: cores = 1' "$STUB_LOG" | grep -qx 'fsync-store-paths = true'
}

@test "sys-update: Nix waits for the disk by its own configuration -> it is not asked again" {
  trust true
  NIX_WAITS=true run_update
  [ "$status" -eq 0 ]
  grep -q '^switch: cores = 1' "$STUB_LOG"
  run grep -c fsync "$STUB_LOG"; [ "$output" = 0 ]
}

@test "sys-update: Nix does not trust this user -> it is not asked to wait, which would only print warnings" {
  trust false
  run_update
  [ "$status" -eq 0 ]
  grep -q '^switch: cores = 1' "$STUB_LOG"
  run grep -c fsync "$STUB_LOG"; [ "$output" = 0 ]
}

@test "sys-update: a list of programs that a power cut left empty is named, with the commands that repair it" {
  local profiles="$HOME/.local/state/nix/profiles"
  rm -r "$HOME/.nix-profile"
  mkdir "$BATS_TEST_TMPDIR/damaged-profile"; : >"$BATS_TEST_TMPDIR/damaged-profile/manifest.json"
  ln -s "$BATS_TEST_TMPDIR/damaged-profile" "$profiles/profile-7-link"
  ln -s profile-7-link "$profiles/profile"; ln -s "$profiles/profile" "$HOME/.nix-profile"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"Nothing was activated"* ]]
  [[ "$output" == *"the Nix profile manifest is empty; the cause is unknown"*"Inspect previous profile generations"* ]] || { echo "$output"; return 1; }
  run grep -c '^home-manager switch' "$STUB_LOG"; [ "$output" = 0 ]
}

# As after a power cut just before the commit.
unfinished_update() {
  updated_once
  git -C "$FAKE" reset -q HEAD~1
  echo status=verified >>"$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
}

@test "sys-update: the changed files are those of an update that did not finish -> it says so and names the rollback" {
  unfinished_update
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"from an update that did not finish"*"sys-update rollback"*"Resolve:"* ]] || { echo "$output"; return 1; }
}

@test "sys-update: somebody edited the files of an update that did not finish -> they are not called its own" {
  unfinished_update
  echo >>"$FAKE/nix/flake.lock"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"Resolve:"* && "$output" != *"did not finish"* ]]
}

# A power cut leaves the lock files of Git. Every commit then fails, but only after
# the switch. They can also belong to a Git that is running, so nothing removes them.
@test "sys-update: Git is locked -> refused before any change, with the files and the command" {
  mkdir -p "$FAKE/.git/refs/heads"
  local branch; branch="$(git -C "$FAKE" symbolic-ref --short HEAD)"
  : >"$FAKE/.git/index.lock"; : >"$FAKE/.git/refs/heads/$branch.lock"
  SYS_UPDATE_GIT_WAIT=0 run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL"*"git lock"* ]]
  [[ "$output" == *"no Git command"*"rm -- "*"index.lock"*"$branch.lock"* ]] || { echo "$output"; return 1; }
  [ -e "$FAKE/.git/index.lock" ]
  run grep -cE '^(nix flake update|home-manager switch|chezmoi apply)' "$STUB_LOG"; [ "$output" = 0 ]
}

@test "sys-update: a Git command that ends soon is waited for" {
  : >"$FAKE/.git/index.lock"
  # Release only the simulated lock. A later progress tick can overlap Git's own commit.
  export simulated_lock="$FAKE/.git/index.lock"
  cat >"$STUBS/sleep" <<'STUB'
#!/usr/bin/env bash
if [[ $1 == 0.1 && ! -e $BATS_TEST_TMPDIR/git-waited ]]; then
  mv -- "$simulated_lock" "$BATS_TEST_TMPDIR/git-waited"
fi
exec "$real_sleep" "$@"
STUB
  real_sleep="$(command -v sleep)"
  export real_sleep
  chmod +x "$STUBS/sleep"
  run_update
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -e "$BATS_TEST_TMPDIR/git-waited" ]
  [ "$(commits)" -eq 2 ]
}

# ── settings inherited from the caller (T-0098) ─────────────────────────────

@test "sys-update: Git settings of the caller (git -c, GIT_CONFIG_COUNT) -> the hook of this repository runs, not another one" {
  mkdir -p "$FAKE/.git/hooks" "$BATS_TEST_TMPDIR/foreign"
  printf '#!/bin/sh\nexit 1\n' > "$FAKE/.git/hooks/pre-commit"
  printf '#!/bin/sh\necho ran >>%q\n' "$BATS_TEST_TMPDIR/foreign-ran" > "$BATS_TEST_TMPDIR/foreign/pre-commit"
  chmod +x "$FAKE/.git/hooks/pre-commit" "$BATS_TEST_TMPDIR/foreign/pre-commit"
  export GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0="$BATS_TEST_TMPDIR/foreign"
  export GIT_CONFIG_PARAMETERS="'core.hooksPath'='$BATS_TEST_TMPDIR/foreign'"
  run_update
  unset GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ ! -e "$BATS_TEST_TMPDIR/foreign-ran" ]
  [ "$(commits)" -eq 1 ]
  [[ "$output" == *"commit failed; the new lock is left uncommitted"* ]]
}

@test "sys-update: the saved choice is a link to a file that is not there -> it stops before anything is built or switched" {
  export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/sel"
  mkdir -p "$APP_CONFIGS_SELECTION_DIR"
  ln -s "$BATS_TEST_TMPDIR/not-mounted" "$APP_CONFIGS_SELECTION_DIR/selection.toml"
  run_update
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"FAIL  selection"*"$(basename "$APP_CONFIGS_SELECTION_DIR")/selection.toml"* ]]
  if grep -Eq '^nix build .*activationPackage|^chezmoi .*apply|^home-manager .*switch' "$STUB_LOG"; then cat "$STUB_LOG"; return 1; fi
}

# ── a question that got no answer is not good news (T-0098) ─────────────────

# failing_call <tool> <words of the call>: that one call fails, the rest works.
failing_call() {
  mv "$STUBS/$1" "$STUBS/$1.works"
  printf '#!/usr/bin/env bash\n[[ " $* " != *" %s "* ]] || exit 1\nexec %q "$@"\n' "$2" "$STUBS/$1.works" > "$STUBS/$1"
  chmod +x "$STUBS/$1"
}

@test "sys-update: chezmoi diff fails, so an edit during the build could not be noticed -> it stops, nothing is applied" {
  failing_call chezmoi diff
  run_update
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"FAIL  managed files"*"chezmoi diff failed"* ]]
  if grep -Eq '^chezmoi apply|^home-manager switch' "$STUB_LOG"; then cat "$STUB_LOG"; return 1; fi
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
}

@test "sys-update: failed units, installed packages or free space cannot be read -> said so, never 'no failed units' or 0 packages" {
  failing_call systemctl list-units
  failing_call nix-store -q
  printf '#!/bin/sh\nexit 1\n' > "$STUBS/df"; chmod +x "$STUBS/df"
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [[ "$output" == *"WARN  package state"* && "$output" != *"0 Home Manager packages recorded"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"WARN  disk"*"unknown"* ]] || { echo "$output"; return 1; }
  [[ "$output" == *"WARN  user services"*"not checked"* && "$output" != *"no failed units"* ]] || { echo "$output"; return 1; }
}
