#!/usr/bin/env bats
# bats file_tags=component:update,risk:critical
#
# ops/update-all.sh --apply: rollback, and keeping the generations it needs.
# The fixture and shared helpers are in tests/lib/update-all-fixture.bash.

bats_require_minimum_version 1.5.0
load ../lib/update-all-fixture.bash
load ../lib/own-rm.bash

# lock_is_free: the next update can start. lock.d matters too: the kernel frees
# the flock when a process ends, but lock.d stays until somebody removes it.
lock_is_free() { flock -n 9 9<"$SYS_UPDATE_STATE_DIR/lock" && [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]; }

# ── T-0010 Gate B: rollback (T5) ────────────────────────────────────────────

do_rollback_cmd() { run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" rollback --yes "$@"; }

@test "S32: a rollback whose activate leaves the profile elsewhere sets the profile itself" {
  updated_once
  export STUB_ACTIVATE_NO_RELINK=1
  do_rollback_cmd
  [ "$status" -eq 0 ]
  grep -q "^nix-env --profile $HOME/.local/state/nix/profiles/home-manager --set $GEN_DIR\$" "$STUB_LOG"
  [ "$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")" = "$(readlink -f "$GEN_DIR")" ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  [ "$(meta_value status)" = rolled-back ]
}

@test "a rollback says that restoring the dotfiles overwrites later edits, and how to compare first" {
  updated_once
  do_rollback_cmd
  [ "$status" -eq 0 ]
  local snap; snap="$(meta_value snapshot_dir)"
  [[ "$output" == *"Restoring overwrites every later edit"*"Files created since the snapshot remain"*"diff -rq $snap $HOME"* ]]
}

@test "sys-update rollback: any answer but y, or no answer -> nothing is rolled back" {
  updated_once
  local before answer; before="$(git -C "$FAKE" rev-parse HEAD)"
  for answer in n '' yes; do
    run env PATH="$STUBS:$PATH" bash -c 'printf "%s\n" "$2" | bash "$1" rollback' _ "$FAKE/ops/update-all.sh" "$answer"
    [ "$status" -eq 1 ] || { echo "answer '$answer': $output"; return 1; }
    [[ "$output" == *"Will restore"*"generation 1"*"Proceed with rollback? [y/N]"*"Aborted: nothing was changed."* ]]
    [[ "$output" != *"Rolling back"* ]]
  done
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" rollback </dev/null
  [ "$status" -eq 1 ]
  [ ! -s "$STUB_LOG" ]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  [ "$(git -C "$FAKE" rev-parse HEAD)" = "$before" ]
  [ "$(meta_value status)" = done ]
  lock_is_free
  # The same command does roll back after a y.
  run env PATH="$STUBS:$PATH" bash -c 'echo y | bash "$1" rollback' _ "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
}

# failing_activate [moves]: the activate of the old generation stops with an
# error, before it touches the profile or, with "moves", right after. The real
# one does both: a file in the way, or a package that cannot be installed.
failing_activate() {
  cp "$GEN_DIR/activate" "$BATS_TEST_TMPDIR/activate.works"
  {
    printf '#!/usr/bin/env bash\n'
    [[ "${1:-}" != moves ]] || printf 'bash %q\n' "$BATS_TEST_TMPDIR/activate.works"
    printf 'echo "error: activation stopped" >&2\nexit 1\n'
  } > "$GEN_DIR/activate"
}

# recorded_update: what updated_once leaves for a rollback, without the update,
# which would take these tests over a second.
recorded_update() {
  local runs="$SYS_UPDATE_STATE_DIR/runs" profiles="$HOME/.local/state/nix/profiles"
  mkdir -p "$runs"
  cp "$FAKE/nix/flake.lock" "$runs/one.flake.lock"
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"new"}}}}\n' > "$FAKE/nix/flake.lock"
  git -C "$FAKE" commit -q -am 'new pins'
  ln -s "$STUB_HM_OUT" "$profiles/home-manager-2-link"
  ln -sfn home-manager-2-link "$profiles/home-manager"
  printf '%s\n' run_id=one host=linux-desktop "hm_profile=$profiles/home-manager" lock_was_clean=1 \
    hm_gen_before=1 "hm_path_before=$GEN_DIR" "flake_lock_backup=$runs/one.flake.lock" flake_lock_writer_started=1 \
    "flake_lock_hash_written=$(git hash-object "$FAKE/nix/flake.lock")" status=done > "$runs/one.meta"
  printf '%s\n' "$runs/one.meta" > "$SYS_UPDATE_STATE_DIR/last-run"
}

@test "update-all rollback: unknown or missing run status -> keeps the generation and pins" {
  recorded_update
  local meta="$SYS_UPDATE_STATE_DIR/runs/one.meta"
  local metadata profile="$HOME/.local/state/nix/profiles/home-manager"
  local recorded_status
  metadata="$(sed '/^status=/d' "$meta")"
  : >"$STUB_LOG"

  for recorded_status in status=unexpected status= ''; do
    printf '%s\n' "$metadata" "$recorded_status" >"$meta"
    do_rollback_cmd
    [ "$status" -eq 1 ] || return 1
    [[ "$output" == *"unknown update status '${recorded_status#status=}'"* ]] || return 1
    [ "$(readlink "$profile")" = home-manager-2-link ] || return 1
    grep -q '"rev":"new"' "$FAKE/nix/flake.lock" || return 1
  done
  run grep -q '^activate' "$STUB_LOG"
  [ "$status" -eq 1 ]
}

# rollback_fails_then_works: a failed activation is a failed rollback, and once
# its cause is gone the same command activates again.
rollback_fails_then_works() {
  do_rollback_cmd
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"FAIL  rollback"*"incomplete"* ]] || return 1
  [[ "$output" != *"is active again"* ]] || return 1
  [ "$(meta_value status)" != rolled-back ] || return 1
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock" || return 1
  cp "$BATS_TEST_TMPDIR/activate.works" "$GEN_DIR/activate"
  : > "$STUB_LOG"
  do_rollback_cmd
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q '^activate' "$STUB_LOG" || { echo "not activated again: $output"; return 1; }
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
}

