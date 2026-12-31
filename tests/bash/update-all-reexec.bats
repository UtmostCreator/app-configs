#!/usr/bin/env bats
# bats file_tags=component:update,risk:critical
#
# ops/update-all.sh --apply: verification before the commit, continuing in a pulled updater, the progress ticker.
# The fixture and shared helpers are in tests/lib/update-all-fixture.bash.

bats_require_minimum_version 1.5.0
load ../lib/update-all-fixture.bash

# lock_is_free: the next update can start. lock.d matters too: the kernel frees
# the flock when a process ends, but lock.d stays until somebody removes it.
lock_is_free() { flock -n 9 9<"$SYS_UPDATE_STATE_DIR/lock" && [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]; }

# ── T-0010 Gate B: VERIFY gate, commit order, --skip-verify (T3) ────────────

# A run that keeps the VERIFY gate and the CHECKS, with a graphical session.
# The tools the CHECKS call are stubbed so the real machine is never queried.
run_verified() {
  printf '#!/usr/bin/env bash\n[[ -n "${STUB_FAILED_UNITS:-}" ]] || exit 0\nif [[ "$*" == *is-system-running ]]; then echo degraded; exit 1; fi\necho "$STUB_FAILED_UNITS loaded failed failed x"\n' > "$STUBS/systemctl"
  printf '#!/usr/bin/env bash\necho "Claude 30d left · Codex signed in"\n' > "$STUBS/ai-auth-status"
  chmod +x "$STUBS/systemctl" "$STUBS/ai-auth-status"
  run env PATH="$STUBS:$PATH" DISPLAY=:0 WAYLAND_DISPLAY=wayland-0 XDG_SESSION_TYPE=wayland \
    bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup "$@"
}

@test "S24: a verification failure keeps the lock uncommitted and offers both ways out" {
  export FAIL_BRAVE=1
  run_verified
  [ "$status" -eq 1 ]
  [ "$(commits)" -eq 1 ]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  [ "$(statuses | awk '{print $NF}')" = "failed:verify" ]
  [[ "$output" == *"sys-update rollback"* ]]
  [[ "$output" == *'commit --only -m "chore(nix): update flake inputs" -- nix/flake.lock'* ]]
}

@test "S24: a verified update records verified and commits afterwards" {
  run_verified
  [ "$status" -eq 0 ]
  [ "$(statuses)" = "started prepared activating activated verified committed done" ]
  [ "$(meta_value runtime_verified)" = 1 ]
  [ "$(commits)" -eq 2 ]
  [[ "$(git -C "$FAKE" log -1 --format=%B)" != *"Not runtime-verified"* ]]
}

@test "S25a: a default-browser mapping that did not apply fails and names mimeapps.list" {
  export STUB_MIME=firefox.desktop
  run_verified
  [ "$status" -eq 1 ]
  [[ "$output" == *"firefox.desktop"* ]]
  [[ "$output" == *"mimeapps.list"* ]]
  [ "$(commits)" -eq 1 ]
}

@test "S25a: another browser that your own list names is your choice, not a failure" {
  export STUB_MIME=firefox.desktop
  mkdir -p "$HOME/.config"
  printf '[Default Applications]\n%s\n' {x-scheme-handler/http,x-scheme-handler/https,text/html,application/pdf}=firefox.desktop > "$HOME/.config/mimeapps.list"
  run_verified
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"your own default stays for: x-scheme-handler/http=firefox.desktop"* ]]
  [ "$(commits)" -eq 2 ]
}

@test "S25a: only your own default or removal of Brave explains another browser" {
  source <(sed -n '/^browser_yours() {/,/^}/p' "$REPO_ROOT/ops/update-all.sh")
  local list="$HOME/.config/mimeapps.list" part value
  mkdir -p "$HOME/.config"
  while IFS='|' read -r part value; do
    printf '[%s]\ntext/html=%s\n' "$part" "$value" >"$list"
    browser_yours text/html || { echo "not yours: $part $value"; return 1; }
  done <<'YOURS'
Default Applications|firefox.desktop
Default Applications|gone.desktop;brave-browser.desktop
Removed Associations|other.desktop;brave-browser.desktop;
YOURS
  while IFS='|' read -r part value; do
    printf '[%s]\ntext/html=%s\nx-text/html=firefox.desktop\n' "$part" "$value" >"$list"
    if browser_yours text/html; then echo "called yours: $part $value"; return 1; fi
  done <<'NOT'
Added Associations|firefox.desktop
Removed Associations|firefox.desktop
Default Applications|brave-browser.desktop;firefox.desktop
Default Applications|
NOT
}

