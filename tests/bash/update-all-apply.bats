#!/usr/bin/env bats
# bats file_tags=component:update,risk:critical
#
# ops/update-all.sh --apply: the steps of an update: order, chezmoi, conflicts, the lock commit.
# The fixture and shared helpers are in tests/lib/update-all-fixture.bash.

bats_require_minimum_version 1.5.0
load ../lib/update-all-fixture.bash

# bats test_tags=default-run
@test "a clean run keeps raw command output off the terminal" {
  default_run
  [ "$status" -eq 0 ]
  [[ "$output" != *"unread and relevant news items"* ]]
  [[ "$output" == *"home-manager"* ]]
}

# bats test_tags=default-run
@test "the raw output is kept in a run log" {
  default_run
  log="$(ls "$SYS_UPDATE_STATE_DIR"/runs/*.log | head -1)"
  grep -q "unread and relevant news items" "$log"
  [[ "$output" == *"full log"* ]]
}

# bats test_tags=default-run
@test "noisy warnings are re-stated as classified notes" {
  default_run
  [[ "$output" == *"Warnings"* ]]
  [[ "$output" == *"aarch64-darwin"* ]]
  [[ "$output" == *"394"* ]]
}

# bats test_tags=default-run
@test "the run record holds the old lock before the switch begins" {
  default_run
  [ -f "$SYS_UPDATE_STATE_DIR/last-run" ]
  meta="$(cat "$SYS_UPDATE_STATE_DIR/last-run")"
  grep -q '^flake_lock_backup=' "$meta"
  grep -q '^repo=' "$meta"
  [[ "$output" == *"sys-update rollback"* ]]
  [ "$(grep -n '^flake_lock_backup=' "$meta" | cut -d: -f1)" -lt "$(grep -n '^status=activating$' "$meta" | cut -d: -f1)" ]
  # the pre-update lock is recoverable
  grep -q '"rev":"old"' "$(sed -n 's/^flake_lock_backup=//p' "$meta")"
}

# bats test_tags=default-run
@test "nix profile is never asked to upgrade what Home Manager owns" {
  default_run
  grep -q 'nix profile upgrade chezmoi' "$STUB_LOG"
  ! grep -q 'home-manager-path' "$STUB_LOG"
}

# bats test_tags=default-run
@test "sys-update: chezmoi is applied -> with --no-tty, so it never prompts, and without --force" {
  default_run
  grep -qx 'chezmoi apply --no-tty' "$STUB_LOG"
}

# T-0009 covers an unconfigured checkout requiring --source for status, diff
# and apply. The plain source-path probe still succeeds.
# bats test_tags=default-run
@test "T-0009: unconfigured chezmoi: apply, status and diff carry --source=<repo>" {
  default_run
  [ "$status" -eq 0 ]
  [[ "$output" != *"no such file"* ]]
  [[ "$output" != *"chezmoi status failed"* ]]
  [[ "$output" != *"dotfiles differ"* ]]
  for sub in "status" "diff" "apply --no-tty"; do
    grep -qF "chezmoi --source=$FAKE $sub" "$STUB_LOG.raw" || { echo "no '$sub' call with --source=$FAKE"; cat "$STUB_LOG.raw"; return 1; }
  done
  # no chezmoi call ran without it (source-path is the configured-source probe)
  if grep -v -e '^chezmoi --source=' -e '^chezmoi source-path' "$STUB_LOG.raw"; then echo "plain chezmoi call above"; return 1; fi
  grep -q '^chezmoi apply --no-tty' "$STUB_LOG"
}

@test "T-0009: unconfigured chezmoi: the post-apply drift check (verify) carries --source=<repo>" {
  export HOST_PROFILE=linux-cli   # no browser gate
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup
  [[ "$output" != *"dotfiles differ"* ]] || { echo "$output"; return 1; }
  grep -qF "chezmoi --source=$FAKE verify" "$STUB_LOG.raw" || { cat "$STUB_LOG.raw"; echo "$output"; return 1; }
}

