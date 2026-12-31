#!/usr/bin/env bats
# bats file_tags=component:update,risk:critical
#
# ops/update-all.sh --apply: selection, applied state, dry run, and the question before anything changes.
# The fixture and shared helpers are in tests/lib/update-all-fixture.bash.

bats_require_minimum_version 1.5.0
load ../lib/update-all-fixture.bash

# -- local install selection (T-0042) ------------------------------------------

mk_selection() {
  SEL="$BATS_TEST_TMPDIR/sel"; mkdir -p "$SEL"
  printf 'profile = "work"\n' > "$SEL/selection.toml"
  export APP_CONFIGS_SELECTION_DIR="$SEL"
}

@test "selection: with a local file both host builds and the switch carry the override, the flake check does not" {
  mk_selection
  run_update
  [ "$status" -eq 0 ]
  local t="homeConfigurations.linux-desktop.activationPackage"
  stage="$(sed -n 's|^nix flake update --flake \(.*\)/nix$|\1|p' "$STUB_LOG")"
  [ -n "$stage" ]; [ "$stage" != "$FAKE" ]
  grep -qxF "nix build --no-link $stage/nix#$t --override-input selection path:$SEL" "$STUB_LOG"
  grep -qxF "nix build --no-link --print-out-paths $stage/nix#$t --override-input selection path:$SEL" "$STUB_LOG"
  grep -qx "home-manager switch --flake $FAKE/nix#linux-desktop --override-input selection path:$SEL" "$STUB_LOG"
  # the check stays on the committed default, like CI
  grep -q '^nix flake check' "$STUB_LOG"
  run grep -E '^nix flake .*override-input' "$STUB_LOG"
  [ "$status" -eq 1 ]
}

# bats test_tags=default-run
@test "selection: without a local file every host command line is unchanged" {
  default_run
  [ "$status" -eq 0 ]
  local t="homeConfigurations.linux-desktop.activationPackage"
  stage="$(sed -n 's|^nix flake update --flake \(.*\)/nix$|\1|p' "$STUB_LOG")"
  [ -n "$stage" ]; [ "$stage" != "$FAKE" ]
  grep -qxF "nix build --no-link $stage/nix#$t" "$STUB_LOG"
  grep -qxF "nix build --no-link --print-out-paths $stage/nix#$t" "$STUB_LOG"
  grep -qx "home-manager switch --flake $FAKE/nix#linux-desktop" "$STUB_LOG"
  run grep -c 'override-input' "$STUB_LOG"
  [ "$output" = 0 ]
}

@test "selection: a selection that fails the host build stops before dotfiles or activation" {
  mk_selection
  FAIL_HOST_BUILD=override run_update
  [ "$status" -eq 1 ]
  grep -q -- '--override-input selection' "$STUB_LOG"
  run grep -E '^(chezmoi apply|home-manager switch)' "$STUB_LOG"
  [ "$status" -eq 1 ]
}

@test "selection: no prompt runs in an update (nothing is read from stdin, selection present)" {
  mk_selection
  # A question would take the line that is waiting on stdin.
  run env PATH="$STUBS:$PATH" bash -c 'echo untouched | { bash "$@"; rc=$?; echo "left=$(cat)"; exit "$rc"; }' _ \
    "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup --skip-verify
  [ "$status" -eq 0 ]
  [[ "$output" == *"left=untouched"* ]]
  [[ "$output" != *"[y/N]"* ]]
  grep -q '^home-manager switch .*--override-input selection' "$STUB_LOG"
  run grep -nE 'selection_(preview|write|prompt)|read -p' "$REPO_ROOT/ops/update-all.sh" "$REPO_ROOT/ops/lib/hm-switch.sh" "$REPO_ROOT/ops/ci.sh"
  [ "$status" -eq 1 ]
}

# ── T-0043: the applied-state record ────────────────────────────────────────

