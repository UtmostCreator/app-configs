#!/usr/bin/env bats
# bats file_tags=component:update,risk:critical
#
# Check recovery of pins written by the updater, preservation of local edits
# and refusal of unknown hosts. Kept files may leave a dirty checkout.
#
# Same harness as update-all-apply.bats: stub tools, a scratch repo copy, a
# scratch HOME.

# The repository copy is made and committed once; every test gets its own copy.
setup_file() {
  local root tpl="$BATS_FILE_TMPDIR/repo" HOME="$BATS_FILE_TMPDIR/home"
  root="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  mkdir -p "$HOME" "$tpl/nix/packages/brave"
  cp -a "$root/ops" "$tpl/ops"
  # Hook install has its own tests (githooks.bats); here it must not put a
  # guard on the fixture's own commits.
  printf '#!/usr/bin/env bash\nexit 0\n' > "$tpl/ops/install-git-hooks.sh"
  printf '#!/usr/bin/env bash\nexec nix flake check "$@"\n' >"$tpl/ops/flake-check.sh" # has its own tests (flake-check.bats)
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"old"}}}}\n' > "$tpl/nix/flake.lock"
  printf '{ outputs = _: { }; }\n' > "$tpl/nix/flake.nix"
  printf '{"version":"1.0.0"}\n' > "$tpl/nix/packages/brave/release.json"
  cat > "$tpl/ops/update-brave.sh" <<'STUB'
#!/usr/bin/env bash
echo update-brave >> "$STUB_LOG"
root="$(cd "$(dirname "$0")/.." && pwd)"
printf '{"version":"2.0.0"}\n' > "$root/nix/packages/brave/release.json"
STUB
  git -C "$tpl" init -q
  git -C "$tpl" add -A
  git -C "$tpl" -c user.email=t@t -c user.name=t commit -q -m init
  git -C "$tpl" repack -adq
}

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  export NO_COLOR=1
  export HOME="$BATS_TEST_TMPDIR/home"
  export SYS_UPDATE_STATE_DIR="$HOME/.local/state/sys-update"
  export SYS_UPDATE_SYSTEM_ROOT="$BATS_TEST_TMPDIR/system"   # never read this computer's system
  export HOST_PROFILE=linux-desktop
  export STUB_LOG="$BATS_TEST_TMPDIR/calls.log"
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  export STUB_HM_OUT="$BATS_TEST_TMPDIR/hm-out"
  mkdir -p "$STUB_HM_OUT/home-path/bin" "$STUB_HM_OUT/home-files" "$HOME/.local/state/nix/profiles" "$HOME/.nix-profile"

  GEN_DIR="$BATS_TEST_TMPDIR/hm-generation-1"
  mkdir -p "$GEN_DIR/home-files"
  # like a real activate, it moves the profile back onto this generation
  printf '#!/usr/bin/env bash\nprintf "activate %%s\\n" "$*" >> "$STUB_LOG"\nln -sfn home-manager-1-link "%s/home-manager"\n' \
    "$HOME/.local/state/nix/profiles" > "$GEN_DIR/activate"
  chmod +x "$GEN_DIR/activate"
  ln -s "$GEN_DIR" "$HOME/.local/state/nix/profiles/home-manager-1-link"
  ln -s home-manager-1-link "$HOME/.local/state/nix/profiles/home-manager"
  printf '{"elements":{}}\n' > "$HOME/.nix-profile/manifest.json"

  FAKE="$BATS_TEST_TMPDIR/repo"
  cp -a "$BATS_FILE_TMPDIR/repo" "$FAKE"

  STUBS="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUBS"
  for tool in nix chezmoi home-manager mise lefthook; do
    cat > "$STUBS/$tool" <<STUB
#!/usr/bin/env bash
printf '%s %s\n' "$tool" "\$*" >> "\$STUB_LOG"
case "$tool \$*" in
  "nix flake update"*)    printf '{"nodes":{"nixpkgs":{"locked":{"rev":"new"}}}}\n' > "\${@: -1}/flake.lock"
                          [[ "\${FOREIGN_BRAVE:-0}" == 1 ]] && printf '{"version":"3.0.0"}\n' > "$FAKE/nix/packages/brave/release.json" ;;
  "nix build"*)          [[ "\${FAIL_HOST_BUILD:-0}" == 1 ]] && exit 1
                          [[ "\$*" == *--print-out-paths* ]] && printf '%s\n' "\$STUB_HM_OUT" ;;
  "chezmoi status"*)      : ;;
  "home-manager switch"*) [[ "\${FAIL_SWITCH:-0}" == 1 ]] && exit 1
                          # a real switch moves the profile; the updater checks that it did
                          ln -sfn "\$STUB_HM_OUT" "$HOME/.local/state/nix/profiles/home-manager-2-link"
                          ln -sfn home-manager-2-link "$HOME/.local/state/nix/profiles/home-manager" ;;
