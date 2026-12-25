#!/usr/bin/env bats
# bats file_tags=component:update,risk:critical
#
# Precheck failures stop package and configuration updates. Apply can already
# have acquired a lock and created run state.

bats_require_minimum_version 1.5.0

# The repository copy is made and committed once; every test gets its own copy.
setup_file() {
  local root tpl="$BATS_FILE_TMPDIR/repo" HOME="$BATS_FILE_TMPDIR/home"
  root="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  mkdir -p "$HOME" "$tpl/nix"
  cp -a "$root/ops" "$tpl/ops"
  printf '{}\n' > "$tpl/nix/flake.lock"
  printf '{ outputs = _: { }; }\n' > "$tpl/nix/flake.nix"
  git -C "$tpl" init -q
  git -C "$tpl" add -A
  git -C "$tpl" -c user.email=t@t -c user.name=t commit -q -m init
  git -C "$tpl" repack -adq
}

setup() {
  REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
  # The --apply runs below rely on the preflight stopping; keep the real HOME
  # out of reach in case one ever gets further.
  export HOME="$BATS_TEST_TMPDIR/home"; mkdir -p "$HOME"
  export SYS_UPDATE_STATE_DIR="$BATS_TEST_TMPDIR/state"
  export NO_COLOR=1
  # Home Manager's profile directory is looked up under XDG_STATE_HOME, then
  # under NIX_STATE_DIR; point both into the sandbox so the real ones never
  # decide a result (the second holds a per-user profile directory).
  export XDG_STATE_HOME="$BATS_TEST_TMPDIR/xdg-state"
  export NIX_STATE_DIR="$BATS_TEST_TMPDIR/nix-state"
  # No NixOS system unless a test makes one: never read this computer's.
  export SYS_UPDATE_SYSTEM_ROOT="$BATS_TEST_TMPDIR/system"
  mkdir -p "$NIX_STATE_DIR/profiles/per-user/${USER:-$(id -un)}"
  FAKE="$BATS_TEST_TMPDIR/repo"
  cp -a "$BATS_FILE_TMPDIR/repo" "$FAKE"
  # The host and the tools are the same on every computer. No check before an
  # update may call nix or home-manager: a call is logged and fails.
  export HOST_PROFILE=linux-cli TOOL_CALLS="$BATS_TEST_TMPDIR/tool-calls"
  local t; mkdir -p "$BATS_TEST_TMPDIR/tools"
  for t in nix home-manager; do
    printf '#!/bin/sh\necho "%s $*" >> "$TOOL_CALLS"\nexit 64\n' "$t" > "$BATS_TEST_TMPDIR/tools/$t"
  done
  chmod +x "$BATS_TEST_TMPDIR/tools/"*
  stub_chezmoi
  PATH="$BATS_TEST_TMPDIR/tools:$STUBS:$PATH"
}

nothing_called() { [ ! -e "$TOOL_CALLS" ] || { cat "$TOOL_CALLS"; return 1; }; }

dirty_it() {
  printf 'local edit\n' > "$FAKE/nix/flake.lock"
  printf 'scratch\n' > "$FAKE/untracked"
}

@test "a dirty worktree aborts before anything is mutated" {
  dirty_it
  run bash "$FAKE/ops/update-all.sh" --apply --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"uncommitted"* ]]
  [[ "$output" == *"stopped before"* ]]
  # the offending files are still exactly as they were
  [ "$(cat "$FAKE/nix/flake.lock")" = "local edit" ]
  [ "$(cat "$FAKE/untracked")" = scratch ]
  nothing_called
}

