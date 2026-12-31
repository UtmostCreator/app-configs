#!/usr/bin/env bats
# bats file_tags=component:update,risk:critical
#
# ops/update-all.sh --apply: browser release, verification report, macOS, warnings and the switch.
# The fixture and shared helpers are in tests/lib/update-all-fixture.bash.

bats_require_minimum_version 1.5.0
load ../lib/update-all-fixture.bash

@test "Brave updates are committed with the flake lock and the next run stays clean" {
  prepare_brave_lock
  run_update
  [ "$status" -eq 0 ]
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
  [ "$(git -C "$FAKE" diff --name-only HEAD~1 HEAD)" = "nix/flake.lock
nix/packages/brave/release.json" ]
  [ "$(git -C "$FAKE" show HEAD:nix/packages/brave/release.json | jq -r .version)" = 999.0.0 ]
  run_update
  [ "$status" -eq 0 ]
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
}

@test "rollback restores both the browser release and flake lock" {
  prepare_brave_lock
  run_update
  [ "$status" -eq 0 ]
  [ "$(jq -r .version "$FAKE/nix/packages/brave/release.json")" = 999.0.0 ]
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" rollback --yes
  [ "$status" -eq 0 ]
  cmp "$REPO_ROOT/nix/packages/brave/release.json" "$FAKE/nix/packages/brave/release.json"
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
}

@test "Brave metadata failure stops before configuration is applied" {
  prepare_brave_lock
  export FAIL_BRAVE_UPDATE=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"could not verify the latest official release"* ]]
  ! grep -q 'nix build\|chezmoi apply\|home-manager switch' "$STUB_LOG"
}

@test "--allow-dirty commits only the lock and leaves other changes alone" {
  printf 'scratch\n' > "$FAKE/untracked"
  printf 'edit\n' > "$FAKE/nix/flake.nix.note"
  git -C "$FAKE" add nix/flake.nix.note
  run_update --allow-dirty
  [ "$status" -eq 0 ]
  [[ "$output" == *"updated from a dirty worktree: "* ]]
  [ "$(git -C "$FAKE" diff --name-only HEAD~1 HEAD)" = "nix/flake.lock" ]
  [ "$(git -C "$FAKE" status --porcelain)" = "$(printf 'A  nix/flake.nix.note\n?? untracked')" ]
}

@test "a lock that already had local edits is never committed for you" {
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"mine"}}}}\n' > "$FAKE/nix/flake.lock"
  run_update --allow-dirty
  [ "$status" -eq 0 ]
  [ "$(commits)" -eq 1 ]
  [[ "$output" == *"not committed"* ]]
}

@test "a failing step stops the run and points at the rollback" {
  cat > "$STUBS/home-manager" <<'STUB'
#!/usr/bin/env bash
printf 'home-manager %s\n' "$*" >> "$STUB_LOG"
echo "error: attribute 'linux-desktop' missing" >&2
exit 1
STUB
  chmod +x "$STUBS/home-manager"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"Update failed"* ]]
  [[ "$output" == *"attribute 'linux-desktop' missing"* ]]
  [[ "$output" == *"Roll back with: sys-update rollback"* ]]
  [ "$(commits)" -eq 1 ]
  # later steps never ran
  ! grep -q 'mise upgrade' "$STUB_LOG"
}

@test "rollback restores the previous generation and the previous lock" {
  run_update
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  : > "$STUB_LOG"

  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" rollback --yes
  [ "$status" -eq 0 ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  grep -q '^activate' "$STUB_LOG"
  [[ "$output" == *"generation 1"* ]]
}

@test "verification says how long until the AI CLIs need a new login" {
  cat > "$STUBS/ai-auth-status" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == --summary ]] || exit 2
echo "Claude ${CLAUDE_DAYS}d left · Codex signed in"
(( CLAUDE_DAYS >= 7 ))
STUB
  printf '#!/usr/bin/env bash\nexit 0\n' > "$STUBS/systemctl"
  chmod +x "$STUBS/ai-auth-status" "$STUBS/systemctl"
  verify_run() { run env PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli CLAUDE_DAYS="$1" \
    bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup; }

  verify_run 23
  [ "$status" -eq 0 ]
  [[ "$output" == *"AI logins"*"Claude 23d left · Codex signed in"* ]]

  reset_repo
  verify_run 3
  [ "$status" -eq 0 ]
  [[ "$output" == *"AI logins"*"Claude 3d left"* ]]
  [[ "$output" == *"log in again before you travel"* ]]
}