@test "S25b: an empty xdg-mime answer is advisory, not a failure" {
  export STUB_MIME_EMPTY=1
  run_verified
  [ "$status" -eq 0 ]
  [[ "$output" == *"could not be judged"* ]]
  [ "$(commits)" -eq 2 ]
}

@test "S25c: with no graphical session a wrong mapping is advisory" {
  export STUB_MIME=firefox.desktop
  printf '#!/usr/bin/env bash\nexit 0\n' > "$STUBS/systemctl"
  printf '#!/usr/bin/env bash\necho ok\n' > "$STUBS/ai-auth-status"
  chmod +x "$STUBS/systemctl" "$STUBS/ai-auth-status"
  run env PATH="$STUBS:$PATH" DISPLAY= WAYLAND_DISPLAY= XDG_SESSION_TYPE=tty \
    bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [ "$status" -eq 0 ]
  [[ "$output" == *"no graphical session"* ]]
  [ "$(commits)" -eq 2 ]
}

@test "S25: a Brave that does not run is a hard failure even without a graphical session" {
  export FAIL_BRAVE=1
  printf '#!/usr/bin/env bash\nexit 0\n' > "$STUBS/systemctl"
  chmod +x "$STUBS/systemctl"
  run env PATH="$STUBS:$PATH" DISPLAY= WAYLAND_DISPLAY= XDG_SESSION_TYPE=tty \
    bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [ "$status" -eq 1 ]
  [[ "$output" == *"brave --version failed"* ]]
}

@test "S26: --skip-verify records that the update was not runtime-verified" {
  export FAIL_BRAVE=1
  run_update
  [ "$status" -eq 0 ]
  [ "$(meta_value runtime_verified)" = 0 ]
  [ "$(statuses)" = "started prepared activating activated verify-skipped committed done" ]
  [[ "$(git -C "$FAKE" log -1 --format=%B)" == *"Not runtime-verified"* ]]
  [ "$(git -C "$FAKE" log -1 --format=%s)" = "chore(nix): update flake inputs" ]
  [[ "$output" == *"not runtime-verified"* ]]
}

@test "S27: a failing advisory check warns and never blocks the committed update" {
  export STUB_FAILED_UNITS=broken.service
  run_verified
  [ "$status" -eq 0 ]
  [[ "$output" == *"failed: broken.service"* ]]
  [ "$(commits)" -eq 2 ]
  [ "$(statuses)" = "started prepared activating activated verified committed done" ]
}

@test "a lock changed by something else during the run is not committed" {
  export STUB_TOUCH_LOCK=1
  run_update
  [ "$status" -eq 0 ]
  [ "$(commits)" -eq 1 ]
  grep -q '"rev":"foreign"' "$FAKE/nix/flake.lock"
  [[ "$output" == *"changed during the update by something else"* ]]
  [ "$(statuses)" = "started prepared activating activated verify-skipped commit-skipped done" ]
}

# ── T-0010 Gate B: pull, re-exec and adoption (T4) ──────────────────────────