@test "sys-update rollback: the old version cannot be activated -> the rollback fails, and a second one activates it" {
  recorded_update
  failing_activate
  rollback_fails_then_works
}

@test "sys-update rollback: the activation stops after it moved the profile -> the rollback fails, and a second one activates it" {
  recorded_update
  failing_activate moves
  rollback_fails_then_works
}

# Home Manager takes its packages off PATH and puts the new ones there, also when
# the version stays the same. The profile then does not move at all.
@test "sys-update rollback: the switch to the same version stopped after it removed the packages -> the rollback puts them back" {
  mkdir -p "$GEN_DIR/home-path/bin" "$GEN_DIR/home-files"
  export STUB_HM_OUT="$GEN_DIR"
  # As with real Nix, the packages change by moving the link ~/.nix-profile.
  mv "$HOME/.nix-profile" "$HOME/packages"
  cp -r "$HOME/packages" "$HOME/no-packages"
  : > "$HOME/packages/program"
  ln -s "$HOME/packages" "$HOME/.nix-profile"
  echo 'ln -sfn "$HOME/packages" "$HOME/.nix-profile"' >> "$GEN_DIR/activate"
  printf '#!/usr/bin/env bash\nln -sfn "$HOME/no-packages" "$HOME/.nix-profile"\nexit 1\n' > "$STUBS/home-manager"
  run_update
  [ "$status" -eq 1 ]
  [ ! -e "$HOME/.nix-profile/program" ]
  do_rollback_cmd
  [ "$status" -eq 0 ]
  [ -e "$HOME/.nix-profile/program" ] || { echo "$output"; return 1; }
}

# A file in the way stops Home Manager before it changes anything. The old
# version can be stopped by the same file.
@test "sys-update rollback: the switch failed before it changed anything -> there is nothing to switch back" {
  mv "$HOME/.nix-profile" "$HOME/packages"
  ln -s "$HOME/packages" "$HOME/.nix-profile"
  # Only for the version that is active: for another one Home Manager moves the
  # profile before it finds the file in the way.
  export STUB_HM_OUT="$GEN_DIR"
  failing_home_manager
  failing_activate
  run_update
  [ "$status" -eq 1 ]
  do_rollback_cmd
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"already on generation 1; nothing to switch"* ]]
}

# After the switch had begun without this record, a rollback could take a
# half-finished switch to the same version for "nothing to switch".
@test "sys-update: the start of the switch cannot be recorded -> it stops before the switch" {
  mv "$STUBS/chezmoi" "$STUBS/chezmoi.works"
  printf '#!/usr/bin/env bash\n"$0.works" "$@"; rc=$?\n[[ " $* " != *" apply "* ]] || chmod 444 "$SYS_UPDATE_STATE_DIR"/runs/*.meta\nexit $rc\n' > "$STUBS/chezmoi"
  chmod +x "$STUBS/chezmoi"
  run_update
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"cannot write 'hm_switch'"* ]]
  run grep -c '^home-manager switch' "$STUB_LOG"
  [ "$output" = 0 ]
}

@test "sys-update rollback: the activation fails and cannot be recorded -> it fails and prints the command to run again" {
  recorded_update
  failing_activate moves
  chmod 444 "$SYS_UPDATE_STATE_DIR/runs/one.meta"
  do_rollback_cmd
  [ "$status" -eq 1 ]
  [[ "$output" == *"a second rollback would not repeat it; run: $GEN_DIR/activate"* ]] || { echo "$output"; return 1; }
}

@test "sys-update rollback: started from another checkout -> refused, names both, and changes neither" {
  recorded_update
  other="$BATS_TEST_TMPDIR/other"
  git clone -q "$FAKE" "$other"
  echo "repo=$FAKE" >> "$SYS_UPDATE_STATE_DIR/runs/one.meta"
  before="$(git -C "$FAKE" rev-parse HEAD)"
  run env PATH="$STUBS:$PATH" bash "$other/ops/update-all.sh" rollback --yes
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"updated from: $FAKE"*"this one is: $other"*"rollback"* ]] || { echo "$output"; return 1; }
  [ "$(git -C "$other" rev-parse HEAD) $(git -C "$FAKE" rev-parse HEAD)" = "$before $before" ]
  [ -z "$(git -C "$other" status --porcelain)$(git -C "$FAKE" status --porcelain)" ]
  run grep -c '^activate' "$STUB_LOG"
  [ "$output" = 0 ]
  # The recorded checkout is gone: the command for the programs alone.
  sed -i "s|^repo=.*|repo=$BATS_TEST_TMPDIR/gone|" "$SYS_UPDATE_STATE_DIR/runs/one.meta"
  run env PATH="$STUBS:$PATH" bash "$other/ops/update-all.sh" rollback --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"$GEN_DIR/activate"* ]] || { echo "$output"; return 1; }
}