@test "T-0043: a successful apply writes the applied-state record after the commit, with the run id and the new generation" {
  export APP_CONFIGS_STATE_DIR="$BATS_TEST_TMPDIR/app-state"
  run_update
  [ "$status" -eq 0 ]
  [ "$(commits)" -eq 2 ]
  rec="$APP_CONFIGS_STATE_DIR/installed.meta"
  [ -f "$rec" ]
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  grep -qx 'written_by=sys-update' "$rec"
  grep -qx "run_id=$(sed -n 's/^run_id=//p' "$meta")" "$rec"
  grep -qx 'host=linux-desktop' "$rec"
  grep -qx 'generation_kind=home-manager' "$rec"
  grep -qx "generation=$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")" "$rec"
  grep -qx "repo_rev=$(git -C "$FAKE" rev-parse HEAD)" "$rec"
  grep -qx 'selection_file=absent' "$rec"
  run bash -c 'source "$1/ops/lib/selection.sh"; source "$1/ops/lib/install-record.sh"; install_record_read "$2"' _ "$REPO_ROOT" "$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")"
  [ "$output" = ok ]
  [ "$(ls -A "$APP_CONFIGS_STATE_DIR")" = $'dotfiles.list\ninstalled.meta' ]
}

@test "T-0043: a failed apply writes no record and leaves an existing one alone" {
  export APP_CONFIGS_STATE_DIR="$BATS_TEST_TMPDIR/app-state"
  export STUB_HM_NO_RELINK=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not point at the built closure"* ]]
  [ ! -e "$APP_CONFIGS_STATE_DIR/installed.meta" ]
  mkdir -p "$APP_CONFIGS_STATE_DIR"
  printf 'keep me\n' >"$APP_CONFIGS_STATE_DIR/installed.meta"
  reset_repo
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"does not point at the built closure"* ]]
  [ "$(cat "$APP_CONFIGS_STATE_DIR/installed.meta")" = 'keep me' ]
}

@test "T-0043: report mode writes no record" {
  export APP_CONFIGS_STATE_DIR="$BATS_TEST_TMPDIR/app-state"
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Report only"* ]]
  [ ! -e "$APP_CONFIGS_STATE_DIR" ]
}

@test "T-0043: a record that cannot be written warns and does not fail the update" {
  export APP_CONFIGS_STATE_DIR="$BATS_TEST_TMPDIR/app-state-is-a-file"
  : >"$APP_CONFIGS_STATE_DIR"
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"applied-state record"* ]]
}

@test "T-0043: a failing verify gate writes no record" {
  export APP_CONFIGS_STATE_DIR="$BATS_TEST_TMPDIR/app-state"
  export FAIL_BRAVE=1
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [ "$status" -eq 1 ]
  [[ "$output" == *"verification failed"* ]]
  [ ! -e "$APP_CONFIGS_STATE_DIR/installed.meta" ]
}

# -- wsl: one host profile, its output is wsl-nixos --

@test "T5: on NixOS-WSL the host build and the switch both use wsl-nixos" {
  : > "$BATS_TEST_TMPDIR/NIXOS"
  export HOST_PROFILE=wsl DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/NIXOS"
  run_update
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  grep -q 'nix build --no-link .*#homeConfigurations.wsl-nixos.activationPackage' "$STUB_LOG"
  grep -q '^home-manager switch .*--flake .*#wsl-nixos' "$STUB_LOG"
}

@test "T5: on a WSL2 distro that is not NixOS the apply stops, before anything is built" {
  printf 'Linux version 6.6.87.2-microsoft-standard-WSL2 (r@h) #1 SMP\n' >"$BATS_TEST_TMPDIR/wsl-version"
  export HOST_PROFILE=wsl DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/wsl-version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/none"
  run_update
  [ "$status" -eq 4 ] || { echo "$output"; return 1; }
  [[ "$output" == *"WSL2 runs NixOS-WSL only"* ]]
  if grep -q 'nix flake update\|nix build\|home-manager switch\|chezmoi apply' "$STUB_LOG"; then cat "$STUB_LOG" >&2; return 1; fi
}

@test "F14: a failing Home Manager target resolver stops the apply before anything is mutated, for every profile" {
  local p
  for p in wsl linux-cli linux-desktop; do
    : > "$STUB_LOG"
    export HOST_PROFILE="$p"
    # A detect-host that answers the profile but cannot map it.
    printf '#!/bin/sh\ncase "$1" in --hm-attr) exit 1 ;; --wsl-version) echo 2 ;; *) echo %s ;; esac\n' "$p" > "$FAKE/ops/detect-host.sh"
    run_update
    [ "$status" -eq 4 ] || { echo "$p: status $status: $output"; return 1; }
    [[ "$output" == *"cannot choose the Home Manager output for host $p"* ]]
    if grep -q 'nix flake update\|nix build\|home-manager switch\|chezmoi apply' "$STUB_LOG"; then cat "$STUB_LOG" >&2; return 1; fi
  done
}