@test "checks: systemd user manager offline is reported, never a false 'no failed units' (T-0045)" {
  cat > "$STUBS/systemctl" <<'STUB'
#!/usr/bin/env bash
case "$*" in
  "--user is-system-running") echo offline; exit 1 ;;
  *) echo "System has not been booted with systemd as init system (PID 1)." >&2; exit 1 ;;
esac
STUB
  chmod +x "$STUBS/systemctl"
  run env PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [ "$status" -eq 0 ]
  [[ "$output" == *"systemd user manager not running"* ]]
  [[ "$output" != *"no failed units"* ]]
  [[ "$output" != *"wsl.conf"* ]]
}

@test "checks: on WSL2 an offline user manager names the wsl.conf fix (T-0045)" {
  : >"$BATS_TEST_TMPDIR/NIXOS"; export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/NIXOS"
  cat > "$STUBS/systemctl" <<'STUB'
#!/usr/bin/env bash
[[ "$*" == "--user is-system-running" ]] && echo offline
exit 1
STUB
  chmod +x "$STUBS/systemctl"
  echo init >"$BATS_TEST_TMPDIR/comm"
  run env WSL_CHECK_PROC1_COMM="$BATS_TEST_TMPDIR/comm" PATH="$STUBS:$PATH" HOST_PROFILE=wsl bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [ "$status" -eq 0 ]
  [[ "$output" == *"systemd user manager not running"* ]]
  [[ "$output" == *"[boot] systemd=true in /etc/wsl.conf"*"stops every distro"* ]]
  # systemd is on already: that advice would change nothing (T-0093 B3).
  echo systemd >"$BATS_TEST_TMPDIR/comm"
  run env WSL_CHECK_PROC1_COMM="$BATS_TEST_TMPDIR/comm" PATH="$STUBS:$PATH" HOST_PROFILE=wsl bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [[ "$output" == *"see: systemctl status user@$UID"* && "$output" != *"wsl.conf"* ]]
}

@test "checks: systemd running with no failed units still says so (T-0045)" {
  cat > "$STUBS/systemctl" <<'STUB'
#!/usr/bin/env bash
case "$*" in
  "--user is-system-running") echo running ;;
esac
exit 0
STUB
  chmod +x "$STUBS/systemctl"
  run env PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [ "$status" -eq 0 ]
  [[ "$output" == *"user services"*"no failed units"* ]]
}

@test "checks: a degraded manager lists the failed units (T-0045)" {
  cat > "$STUBS/systemctl" <<'STUB'
#!/usr/bin/env bash
case "$*" in
  "--user is-system-running") echo degraded; exit 1 ;;
  "--user list-units --state=failed --no-legend --plain") echo "cbm-ui.service loaded failed failed CBM UI" ;;
esac
exit 0
STUB
  chmod +x "$STUBS/systemctl"
  run env PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [ "$status" -eq 0 ]
  [[ "$output" == *"failed: cbm-ui.service"* ]]
}

@test "a nix-profile entry that collides with Home Manager stops before the switch" {
  pkg="$BATS_TEST_TMPDIR/parallel-pkg"; mkdir -p "$pkg/bin"; touch "$pkg/bin/parallel"
  out="$BATS_TEST_TMPDIR/hm-out"; mkdir -p "$out/home-path/bin" "$out/home-files"; touch "$out/home-path/bin/parallel"
  cat > "$HOME/.nix-profile/manifest.json" <<JSON
{"elements":{"parallel":{"active":true,"originalUrl":"flake:nixpkgs","storePaths":["$pkg"]},
             "home-manager-path":{"active":true,"storePaths":["/nix/store/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb-home-manager-path"]}}}
JSON
  printf 'enable -n mapfile readarray\n' >"$BATS_TEST_TMPDIR/old-bash"
  export BASH_ENV="$BATS_TEST_TMPDIR/old-bash"
  STUB_HM_OUT="$out" run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"nix profile remove parallel"* ]]
  run grep -c '^home-manager switch' "$STUB_LOG"; [ "$output" = 0 ]
  run grep -c '^chezmoi apply' "$STUB_LOG"; [ "$output" = 0 ]
}