# Git can be one of the packages that a stopped activation took off PATH.
@test "sys-update rollback: git comes back only with the activation -> the old lock is committed, not taken for a local edit" {
  recorded_update
  ln -s "$(command -v git)" "$BATS_TEST_TMPDIR/git.kept"
  printf '#!/usr/bin/env bash\nexit 127\n' > "$STUBS/git"
  chmod +x "$STUBS/git"
  echo 'ln -sf "$BATS_TEST_TMPDIR/git.kept" "$STUBS/git"' >> "$GEN_DIR/activate"
  export STUBS
  do_rollback_cmd
  [ "$status" -eq 0 ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  [[ "$output" != *"had local edits"* ]] || { echo "$output"; return 1; }
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
}

@test "S33: a rollback that cannot move the profile fails and keeps the lock" {
  updated_once
  export STUB_ACTIVATE_NO_RELINK=1
  printf '#!/usr/bin/env bash\nprintf "nix-env %%s\\n" "$*" >> "$STUB_LOG"\nexit 1\n' > "$STUBS/nix-env"
  chmod +x "$STUBS/nix-env"
  do_rollback_cmd
  [ "$status" -eq 1 ]
  [[ "$output" == *"still does not point at the previous generation"* ]]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  [ "$(meta_value status)" != rolled-back ]
}

@test "S34: rolling back twice is harmless: the second finds the profile on target" {
  updated_once
  do_rollback_cmd
  [ "$status" -eq 0 ]
  : > "$STUB_LOG"
  do_rollback_cmd
  [ "$status" -eq 0 ]
  [[ "$output" == *"already on generation 1"* ]]
  run grep -c '^activate' "$STUB_LOG"
  [ "$output" = 0 ]
}

@test "with no earlier version recorded a rollback changes nothing, fails and names the active version" {
  rm "$HOME/.local/state/nix/profiles/home-manager"
  own_update
  local before; before="$(git -C "$FAKE" rev-parse HEAD)"
  for flag in --dry-run --yes; do
    run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" rollback "$flag"
    [ "$status" -eq 1 ]
    [[ "$output" == *"no earlier version was recorded; nothing was rolled back"* ]]
    [[ "$output" == *"Still active: "*"hm-out"* ]]
    [[ "$output" != *"rollback"*"done"* ]]
  done
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  [ "$(git -C "$FAKE" rev-parse HEAD)" = "$before" ]
  [ "$(meta_value status)" != rolled-back ]
  run grep -c '^activate\|^nix-env' "$STUB_LOG"
  [ "$output" = 0 ]
}

@test "with no earlier version recorded and no active one found, a rollback does not claim one" {
  rm "$HOME/.local/state/nix/profiles/home-manager"
  own_update
  rm "$HOME/.local/state/nix/profiles/home-manager"
  do_rollback_cmd
  [ "$status" -eq 1 ]
  [[ "$output" == *"No active version was found"* && "$output" != *"Still active"* ]]
}

@test "S35b: a run that stopped while preparing has nothing to roll back" {
  export FAIL_HOST_BUILD=1
  run_update
  [ "$status" -eq 1 ]
  : > "$STUB_LOG"
  do_rollback_cmd
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing to roll back"* ]]
  run grep -c '^activate\|^nix-env' "$STUB_LOG"
  [ "$output" = 0 ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
}

@test "S35b: a run recorded as started restores a clean lock and activates nothing" {
  run_update
  [ "$status" -eq 0 ]
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  sed -i 's/^status=.*/status=started/' "$meta"
  # The update's own lock content is back in the worktree, uncommitted, as it
  # would be after a run that stopped right after writing it.
  git -C "$FAKE" reset -q --hard "$(git -C "$FAKE" rev-list --max-parents=0 HEAD)"
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"new"}}}}\n' > "$FAKE/nix/flake.lock"
  : > "$STUB_LOG"
  do_rollback_cmd
  [ "$status" -eq 0 ]
  [[ "$output" == *"nothing to roll back"* ]]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  run grep -c '^activate' "$STUB_LOG"
  [ "$output" = 0 ]
}

@test "S36: a rollback uses the profile the run recorded, not one found today" {
  updated_once
  export STUB_ACTIVATE_NO_RELINK=1
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/somewhere-else"
  mkdir -p "$XDG_STATE_HOME/nix/profiles"
  do_rollback_cmd
  [ "$status" -eq 0 ]
  grep -q "^nix-env --profile $HOME/.local/state/nix/profiles/home-manager --set" "$STUB_LOG"
}

@test "S37: a rollback is refused while an update holds the lock, and changes nothing" {
  updated_once
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  before="$(sha256sum "$meta" "$FAKE/nix/flake.lock")"
  runs_before="$(ls "$SYS_UPDATE_STATE_DIR/runs")"
  hold_flock
  do_rollback_cmd
  [ "$status" -eq 5 ]
  [[ "$output" == *"another sys-update"* ]]
  no_rm_hint "$output"
  [ "$(sha256sum "$meta" "$FAKE/nix/flake.lock")" = "$before" ]
  [ "$(ls "$SYS_UPDATE_STATE_DIR/runs")" = "$runs_before" ]
  run grep -c '^activate\|^nix-env\|^home-manager' "$STUB_LOG"
  [ "$output" = 0 ]
}

@test "S38: in mkdir mode a refused rollback leaves the foreign lock alone" {
  updated_once
  export SYS_UPDATE_FORCE_MKDIR_LOCK=1
  sleep 60 3>&- & HOLDER=$!
  mkdir -p "$SYS_UPDATE_STATE_DIR/lock.d"
  printf '%s %s\n' "$HOLDER" "20260101T000000Z-$HOLDER" > "$SYS_UPDATE_STATE_DIR/lock.d/owner"
  do_rollback_cmd
  [ "$status" -eq 5 ]
  [ "$(cat "$SYS_UPDATE_STATE_DIR/lock.d/owner")" = "$HOLDER 20260101T000000Z-$HOLDER" ]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  # A finished owner that used flock: only mkdir mode still refuses this one.
  local gone; true & gone=$!; wait "$gone"
  printf '%s 20260101T000000Z-%s flock\n' "$gone" "$gone" > "$SYS_UPDATE_STATE_DIR/lock.d/owner"
  do_rollback_cmd
  [ "$status" -eq 5 ]
  [ "$(cat "$SYS_UPDATE_STATE_DIR/lock.d/owner")" = "$gone 20260101T000000Z-$gone flock" ]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
}

