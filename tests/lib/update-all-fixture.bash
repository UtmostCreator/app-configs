# shellcheck shell=bash
# Shared fixture of the tests/bash/update-all-*.bats suites that apply an update.
#
# Exercise apply with stubs in a scratch checkout. The snapshot precedes pin
# updates and activation. Locking, run state and a fast-forward pull can come
# first. The suites are several files because Bats runs the tests of one file in
# sequence: one file would decide how long the whole run takes.

# Reuse the initial commit. Each test still owns its working tree, Git index,
# refs and hooks under a path containing a quote and a space.
setup_file() {
  local REPO_ROOT FAKE="$BATS_FILE_TMPDIR/repo-template"
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  local HOME="$BATS_FILE_TMPDIR/template-home"
  mkdir -p "$HOME"
  mkdir -p "$FAKE/nix"
  cp -a "$REPO_ROOT/ops" "$FAKE/ops"
  # The hook installer has its own tests (githooks.bats); by default it must
  # not put a guard on the fixture's own commits. S46 restores the real one.
  printf '#!/usr/bin/env bash\nexit 0\n' > "$FAKE/ops/install-git-hooks.sh"
  printf '#!/usr/bin/env bash\nexec nix flake check "$@"\n' >"$FAKE/ops/flake-check.sh" # has its own tests (flake-check.bats)
  printf '{"nodes":{"nixpkgs":{"locked":{"rev":"old"}}}}\n' > "$FAKE/nix/flake.lock"
  printf '{ outputs = _: { }; }\n' > "$FAKE/nix/flake.nix"
  git -C "$FAKE" init -q
  git -C "$FAKE" add -A
  git -C "$FAKE" -c user.email=t@t -c user.name=t commit -q -m init
  # One pack instead of hundreds of loose objects: every test copies this folder.
  git -C "$FAKE" repack -adq

  if grep -q '^  fake_upstream_with_new_updater$' "$BATS_TEST_FILENAME"; then
    mkdir -p "$BATS_FILE_TMPDIR/upstream"
    make_upstream "$FAKE" "$BATS_FILE_TMPDIR/upstream" || return 1
  fi

  # The same update for every test that starts with updated_once.
  if grep -q '^  updated_once$' "$BATS_TEST_FILENAME"; then
    (
      BATS_TEST_TMPDIR="$BATS_FILE_TMPDIR/updated"
      mkdir -p "$BATS_TEST_TMPDIR"
      fixture
      if declare -F wsl_host >/dev/null; then wsl_host; fi
      run_update
      [ "$status" -eq 0 ] || { echo "$output" >&2; exit 1; }
      if [[ "$HOST_PROFILE" == wsl ]]; then
        printf '%s' "$output" > "$BATS_FILE_TMPDIR/wsl-output"
        cp "$STUB_LOG" "$BATS_FILE_TMPDIR/wsl-calls"
      fi
      : > "$STUB_LOG"
    )
  fi

  # One update with the default fixture, for the tests tagged default-run: they
  # only read its output, log, record and repository.
  grep -q '^# bats test_tags=default-run' "$BATS_TEST_FILENAME" || return 0
  (
    BATS_TEST_TMPDIR="$BATS_FILE_TMPDIR/default-run"
    mkdir -p "$BATS_TEST_TMPDIR"
    fixture
    run_update
    printf '%s' "$output" >"$BATS_TEST_TMPDIR/output"
    printf '%s' "$status" >"$BATS_TEST_TMPDIR/status"
    declare -p HOME FAKE GEN_DIR STUBS STUB_LOG SYS_UPDATE_STATE_DIR | sed 's/^declare -[-x]*/export/' >"$BATS_TEST_TMPDIR/env"
  )
}

setup() {
  if [[ " ${BATS_TEST_TAGS[*]-} " == *" default-run "* ]]; then
    source "$BATS_FILE_TMPDIR/default-run/env"
  else
    fixture
  fi
}

# default_run: the result of the shared update. Do not change its files.
default_run() {
  output="$(<"$BATS_FILE_TMPDIR/default-run/output")"
  status="$(<"$BATS_FILE_TMPDIR/default-run/status")"
}