@test "the abort names both the fix and the override" {
  dirty_it
  run bash "$FAKE/ops/update-all.sh" --apply --yes
  [[ "$output" == *"diff --binary HEAD -- <your files> > <private dir>/wip.patch"* ]]
  [[ "$output" == *"restore --staged --worktree -- <your files>"* ]]
  # Without the paths, commit would take what another session has staged.
  [[ "$output" == *'commit -m "chore(config): local changes" -- <your files>'* ]]
  # Another session may own some of the changes: no advice may touch them all.
  [[ "$output" == *"only the files you changed"* ]]
  [[ "$output" != *"commit -am"* ]]
  [[ "$output" != *"--worktree -- ."* ]]
  [[ "$output" == *"untracked files must be moved aside or committed by hand"* ]]
  [[ "$output" != *"stash push"* ]]
  [[ "$output" == *"status"* ]]
  [[ "$output" == *"--allow-dirty"* ]]
}

@test "the abort lists the changed paths so the cause is visible" {
  dirty_it
  run bash "$FAKE/ops/update-all.sh" --apply --yes
  [[ "$output" == *"Changed:"* ]]
  [[ "$output" == *"M nix/flake.lock"* ]]
  [[ "$output" == *"?? untracked"* ]]
}

@test "the changed-path list is capped with a count of the rest" {
  for i in $(seq 1 15); do printf 'x\n' >"$FAKE/scratch-$i"; done
  run bash "$FAKE/ops/update-all.sh" --apply --yes
  [ "$(grep -c '?? scratch-' <<<"$output")" -eq 10 ]
  [[ "$output" == *"and 5 more"* ]]
}

@test "--allow-dirty converts the gate into a warning" {
  dirty_it
  run bash "$FAKE/ops/update-all.sh" --allow-dirty
  [ "$status" -eq 0 ]
  [[ "$output" != *"stopped before"* ]]
  [[ "$output" == *"1 modified"* ]]
  [[ "$output" == *"1 untracked"* ]]
}

@test "the repository is reported by its canonical path" {
  ln -s "$FAKE" "$BATS_TEST_TMPDIR/alias"
  run bash "$BATS_TEST_TMPDIR/alias/ops/update-all.sh"
  [[ "$output" == *"$(cd "$FAKE" && pwd -P)"* ]]
}

@test "report mode is the default and mutates nothing" {
  run bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"would run: nix flake update"* ]]
  [[ "$output" == *"Report only"* ]]
  nothing_called
  [ ! -e "$SYS_UPDATE_STATE_DIR" ]
  [ -z "$(git -C "$FAKE" status --porcelain)" ]
}

@test "an unknown flag is rejected before any work starts" {
  run bash "$FAKE/ops/update-all.sh" --definitely-not-a-flag
  [ "$status" -eq 2 ]
  [[ "$output" == *"unknown argument: --definitely-not-a-flag"* ]]
  [[ "$output" != *"SYSTEM UPDATE"* ]]
}

@test "--allow-dirty still stops on untracked files under nix/ (Git-backed flakes omit them)" {
  mkdir -p "$FAKE/nix/modules"; printf '{ }\n' > "$FAKE/nix/modules/new.nix"
  run bash "$FAKE/ops/update-all.sh" --apply --yes --allow-dirty
  [ "$status" -eq 1 ]
  [[ "$output" == *"if these are yours, run: git -C "*" add -- nix/modules/new.nix"* ]]
  [[ "$output" == *"stopped before"* ]]
  nothing_called
}

@test "under bats a clean apply against the real HOME is refused before mutation" {
  outside="${BATS_RUN_TMPDIR:-/tmp}/outside-home-$$"
  mkdir -p "$outside"
  run env HOME="$outside" bash "$FAKE/ops/update-all.sh" --apply --yes
  [ "$status" -eq 3 ]
  [[ "$output" == *"refusing to apply from a bats test"* ]]
  [ -z "$(ls -A "$outside")" ]   # no snapshot or state written there
}