@test "S39: two rollbacks cannot run at once" {
  updated_once
  cat > "$GEN_DIR/activate" <<'ACT'
#!/usr/bin/env bash
: > "$BATS_TEST_TMPDIR/in-activate"
for _ in $(seq 200); do [[ -e "$BATS_TEST_TMPDIR/release" ]] && break; sleep 0.05; done
printf 'activate %s\n' "$*" >> "$STUB_LOG"
ln -sfn home-manager-1-link "$HOME/.local/state/nix/profiles/home-manager"
ACT
  chmod +x "$GEN_DIR/activate"
  env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" rollback --yes \
    3>&- > "$BATS_TEST_TMPDIR/first.out" 2>&1 &
  HOLDER=$!
  for _ in $(seq 100); do [[ -e "$BATS_TEST_TMPDIR/in-activate" ]] && break; sleep 0.05; done
  [ -e "$BATS_TEST_TMPDIR/in-activate" ]
  do_rollback_cmd
  [ "$status" -eq 5 ]
  : > "$BATS_TEST_TMPDIR/release"
  wait "$HOLDER"
  HOLDER=""
  grep -q 'rollback.*done' "$BATS_TEST_TMPDIR/first.out"
  lock_is_free
}

@test "S40: an interrupted rollback frees its lock and rolls nothing further" {
  updated_once
  cat > "$GEN_DIR/activate" <<'ACT'
#!/usr/bin/env bash
if [ ! -f "$SYS_UPDATE_STATE_DIR/lock" ]; then echo missing > "$BATS_TEST_TMPDIR/lock-state"
elif flock -n 9 9<"$SYS_UPDATE_STATE_DIR/lock"; then echo free > "$BATS_TEST_TMPDIR/lock-state"
else echo held > "$BATS_TEST_TMPDIR/lock-state"; fi
# Its parent is the shell that runs this step; the updater is above that.
kill -TERM "$(ps -o ppid= -p "$PPID" | tr -d ' ')"
sleep 0.3
ACT
  chmod +x "$GEN_DIR/activate"
  do_rollback_cmd
  [ "$status" -eq 143 ]
  [ "$(cat "$BATS_TEST_TMPDIR/lock-state")" = held ]
  lock_is_free
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
}

@test "S40: a failed rollback frees its lock" {
  updated_once
  rm -rf "$GEN_DIR"
  do_rollback_cmd
  [ "$status" -eq 1 ]
  [[ "$output" == *"the previous generation is gone from the store"* ]]
  lock_is_free
}

@test "a rollback keeps a lock that was edited after the update" {
  updated_once
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"later-edit"}}}}\n' > "$FAKE/nix/flake.lock"
  do_rollback_cmd
  [ "$status" -eq 0 ]
  grep -q '"rev":"later-edit"' "$FAKE/nix/flake.lock"
  [[ "$output" == *"left in place"* ]]
}

@test "a rollback whose restore commit fails says how to settle the repository" {
  updated_once
  # The rollback commits the restored lock by itself; with that refused, the
  # repository is left differing from HEAD and the output must say what to do.
  mkdir -p "$FAKE/.git/hooks"
  printf '#!/bin/sh\nexit 1\n' > "$FAKE/.git/hooks/pre-commit"
  chmod +x "$FAKE/.git/hooks/pre-commit"
  do_rollback_cmd
  [ "$status" -eq 0 ]
  [[ "$output" == *"checkout HEAD -- nix/flake.lock"* ]]
  [[ "$output" == *"commit --only"* ]]
}

@test "sys-update rollback: stopped while the old lock is copied back -> no leftover file blocks the next update" {
  updated_once
  cat > "$STUBS/cp" <<'STUB'
#!/usr/bin/env bash
PATH="${PATH//$(dirname "$0"):/}" command cp "$@" || exit
[[ "${*: -1}" != */nix/flake.lock.tmp.* ]] || kill -TERM "$PPID"
STUB
  chmod +x "$STUBS/cp"
  do_rollback_cmd
  [ "$status" -eq 143 ]
  [[ "$output" == *"Rolling back"* ]]
  [ -z "$(git -C "$FAKE" status --porcelain --untracked-files=all)" ] || { git -C "$FAKE" status --short; return 1; }
}

# The pre-commit hook takes seconds, so a Ctrl-C there is likely.
@test "sys-update rollback: stopped while the old lock is committed -> a second rollback says that it is not committed and how to settle it" {
  updated_once
  mkdir -p "$FAKE/.git/hooks"
  cat > "$FAKE/.git/hooks/pre-commit" <<'HOOK'
#!/usr/bin/env bash
read -r rollback _ < "$SYS_UPDATE_STATE_DIR/lock.d/owner"
kill -TERM "$rollback"
exit 1
HOOK
  chmod +x "$FAKE/.git/hooks/pre-commit"
  do_rollback_cmd
  [ "$status" -eq 143 ]
  rm "$FAKE/.git/hooks/pre-commit"
  do_rollback_cmd
  [ "$status" -eq 0 ]
  [ "$(git -C "$FAKE" status --porcelain)" = "M  nix/flake.lock" ] || [ "$(git -C "$FAKE" status --porcelain)" = " M nix/flake.lock" ]
  [[ "$output" == *"now differ from HEAD"*"commit --only"*"-- nix/flake.lock"* ]]
}

# "checkout HEAD" would delete the edits that the rollback has just put back.
@test "sys-update rollback: the lock had own edits before the update -> they are back, and no command that deletes them is offered" {
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"mine"}}}}\n' > "$FAKE/nix/flake.lock"
  run_update --allow-dirty
  [ "$status" -eq 0 ]
  do_rollback_cmd
  [ "$status" -eq 0 ]
  grep -q '"rev":"mine"' "$FAKE/nix/flake.lock"
  [[ "$output" == *"not committed (they had local edits before the rollback): nix/flake.lock"* ]]
  [[ "$output" != *"checkout HEAD"* ]] || { echo "$output"; return 1; }
}

@test "a record without a host is rolled back with a detected host, and fails closed when detection fails" {
  updated_once
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  sed -i '/^host=/d; /^hm_profile=/d' "$meta"
  HOST_PROFILE=bogus do_rollback_cmd
  [ "$status" -eq 4 ]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  do_rollback_cmd
  [ "$status" -eq 0 ]
}