@test "T-0009: a chezmoi already configured with this repo is called without --source" {
  # source-path resolves to <repo>/home (.chezmoiroot): the same decision as selection-facts
  mkdir -p "$FAKE/home"; printf 'home\n' > "$FAKE/.chezmoiroot"
  export CHEZMOI_UNCONFIGURED=0
  local real="$STUBS/chezmoi"
  mv "$real" "$STUBS/chezmoi.inner"
  cat > "$real" <<STUB
#!/usr/bin/env bash
if [[ "\$1" == source-path && \$# -eq 1 ]]; then printf '%s\n' "$FAKE/home"; exit 0; fi
exec "$STUBS/chezmoi.inner" "\$@"
STUB
  chmod +x "$real"
  git -C "$FAKE" add -A; git -C "$FAKE" -c user.email=t@t -c user.name=t commit -q -m chezmoiroot
  run_update
  [ "$status" -eq 0 ]
  grep -q '^chezmoi apply --no-tty' "$STUB_LOG.raw"
  if grep -q -- '--source=' "$STUB_LOG.raw"; then cat "$STUB_LOG.raw"; return 1; fi
}

@test "T-0009: a configured source reached through a symlink is also called without --source" {
  mkdir -p "$FAKE/home"; printf 'home\n' > "$FAKE/.chezmoiroot"
  ln -s "$FAKE/home" "$BATS_TEST_TMPDIR/home-link"
  export CHEZMOI_UNCONFIGURED=0
  mv "$STUBS/chezmoi" "$STUBS/chezmoi.inner"
  printf '#!/usr/bin/env bash\nif [[ "$1" == source-path && $# -eq 1 ]]; then printf "%%s\\n" "%s"; exit 0; fi\nexec "%s" "$@"\n' \
    "$BATS_TEST_TMPDIR/home-link" "$STUBS/chezmoi.inner" > "$STUBS/chezmoi"
  chmod +x "$STUBS/chezmoi"
  git -C "$FAKE" add -A; git -C "$FAKE" -c user.email=t@t -c user.name=t commit -q -m chezmoiroot
  run_update
  [ "$status" -eq 0 ]
  grep -q '^chezmoi apply --no-tty' "$STUB_LOG.raw"
  if grep -q -- '--source=' "$STUB_LOG.raw"; then cat "$STUB_LOG.raw"; return 1; fi
}

# F1: chezmoi is configured for another, existing checkout and this one is a
# worktree: applying with --source=<worktree> would bake the worktree path into
# the rendered files (sourceDir), so an apply is refused. Report mode only reads.
@test "T-0009: apply from a worktree on a host configured for another checkout is refused, nothing changed" {
  mkdir -p "$BATS_TEST_TMPDIR/main checkout/home"
  export CHEZMOI_SP="$BATS_TEST_TMPDIR/main checkout/home"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"chezmoi is configured for $CHEZMOI_SP; run sys-update from that checkout"* ]]
  [[ "$output" == *"stopped before"* ]]
  if grep -q 'nix flake update\|chezmoi apply\|home-manager switch' "$STUB_LOG"; then cat "$STUB_LOG" >&2; return 1; fi
}

@test "T-0009: the same host in report mode is not refused (read-only calls keep --source)" {
  mkdir -p "$BATS_TEST_TMPDIR/main checkout/home"
  export CHEZMOI_SP="$BATS_TEST_TMPDIR/main checkout/home"
  run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh"
  [[ "$output" == *"--apply will refuse: chezmoi is configured for $CHEZMOI_SP; run sys-update from that checkout"* ]]
  [[ "$output" != *"Update stopped"* ]]
  grep -qF "chezmoi --source=$FAKE status" "$STUB_LOG.raw"
}

@test "T-0009: a default source path that does not exist (real chezmoi prints it with rc 0) applies with --source" {
  # CHEZMOI_SP unset: source-path prints $HOME/.local/share/chezmoi, which is
  # missing while ~/.local/share exists (the real WSL shape: readlink -f
  # succeeds, so only the -d test keeps the state unconfigured)
  mkdir -p "$HOME/.local/share"
  [ ! -e "$HOME/.local/share/chezmoi" ]
  run_update
  [ "$status" -eq 0 ]
  grep -qF "chezmoi --source=$FAKE apply --no-tty" "$STUB_LOG.raw"
}

@test "a hand-edited managed file stops the update before anything is mutated" {
  export CHEZMOI_STATUS='MM .gitconfig'
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"stopped before"* ]]
  [[ "$output" == *".gitconfig"* ]]
  # names a way to inspect the edit and a way past it
  [[ "$output" == *"chezmoi --source="*" diff"* ]]
  [[ "$output" == *"sys-update --replace=~/.gitconfig"* ]]
  if grep -q 'nix flake update' "$STUB_LOG"; then echo 'assertion failed: expected no match' >&2; return 1; fi
  if grep -q 'chezmoi apply' "$STUB_LOG"; then echo 'assertion failed: expected no match' >&2; return 1; fi
  [ "$(commits)" -eq 1 ]
}

@test "a hand edit that already matches the repo is not a conflict" {
  export CHEZMOI_STATUS='M  .gitconfig'
  run_update
  [ "$status" -eq 0 ]
  grep -q 'chezmoi apply --no-tty' "$STUB_LOG"
}