@test "a malformed profile stops sys-update before activation" {
  printf '{' >"$HOME/.nix-profile/manifest.json"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"cannot check nix-profile conflicts"* ]]
  if grep -Eq '^(home-manager switch|chezmoi apply)' "$STUB_LOG"; then return 1; fi
}

# --dry-run wins over --apply in any order: the fish function and the
# ~/.local/bin wrapper put --apply before what the user types.
assert_dry_run_acted_on_nothing() {
  if grep -qE 'nix flake update|nix build|home-manager switch|chezmoi apply|darwin-rebuild switch|lefthook|mise upgrade|nix profile upgrade|^activate' "$STUB_LOG"; then
    cat "$STUB_LOG" >&2; return 1
  fi
  [ ! -s "$BREW_LOG" ]
  [ ! -s "$SUDO_LOG" ]
  [ "$(git -C "$FAKE" rev-parse HEAD)" = "$1" ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
}

@test "--dry-run wins over --apply in either order: no pull, lock change, activation or cleanup" {
  local head upstream="$BATS_TEST_TMPDIR/upstream.git"
  # The clean-up only leaves a mark here, committed so that the tree stays clean.
  printf '#!/usr/bin/env bash\n: >"$BATS_TEST_TMPDIR/cleanup-ran"\n' > "$FAKE/ops/cleanup.sh"
  git -C "$FAKE" -c user.email=t@t -c user.name=t commit -q -am cleanup-marker
  git clone -q --bare "$FAKE" "$upstream"
  git -C "$FAKE" remote add origin "$upstream"
  git -C "$FAKE" fetch -q origin
  git -C "$FAKE" branch -q --set-upstream-to="origin/$(git -C "$FAKE" branch --show-current)"
  git clone -q "$upstream" "$BATS_TEST_TMPDIR/other"
  git -C "$BATS_TEST_TMPDIR/other" commit -q --allow-empty -m newer
  git -C "$BATS_TEST_TMPDIR/other" push -q
  head="$(git -C "$FAKE" rev-parse HEAD)"
  touch "$BREW_LOG" "$SUDO_LOG"
  for args in '--apply --dry-run' '--dry-run --apply' '--apply --yes --gc --dry-run'; do
    run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" $args
    [ "$status" -eq 0 ]
    [[ "$output" == *"Dry run: nothing was changed."* ]]
    [[ "$output" != *"Proceed"* && "$output" != *"[y/N]"* ]]
    assert_dry_run_acted_on_nothing "$head"
    [ ! -e "$BATS_TEST_TMPDIR/cleanup-ran" ]
    [ ! -e "$SYS_UPDATE_STATE_DIR" ]
  done
}

@test "--dry-run --replace does not say that a file was replaced" {
  export CHEZMOI_STATUS='MM .gitconfig'
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply '--replace=~/.gitconfig' --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"will be replaced, as you asked: .gitconfig"* ]]
  [[ "$output" == *"Dry run: nothing was changed."* ]]
  [[ "$output" != *"replaced your"* ]]
}

@test "--dry-run previews on macOS without sudo, brew or a darwin switch" {
  export HOST_PROFILE=macos
  cp "$STUBS/home-manager" "$STUBS/darwin-rebuild"
  touch "$BREW_LOG" "$SUDO_LOG"
  local head; head="$(git -C "$FAKE" rev-parse HEAD)"
  local shell=bash
  if [[ $OSTYPE == darwin* ]]; then shell=/bin/bash; fi
  run env PATH="$STUBS:$PATH" "$shell" "$FAKE/ops/update-all.sh" --apply --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"Dry run: nothing was changed."* ]]
  assert_dry_run_acted_on_nothing "$head"
}