@test "macOS rollback restores the files and says the system switch is manual" {
  export HOST_PROFILE=macos
  cp "$STUBS/home-manager" "$STUBS/darwin-rebuild"
  ln -s "$STUB_HM_OUT" "$BATS_TEST_TMPDIR/current-system"
  export SYS_UPDATE_DARWIN_SYSTEM_LINK="$BATS_TEST_TMPDIR/current-system"
  own_update
  do_rollback_cmd
  [ "$status" -eq 1 ]
  [[ "$output" == *"not rolled back automatically"* ]]
  [[ "$output" == *"switch back by hand: sudo $(readlink -f "$STUB_HM_OUT")/activate"* ]]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
}

# The update committed the new lock, so the old one makes the worktree dirty and
# the next update would refuse.
@test "sys-update rollback: on macOS the old lock is back but not committed -> it says how to settle the repository" {
  export HOST_PROFILE=macos
  recorded_update   # a whole update took this test over a second
  printf '%s\n' host=macos "darwin_system_before=$STUB_HM_OUT" >> "$SYS_UPDATE_STATE_DIR/runs/one.meta"
  git -C "$FAKE" show HEAD:nix/flake.lock | grep -q '"rev":"new"'
  do_rollback_cmd
  [ "$status" -eq 1 ]
  [ "$(git -C "$FAKE" status --porcelain)" = " M nix/flake.lock" ]
  [[ "$output" == *"now differ from HEAD"*"commit --only"*"-- nix/flake.lock"*"checkout HEAD -- nix/flake.lock"* ]] || { echo "$output"; return 1; }
}

@test "sys-update rollback: during the activation Nix waits for the disk" {
  updated_once
  trust true
  do_rollback_cmd
  [ "$status" -eq 0 ]
  grep -A1 '^activation: cores = 1' "$STUB_LOG" | grep -qx 'fsync-store-paths = true'
}

@test "sys-update rollback: --verbose -> the output of the activation is shown" {
  updated_once
  sed -i '2i echo "activation says hello"' "$GEN_DIR/activate"
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" rollback --yes --verbose
  [ "$status" -eq 0 ]
  [[ "$output" == *"generation 1 is active again"* ]]
  [[ "$output" == *"activation says hello"* ]] || { echo "$output"; return 1; }
}

# ── T-0010 Gate B: GC roots for the rollback target (T6) ────────────────────

# A cleanup stub the updater will run (committed, so the worktree stays clean).
# It records its arguments; STUB_CLEANUP_COLLECTS=1 also deletes the previous
# generation, the way a garbage collection would.
install_cleanup_stub() {
  cat > "$FAKE/ops/cleanup.sh" <<'STUB'
#!/usr/bin/env bash
printf 'cleanup %s\n' "$*" >> "$STUB_LOG"
if [[ " $* " == *" --gc "* ]]; then
  read -r owner run_id mode < "$SYS_UPDATE_STATE_DIR/lock.d/owner" || exit 1
  [[ "$owner" == "$PPID" && "$run_id" == "${APP_CONFIGS_CLEANUP_UPDATE_RUN_ID:-}" ]] || exit 1
  if [[ "$mode" == flock ]]; then
    [[ "/proc/$$/fd/9" -ef "$SYS_UPDATE_STATE_DIR/lock" ]] && flock -n 9 || exit 1
  fi
  printf 'cleanup lock verified\n' >> "$STUB_LOG"
fi
[[ "${STUB_CLEANUP_COLLECTS:-0}" == 1 ]] && rm -rf "$GEN_DIR_TO_COLLECT"
exit 0
STUB
  chmod +x "$FAKE/ops/cleanup.sh"
  git -C "$FAKE" add ops/cleanup.sh
  git -C "$FAKE" commit -q -m 'cleanup stub'
}

run_with_cleanup() { run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply --yes --skip-verify "$@"; }

# bats test_tags=default-run
@test "S41: the Home Manager generation about to be replaced is pinned by a GC root" {
  default_run
  [ "$status" -eq 0 ]
  id="$(meta_value run_id)"
  root="$SYS_UPDATE_STATE_DIR/gcroots/$id/hm"
  [ "$(meta_value gcroot)" = "$root" ]
  [ -L "$root" ]
  [ "$(readlink -f "$root")" = "$(readlink -f "$GEN_DIR")" ]
  grep -q "^nix-store --realise $GEN_DIR --add-root $root\$" "$STUB_LOG"
  ! grep -q -- '--indirect' "$STUB_LOG"
}

@test "S41b: with no previous generation there is nothing to pin and the run records gcroot=none" {
  rm "$HOME/.local/state/nix/profiles/home-manager"
  run_update
  [ "$status" -eq 0 ]
  [ "$(meta_value gcroot)" = none ]
  run grep -c '^nix-store --realise' "$STUB_LOG"
  [ "$output" = 0 ]
}

@test "S41: on macOS the running darwin system is pinned too" {
  export HOST_PROFILE=macos
  cp "$STUBS/home-manager" "$STUBS/darwin-rebuild"
  ln -s "$STUB_HM_OUT" "$BATS_TEST_TMPDIR/current-system"
  export SYS_UPDATE_DARWIN_SYSTEM_LINK="$BATS_TEST_TMPDIR/current-system"
  run_update
  [ "$status" -eq 0 ]
  id="$(meta_value run_id)"
  [ "$(meta_value darwin_system_before)" = "$(readlink -f "$STUB_HM_OUT")" ]
  [ "$(meta_value darwin_gcroot)" = "$SYS_UPDATE_STATE_DIR/gcroots/$id/darwin" ]
  [ -L "$SYS_UPDATE_STATE_DIR/gcroots/$id/darwin" ]
}

@test "S42: a GC root that cannot be created stops the update before anything changes" {
  export FAIL_GCROOT=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"cannot pin"* ]]
  [[ "$output" == *"cannot add root"* ]]
  run grep -c '^nix flake update\|^chezmoi apply\|^home-manager switch' "$STUB_LOG"
  [ "$output" = 0 ]
  [ ! -e "$SYS_UPDATE_STATE_DIR/last-run" ]
}