@test "sys-update: a file of yours that you named is replaced, and only that one with --force" {
  export CHEZMOI_STATUS='MM .gitconfig'
  echo mine > "$HOME/.gitconfig"
  run_update '--replace=~/.gitconfig'
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [[ "$output" == *"replaced your files, as you asked: .gitconfig"* ]] || { echo "$output"; return 1; }
  grep -q "^chezmoi apply --no-tty --force --recursive=false --parent-dirs -- $HOME/.gitconfig\$" "$STUB_LOG"
  grep -qx 'chezmoi apply --no-tty' "$STUB_LOG"
}

@test "sys-update: --yes, another name or the old --force -> a file of yours stays" {
  export CHEZMOI_STATUS=$'MM .gitconfig\n M .never'
  echo mine > "$HOME/.gitconfig"; echo mine > "$HOME/.never"   # chezmoi never wrote the second one
  local args
  for args in --yes '--replace=~/.gitconfig'; do
    run_update "$args"
    [ "$status" -eq 1 ] || { echo "$args: $output"; return 1; }
    [[ "$output" == *"never written by chezmoi: "*".never"* ]] || { echo "$args: $output"; return 1; }
  done
  run_update --force
  [ "$status" -eq 2 ]
  [[ "$output" == *"--replace=~/.profile"* ]]
  run_update --replace=/etc/passwd
  [ "$status" -eq 2 ]
  if grep -q 'chezmoi apply' "$STUB_LOG"; then return 1; fi
}

@test "sys-update: a file of yours in the way of Home Manager, or a name that fits nothing -> stops before anything is applied" {
  mkdir -p "$STUB_HM_OUT/home-files"; echo new > "$STUB_HM_OUT/home-files/.tool"; echo mine > "$HOME/.tool"
  run_update --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  home files"*"~/.tool"*"--replace=~/.tool"*"Nothing was activated."* ]] || { echo "$output"; return 1; }
  run_update '--replace=~/.tool' '--replace=~/.tolo'
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  --replace"*".tolo"* ]] || { echo "$output"; return 1; }
  if grep -q 'chezmoi apply\|home-manager switch' "$STUB_LOG"; then return 1; fi
  [ "$(cat "$HOME/.tool")" = mine ]
}

# bats test_tags=default-run
@test "the flake lock is only checked for this host unless --full-check" {
  default_run
  grep -q '^nix flake check ' "$STUB_LOG"
  run grep -q 'all-systems' "$STUB_LOG"
  [ "$status" -eq 1 ]
}

@test "sys-update: --full-check -> the flake is checked for every platform" {
  run_update --full-check
  [ "$status" -eq 0 ]
  grep -q '^nix flake check --all-systems ' "$STUB_LOG"
}

# bats test_tags=default-run
@test "changed flake inputs are counted, not dumped" {
  default_run
  [[ "$output" == *"flake inputs"* ]]
  [[ "$output" == *"1 input(s) updated"* ]]
}

# bats test_tags=default-run
@test "the host closure builds before dotfiles are applied" {
  default_run
  [ "$status" -eq 0 ]
  build_line="$(grep -n 'nix build --no-link.*homeConfigurations.linux-desktop.activationPackage' "$STUB_LOG" | head -n1 | cut -d: -f1)"
  apply_line="$(grep -n 'chezmoi apply' "$STUB_LOG" | cut -d: -f1)"
  [ "$build_line" -lt "$apply_line" ]
}

@test "a failed host build leaves dotfiles and the active generation untouched" {
  export FAIL_HOST_BUILD=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"host build"* ]]
  if grep -q 'chezmoi apply\|home-manager switch\|mise upgrade' "$STUB_LOG"; then echo 'assertion failed: expected no match' >&2; return 1; fi
  [ "$(commits)" -eq 1 ]
}

# macos_host: a Mac whose system link points at an older system. darwin-rebuild
# moves the link, as a real switch does; sudo, brew and the rest share one log.
macos_host() {
  export HOST_PROFILE=macos BREW_LOG="$STUB_LOG" SUDO_LOG="$STUB_LOG"
  export SYS_UPDATE_DARWIN_SYSTEM_LINK="$BATS_TEST_TMPDIR/current-system"
  mkdir -p "$BATS_TEST_TMPDIR/old-system"
  ln -s "$BATS_TEST_TMPDIR/old-system" "$SYS_UPDATE_DARWIN_SYSTEM_LINK"
  cat > "$STUBS/darwin-rebuild" <<'STUB'
#!/usr/bin/env bash
printf 'darwin-rebuild %s\n' "$*" >> "$STUB_LOG"
[[ "${STUB_DARWIN_NO_RELINK:-0}" == 1 ]] || ln -sfn "$STUB_HM_OUT" "$SYS_UPDATE_DARWIN_SYSTEM_LINK"
STUB
  chmod +x "$STUBS/darwin-rebuild"
}