@test "sys-update (S28, S29, S30): a pull moved HEAD -> one restart in the new updater, before any change, as one run with one log" {
  fake_upstream_with_new_updater
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"restarting in the updated version"* ]]
  [ "$(grep -c '^updater-version=2' "$STUB_LOG")" -eq 1 ]
  grep -q '^updater-version=2 reexec=1$' "$STUB_LOG"
  # one run: one record, one log, one update
  [ "$(ls "$SYS_UPDATE_STATE_DIR"/runs/*.meta | wc -l)" -eq 1 ]
  [ "$(grep -c '^nix flake update' "$STUB_LOG")" -eq 1 ]
  [ "$(statuses)" = "started prepared activating activated verify-skipped committed done" ]
  # the restarted updater appends to the log of the first one, and pulls nothing
  log="$(ls "$SYS_UPDATE_STATE_DIR"/runs/*.log)"
  [ "$(grep -c 'SYSTEM UPDATE\|== Preflight ==' "$log")" -ge 2 ]
  grep -q '\[OK\] git pull' "$log"
  grep -q '\[OK\] flake.lock: committed' "$log"
  [ "$(grep -c '^\$ git .* pull' "$log")" -eq 1 ]
  # No flake update, build, activation or store command preceded the restart.
  first_marker="$(grep -n '^updater-version=2' "$STUB_LOG" | head -1 | cut -d: -f1)"
  run grep -c '^nix flake update\|^nix build\|^chezmoi apply\|^home-manager switch\|^nix-store' <(head -n "$first_marker" "$STUB_LOG")
  [ "$output" = 0 ]
}

@test "S30: the lock is held across the re-exec and free afterwards" {
  fake_upstream_with_new_updater
  cat > "$STUBS/nix" <<'STUB'
#!/usr/bin/env bash
if [[ "$*" == "flake update"* ]]; then
  if [ ! -f "$SYS_UPDATE_STATE_DIR/lock" ]; then echo lock-missing > "$BATS_TEST_TMPDIR/relock.out"
  elif flock -n 9 9<"$SYS_UPDATE_STATE_DIR/lock"; then echo lock-free > "$BATS_TEST_TMPDIR/relock.out"
  else echo lock-held > "$BATS_TEST_TMPDIR/relock.out"; fi
fi
[[ "$*" == *--print-out-paths* ]] && echo "$STUB_HM_OUT"
exit 0
STUB
  chmod +x "$STUBS/nix"
  run_update
  [ "$status" -eq 0 ]
  grep -q '^updater-version=2 reexec=1$' "$STUB_LOG"
  [ "$(cat "$BATS_TEST_TMPDIR/relock.out")" = lock-held ]
  lock_is_free
}

@test "S30: a second update started while the re-exec'd one runs is refused" {
  fake_upstream_with_new_updater
  cat > "$STUBS/nix" <<'STUB'
#!/usr/bin/env bash
if [[ "$*" == "flake update"* ]]; then
  bash "$FAKE_REPO/ops/update-all.sh" --apply --yes --no-cleanup --skip-verify > "$BATS_TEST_TMPDIR/second.out" 2>&1
  echo "rc=$?" >> "$BATS_TEST_TMPDIR/second.out"
fi
[[ "$*" == *--print-out-paths* ]] && echo "$STUB_HM_OUT"
exit 0
STUB
  chmod +x "$STUBS/nix"
  export FAKE_REPO="$FAKE"
  run_update
  [ "$status" -eq 0 ]
  grep -q '^updater-version=2 reexec=1$' "$STUB_LOG"
  # One second update, and it was refused.
  [ "$(grep '^rc=' "$BATS_TEST_TMPDIR/second.out")" = rc=5 ]
}

@test "S30: mkdir-mode lock ownership survives the re-exec" {
  export SYS_UPDATE_FORCE_MKDIR_LOCK=1
  fake_upstream_with_new_updater
  run_update
  [ "$status" -eq 0 ]
  grep -q '^updater-version=2 reexec=1$' "$STUB_LOG"
  # One run: the restarted updater adds to the log of the first one.
  local log; log="$(ls "$SYS_UPDATE_STATE_DIR"/runs/*.log)"
  [ "$(wc -l <<<"$log")" -eq 1 ]
  grep -q '\[OK\] git pull' "$log"
  [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]
}

@test "a pulled updater that exits before its traps releases the directory lock and preserves its error" {
  export SYS_UPDATE_FORCE_MKDIR_LOCK=1
  fake_upstream_with_new_updater
  local other="$BATS_TEST_TMPDIR/other"
  printf 'exit 42\n' > "$other/ops/update-all.sh"
  git -C "$other" commit -q -am "stop before installing the exit trap"
  git -C "$other" push -q

  run_update
  [ "$status" -eq 42 ]
  [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]
  run bash -c 'source "$1/ops/lib/state-lock.sh"; acquire_state_lock "$2" retry || exit $?; release_state_lock "$2" retry' _ "$FAKE" "$SYS_UPDATE_STATE_DIR"
  [ "$status" -eq 0 ]
}