esac
exit 0
STUB
    chmod +x "$STUBS/$tool"
  done
  # The updater pins the running generation with a GC root; the stub makes the
  # link without touching a real store.
  cat > "$STUBS/nix-store" <<'STUB'
#!/usr/bin/env bash
target="" root=""
while (($#)); do
  case "$1" in
    --realise) target="$2"; shift ;;
    --add-root) root="$2"; shift ;;
  esac
  shift
done
if [[ -n "$root" ]]; then mkdir -p "$(dirname "$root")"; ln -sfn "$target" "$root"; fi
exit 0
STUB
  # Never wait for this computer's disk.
  printf '#!/usr/bin/env bash\nexit 0\n' > "$STUBS/sync"
  chmod +x "$STUBS/nix-store" "$STUBS/sync"
  PATH="$STUBS:$PATH"
}

run_update() { run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup --skip-verify "$@"; }
run_rollback() { run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" rollback --yes; }
commits() { git -C "$FAKE" rev-list --count HEAD; }
clean() { [ -z "$(git -C "$FAKE" status --porcelain)" ]; }

# ── rollback ────────────────────────────────────────────────────────────────

@test "rollback commits the restored files so the next sys-update starts clean" {
  run_update
  [ "$status" -eq 0 ]
  [ "$(commits)" -eq 2 ]
  run_rollback
  [ "$status" -eq 0 ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  clean
  [ "$(git -C "$FAKE" log -1 --format=%s)" = "chore(nix): roll back flake inputs" ]
  # the browser lock went back with the flake lock, in the same commit
  git -C "$FAKE" diff --name-only HEAD~1 HEAD | grep -qx 'nix/packages/brave/release.json'
  git -C "$FAKE" diff --name-only HEAD~1 HEAD | grep -qx 'nix/flake.lock'
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"Report only"* && "$output" != *"stopped before"* ]]
}

@test "rollback does not commit a lock that had local edits before it ran" {
  run_update
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"mine"}}}}\n' > "$FAKE/nix/flake.lock"
  run_rollback
  [ "$status" -eq 0 ]
  [ "$(commits)" -eq 2 ]
  [[ "$output" == *"not committed"* ]]
  grep -q '"rev":"mine"' "$FAKE/nix/flake.lock"
}

# A run restores only a file it recorded writing. On a host that never runs
# update-brave, the Brave lock is not this run's, whoever else changed it.
@test "rollback leaves a Brave bump committed by another session on a host that never wrote it" {
  export HOST_PROFILE=linux-cli
  run_update
  [ "$status" -eq 0 ]
  printf '{"version":"3.0.0"}\n' > "$FAKE/nix/packages/brave/release.json"
  git -C "$FAKE" commit -q -am "chore(nix): bump brave"
  before="$(commits)"
  run_rollback
  [ "$status" -eq 0 ]
  grep -q '"3.0.0"' "$FAKE/nix/packages/brave/release.json"
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  [ "$(commits)" -eq $((before + 1)) ]
  [ "$(git -C "$FAKE" diff --name-only HEAD~1 HEAD)" = "nix/flake.lock" ]
  [[ "$output" == *"Brave release"*"not restored"* ]]
  clean
}

@test "rollback commits nothing when a file it wrote was kept" {
  run_update
  [ "$status" -eq 0 ]
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"theirs"}}}}\n' > "$FAKE/nix/flake.lock"
  git -C "$FAKE" commit -q -am "chore(nix): their lock"
  before="$(commits)"
  run_rollback
  [ "$status" -eq 0 ]
  grep -q '"rev":"theirs"' "$FAKE/nix/flake.lock"
  [ "$(commits)" -eq "$before" ]
  [[ "$output" == *"not committed"* ]]
}

# ── a failed step ───────────────────────────────────────────────────────────