fixture() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  export NO_COLOR=1
  export HOME="$BATS_TEST_TMPDIR/home"
  # An exact-command-line suite: never pick up a real selection file or an
  # exported XDG_CONFIG_HOME (tests that want a selection set their own).
  export APP_CONFIGS_SELECTION_DIR="$BATS_TEST_TMPDIR/no-selection"
  export SYS_UPDATE_STATE_DIR="$HOME/.local/state/sys-update"
  export HOST_PROFILE=linux-desktop
  # The host is not NixOS unless a test says so (wsl maps to wsl-nixos there).
  export DETECT_HOST_NIXOS_MARKER="$BATS_TEST_TMPDIR/no-NIXOS" DETECT_HOST_OS_RELEASE="$BATS_TEST_TMPDIR/no-os-release"
  # Never let the developer's real state directories leak into a run.
  export XDG_STATE_HOME="$HOME/.local/state"
  export NIX_STATE_DIR="$BATS_TEST_TMPDIR/nix-state"
  export SYS_UPDATE_SYSTEM_ROOT="$BATS_TEST_TMPDIR/system"
  export STUB_LOG="$BATS_TEST_TMPDIR/calls.log"
  : > "$STUB_LOG"
  # The updater commits the new lock; the fake $HOME has no git identity.
  export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
  mkdir -p "$HOME/.local/state/nix/profiles" "$HOME/.nix-profile"
  # What `nix build --print-out-paths` yields: the conflict check needs a real
  # activation package with a home-path (an empty answer is an error).
  export STUB_HM_OUT="$BATS_TEST_TMPDIR/hm-out-default"
  mkdir -p "$STUB_HM_OUT/home-path/bin" "$STUB_HM_OUT/home-files"

  # A previous Home Manager generation, so the rollback handle has something
  # real to point at.
  GEN_DIR="$BATS_TEST_TMPDIR/hm-generation-1"
  mkdir -p "$GEN_DIR/home-files"
  cat > "$GEN_DIR/activate" <<'ACT'
#!/usr/bin/env bash
printf 'activate %s
' "$*" >> "$STUB_LOG"
[[ "${STUB_ACTIVATE_NO_RELINK:-0}" == 1 ]] \
  || ln -sfn home-manager-1-link "${STUB_PROFILE_DIR:-$HOME/.local/state/nix/profiles}/home-manager"
ACT
  chmod +x "$GEN_DIR/activate"
  ln -s "$GEN_DIR" "$HOME/.local/state/nix/profiles/home-manager-1-link"
  ln -s home-manager-1-link "$HOME/.local/state/nix/profiles/home-manager"

  # A quote and a space in the path: the updater must quote its own repo path.
  FAKE="$BATS_TEST_TMPDIR/it's a repo"
  cp -a "$BATS_FILE_TMPDIR/repo-template" "$FAKE"

  # A profile with one flake-installed entry and one Home Manager owns.
  cat > "$HOME/.nix-profile/manifest.json" <<'JSON'
{"elements":{"chezmoi":{"active":true,"originalUrl":"flake:nixpkgs","storePaths":["/nix/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-chezmoi-2.70.3"]},
             "home-manager-path":{"active":true,"storePaths":["/nix/store/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb-home-manager-path"]}}}
JSON

  STUBS="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUBS"
  # Never ask this computer about its services or logins.
  cat > "$STUBS/systemctl" <<'STUB'