@test "a restarted updater that stops before it takes over the run still frees the lock" {
  # On macOS nothing else frees lock.d: every later update would be refused.
  export SYS_UPDATE_FORCE_MKDIR_LOCK=1
  fake_upstream_with_new_updater
  printf '#!/bin/sh\nexit 1\n' > "$BATS_TEST_TMPDIR/other/ops/detect-host.sh"
  git -C "$BATS_TEST_TMPDIR/other" commit -q -am "detection fails"
  git -C "$BATS_TEST_TMPDIR/other" push -q
  # A real pull takes over a second. In the same second both would get the same
  # run id, and the lock would look like the new updater's own.
  cat > "$STUBS/date" <<'STUB'
#!/usr/bin/env bash
echo x >> "$BATS_TEST_TMPDIR/date.calls"
printf '20260101T0000%02dZ\n' "$(grep -c x "$BATS_TEST_TMPDIR/date.calls")"
STUB
  chmod +x "$STUBS/date"
  run_update
  [ "$status" -eq 4 ]
  grep -q '^updater-version=2 reexec=1$' "$STUB_LOG"
  [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]
}

@test "report mode never writes to the run record named by a stray re-exec environment" {
  run_update
  [ "$status" -eq 0 ]
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  before="$(sha256sum "$meta")"
  id="$(sed -n 's/^run_id=//p' "$meta")"
  run env SYS_UPDATE_REEXEC=1 SYS_UPDATE_RUN_ID="$id" PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [ "$(sha256sum "$meta")" = "$before" ]
}

@test "a re-exec environment without an inherited lock is not adopted" {
  run env SYS_UPDATE_REEXEC=1 SYS_UPDATE_RUN_ID=20260101T000000Z-4242 \
    PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup --skip-verify
  [ "$status" -eq 0 ]
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  [ "$(sed -n 's/^run_id=//p' "$meta")" != 20260101T000000Z-4242 ]
}

# ── T-0011: the progress ticker follows the updater, not its parent ─────────

# Runs the updater on a pseudo-terminal (so the progress ticker is on) inside a
# wrapper that, once the updater is gone, reports whether the ticker it forked
# is still alive and whether the lock is free, without closing the terminal.
# STUB_KILL_MODE (kill9|int|term|none) is what the stubbed `nix flake update`
# does to the updater; it records the updater's children (the ticker) first.
pty_update() {
  local w="$BATS_TEST_TMPDIR/wrapper.sh" pids="$BATS_TEST_TMPDIR/ticker.pids"
  cat > "$STUBS/nix" <<'STUB'
#!/usr/bin/env bash
if [[ "$*" == "flake update"* ]]; then
  pgrep -P "$PPID" | grep -vx "$$" > "$BATS_TEST_TMPDIR/ticker.pids"
  case "${STUB_KILL_MODE:-none}" in
    kill9) kill -9 "$PPID"; sleep 1 ;;
    int)   kill -INT "$PPID" ;;
    term)  kill -TERM "$PPID" ;;
  esac
fi
[[ "$*" == *--print-out-paths* ]] && echo "$STUB_HM_OUT"
exit 0
STUB
  chmod +x "$STUBS/nix"
  {
    # bats -j starts tests with SIGINT ignored, and bash cannot trap a signal
    # ignored at startup: restore the default so the INT mode can be seen.
    printf 'env --default-signal=INT bash %q --apply --yes --no-cleanup --skip-verify\nrc=$?\n' "$FAKE/ops/update-all.sh"
    printf 'for _ in $(seq 40); do\n  alive=0\n  for p in $(cat %q 2>/dev/null); do kill -0 "$p" 2>/dev/null && alive=1; done\n  [ "$alive" = 0 ] && break\n  sleep 0.1\ndone\n' "$pids"
    printf 'if [ "$alive" = 0 ]; then echo TICKER_GONE; else echo TICKER_ALIVE; fi\n'
    printf 'if flock -n 9 9<%q; then echo LOCK_FREE; else echo LOCK_HELD; fi\n' "$SYS_UPDATE_STATE_DIR/lock"
    printf 'echo "rc=$rc"\n'
  } > "$w"
  run env SHELL=/bin/sh script -qec "bash $w" /dev/null
}