# A chezmoi stub for the managed-files gate: `status` prints $CHEZMOI_STATUS,
# `source-path` names a modify_ source for each target listed in
# $CHEZMOI_MODIFY_TARGETS and a plain source for everything else.
stub_chezmoi() {
  STUBS="$BATS_TEST_TMPDIR/bin"
  mkdir -p "$STUBS"
  cat > "$STUBS/chezmoi" <<'STUB'
#!/usr/bin/env bash
# Strip --source before dispatch. Unconfigured calls require it except for a
# bare source-path probe.
_src=0 _a=()
for _x in "$@"; do if [[ "$_x" == --source=* ]]; then _src=1; else _a+=("$_x"); fi; done
set -- ${_a[@]+"${_a[@]}"}
# a plain source-path answers like real chezmoi: the default path, rc 0, directory missing
if [[ "$*" == source-path && "$_src" == 0 ]]; then echo "$HOME/.local/share/chezmoi"; exit 0; fi
if [[ "${CHEZMOI_UNCONFIGURED:-1}" == 1 && "$_src" == 0 ]]; then
  echo "stat $HOME/.local/share/chezmoi: no such file or directory" >&2
  exit 1
fi
case "$1" in
  status) [[ -n "${CHEZMOI_STATUS:-}" ]] && printf '%s\n' "$CHEZMOI_STATUS" ;;
  target-path) [[ $# -eq 1 ]] && printf '%s\n' "$HOME" ;;
  source-path)
    shift
    for t in "$@"; do
      rel="${t#"$HOME"/}" base="${t##*/}" src="dot_${base#.}"
      for m in ${CHEZMOI_MODIFY_TARGETS:-}; do [[ "$rel" == "$m" ]] && src="modify_${base}.tmpl"; done
      printf '/src/%s/%s\n' "$(dirname "$rel")" "$src"
    done ;;
esac
exit 0
STUB
  chmod +x "$STUBS/chezmoi"
}

@test "a hand-edited plain managed file is reported as a conflict" {
  export CHEZMOI_STATUS='MM .gitconfig'
  run bash "$FAKE/ops/update-all.sh"
  [[ "$output" == *"1 of yours, edited, deleted or never written by chezmoi: .gitconfig"* ]]
}

@test "a modify_ target is not a conflict: chezmoi merges it without prompting" {
  export CHEZMOI_STATUS='MM .claude/settings.json'
  export CHEZMOI_MODIFY_TARGETS='.claude/settings.json'
  run bash "$FAKE/ops/update-all.sh"
  [[ "$output" != *"of yours, edited, deleted"* ]]
  [[ "$output" == *"managed files"*"no conflicting local edits"* ]]
}

@test "a managed file deleted by hand is a conflict: chezmoi apply would stop there" {
  export CHEZMOI_STATUS='DA .gitconfig'
  run bash "$FAKE/ops/update-all.sh"
  [[ "$output" == *"1 of yours, edited, deleted or never written by chezmoi: .gitconfig"* ]]
}

# On macOS chezmoi manages files under "Library/Application Support".
@test "several hand-edited files: the printed chezmoi commands name all of them and can be pasted" {
  export CHEZMOI_STATUS=$'MM .bashrc\nMM Library/Application Support/app.json\nMM .zshrc'
  run bash "$FAKE/ops/update-all.sh" --apply --yes
  [ "$status" -eq 1 ]
  local line verb
  for verb in diff apply; do
    line="$(grep -oE "chezmoi (--source=[^ ]+ )?$verb .*" <<< "$output")"
    [ "$(wc -l <<< "$line")" -eq 1 ]
    eval "set -- ${line#*"$verb"}"
    [ "$#" -eq 3 ] || { echo "$line"; return 1; }
    [ "$1" = "$HOME/.bashrc" ]
    [ "$2" = "$HOME/Library/Application Support/app.json" ]
    [ "$3" = "$HOME/.zshrc" ]
  done
}

@test "modify_ targets are dropped but plain conflicts beside them still count" {
  export CHEZMOI_STATUS=$'MM .claude/settings.json\nMM .gitconfig\nMM .config/Code/User/settings.json'
  export CHEZMOI_MODIFY_TARGETS='.claude/settings.json .config/Code/User/settings.json'
  run bash "$FAKE/ops/update-all.sh"
  [[ "$output" == *"1 of yours, edited, deleted or never written by chezmoi: .gitconfig"* ]]
  [[ "$output" != *"by chezmoi: .claude"* ]]
  [[ "$output" != *"Code/User/settings.json"*"edited"* ]]
}