@test "rollback --dry-run shows what would be restored and never rolls back" {
  run_update
  [ "$status" -eq 0 ]
  local head lock meta profile
  head="$(git -C "$FAKE" rev-parse HEAD)"
  lock="$(cat "$FAKE/nix/flake.lock")"
  meta="$(cat "$(cat "$SYS_UPDATE_STATE_DIR/last-run")")"
  profile="$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")"
  : > "$STUB_LOG"
  for args in 'rollback --dry-run' '--dry-run rollback' '--apply rollback --dry-run --yes'; do
    run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" $args
    [ "$status" -eq 0 ]
    [[ "$output" == *"Will restore"*"generation 1"*"Dry run: nothing was changed."* ]]
    [[ "$output" != *"Rolling back"* && "$output" != *"[y/N]"* ]]
    [ ! -s "$STUB_LOG" ]
    [ "$(git -C "$FAKE" rev-parse HEAD)" = "$head" ]
    [ "$(cat "$FAKE/nix/flake.lock")" = "$lock" ]
    [ "$(cat "$(cat "$SYS_UPDATE_STATE_DIR/last-run")")" = "$meta" ]
    [ "$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")" = "$profile" ]
    [ ! -d "$SYS_UPDATE_STATE_DIR/lock.d" ]
  done
}

# The package list comes before activation. nix-store -q answers from a "refs"
# file in the queried directory, and fails without one, as nix-store does.
store_refs() {
  mkdir -p "$1"
  printf '/nix/store/%032d-%s\n' 0 "${2:-}" > "$1/refs"
  local p; for p in "${@:3}"; do printf '/nix/store/%032d-%s\n' 0 "$p" >> "$1/refs"; done
}
stub_nix_store_queries() {
  mv "$STUBS/nix-store" "$STUBS/nix-store.real"
  cat > "$STUBS/nix-store" <<'STUB'
#!/usr/bin/env bash
if [[ "$1" == -q ]]; then cat "$3/refs"; exit; fi
exec "$(dirname "$0")/nix-store.real" "$@"
STUB
  chmod +x "$STUBS/nix-store"
}

@test "the planned package changes are listed before activation, removals by name" {
  stub_nix_store_queries
  store_refs "$GEN_DIR/home-path" git-1.0 ripgrep-13.0 navi-2.0
  store_refs "$STUB_HM_OUT/home-path" git-1.1 ripgrep-13.0 fd-9.0
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"Will change: 1 upgraded, 1 added, 1 removed"* ]]
  [[ "$output" == *"will remove"*"navi"* ]]
  local log; log="$(ls "$SYS_UPDATE_STATE_DIR"/runs/*.log)"
  [ "$(grep -n -m1 'Will change:' "$log" | cut -d: -f1)" -lt "$(grep -n -m1 '^\$ chezmoi' "$log" | cut -d: -f1)" ]
}

@test "a package list that fails prints WARN and the update goes on" {
  stub_nix_store_queries
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"WARN  package changes"*"could not list"* ]]
  [[ "$output" != *"Will change:"* ]]
  grep -q '^home-manager switch' "$STUB_LOG"
}

@test "macOS lists system and user packages of the new system before the switch" {
  export HOST_PROFILE=macos
  stub_nix_store_queries
  local old="$BATS_TEST_TMPDIR/darwin-old"
  store_refs "$old/sw" git-1.0 vim-9.0
  store_refs "$old/etc/profiles/per-user/me" jq-1.6 navi-2.0
  store_refs "$STUB_HM_OUT/sw" git-1.0
  store_refs "$STUB_HM_OUT/etc/profiles/per-user/me" jq-1.7
  export SYS_UPDATE_DARWIN_SYSTEM_LINK="$BATS_TEST_TMPDIR/current-system"
  ln -s "$old" "$SYS_UPDATE_DARWIN_SYSTEM_LINK"
  cat > "$STUBS/darwin-rebuild" <<'STUB'
#!/usr/bin/env bash
printf 'darwin-rebuild %s\n' "$*" >> "$STUB_LOG"
rm "$SYS_UPDATE_DARWIN_SYSTEM_LINK"; ln -s "$STUB_HM_OUT" "$SYS_UPDATE_DARWIN_SYSTEM_LINK"
STUB
  chmod +x "$STUBS/darwin-rebuild"
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"Will change: 1 upgraded, 0 added, 2 removed"* ]]
  [[ "$output" == *"will remove"*"navi, vim"* ]]
  local log; log="$(ls "$SYS_UPDATE_STATE_DIR"/runs/*.log)"
  [ "$(grep -n -m1 'Will change:' "$log" | cut -d: -f1)" -lt "$(grep -n -m1 '^\$ .*sudo darwin-rebuild' "$log" | cut -d: -f1)" ]
}