@test "a failed step puts the pre-run lock and browser lock back" {
  export FAIL_SWITCH=1
  run_update
  [ "$status" -eq 1 ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  grep -q '"1.0.0"' "$FAKE/nix/packages/brave/release.json"
  clean
  [ "$(commits)" -eq 1 ]
  [[ "$output" == *"restored"* ]]
  # so the next run is not stopped by our own leftovers
  unset FAIL_SWITCH
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" != *"stopped before"* ]]
}

# Git can come from Home Manager, and a stopped switch takes it off PATH.
@test "sys-update: the switch fails and takes git off PATH -> both pins still go back" {
  ln -s "$(readlink -f "$(command -v git)")" "$STUBS/git"
  cat > "$STUBS/home-manager" <<'STUB'
#!/usr/bin/env bash
rm "${0%/*}/git"
printf '#!/usr/bin/env bash\nexit 127\n' > "${0%/*}/git"
chmod +x "${0%/*}/git"
exit 1
STUB
  run_update
  [ "$status" -eq 1 ]
  [ ! -L "$STUBS/git" ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock" || { echo "$output"; return 1; }
  grep -q '"1.0.0"' "$FAKE/nix/packages/brave/release.json"
}

@test "a failed run does not revert a foreign Brave edit on a host that never wrote it" {
  export HOST_PROFILE=linux-cli FAIL_SWITCH=1 FOREIGN_BRAVE=1
  run_update
  [ "$status" -eq 1 ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  grep -q '"3.0.0"' "$FAKE/nix/packages/brave/release.json"
}

@test "sys-update: the host build fails after both pins were updated -> the repository is as it was" {
  export FAIL_HOST_BUILD=1
  run_update
  [ "$status" -eq 1 ]
  # Both pins were updated, in the private copy, before the build failed.
  grep -qx update-brave "$STUB_LOG"
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  grep -q '"1.0.0"' "$FAKE/nix/packages/brave/release.json"
  clean
}

@test "a failed step restores a locally edited lock to the user's version, not HEAD's" {
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"mine"}}}}\n' > "$FAKE/nix/flake.lock"
  export FAIL_SWITCH=1
  run_update --allow-dirty
  [ "$status" -eq 1 ]
  grep -q '^home-manager switch' "$STUB_LOG"
  grep -q '"rev":"mine"' "$FAKE/nix/flake.lock"
  [ "$(commits)" -eq 1 ]
}

# `sys-update | tee log` and Ctrl-C: the reader dies with the step, so every
# line the restore prints meets a closed pipe.
@test "sys-update: stopped in the dotfiles step while its output goes to a pipe that is gone -> both pins are back, the failure is recorded and the lock is free" {
  env --default-signal=PIPE true 2>/dev/null || skip "env signal reset unavailable"
  mkfifo "$BATS_TEST_TMPDIR/pipe"
  cat "$BATS_TEST_TMPDIR/pipe" >/dev/null 3>&- &
  export READER=$!
  mv "$STUBS/chezmoi" "$STUBS/chezmoi.real"
  cat > "$STUBS/chezmoi" <<'STUB'
#!/usr/bin/env bash
[[ " $* " == *" apply "* ]] || exec "$0.real" "$@"
kill "$READER"
for _ in $(seq 100); do kill -0 "$READER" 2>/dev/null || break; sleep 0.02; done
kill -TERM "$PPID"
exit 143
STUB
  chmod +x "$STUBS/chezmoi"
  # A caller that ignores SIGPIPE, as some test runners do, would hide the fault.
  run env --default-signal=PIPE bash -c 'bash "$1" --apply --yes --no-cleanup --skip-verify >"$2" 2>"$3" 3>&-' _ \
    "$FAKE/ops/update-all.sh" "$BATS_TEST_TMPDIR/pipe" "$BATS_TEST_TMPDIR/err"
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  grep -q '"1.0.0"' "$FAKE/nix/packages/brave/release.json"
  clean
  local meta; meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  [ "$(sed -n 's/^status=//p' "$meta" | tail -1)" = "failed:activate" ]
  grep -qx 'exit_code=143' "$meta"
  [ "$status" -eq 143 ]
  [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]
}