# ── T-0010: host detection, PRECHECK contracts, exit codes ──────────────────

@test "S10: a failed host detection stops with exit 4 and shows the reason" {
  run env -u HOST_PROFILE DETECT_HOST_OSRELEASE=/nonexistent DETECT_HOST_PROC_VERSION=/nonexistent \
    bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 4 ]
  [[ "$output" == *"host detection failed"* ]]
  [[ "$output" == *"detect-host"* ]]
  [[ "$output" == *"cannot read kernel release"* ]]
}

@test "S10: a failed host detection never falls back to linux-desktop" {
  run env -u HOST_PROFILE DETECT_HOST_OSRELEASE=/nonexistent DETECT_HOST_PROC_VERSION=/nonexistent \
    bash "$FAKE/ops/update-all.sh" --apply --yes
  [ "$status" -eq 4 ]
  [[ "$output" != *"SYSTEM UPDATE"* ]]
  [ ! -e "$SYS_UPDATE_STATE_DIR/runs" ]
  nothing_called
}

@test "G-02: rollback does not need host detection and reaches its own no-run message" {
  run -1 env -u HOST_PROFILE DETECT_HOST_OSRELEASE=/nonexistent DETECT_HOST_PROC_VERSION=/nonexistent \
    bash "$FAKE/ops/update-all.sh" rollback --yes
  [[ "$output" == *"no recorded run"* ]]
  [[ "$output" != *"host detection failed"* ]]
}

@test "S11: an unsupported HOST_PROFILE is rejected with exit 4" {
  run env HOST_PROFILE=bogus bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 4 ]
  [[ "$output" == *"unsupported HOST_PROFILE: bogus"* ]]
}

@test "an unreadable worktree status stops the update (git state error)" {
  printf 'not an index\n' > "$FAKE/.git/index"
  run bash "$FAKE/ops/update-all.sh" --apply --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"worktree status"* ]]
  [[ "$output" == *"stopped before"* ]]
}

@test "an upstream that is configured but cannot be resolved stops an apply" {
  branch="$(git -C "$FAKE" symbolic-ref --short HEAD)"
  git -C "$FAKE" config "branch.$branch.remote" origin
  git -C "$FAKE" config "branch.$branch.merge" "refs/heads/$branch"
  run bash "$FAKE/ops/update-all.sh" --apply --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"upstream"*"cannot be resolved"* ]]
  [[ "$output" == *"stopped before"* ]]
}

@test "an unresolvable upstream is only a warning in report mode" {
  branch="$(git -C "$FAKE" symbolic-ref --short HEAD)"
  git -C "$FAKE" config "branch.$branch.remote" origin
  git -C "$FAKE" config "branch.$branch.merge" "refs/heads/$branch"
  run bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"upstream"*"cannot be resolved"* ]]
}

@test "a branch with no upstream is information, not a failure" {
  run bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"no upstream"* ]]
}

@test "update-all: --help -> prints exactly the header comment block, with the phases and every exit code (S47)" {
  local script="$FAKE/ops/update-all.sh" line
  local -a header=()
  # the header: the comment lines after the shebang, up to the first non-comment
  while IFS= read -r line; do
    [[ "$line" == "#"* ]] || break
    line="${line#\#}"
    header+=("${line# }")
  done < <(tail -n +2 "$script")
  [ "${#header[@]}" -gt 20 ]
  run bash "$script" --help
  [ "$status" -eq 0 ]
  # bats' $lines collapses blank lines; split the output ourselves
  mapfile -t lines <<<"$output"
  [ "${#lines[@]}" -eq "${#header[@]}" ] || { echo "help has ${#lines[@]} lines, header ${#header[@]}"; return 1; }
  [ "${lines[0]}" = "${header[0]}" ]
  [ "${lines[-1]}" = "${header[-1]}" ]
  [ "$output" = "$(printf '%s\n' "${header[@]}")" ]
  # That header names the phases, the preview, the way back and every exit code (S47).
  local want
  for want in PRECHECK VERIFY rollback --dry-run "Exit codes" "host detection" "holds the lock"; do
    [[ "$output" == *"$want"* ]] || { echo "missing: $want"; return 1; }
  done
  for want in 0 1 2 3 4 5 129 130 131 141 143; do
    grep -Eq "^ +$want +" <<<"$output" || { echo "missing exit code $want"; return 1; }
  done
  nothing_called
}