@test "S43: cleanup is told which Home Manager generation to protect" {
  install_cleanup_stub
  : > "$STUB_LOG"
  run_with_cleanup
  [ "$status" -eq 0 ]
  grep -q '^cleanup --apply --yes --protect-hm-generation 1$' "$STUB_LOG"
}

@test "sys-update --gc passes its lock to the direct cleanup child" {
  install_cleanup_stub
  run_with_cleanup --gc
  [ "$status" -eq 0 ]
  grep -qx 'cleanup --apply --yes --gc --protect-hm-generation 1' "$STUB_LOG"
  grep -qx 'cleanup lock verified' "$STUB_LOG"
  [ ! -d "$SYS_UPDATE_STATE_DIR/lock.d" ]
}

@test "S43: no protect flag when the generation number is unknown" {
  install_cleanup_stub
  # a profile that is not a numbered generation link has no number to protect
  ln -sfn "$GEN_DIR" "$HOME/.local/state/nix/profiles/home-manager"
  : > "$STUB_LOG"
  run_with_cleanup
  [ "$status" -eq 0 ]
  grep -q '^cleanup --apply --yes$' "$STUB_LOG"
}

@test "S44: a previous generation that cleanup collected is reported as a lost rollback handle" {
  install_cleanup_stub
  export STUB_CLEANUP_COLLECTS=1 GEN_DIR_TO_COLLECT="$GEN_DIR"
  run_with_cleanup
  [ "$status" -eq 0 ]
  [[ "$output" == *"no longer in the store"* ]]
  [ "$(meta_value rollback_handle)" = lost ]
}

@test "S44: an intact previous generation records no lost handle" {
  install_cleanup_stub
  run_with_cleanup
  [ "$status" -eq 0 ]
  grep -q '^cleanup --apply --yes' "$STUB_LOG"
  [ "$(meta_value status)" = done ]
  [ -z "$(meta_value rollback_handle)" ]
}

@test "S45: GC roots older than KEEP_DAYS are removed, younger ones and the new run's stay" {
  touch -d now "$BATS_TEST_TMPDIR" 2>/dev/null || skip "touch -d unavailable"
  roots="$SYS_UPDATE_STATE_DIR/gcroots"
  mkdir -p "$roots/20250101T000000Z-1" "$roots/20260101T000000Z-2"
  touch -d '30 days ago' "$roots/20250101T000000Z-1"
  touch -d '2 days ago' "$roots/20260101T000000Z-2"
  run_update
  [ "$status" -eq 0 ]
  [ ! -e "$roots/20250101T000000Z-1" ]
  [ -d "$roots/20260101T000000Z-2" ]
  [ -L "$roots/$(meta_value run_id)/hm" ]
}

@test "S45: KEEP_DAYS from the environment sets the GC root lifetime" {
  touch -d now "$BATS_TEST_TMPDIR" 2>/dev/null || skip "touch -d unavailable"
  roots="$SYS_UPDATE_STATE_DIR/gcroots"
  mkdir -p "$roots/20260101T000000Z-2"
  touch -d '3 days ago' "$roots/20260101T000000Z-2"
  KEEP_DAYS=1 run_update
  [ "$status" -eq 0 ]
  [ ! -e "$roots/20260101T000000Z-2" ]
}

# ── T-0010 review fixes: rollback of a failed run, .failed copy, verify n/a ──

# A run that stopped right after writing the new lock: status started, the
# update's own lock content back in the worktree, uncommitted.
started_run_with_new_lock() {
  run_update
  [ "$status" -eq 0 ]
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  sed -i 's/^status=.*/status=started/' "$meta"
  git -C "$FAKE" reset -q --hard "$(git -C "$FAKE" rev-list --max-parents=0 HEAD)"
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"new"}}}}\n' > "$FAKE/nix/flake.lock"
  : > "$STUB_LOG"
}

@test "F-01: rolling back a failed run does not claim a restore of a file it kept" {
  started_run_with_new_lock
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"later-edit"}}}}\n' > "$FAKE/nix/flake.lock"
  do_rollback_cmd
  [ "$status" -eq 0 ]
  grep -q '"rev":"later-edit"' "$FAKE/nix/flake.lock"
  [[ "$output" == *"left in place"* ]]
  [[ "$output" != *"changes were restored"* ]]
}

@test "F-01: rolling back a failed run exits 1 when a file cannot be restored" {
  started_run_with_new_lock
  chmod 555 "$FAKE/nix"
  do_rollback_cmd
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not be restored"* ]]
  [[ "$output" != *"changes were restored"* ]]
}

@test "F-02: a restore that cannot keep the .failed copy leaves the file alone" {
  updated_once
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  backup="$(sed -n 's/^flake_lock_backup=//p' "$meta")"
  ln -s /nonexistent-dir/copy "$backup.failed"
  do_rollback_cmd
  [ "$status" -eq 1 ]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  [[ "$output" == *"could not keep a copy"* ]]
  [[ "$output" == *"incomplete"* ]]
  [[ "$output" != *"left in place)"* ]]
  [ "$(meta_value status)" != rolled-back ]
}

@test "F-02: the same failure in a rollback of a failed run is incomplete, not kept" {
  started_run_with_new_lock
  backup="$(sed -n 's/^flake_lock_backup=//p' "$meta")"
  ln -s /nonexistent-dir/copy "$backup.failed"
  do_rollback_cmd
  [ "$status" -eq 1 ]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  [[ "$output" == *"could not be restored"* ]]
  [[ "$output" != *"edited since the failed run"* ]]
}