@test "sys-update: stopped in the switch -> it still says what went back and how to roll back" {
  cat > "$STUBS/home-manager" <<'STUB'
#!/usr/bin/env bash
read -r updater _ < "$SYS_UPDATE_STATE_DIR/lock.d/owner"
kill -TERM "$updater"
exit 143
STUB
  run_update
  [ "$status" -eq 143 ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  [[ "$output" == *"OK    flake.lock"*"restored"* ]]
  [[ "$output" == *"Roll back with: sys-update rollback"* ]]
}

# The commit hook takes seconds, so a Ctrl-C there is likely. The next step must
# be a command that works, also in a folder with a space.
@test "sys-update: stopped while the pins are committed -> it names the rollback and a commit command that works" {
  mv "$FAKE" "$BATS_TEST_TMPDIR/my repo"
  FAKE="$BATS_TEST_TMPDIR/my repo"
  cat > "$FAKE/.git/hooks/pre-commit" <<'HOOK'
#!/usr/bin/env bash
read -r updater _ < "$SYS_UPDATE_STATE_DIR/lock.d/owner"
kill -TERM "$updater"
exit 1
HOOK
  chmod +x "$FAKE/.git/hooks/pre-commit"
  run_update
  [ "$status" -eq 143 ]
  grep -q '"rev":"new"' "$FAKE/nix/flake.lock"
  [[ "$output" == *"undo it:"*"sys-update rollback"* ]] || { echo "$output"; return 1; }
  rm "$FAKE/.git/hooks/pre-commit"
  keep="$(sed -n 's/^ *keep it: *//p' <<<"$output")"
  bash -c "$keep"
  [ "$(commits)" -eq 2 ]
  clean
}

@test "sys-update: uncommitted changes in a folder with a space -> the printed Git commands work" {
  mv "$FAKE" "$BATS_TEST_TMPDIR/my repo"
  FAKE="$BATS_TEST_TMPDIR/my repo"
  echo mine > "$FAKE/note"
  run_update
  [ "$status" -eq 1 ]
  look="$(sed -n 's/^ *Resolve: *//p' <<<"$output")"
  keep="$(sed -n '/add -- <your files>/s/^ *//p' <<<"$output")"
  [[ "$(bash -c "$look")" == *note* ]]
  bash -c "${keep//<your files>/note}"
  clean
}

# The second Ctrl-C of an impatient person arrives while the pins go back.
@test "sys-update: stopped again while the pins go back -> the restore still finishes" {
  export FAIL_SWITCH=1
  cat > "$STUBS/mv" <<'STUB'
#!/usr/bin/env bash
PATH="${PATH//$(dirname "$0"):/}" command mv "$@" || exit
if [[ "${*: -1}" == */nix/flake.lock ]] && grep -q '"rev":"old"' "${@: -1}"; then
  touch "$BATS_TEST_TMPDIR/stopped-again"
  kill -TERM "$PPID"
fi
STUB
  chmod +x "$STUBS/mv"
  run_update
  [ -e "$BATS_TEST_TMPDIR/stopped-again" ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
  grep -q '"1.0.0"' "$FAKE/nix/packages/brave/release.json"
  clean
  [ "$status" -eq 1 ]
  [ "$(sed -n 's/^status=//p' "$(cat "$SYS_UPDATE_STATE_DIR/last-run")" | tail -1)" = "failed:activate" ]
  [ ! -e "$SYS_UPDATE_STATE_DIR/lock.d" ]
}

# ── bats guard ──────────────────────────────────────────────────────────────

@test "--apply refuses a repo outside the test dir even with a scratch HOME" {
  # The copy lives outside $BATS_TEST_TMPDIR, so a missing guard could only
  # reach the PATH stubs, never a real repository.
  outside="${BATS_RUN_TMPDIR:-/tmp}/outside-update-$$"
  mkdir -p "$outside/nix"
  cp -a "$REPO_ROOT/ops" "$outside/ops"
  run env PATH="$STUBS:$PATH" bash "$outside/ops/update-all.sh" --apply --yes
  rm -rf "$outside"
  [ "$status" -eq 3 ]
  [[ "$output" == *"refusing to apply from a bats test"* ]]
  [ ! -s "$STUB_LOG" ]
}

# ── host identity ───────────────────────────────────────────────────────────

@test "WSL1 is refused with the conversion command" {
  printf '4.4.0-19041-Microsoft\n' >"$BATS_TEST_TMPDIR/osrelease"
  printf 'Linux version 4.4.0-19041-Microsoft (Microsoft@Microsoft.com)\n' > "$BATS_TEST_TMPDIR/version"
  # Another profile name does not make WSL1 a computer that works.
  for profile in wsl linux-cli linux-desktop; do
    run env HOST_PROFILE="$profile" DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/version" \
      DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/osrelease" \
      PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh"
    [ "$status" -eq 4 ] || { echo "$profile: $status $output"; return 1; }
    [[ "$output" == *"WSL1"* ]]
    [[ "$output" == *"wsl --set-version"* ]]
    [[ "$output" != *"SYSTEM UPDATE"* ]]
  done
}