# -- remembered linux host (T-0044) ------------------------------------------------
# update-all reads the host file through detect-host and warns, in report and in
# apply output, when personal.yaml disagrees. The warning is in the Preflight
# section, before the managed-files check and activation.

host_file_fixture() { # host_file_fixture <value> <hostProfile-line> <gui-line>
  export APP_CONFIGS_HOST_FILE="$BATS_TEST_TMPDIR/cfg/app-configs/host"
  mkdir -p "$(dirname "$APP_CONFIGS_HOST_FILE")" "$FAKE/home/.chezmoidata"
  printf '%s\n' "$1" >"$APP_CONFIGS_HOST_FILE"
  printf 'name: Sentinel\n%s\n%s\n' "$2" "$3" >"$FAKE/home/.chezmoidata/personal.yaml"
  # committed, so the worktree stays clean and the report is not cut short
  git -C "$FAKE" add -A
  git -C "$FAKE" -c user.email=t@t -c user.name=t commit -q -m personal
  unset HOST_PROFILE WSL_DISTRO_NAME
  echo 'Linux version 6.18.33 (b@h) (gcc) #1 SMP' >"$BATS_TEST_TMPDIR/proc-version"
  echo 6.18.33 >"$BATS_TEST_TMPDIR/osrelease"
  export DETECT_HOST_PROC_VERSION="$BATS_TEST_TMPDIR/proc-version" DETECT_HOST_OSRELEASE="$BATS_TEST_TMPDIR/osrelease"
  export DETECT_HOST_WSL_RUN="$BATS_TEST_TMPDIR/no-wsl-run" DETECT_HOST_WSL_INTEROP="$BATS_TEST_TMPDIR/no-wsl-interop"
  mkdir -p "$BATS_TEST_TMPDIR/ubin"
  printf '#!/bin/sh\necho Linux\n' >"$BATS_TEST_TMPDIR/ubin/uname"; chmod +x "$BATS_TEST_TMPDIR/ubin/uname"
  export PATH="$BATS_TEST_TMPDIR/ubin:$PATH"
}

@test "report mode reports the host from the host file (linux-cli)" {
  host_file_fixture linux-cli 'hostProfile: "linux-cli"' 'gui: false'
  run bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"SYSTEM UPDATE · linux-cli"* ]]
  [[ "$output" != *"detected host"* ]]
}

@test "report mode warns about a personal.yaml that disagrees, with values and the fix, and edits nothing" {
  host_file_fixture linux-cli 'hostProfile: "linux-desktop"' 'gui: true'
  local before; before="$(cksum <"$FAKE/home/.chezmoidata/personal.yaml")"
  run bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"SYSTEM UPDATE · linux-cli"* ]]
  [[ "$output" == *"detected host: linux-cli"* ]]
  [[ "$output" == *'hostProfile: "linux-desktop"'* ]]
  [[ "$output" == *"gui: true"* ]]
  [[ "$output" == *'set hostProfile: "linux-cli" and gui: false'* ]]
  [[ "$output" == *"chezmoi apply"* ]]
  [[ "$output" != *Sentinel* ]]
  [ "$(cksum <"$FAKE/home/.chezmoidata/personal.yaml")" = "$before" ]
}