@test "T-0011: after SIGKILL of the updater the ticker exits and the next run gets the lock" {
  script --version 2>/dev/null | grep -q util-linux || skip "util-linux script required"
  env --default-signal=INT true 2>/dev/null || skip "env signal reset unavailable"
  export STUB_KILL_MODE=kill9
  pty_update
  [ -s "$BATS_TEST_TMPDIR/ticker.pids" ]
  [[ "$output" == *"TICKER_GONE"* ]]
  [[ "$output" == *"LOCK_FREE"* ]]
  [[ "$output" == *"rc=137"* ]]
  # the next run is not refused
  export STUB_KILL_MODE=none
  run_update
  [ "$status" -eq 0 ]
}

@test "T-0011: a normal exit, SIGINT and SIGTERM leave no ticker behind" {
  script --version 2>/dev/null | grep -q util-linux || skip "util-linux script required"
  env --default-signal=INT true 2>/dev/null || skip "env signal reset unavailable"
  for mode in none int term; do
    reset_repo
    export STUB_KILL_MODE="$mode"
    pty_update
    [ -s "$BATS_TEST_TMPDIR/ticker.pids" ]
    [[ "$output" == *"TICKER_GONE"* ]]
    [[ "$output" == *"LOCK_FREE"* ]]
    case "$mode" in
      none) [[ "$output" == *"rc=0"* ]] ;;
      int)  [[ "$output" == *"rc=130"* ]] ;;
      term) [[ "$output" == *"rc=143"* ]] ;;
    esac
  done
}

@test "a git pull that fails on a diverged history says so and names the local revision" {
  fake_upstream_with_new_updater
  local here
  git -C "$FAKE" commit -q --allow-empty -m "local work"
  here="$(git -C "$FAKE" rev-parse HEAD)"
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"git pull"*"local commits and origin/"*" have diverged; continuing with the local revision ${here:0:8}, which may be out of date"* ]]
}

@test "a git pull that cannot fetch says so and does not claim a diverged history" {
  fake_upstream_with_new_updater
  mv "$BATS_TEST_TMPDIR/origin.git" "$BATS_TEST_TMPDIR/gone.git"
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"git pull"*"could not fetch from origin/"*"; continuing with the local revision"* ]]
  [[ "$output" != *"diverged"* ]]
}

# The variables of a restart can be left in a shell. They are no lock.
stray_restart() {
  run env SYS_UPDATE_REEXEC=1 SYS_UPDATE_RUN_ID=20260101T000000Z-4242 PATH="$STUBS:$PATH" \
    bash -c 'exec 9>"$2"; exec bash "$1" --apply --yes --no-cleanup --skip-verify' _ "$FAKE/ops/update-all.sh" "$BATS_TEST_TMPDIR/another-file"
}

@test "sys-update: another update holds the lock and the variables of a restart are set -> refused, with and without flock" {
  hold_flock
  stray_restart
  kill "$HOLDER"
  [ "$status" -eq 5 ] || { echo "$output"; return 1; }
  export SYS_UPDATE_FORCE_MKDIR_LOCK=1
  mkdir -p "$SYS_UPDATE_STATE_DIR/lock.d"
  printf '%s %s\n' "$$" "20260101T000000Z-$$" > "$SYS_UPDATE_STATE_DIR/lock.d/owner"
  stray_restart
  [ "$status" -eq 5 ] || { echo "$output"; return 1; }
  run grep -c 'nix flake update' "$STUB_LOG"
  [ "$output" = 0 ]
}

@test "sys-update --allow-dirty: the worktree has changes and the server has new commits -> it does not pull" {
  fake_upstream_with_new_updater
  echo edit >> "$FAKE/nix/flake.nix"
  run_update --allow-dirty
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  run grep -c '^updater-version=2' "$STUB_LOG"
  [ "$output" = 0 ]
  [ -z "$(git -C "$FAKE" log --format=%s | grep -x 'newer updater')" ]
  # The update itself did run and committed its lock.
  [ "$(commits)" -eq 2 ]
}