@test "sys-update: an apply that works -> no temporary file is left" {
  export TMPDIR="$BATS_TEST_TMPDIR/scratch-tmp"
  mkdir -p "$TMPDIR"
  run_update
  [ "$status" -eq 0 ]
  [ "$(meta_value status)" = done ]
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "sys-update: the snapshot fails -> no temporary file is left" {
  export TMPDIR="$BATS_TEST_TMPDIR/scratch-tmp"
  mkdir -p "$TMPDIR"
  export CHEZMOI_MANAGED_FAIL=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"snapshot failed"* ]]
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "sys-update (R3-01): interrupted during the snapshot -> no temporary file is left" {
  export TMPDIR="$BATS_TEST_TMPDIR/scratch-tmp"
  mkdir -p "$TMPDIR"
  # The snapshot script signals the updater, as a kill would during a slow
  # snapshot. It runs in a command substitution, so the updater is the parent
  # of its parent.
  printf '#!/usr/bin/env bash\nls "$TMPDIR" > "$BATS_TEST_TMPDIR/during"\nkill -TERM "$(ps -o ppid= -p "$PPID" | tr -d " ")"\nexit 1\n' > "$FAKE/ops/snapshot-home.sh"
  chmod +x "$FAKE/ops/snapshot-home.sh"
  run_update --allow-dirty
  [ "$status" -eq 143 ]
  [ -s "$BATS_TEST_TMPDIR/during" ]
  [ -z "$(ls -A "$TMPDIR")" ]
}

@test "N-01: a host without a verify gate records runtime_verified=n/a" {
  export HOST_PROFILE=linux-cli
  # a running user manager with no failed units (T-0045 reads is-system-running)
  printf '#!/usr/bin/env bash\n[[ "$*" == "--user is-system-running" ]] && echo running\nexit 0\n' > "$STUBS/systemctl"
  printf '#!/usr/bin/env bash\necho ok\n' > "$STUBS/ai-auth-status"
  # quiet nix and home-manager stubs, so the final verdict carries no warnings
  mkdir -p "$BATS_TEST_TMPDIR/hm-out/home-files"
  printf '#!/usr/bin/env bash\n[[ "$*" == *--print-out-paths* ]] && echo "%s"\nexit 0\n' "$BATS_TEST_TMPDIR/hm-out" > "$STUBS/nix"
  # A note that needs no action is not a warning.
  printf '#!/usr/bin/env bash\necho "There are 3 unread and relevant news items."\nln -sfn "%s" "%s/home-manager-2-link"\nln -sfn home-manager-2-link "%s/home-manager"\nexit 0\n' \
    "$BATS_TEST_TMPDIR/hm-out" "$HOME/.local/state/nix/profiles" "$HOME/.local/state/nix/profiles" > "$STUBS/home-manager"
  chmod +x "$STUBS/systemctl" "$STUBS/ai-auth-status" "$STUBS/nix" "$STUBS/home-manager"
  # the core-commands check must not depend on what this machine has installed
  for t in fish rg fd; do printf '#!/usr/bin/env bash\nexit 0\n' > "$STUBS/$t"; chmod +x "$STUBS/$t"; done
  # no Syncthing step: it needs a real config and would end the run with a warning
  git -C "$FAKE" rm -q ops/syncthing-obsidian-stignore.sh
  git -C "$FAKE" commit -q -m "drop the syncthing step"
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [ "$status" -eq 0 ]
  [[ "$output" == *"3 unread news entries"* ]]
  [[ "$output" == *"OK    updated"*"(no runtime verification gate for linux-cli)"* ]] || { echo "$output"; return 1; }
  [ "$(meta_value runtime_verified)" = "n/a" ]
  [[ "$output" == *"no runtime verification gate for linux-cli"* ]]
  [[ "$output" != *"and verified"* ]]
}

# An update in a repository that has the Syncthing template.
update_with_template() {
  mkdir -p "$FAKE/reference/syncthing"
  cp "$REPO_ROOT/reference/syncthing/obsidian.stignore" "$FAKE/reference/syncthing/"
  git -C "$FAKE" add reference
  git -C "$FAKE" commit -q -m stignore
  run_update
}

@test "syncthing: no folder found is skipped, not reported as unchanged" {
  update_with_template
  [ "$status" -eq 0 ]
  [[ "$output" == *"syncthing"*"no Syncthing folder was found, so no .stignore was checked"* ]]
}

@test "syncthing: a folder without the template is updated" {
  mkdir -p "$HOME/Documents/___sync/obsidian/.stfolder"
  update_with_template
  [ "$status" -eq 0 ]
  [[ "$output" == *"syncthing"*"1 folder(s) updated"* ]]
  cmp "$REPO_ROOT/reference/syncthing/obsidian.stignore" "$HOME/Documents/___sync/obsidian/.stignore"
}

@test "syncthing: a folder that has the template is reported as unchanged" {
  mkdir -p "$HOME/Documents/___sync/obsidian/.stfolder"
  cp "$REPO_ROOT/reference/syncthing/obsidian.stignore" "$HOME/Documents/___sync/obsidian/.stignore"
  update_with_template
  [ "$status" -eq 0 ]
  [[ "$output" == *"syncthing"*".stignore unchanged"* ]]
}

@test "the cleanup line claims only what the clean-up reported" {
  install_cleanup_stub
  run_with_cleanup
  [ "$status" -eq 0 ]
  [[ "$output" != *"caches pruned"* ]]
  grep -qE 'OK +cleanup +finished$' <<<"$output"
}

@test "sys-update rollback: the record of the last run is gone -> exit 1, not success" {
  recorded_update
  rm "$SYS_UPDATE_STATE_DIR/runs/one.meta"
  do_rollback_cmd
  [ "$status" -eq 1 ]
  [[ "$output" == *"recorded run is gone"* ]]
}

@test "sys-update rollback: the old lock cannot be put in place -> it fails and leaves no temporary file in the repository" {
  recorded_update
  printf '#!/usr/bin/env bash\n[[ "${*: -1}" != */nix/flake.lock ]] || exit 1\nexec %q "$@"\n' "$(command -v mv)" > "$STUBS/mv"
  chmod +x "$STUBS/mv"
  before="$(ls "$FAKE/nix")"
  do_rollback_cmd
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"flake.lock"*"restore failed"* ]]
  [ "$(ls "$FAKE/nix")" = "$before" ]
}