#!/usr/bin/env bash
if [[ $# == 2 && $1 == --user && $2 == is-system-running ]]; then
  echo running
elif [[ $# == 5 && $1 == --user && $2 == list-units && $3 == --state=failed && $4 == --no-legend && $5 == --plain ]]; then
  exit 0
else
  echo "systemctl: the fixture has no answer for: $*" >&2
  exit 97
fi
STUB
  printf '#!/usr/bin/env bash\necho ok\n' > "$STUBS/ai-auth-status"
  # The real ones would clean up and update this computer.
  for tool in nix-collect-garbage npm; do
    printf '#!/usr/bin/env bash\nprintf "%s %%s\\n" "$*" >> "$STUB_LOG"\n' "$tool" > "$STUBS/$tool"
    chmod +x "$STUBS/$tool"
  done
  # Nor wait for its disk; run-bats.sh says the same to Git.
  printf '#!/usr/bin/env bash\nexit 0\n' > "$STUBS/sync"
  chmod +x "$STUBS/systemctl" "$STUBS/ai-auth-status" "$STUBS/sync"
  for tool in nix chezmoi home-manager mise lefthook; do
    cat > "$STUBS/$tool" <<STUB
#!/usr/bin/env bash
# Plain source-path succeeds even if the default directory is absent. Other
# unconfigured calls need --source. The raw log retains that flag.
if [[ "$tool" == chezmoi ]]; then
  printf 'chezmoi %s\n' "\$*" >> "\$STUB_LOG.raw"
  _has_src=0 _args=()
  for _a in "\$@"; do if [[ "\$_a" == --source=* ]]; then _has_src=1; else _args+=("\$_a"); fi; done
  set -- \${_args[@]+"\${_args[@]}"}
  # Real chezmoi prints its default source path with rc 0 even when that
  # directory does not exist (CHEZMOI_SP overrides the answer).
  if [[ "\$*" == source-path && "\$_has_src" == 0 ]]; then
    printf '%s\\n' "\${CHEZMOI_SP:-\$HOME/.local/share/chezmoi}"; exit 0
  fi
  if [[ "\${CHEZMOI_UNCONFIGURED:-1}" == 1 && "\$_has_src" == 0 ]]; then
    echo "chezmoi: stat \$HOME/.local/share/chezmoi: no such file or directory" >&2
    exit 1
  fi
fi
printf '%s %s\n' "$tool" "\$*" >> "\$STUB_LOG"
case "$tool \$*" in
  "nix flake update"*)    if [[ "\${STUB_SECOND_UPDATE:-0}" == 1 ]]; then
                            second_rc=0
                            STUB_SECOND_UPDATE=0 bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup --skip-verify > "\$BATS_TEST_TMPDIR/second-update" 2>&1 || second_rc=\$?
                            printf '%s\n' "\$second_rc" >> "\$BATS_TEST_TMPDIR/second-update"
                          fi
                          [[ "\${FAIL_FLAKE_UPDATE:-0}" == 1 ]] && { echo "error: cannot update inputs" >&2; exit 1; }
                          _flake=""; while ((\$#)); do [[ "\$1" == --flake ]] && _flake="\$2"; shift; done
                          printf '{"nodes":{"nixpkgs":{"locked":{"rev":"new"}}}}\n' > "\$_flake/flake.lock"
                          [[ "\${STUB_TOUCH_LOCK_EARLY:-0}" == 1 ]] && printf '{"nodes":{"nixpkgs":{"locked":{"rev":"foreign"}}}}\n' > "$FAKE/nix/flake.lock"
                          [[ "\${STUB_TOUCH_REPO:-0}" == 1 ]] && printf '# edited meanwhile\n' >> "$FAKE/nix/flake.nix"
                          [[ "\${STUB_HUP_AFTER_UPDATE:-0}" == 1 ]] && kill -HUP "\$PPID"
                          [[ "\${STUB_TERM_AFTER_UPDATE:-0}" == 1 ]] && kill -TERM "\$PPID"
                          [[ "\${STUB_INT_AFTER_UPDATE:-0}" == 1 ]] && kill -INT "\$PPID" ;;
  "nix flake check"*)     printf 'warning: The check omitted these incompatible systems: aarch64-darwin\n' >&2 ;;
  "nix build "*nixosConfigurations.wsl-nixos.*)
                          [[ "\${FAIL_SYSTEM_BUILD:-0}" != 1 && -n "\${STUB_WSL_OUT:-}" ]] || exit 1
                          [[ "\$*" != *--print-out-paths* ]] || echo "\$STUB_WSL_OUT" ;;
  "nix build"*)          [[ "\${FAIL_HOST_BUILD:-0}" == 1 ]] && exit 1
                          [[ "\${FAIL_HOST_BUILD:-0}" == override && "\$*" == *--override-input* ]] && exit 1
                          if [[ "\$*" == *--print-out-paths* ]]; then
                            [[ "\${FAIL_PRINT_OUT:-0}" == 1 ]] && exit 1
                            [[ "\${STUB_HM_OUT_EMPTY:-0}" == 1 ]] || printf '%s\n' "\${STUB_HM_OUT:-$BATS_TEST_TMPDIR/hm-out}"
                          fi ;;
  "chezmoi managed"*)     [[ "\${CHEZMOI_MANAGED_FAIL:-0}" == 1 ]] && { echo "chezmoi: managed exploded" >&2; exit 1; } ;;
  "chezmoi status"*)      [[ "\${CHEZMOI_STATUS_FAIL:-0}" == 1 ]] && { echo "chezmoi: status exploded" >&2; exit 1; }
                          printf '%s\n' "\${CHEZMOI_STATUS:- M dot_thing}" ;;
  "chezmoi apply"*)       # STUB_TOUCH_LOCK=1: another session edits flake.lock mid-run
                          [[ "\${STUB_TOUCH_LOCK:-0}" == 1 ]] && printf '{"nodes":{"nixpkgs":{"locked":{"rev":"foreign"}}}}\n' > "$FAKE/nix/flake.lock" ;;
  "home-manager switch"*) printf 'There are 394 unread and relevant news items.\n'
                          if [[ "\${STUB_HM_NO_RELINK:-0}" != 1 ]]; then
                            ln -sfn "\${STUB_HM_OUT:-$BATS_TEST_TMPDIR/hm-out}" "\${STUB_PROFILE_DIR:-$HOME/.local/state/nix/profiles}/home-manager-2-link"
                            ln -sfn home-manager-2-link "\${STUB_PROFILE_DIR:-$HOME/.local/state/nix/profiles}/home-manager"
                          fi ;;
  "chezmoi target-path"*) echo "\$HOME" ;;
  "chezmoi diff"*)        echo "diff --git a/.thing b/.thing" ;;
  # Known, and nothing to say.
  "chezmoi verify"|"chezmoi "*source-path*|"chezmoi state "*|"nix profile "*|"nix eval "*|"nix config show "*|"nix store info "*) ;;
  "mise ls "*|"mise upgrade"|"home-manager --version"|"lefthook "*) ;;
  # A misspelt or new call must not look like a success.
  *)                      echo "$tool: the fixture has no answer for: \$*" >&2; exit 97 ;;