# ── the question comes after the build, when the changes are known ──────────

ask_update() { # ask_update <answer> [flags]
  local answer="$1"; shift
  export ANSWER="$answer"
  run env PATH="$STUBS:$PATH" bash -c 'printf "%s\n" "$ANSWER" | bash "$@"' _ \
    "$FAKE/ops/update-all.sh" --apply --no-cleanup --skip-verify "$@"
}
planned_changes() {
  stub_nix_store_queries
  mkdir -p "$GEN_DIR/home-path/bin" "$STUB_HM_OUT/home-path/bin"
  store_refs "$GEN_DIR/home-path" git-1.0 fzf-2.0 navi-2.0 docker-buildx-1.0
  store_refs "$STUB_HM_OUT/home-path" git-1.1 fzf-1.9 fd-9.0
  touch "$GEN_DIR/home-path/bin/"{git,fzf,navi,docker-buildx} "$STUB_HM_OUT/home-path/bin/"{git,fzf,fd,docker-buildx}
  touch "$GEN_DIR/home-path/bin/.navi-wrapped"
}
nothing_applied() { ! grep -qE '^(chezmoi apply|home-manager switch|activate|mise upgrade|nix profile upgrade|nix-collect-garbage)' "$STUB_LOG"; }

@test "the question follows the plan, is asked once, and names the number of removals" {
  planned_changes
  ask_update y
  [ "$status" -eq 0 ]
  [ "$(grep -o '\[y/N\]' <<< "$output" | wc -l)" -eq 1 ]
  [[ "$output" == *"will remove"*"docker-buildx, navi"*"Install this version on linux-desktop? 2 package entries will be removed. [y/N]"* ]]
  grep -q '^home-manager switch' "$STUB_LOG"
}

@test "the question names no deletion when --gc is given but the clean-up is off" {
  planned_changes
  ask_update n --gc
  [ "$status" -eq 1 ]
  [[ "$output" == *"[y/N]"* && "$output" != *"deleted for good"* ]]
}

@test "the question says that --gc deletes old versions" {
  planned_changes
  run env PATH="$STUBS:$PATH" bash -c 'echo n | bash "$1" --apply --skip-verify --gc' _ "$FAKE/ops/update-all.sh"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Install this version on linux-desktop?"*"old Home Manager versions that are not protected and unused store files are deleted for good (--gc). [y/N]"* ]]
  nothing_applied
}

@test "a no leaves lock, profile, worktree and the last rollback pointer as they were" {
  mkdir -p "$SYS_UPDATE_STATE_DIR/runs"
  pointer="$SYS_UPDATE_STATE_DIR/runs/20260101T000000Z-1.meta"
  printf 'status=done\nexit_code=0\n' > "$pointer"
  printf '%s\n' "$pointer" > "$SYS_UPDATE_STATE_DIR/last-run"
  before="$(git hash-object "$FAKE/nix/flake.lock")"
  profile="$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")"
  ask_update n
  [ "$status" -eq 1 ]
  [[ "$output" == *"Cancelled: nothing was installed"* ]]
  [[ "$output" != *"Update failed"* && "$output" != *"FAIL"* ]]
  [ "$(git hash-object "$FAKE/nix/flake.lock")" = "$before" ]
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
  [ "$(readlink -f "$HOME/.local/state/nix/profiles/home-manager")" = "$profile" ]
  [ "$(cat "$SYS_UPDATE_STATE_DIR/last-run")" = "$pointer" ]
  [ "$(ls "$SYS_UPDATE_STATE_DIR"/runs/*.meta | wc -l)" -eq 1 ]
  nothing_applied
}