@test "sys-update: an apply on macOS -> sudo check, build, switch under sudo, Homebrew upgrade, in that order" {
  macos_host
  [ "$(PATH="$STUBS:$PATH" command -v brew)" = "$STUBS/brew" ]
  run_update
  [ "$status" -eq 0 ]
  local steps
  steps="$(sed -nE 's/^(sudo) -(n true|v)$/\1 check/p; s/^(nix build) --no-link [^-].*#(darwinConfigurations\.macos\.system)$/\1 \2/p
    s/^(sudo darwin-rebuild switch) --flake .*#macos$/\1/p; /^darwin-rebuild switch/s/ --flake.*//p; /^brew /p' "$STUB_LOG")"
  [ "$steps" = "sudo check
nix build darwinConfigurations.macos.system
sudo check
sudo darwin-rebuild switch
darwin-rebuild switch
brew update
brew upgrade --formula
brew upgrade --cask" ] || { echo "$steps"; return 1; }
}

@test "sys-update: a macOS switch that exits 0 without moving the system -> fails, nothing committed, no Homebrew upgrade" {
  macos_host
  STUB_DARWIN_NO_RELINK=1 run_update
  [ "$status" -eq 1 ]
  grep -q '^darwin-rebuild switch' "$STUB_LOG"
  [[ "$output" == *"does not point at the built closure"* ]]
  [ "$(commits)" -eq 1 ]
  run grep -q '^brew' "$STUB_LOG"
  [ "$status" -eq 1 ]
}

@test "sys-update: Homebrew in its usual place but not on PATH -> it is still upgraded" {
  macos_host
  export SYS_UPDATE_BREW_PREFIX="$BATS_TEST_TMPDIR/homebrew"
  mkdir -p "$SYS_UPDATE_BREW_PREFIX/bin"
  mv "$STUBS/brew" "$SYS_UPDATE_BREW_PREFIX/bin/brew"
  # As if none were on PATH, on a computer that has one of its own.
  export SYS_UPDATE_BREW=""
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" == *"OK    homebrew"*"$SYS_UPDATE_BREW_PREFIX/bin/brew"* ]]
  [ "$(grep '^brew ' "$STUB_LOG")" = "brew update
brew upgrade --formula
brew upgrade --cask" ]
}

@test "macOS apply stops before changing anything when sudo refuses" {
  macos_host
  export STUB_SUDO_FAIL=1
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"needs root"* ]]
  if grep -q 'chezmoi apply\|darwin-rebuild\|nix flake update\|^brew' "$STUB_LOG"; then echo 'a step ran before the sudo check' >&2; return 1; fi
}

@test "sys-update: on macOS the sudo login ran out during the build -> stops before the dotfiles are written" {
  macos_host
  # sudo forgets the password after 5 minutes; a build takes longer.
  cat > "$STUBS/sudo" <<'STUB'
#!/usr/bin/env bash
printf 'sudo %s\n' "$*" >> "$STUB_LOG"
if grep -q '^nix build' "$STUB_LOG"; then echo "sudo: a password is required" >&2; exit 1; fi
case "${1:-}" in -v | -n) exit 0 ;; esac
exec "$@"
STUB
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"FAIL  sudo"*"the macOS switch needs root"*"Nothing was activated."* ]]
  grep -q '^nix build' "$STUB_LOG"
  run grep -c '^chezmoi apply\|^darwin-rebuild' "$STUB_LOG"
  [ "$output" = 0 ]
  grep -q '"rev":"old"' "$FAKE/nix/flake.lock"
}

@test "macOS apply stops before changing anything when Homebrew is missing, and never installs it" {
  macos_host
  export SYS_UPDATE_BREW="" SYS_UPDATE_BREW_PREFIX="$BATS_TEST_TMPDIR/no-brew-prefix"
  run_update
  [ "$status" -eq 1 ]
  [[ "$output" == *"install Homebrew yourself"* ]]
  if grep -q 'chezmoi apply\|darwin-rebuild\|nix flake update\|^brew' "$STUB_LOG"; then echo 'a step ran before the Homebrew check' >&2; return 1; fi
}

@test "a successful update commits the new lock so the next run starts clean" {
  run_update
  [ "$status" -eq 0 ]
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
  [ "$(git -C "$FAKE" log -1 --format=%s)" = "chore(nix): update flake inputs" ]
  [ "$(git -C "$FAKE" diff --name-only HEAD~1 HEAD)" = "nix/flake.lock" ]
  [[ "$output" == *"committed"* ]]

  # the regression: a second run used to stop at the dirty-worktree gate
  run_update
  [ "$status" -eq 0 ]
  [[ "$output" != *"stopped before"* ]]
  # nothing changed this time, so nothing new is committed
  [ "$(commits)" -eq 2 ]
}