esac
exit 0
STUB
    chmod +x "$STUBS/$tool"
  done

  mkdir -p "$BATS_TEST_TMPDIR/hm-out"

  export SUDO_LOG="$BATS_TEST_TMPDIR/sudo.calls"
  cat > "$STUBS/sudo" <<'STUB'
#!/usr/bin/env bash
printf 'sudo %s\n' "$*" >> "$SUDO_LOG"
case "${1:-}" in
  -v | -n) [[ "${STUB_SUDO_FAIL:-0}" == 1 ]] && exit 1; exit 0 ;;
esac
exec "$@"
STUB
  chmod +x "$STUBS/sudo"
  export BREW_LOG="$BATS_TEST_TMPDIR/brew.calls"
  cat > "$STUBS/brew" <<'STUB'
#!/usr/bin/env bash
printf 'brew %s\n' "$*" >> "$BREW_LOG"
STUB
  chmod +x "$STUBS/brew"

  # Tools the lifecycle work calls directly. None of them touches real state.
  cat > "$STUBS/nix-store" <<'STUB'
#!/usr/bin/env bash
printf 'nix-store %s\n' "$*" >> "$STUB_LOG"
[[ "${FAIL_GCROOT:-0}" == 1 ]] && { echo "nix-store: cannot add root" >&2; exit 1; }
if [[ $# == 3 && $1 == -q && $2 == --references && -n $3 ]]; then
  exit 0
elif [[ $# == 2 && $1 == -qR && -n $2 ]]; then
  # On macOS the version of Home Manager is one part of the system.
  generation="$BATS_TEST_TMPDIR/x-home-manager-generation"
  [[ ! -d $generation || -L $generation ]] || exit 1
  ln -sfn "$2" "$generation" && echo "$generation"
elif [[ $# == 4 && $1 == --realise && -n $2 && $3 == --add-root && -n $4 ]]; then
  [[ ! -d $4 || -L $4 ]] || exit 1
  mkdir -p "$(dirname "$4")" && ln -sfn "$2" "$4"
else
  echo "nix-store: the fixture has no answer for: $*" >&2
  exit 97
fi
STUB
  cat > "$STUBS/nix-env" <<'STUB'
#!/usr/bin/env bash
printf 'nix-env %s\n' "$*" >> "$STUB_LOG"
if [[ $# != 4 || $1 != --profile || -z $2 || $3 != --set || -z $4 ]]; then
  echo "nix-env: the fixture has no answer for: $*" >&2
  exit 97
fi
for link in "$2" "$2-99-link"; do
  [[ ! -d $link || -L $link ]] || exit 1
done
ln -sfn "$4" "$2-99-link" && ln -sfn "$(basename "$2")-99-link" "$2"
STUB
  cat > "$STUBS/xdg-mime" <<'STUB'
#!/usr/bin/env bash
[[ "${STUB_MIME_EMPTY:-0}" == 1 ]] && exit 0
printf '%s\n' "${STUB_MIME-brave-browser.desktop}"
STUB
  cat > "$STUBS/brave" <<'STUB'
#!/usr/bin/env bash
[[ "${FAIL_BRAVE:-0}" == 1 ]] && exit 1
echo "Brave Browser 1.0.0"
STUB
  chmod +x "$STUBS/nix-store" "$STUBS/nix-env" "$STUBS/xdg-mime" "$STUBS/brave"
  PATH="$STUBS:$PATH"
}

run_update() { run env PATH="$STUBS:$PATH" bash "$FAKE/ops/update-all.sh" --apply --yes --no-cleanup --skip-verify "$@"; }

# trust ANSWER: whether Nix trusts this user; what it is asked is logged.
trust() {
  mv "$STUBS/nix" "$STUBS/nix.real"
  cat >"$STUBS/nix" <<'STUB'
#!/usr/bin/env bash
case "$*" in
  "store info --json") echo "{\"trusted\":$TRUSTED}" ;;
  "config show fsync-store-paths") echo "${NIX_WAITS:-false}" ;;
  *) exec "$0.real" "$@" ;;
esac
STUB
  mv "$STUBS/home-manager" "$STUBS/home-manager.real"
  printf '#!/usr/bin/env bash\n[[ "$*" != *switch* ]] || echo "switch: $NIX_CONFIG" >>"$STUB_LOG"\nexec "$0.real" "$@"\n' >"$STUBS/home-manager"
  chmod +x "$STUBS/nix" "$STUBS/home-manager"
  sed -i '2i echo "activation: $NIX_CONFIG" >>"$STUB_LOG"' "$GEN_DIR/activate"
  export NIX_CONFIG='cores = 1' TRUSTED="$1"
}

# An update that succeeded, so there is a run to roll back; the stub log is
# emptied so the rollback's own calls are all that is left in it. It is a copy of
# one real run with the paths of this test. Call it before you change the fixture;
# to change something before the update, use own_update.
updated_once() {
  local from="$BATS_FILE_TMPDIR/updated" file target
  chmod -R u+w "$BATS_TEST_TMPDIR"
  find "$BATS_TEST_TMPDIR" -mindepth 1 -delete
  cp -a "$from/." "$BATS_TEST_TMPDIR"
  grep -rlIZF --exclude-dir=.git "$from" "$BATS_TEST_TMPDIR" | xargs -0 sed -i "s|$from|$BATS_TEST_TMPDIR|g"
  while IFS= read -r -d '' file; do
    target="$(readlink "$file")"
    [[ "$target" != "$from"* ]] || ln -sfn "$BATS_TEST_TMPDIR${target#"$from"}" "$file"
  done < <(find "$BATS_TEST_TMPDIR" -type l -print0)
  if grep -rqF "$from" "$BATS_TEST_TMPDIR"; then echo "a path of the shared update is left" >&2; return 1; fi
}

own_update() {
  run_update
  [ "$status" -eq 0 ]
  : > "$STUB_LOG"
}

# Put the lock back to "old" so the next run has an input to update again.
reset_repo() {
  git -C "$FAKE" reset -q --hard "$(git -C "$FAKE" rev-list --max-parents=0 HEAD)"
  : > "$STUB_LOG"
}
commits() { git -C "$FAKE" rev-list --count HEAD; }

prepare_brave_lock() {
  mkdir -p "$FAKE/nix/packages/brave"
  cp "$REPO_ROOT/nix/packages/brave/release.json" "$FAKE/nix/packages/brave/"
  cat > "$FAKE/ops/update-brave.sh" <<'STUB'
#!/usr/bin/env bash
[[ "${FAIL_BRAVE_UPDATE:-0}" == 1 ]] && exit 1
root="$(cd "$(dirname "$0")/.." && pwd)"
jq '.version = "999.0.0"' "$root/nix/packages/brave/release.json" > "$root/nix/packages/brave/release.json.tmp"
mv "$root/nix/packages/brave/release.json.tmp" "$root/nix/packages/brave/release.json"
STUB
  git -C "$FAKE" add nix/packages/brave/release.json ops/update-brave.sh
  git -C "$FAKE" commit -q -m 'add browser lock fixture'
}

teardown() {
  [[ -n "${HOLDER:-}" ]] && kill "$HOLDER" 2>/dev/null
  chmod -R u+w "$BATS_TEST_TMPDIR" 2>/dev/null
  return 0
}

# A live holder of the flock lock, standing in for another sys-update.
hold_flock() {
  mkdir -p "$SYS_UPDATE_STATE_DIR"
  bash -c 'exec 9>"$1"; flock -n 9 || exit 1; echo ready; exec sleep 60' _ \
    "$SYS_UPDATE_STATE_DIR/lock" 3>&- > "$BATS_TEST_TMPDIR/holder.out" &
  HOLDER=$!
  for _ in $(seq 100); do [[ -s "$BATS_TEST_TMPDIR/holder.out" ]] && return 0; sleep 0.05; done
  return 1
}

no_rm_hint() { [[ ! "$1" =~ (^|[^a-z])rm[[:space:]] ]]; }

last_meta() { cat "$SYS_UPDATE_STATE_DIR/last-run"; }

meta_value() { sed -n "s/^$1=//p" "$(last_meta)" | tail -1; }

# The statuses of the last run, in order, space separated.
statuses() { sed -n 's/^status=//p' "$(cat "$SYS_UPDATE_STATE_DIR/last-run")" | paste -sd' ' -; }

# A home-manager stub that fails; STUB_FAIL_HM_RELINK=1 moves the profile first.
failing_home_manager() {
  cat > "$STUBS/home-manager" <<'STUB'
#!/usr/bin/env bash
printf 'home-manager %s\n' "$*" >> "$STUB_LOG"
if [[ "${STUB_FAIL_HM_RELINK:-0}" == 1 ]]; then
  ln -sfn "$BATS_TEST_TMPDIR/hm-out" "$HOME/.local/state/nix/profiles/home-manager-2-link"
  ln -sfn home-manager-2-link "$HOME/.local/state/nix/profiles/home-manager"
fi
echo "error: switch exploded" >&2
exit 1
STUB
  chmod +x "$STUBS/home-manager"
}

# Give $FAKE a bare upstream with one new commit that changes the updater: the
# new updater announces itself in $STUB_LOG, so a run of it is observable.
fake_upstream_with_new_updater() {
  local branch; branch="$(git -C "$FAKE" branch --show-current)"
  cp -a "$BATS_FILE_TMPDIR/upstream/." "$BATS_TEST_TMPDIR"
  git -C "$BATS_TEST_TMPDIR/other" remote set-url origin "$BATS_TEST_TMPDIR/origin.git"
  git -C "$FAKE" remote add origin "$BATS_TEST_TMPDIR/origin.git"
  # As after a push of the first commit.
  git -C "$FAKE" update-ref "refs/remotes/origin/$branch" HEAD
  git -C "$FAKE" branch -q --set-upstream-to="origin/$branch" "$branch"
}

# make_upstream REPO DIR: origin.git and a clone of it, one commit newer than REPO.
make_upstream() {
  git clone -q --bare "$1" "$2/origin.git"
  git clone -q "$2/origin.git" "$2/other"
  sed -i '0,/^set -uo pipefail$/s//set -uo pipefail\nprintf "updater-version=2 reexec=%s\\n" "${SYS_UPDATE_REEXEC-unset}" >> "$STUB_LOG"/' \
    "$2/other/ops/update-all.sh"
  git -C "$2/other" -c user.email=t@t -c user.name=t commit -q -am "newer updater"
  git -C "$2/other" push -q origin HEAD
}