@test "the warning comes before the chezmoi step in report output" {
  host_file_fixture linux-cli 'hostProfile: "linux-desktop"' 'gui: true'
  run bash "$FAKE/ops/update-all.sh"
  local warn_line chezmoi_line
  warn_line="$(printf '%s\n' "$output" | grep -n 'detected host: linux-cli' | head -n1 | cut -d: -f1)"
  chezmoi_line="$(printf '%s\n' "$output" | grep -n 'would run: chezmoi .*apply' | head -n1 | cut -d: -f1)"
  [ -n "$warn_line" ]
  [ -n "$chezmoi_line" ] || { echo "no chezmoi step line found:"; echo "$output"; return 1; }
  [ "$warn_line" -lt "$chezmoi_line" ]
}

@test "apply mode shows the warning too, before it stops or changes anything" {
  host_file_fixture linux-cli 'hostProfile: "linux-desktop"' 'gui: true'
  dirty_it
  run bash "$FAKE/ops/update-all.sh" --apply --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"detected host: linux-cli"* ]]
  [[ "$output" == *"stopped before"* ]]
  local warn_pos stop_pos
  warn_pos="$(printf '%s' "$output" | grep -bo 'detected host: linux-cli' | head -n1 | cut -d: -f1)"
  stop_pos="$(printf '%s' "$output" | grep -bo 'stopped before' | head -n1 | cut -d: -f1)"
  [ "$warn_pos" -lt "$stop_pos" ]
}

@test "no warning when HOST_PROFILE is set or the host file is absent" {
  host_file_fixture linux-cli 'hostProfile: "linux-desktop"' 'gui: true'
  HOST_PROFILE=linux-cli run bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Report only"* && "$output" != *"detected host"* ]]
  rm -f "$APP_CONFIGS_HOST_FILE"
  run bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Report only"* && "$output" != *"detected host"* ]]
}

@test "managed edits and untracked flake files are reported without mapfile" {
  export CHEZMOI_STATUS='MM folder/file name'
  printf 'enable -n mapfile readarray\n' >"$BATS_TEST_TMPDIR/old-bash"
  touch "$FAKE/nix/extra.nix"
  run env BASH_ENV="$BATS_TEST_TMPDIR/old-bash" bash "$FAKE/ops/update-all.sh" --allow-dirty
  [ "$status" -eq 1 ]
  [[ "$output" == *"nix/extra.nix"* ]]
  [[ "$output" == *"1 of yours, edited, deleted or never written by chezmoi: folder/file name"* ]]
}

# system_of <YYYYMMDD in the running version> <lock date>
system_of() {
  mkdir -p "$SYS_UPDATE_SYSTEM_ROOT/run/current-system" "$SYS_UPDATE_SYSTEM_ROOT/etc/nixos"
  printf '26.11.%s.abc1234' "$1" > "$SYS_UPDATE_SYSTEM_ROOT/run/current-system/nixos-version"
  printf '{"root":"root","nodes":{"root":{"inputs":{"nixpkgs":"nixpkgs"}},"nixpkgs":{"locked":{"lastModified":%s}}}}\n' \
    "$(date -u -d "$2" +%s)" > "$SYS_UPDATE_SYSTEM_ROOT/etc/nixos/flake.lock"
}

@test "system packages older than 30 days: a warning with the page that says how to update" {
  system_of "$(date -u -d '40 days ago' +%Y%m%d)" today
  run bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"  WARN  system packages      40 days old; sys-update does not update them
                             To update: docs/platforms/nixos/rebuild.md"* ]]
  [ -f "$REPO_ROOT/docs/platforms/nixos/rebuild.md" ]
}

@test "system packages up to 30 days old, or no NixOS system: nothing is said" {
  run bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Report only"* ]]
  [[ "$output" != *"system packages"* ]]
  system_of "$(date -u -d '30 days ago' +%Y%m%d)" today
  run bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" != *"system packages"* ]]
}

@test "system packages without a readable date: the age is unknown, and the check goes on" {
  system_of unknown today
  printf 'not json\n' > "$SYS_UPDATE_SYSTEM_ROOT/etc/nixos/flake.lock"
  run bash "$FAKE/ops/update-all.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"  INFO  system packages      age unknown: no date in the system version or in /etc/nixos/flake.lock"* ]]
}