# bats test_tags=default-run
@test "home-manager switch is not allowed to move files of yours away" {
  default_run
  grep -q '^home-manager switch ' "$STUB_LOG"
  run grep '^home-manager switch .* -b ' "$STUB_LOG"
  [ "$status" -eq 1 ]
}

@test "a missing snapshot script stops the apply before anything runs" {
  rm "$FAKE/ops/snapshot-home.sh"
  run_update --allow-dirty
  [ "$status" -eq 1 ]
  [[ "$output" == *"snapshot script missing or not executable"* ]]
  ! grep -q '^nix flake update\|^chezmoi apply\|^home-manager switch' "$STUB_LOG"
}

@test "a non-executable snapshot script stops the apply" {
  chmod -x "$FAKE/ops/snapshot-home.sh"
  run_update --allow-dirty
  [ "$status" -eq 1 ]
  [[ "$output" == *"snapshot script missing or not executable"* ]]
  ! grep -q '^nix flake update\|^chezmoi apply\|^home-manager switch' "$STUB_LOG"
}

@test "the snapshot dir is taken from --print-dir, not parsed from logs" {
  export DOTFILES_SNAPSHOT_ROOT="$BATS_TEST_TMPDIR/my snaps"
  run_update
  [ "$status" -eq 0 ]
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  dir="$(sed -n 's/^snapshot_dir=//p' "$meta")"
  [[ "$dir" == "$DOTFILES_SNAPSHOT_ROOT"/* ]]
  [ -f "$dir/MANIFEST.txt" ]
}

@test "a failed snapshot stops before any update and shows the cause" {
  export CHEZMOI_MANAGED_FAIL=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"snapshot failed"* ]]
  [[ "$output" == *"managed exploded"* ]]
  run -1 grep -q '^nix flake update' "$STUB_LOG"
  run -1 grep -q '^home-manager switch' "$STUB_LOG"
}

# broken <tool> <word>: the stub of this tool fails when an argument is <word>.
broken() {
  mv "$STUBS/$1" "$STUBS/$1.works"
  printf '#!/usr/bin/env bash\nfor a in "$@"; do [[ "$a" != %q ]] || exit 1; done\nexec "$0.works" "$@"\n' "$2" > "$STUBS/$1"
  chmod +x "$STUBS/$1"
}

@test "checks: a failing mise or chezmoi check is 'not checked', never a pass or a certain difference" {
  broken mise --missing
  broken chezmoi verify
  run env PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [ "$status" -eq 0 ]
  [[ "$output" == *"WARN"*"mise"*"not checked: mise ls failed"* ]]
  [[ "$output" != *"no missing tools"* ]]
  [[ "$output" == *"dotfiles differ, or could not be checked; look first: chezmoi "*"diff"* ]]
}

@test "a failing chezmoi apply shows how to look, and does not suggest --force" {
  broken chezmoi apply
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"not all dotfiles were applied; see what differs: chezmoi "*"diff"* ]]
  [[ "$output" != *"--force"* ]]
}

@test "sys-update: mise upgraded a tool -> the version change is in the report" {
  cat > "$STUBS/mise" <<'STUB'
#!/usr/bin/env bash
printf '%s %s\n' "$*" "$PWD" >> "$BATS_TEST_TMPDIR/mise-calls"
case "$1" in
  ls) v=1.0; [[ ! -e "$BATS_TEST_TMPDIR/upgraded" ]] || v=2.0
      printf '{"node":[{"version":"%s","active":true}]}' "$v" ;;
  up | upgrade) : > "$BATS_TEST_TMPDIR/upgraded" ;;
esac
STUB
  cd "$FAKE"
  run env PATH="$STUBS:$PATH" HOST_PROFILE=linux-cli bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [ "$status" -eq 0 ]
  printf '%s %s\n' 'ls --json' "$HOME" upgrade "$HOME" 'ls --missing' "$HOME" 'ls --json' "$HOME" > "$BATS_TEST_TMPDIR/expected"
  diff -u "$BATS_TEST_TMPDIR/expected" "$BATS_TEST_TMPDIR/mise-calls"
  [[ "$output" == *"mise tools"*"node"*"1.0"*"2.0"* ]] || { echo "$output"; return 1; }
}