@test "a first run that is cancelled leaves no run record behind" {
  ask_update n
  [ "$status" -eq 1 ]
  [[ "$output" == *"Cancelled: nothing was installed"* ]]
  [ ! -e "$SYS_UPDATE_STATE_DIR/last-run" ]
  ! ls "$SYS_UPDATE_STATE_DIR"/runs/*.meta 2>/dev/null
}

@test "no answer at all counts as a no" {
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply --no-cleanup --skip-verify </dev/null
  [ "$status" -eq 1 ]
  [[ "$output" == *"Cancelled: nothing was installed"* ]]
  nothing_applied
}

# no_private_copy: the copy in which this run updated the pins is gone.
no_private_copy() {
  local stage; stage="$(sed -n 's|^nix flake update --flake \(.*\)/nix$|\1|p' "$STUB_LOG")"
  [ -n "$stage" ] && [ "$stage" != "$FAKE" ] && [ ! -e "$stage" ]
}

# bats test_tags=default-run
@test "the private copy is removed after success" {
  default_run; [ "$status" -eq 0 ]; no_private_copy
}

@test "the private copy is removed after a no" {
  ask_update n; [ "$status" -eq 1 ]; no_private_copy
}

@test "the private copy is removed after a failure" {
  FAIL_HOST_BUILD=1 run_update; [ "$status" -eq 1 ]; no_private_copy
}

@test "sys-update: stopped while the question waits -> nothing installed, the last run stays the one to roll back" {
  local pointer="$SYS_UPDATE_STATE_DIR/runs/20260101T000000Z-1.meta" out="$BATS_TEST_TMPDIR/question" rc=0
  mkdir -p "$SYS_UPDATE_STATE_DIR/runs"
  printf 'status=done\n' > "$pointer"; printf '%s\n' "$pointer" > "$SYS_UPDATE_STATE_DIR/last-run"
  mkfifo "$BATS_TEST_TMPDIR/answer"
  exec 7<>"$BATS_TEST_TMPDIR/answer"
  env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply --no-cleanup --skip-verify <&7 >"$out" 2>&1 3>&- 7>&- &
  HOLDER=$!
  for _ in $(seq 200); do ! grep -qF '[y/N]' "$out" || break; sleep 0.05; done
  grep -qF '[y/N]' "$out"
  kill -TERM "$HOLDER"
  for _ in $(seq 200); do kill -0 "$HOLDER" 2>/dev/null || break; sleep 0.05; done
  exec 7>&-
  wait "$HOLDER" || rc=$?
  HOLDER=""
  [ "$rc" -eq 143 ]
  grep -qF 'Cancelled: nothing was installed' "$out"
  [ "$(cat "$SYS_UPDATE_STATE_DIR/last-run")" = "$pointer" ]
  [ "$(ls "$SYS_UPDATE_STATE_DIR"/runs/*.meta)" = "$pointer" ]
  [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]
  no_private_copy
  nothing_applied
}

@test "after a pull that restarts the updater, the question is still asked" {
  fake_upstream_with_new_updater
  ask_update n
  [ "$status" -eq 1 ]
  grep -q '^updater-version=2 reexec=1$' "$STUB_LOG"
  [[ "$output" == *"[y/N]"*"Cancelled: nothing was installed"* ]]
  [[ "$output" == *"git pull"*"stay"* ]]
  nothing_applied
}

@test "a lock changed by someone else before the yes is kept and stops the update, --yes too" {
  export STUB_TOUCH_LOCK_EARLY=1
  run_update
  [ "$status" -eq 1 ]
  grep -q '"rev":"foreign"' "$FAKE/nix/flake.lock"
  [[ "$output" == *"changed while the update was prepared"* ]]
  nothing_applied
  # The same when a person answers the question with yes.
  reset_repo
  ask_update y
  [ "$status" -eq 1 ]
  grep -q '"rev":"foreign"' "$FAKE/nix/flake.lock"
  [[ "$output" == *"[y/N]"*"changed while the update was prepared"* ]]
  nothing_applied
}

@test "a repository edit during the build stops the update when it changes the result" {
  export STUB_TOUCH_REPO=1 STUB_REPO_OUT="$BATS_TEST_TMPDIR/other-result"
  mkdir -p "$STUB_REPO_OUT/home-path/bin"
  mv "$STUBS/nix" "$STUBS/nix.real"
  cat > "$STUBS/nix" <<STUB
#!/usr/bin/env bash
if [[ "\$*" == *--print-out-paths*"$FAKE/nix#"* ]]; then echo "\$STUB_REPO_OUT"; exit 0; fi
exec "$STUBS/nix.real" "\$@"
STUB
  chmod +x "$STUBS/nix"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"no longer matches"* ]]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  grep -q 'edited meanwhile' "$FAKE/nix/flake.nix"
  nothing_applied
}

# selection_changes_after_build <sh command>: Nix builds what selection.toml
# says at that moment, and the command runs right after the build that was shown.
selection_changes_after_build() {
  mv "$STUBS/nix" "$STUBS/nix.real"
  mkdir -p "$BATS_TEST_TMPDIR/other-result/home-path/bin"
  cat > "$STUBS/nix" <<STUB
#!/usr/bin/env bash
out="\$("$STUBS/nix.real" "\$@")" || exit
[[ "\$*" == *--print-out-paths* ]] || { printf '%s\n' "\$out"; exit 0; }
now=none
[[ "\$*" == *--override-input* ]] && now="\$(<"\$APP_CONFIGS_SELECTION_DIR/selection.toml")"
if [[ ! -e "$BATS_TEST_TMPDIR/shown" ]]; then printf '%s' "\$now" >"$BATS_TEST_TMPDIR/shown"; $1; fi
[[ "\$now" == "\$(<"$BATS_TEST_TMPDIR/shown")" ]] || out="$BATS_TEST_TMPDIR/other-result"
printf '%s\n' "\$out"
STUB
  chmod +x "$STUBS/nix"
  run_update
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
  [[ "$output" == *"no longer matches the plan"* ]] || return 1
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock" || return 1
  nothing_applied
}

@test "a selection edited after the build stops the update before anything is applied" {
  mk_selection
  selection_changes_after_build "echo 'profile = \"personal\"' >'$SEL/selection.toml'"
}

@test "a selection created after the build stops the update before anything is applied" {
  export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/new-selection"
  selection_changes_after_build "mkdir '$APP_CONFIGS_SELECTION_DIR'; echo 'profile = \"work\"' >'$APP_CONFIGS_SELECTION_DIR/selection.toml'"
}

@test "a repository edit that does not change the result is kept and the update goes on" {
  export STUB_TOUCH_REPO=1
  run_update
  [ "$status" -eq 0 ]
  grep -q 'edited meanwhile' "$FAKE/nix/flake.nix"
  grep -q '^home-manager switch' "$STUB_LOG"
}

@test "an unknown package list is said in the question" {
  stub_nix_store_queries
  ask_update n
  [[ "$output" == *"could not list"*"The package changes are unknown. [y/N]"* ]]
}

@test "the plan separates downgrades and the commands that really go away" {
  planned_changes
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"Will change: 1 upgraded, 1 downgraded, 1 added, 2 removed"* ]]
  [[ "$output" == *"will downgrade"*"fzf 2.0 → 1.9"* ]]
  # another package still brings docker-buildx: only navi leaves PATH
  line="$(grep 'no longer on PATH' <<< "$output")"
  [[ "$line" == *"navi"* && "$line" != *"docker-buildx"* && "$line" != *"-wrapped"* ]]
}

@test "a dirty preview does not claim that something was updated" {
  echo x > "$FAKE/notes.txt"
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --allow-dirty
  [ "$status" -eq 0 ]
  [[ "$output" != *"updated from a dirty"* ]]
  [[ "$output" == *"would build with uncommitted changes"* ]]
  [[ "$output" == *"--selection-diff"* ]]
}

@test "a dotfile edited during the build stops the update, although the list of files is the same" {
  mv "$STUBS/chezmoi" "$STUBS/chezmoi.real"
  cat > "$STUBS/chezmoi" <<STUB
#!/usr/bin/env bash
[[ " \$* " == *" diff "* ]] && { date +%N; exit 0; }
exec "$STUBS/chezmoi.real" "\$@"
STUB
  chmod +x "$STUBS/chezmoi"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"managed files"*"changed while the update was prepared"* ]]
  nothing_applied
}

# The build takes minutes. chezmoi --no-tty stops at such a file, with the
# dotfiles before it already written.
@test "sys-update: a managed file edited by hand during the build -> stops before any dotfile is written, and names the file" {
  mv "$STUBS/nix" "$STUBS/nix.real"
  cat > "$STUBS/nix" <<'STUB'
#!/usr/bin/env bash
[[ "$1" != build ]] || touch "$BATS_TEST_TMPDIR/edited"
exec "$0.real" "$@"
STUB
  mv "$STUBS/chezmoi" "$STUBS/chezmoi.real"
  cat > "$STUBS/chezmoi" <<'STUB'
#!/usr/bin/env bash
if [[ -e "$BATS_TEST_TMPDIR/edited" ]]; then
  export CHEZMOI_STATUS='MM dot_edited'
  if [[ " $* " == *" apply "* && " $* " != *" --force "* ]]; then
    echo "chezmoi: dot_edited has changed since chezmoi last wrote it" >&2
    "$0.real" "$@"
    exit 1
  fi
fi
exec "$0.real" "$@"
STUB
  chmod +x "$STUBS/nix" "$STUBS/chezmoi"
  run_update
  [ "$status" -eq 1 ]
  [ -e "$BATS_TEST_TMPDIR/edited" ]
  nothing_applied
  [[ "$output" == *"managed files"*"never written by chezmoi: dot_edited"* ]]
}

@test "the run log names the dotfiles that change, never their contents" {
  mv "$STUBS/chezmoi" "$STUBS/chezmoi.real"
  cat > "$STUBS/chezmoi" <<STUB
#!/usr/bin/env bash
[[ " \$* " == *" diff "* ]] && { echo "+token = synthetic-secret"; exit 0; }
exec "$STUBS/chezmoi.real" "\$@"
STUB
  chmod +x "$STUBS/chezmoi"
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" != *synthetic-secret* ]]
  log="$(ls "$SYS_UPDATE_STATE_DIR"/runs/*.log)"
  grep -q 'dot_thing' "$log"
  run -1 grep -rq 'synthetic-secret' "$SYS_UPDATE_STATE_DIR" "$BATS_TEST_TMPDIR/calls.log"
}

@test "a chezmoi status that fails later stops the update before anything is applied" {
  mv "$STUBS/chezmoi" "$STUBS/chezmoi.real"
  cat > "$STUBS/chezmoi" <<STUB
#!/usr/bin/env bash
if [[ " \$* " == *" status "* ]]; then
  n="\$(cat "$BATS_TEST_TMPDIR/n" 2>/dev/null || echo 0)"; echo \$((n + 1)) > "$BATS_TEST_TMPDIR/n"
  ((n == 0)) || exit 1
fi
exec "$STUBS/chezmoi.real" "\$@"
STUB
  chmod +x "$STUBS/chezmoi"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"chezmoi status failed, so files of yours could be in the way"* ]]
  run grep '^chezmoi .*apply\|^home-manager switch' "$STUB_LOG"
  [ "$status" -eq 1 ] || { echo "$output"; return 1; }
}

@test "S50b: a failed switch keeps a lock edited during the run, also when it had local edits before" {
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"mine"}}}}\n' > "$FAKE/nix/flake.lock"
  failing_home_manager
  export STUB_TOUCH_LOCK=1
  run_update --allow-dirty
  [ "$status" -eq 1 ]
  grep -q '"rev":"foreign"' "$FAKE/nix/flake.lock"
  [[ "$output" == *"left in place"* ]]
}

@test "logs of cancelled runs are removed once there are more than the limit" {
  mkdir -p "$SYS_UPDATE_STATE_DIR/runs"
  touch "$SYS_UPDATE_STATE_DIR/runs/"{20200101T000000Z-1,20200102T000000Z-1}.log
  SYS_UPDATE_KEEP_RUNS=2 run_update
  [ "$status" -eq 0 ]
  [ ! -e "$SYS_UPDATE_STATE_DIR/runs/20200101T000000Z-1.log" ]
  [ -e "$SYS_UPDATE_STATE_DIR/runs/20200102T000000Z-1.log" ]
}

@test "an inherited GIT_DIR (a hook, rebase --exec) does not send the update to another repository" {
  local other="$BATS_TEST_TMPDIR/other"
  git init -q "$other"; echo a >"$other/f"; git -C "$other" add f; git -C "$other" commit -q -m one
  echo b >"$other/f"
  GIT_DIR="$other/.git" GIT_INDEX_FILE="$other/.git/index" run_update
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(commits)" -eq 2 ]
  [ "$(git -C "$other" status --porcelain)" = " M f" ]
  [ "$(git -C "$other" rev-list --count HEAD)" = 1 ]
}