@test "sys-update rollback: the result is written to the disk after its commit" {
  recorded_update
  printf '#!/usr/bin/env bash\necho "sync $(git -C "$FAKE" log -1 --format=%%s) | $*" >>"$STUB_LOG"\n' > "$STUBS/sync"
  mkdir -p "$FAKE/.git/hooks"
  printf '#!/bin/sh\necho "commit fsync=$(git config core.fsync)" >>"$STUB_LOG"\n' >"$FAKE/.git/hooks/post-commit"; chmod +x "$FAKE/.git/hooks/post-commit"
  chmod +x "$STUBS/sync"; export FAKE
  do_rollback_cmd
  [ "$status" -eq 0 ]
  local paths="-f $HOME $SYS_UPDATE_STATE_DIR $FAKE"
  [ ! -e /nix/store ] || paths+=" /nix/store"
  grep -qxF "sync chore(nix): roll back flake inputs | $paths" "$STUB_LOG"
  grep -qx 'commit fsync=added,reference' "$STUB_LOG"
}

# ── the saved lock cannot be used (T-0098) ──────────────────────────────────

@test "rollback without jq keeps both pins and restores the previous generation" {
  local before tools="$BATS_TEST_TMPDIR/rollback-bin" tool brave="$FAKE/nix/packages/brave/release.json"
  mkdir -p "${brave%/*}"
  echo '{"version":"new"}' > "$brave"
  git -C "$FAKE" add nix/packages/brave/release.json
  recorded_update
  before="$(git -C "$FAKE" rev-parse HEAD)"
  # One truncated backup and one intact backup. Neither can be validated.
  printf '{"nodes":' > "$(meta_value flake_lock_backup)"
  echo '{"version":"old"}' > "$SYS_UPDATE_STATE_DIR/runs/one.brave.json"
  printf '%s\n' "brave_release_backup=$SYS_UPDATE_STATE_DIR/runs/one.brave.json" \
    "brave_release_hash_written=$(git hash-object "$brave")" >> "$(last_meta)"
  mkdir "$tools"
  own_rm "$tools"
  for tool in awk bash basename cat chmod cmp cp cut date dirname env find git grep head id ln mkdir mktemp mv readlink rmdir sed sort stat tail tee tr uname wc; do
    ln -s "$(command -v "$tool")" "$tools/$tool"
  done
  run env PATH="$STUBS:$tools" bash "$FAKE/ops/update-all.sh" rollback --yes
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"FAIL  flake.lock"*"FAIL  Brave release"*"incomplete"* ]] || { echo "$output"; return 1; }
  [ "$(git -C "$FAKE" rev-parse HEAD)" = "$before" ]
  [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]
  git -C "$FAKE" diff --exit-code HEAD -- nix/flake.lock nix/packages/brave/release.json
  [ "$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")" = "$(readlink -f "$GEN_DIR")" ]
  [ "$(meta_value status)" != rolled-back ]
}

@test "sys-update rollback: the saved lock is empty or cut off -> not put back, the programs go back, and it does not say done" {
  local bad
  for bad in '' '{"nodes":{"nixpkgs":' '{}{}'; do
    [ -z "$bad" ] || updated_once
    [ -e "$SYS_UPDATE_STATE_DIR/last-run" ] || recorded_update
    local backup before; backup="$(meta_value flake_lock_backup)"
    printf '%s' "$bad" > "$backup"
    before="$(git -C "$FAKE" rev-parse HEAD)"
    do_rollback_cmd
    [ "$status" -eq 1 ] || { echo "'$bad': $output"; return 1; }
    [[ "$output" == *"FAIL  flake.lock"*"not usable"*"incomplete"* ]] || { echo "$output"; return 1; }
    grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
    [ "$(git -C "$FAKE" rev-parse HEAD)" = "$before" ]
    [ "$(meta_value status)" != rolled-back ]
    [ "$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")" = "$(readlink -f "$GEN_DIR")" ]
  done
}

@test "sys-update rollback: the recorded lock copy is missing -> says so, and does not report done" {
  recorded_update
  rm "$SYS_UPDATE_STATE_DIR/runs/one.flake.lock"
  do_rollback_cmd
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"FAIL  flake.lock"*"missing"*"incomplete"* ]]
  [[ "$output" != *"no backup recorded"* ]]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  [ "$(meta_value status)" != rolled-back ]
}

# ── the way back is blocked, or gone (T-0098) ───────────────────────────────

@test "sys-update rollback: a file of yours is in the way -> nothing is rolled back until you name it; then it is kept beside it" {
  recorded_update
  mkdir -p "$GEN_DIR/home-files"; echo old > "$GEN_DIR/home-files/.tool"; echo mine > "$HOME/.tool"
  # Home Manager's own rule: it stops at such a file.
  cp "$GEN_DIR/activate" "$BATS_TEST_TMPDIR/activate.works"
  printf '#!/usr/bin/env bash\n[ -z "${HOME_MANAGER_BACKUP_EXT:-}" ] && [ ! -e "$HOME/.tool" ] || { echo "would be clobbered" >&2; exit 1; }\nbash %q\n' \
    "$BATS_TEST_TMPDIR/activate.works" > "$GEN_DIR/activate"
  do_rollback_cmd
  [ "$status" -eq 1 ]
  [[ "$output" == *"~/.tool"*"sys-update rollback --replace=~/.tool"* ]] || { echo "$output"; return 1; }
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  [ "$(cat "$HOME/.tool")" = mine ]
  do_rollback_cmd '--replace=~/.tool'
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(cat "$HOME/.tool.hm-bak")" = mine ]
  [ "$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")" = "$(readlink -f "$GEN_DIR")" ]
}

@test "sys-update rollback: on macOS the earlier system is gone -> says so, no command that cannot work, the pins stay" {
  recorded_update
  export HOST_PROFILE=macos
  printf '%s\n' host=macos "darwin_system_before=$BATS_TEST_TMPDIR/gone" >> "$SYS_UPDATE_STATE_DIR/runs/one.meta"
  do_rollback_cmd
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  darwin"*"gone from the store"* && "$output" != *"gone/activate"* ]] || { echo "$output"; return 1; }
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
}
