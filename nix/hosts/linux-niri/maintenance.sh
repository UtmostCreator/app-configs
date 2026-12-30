#!/usr/bin/env bash
# TODO(niri-trial): pending test and removal, see T-0032.
# Invoked by the four commands in maintenance.nix, as the installed user.
set -euo pipefail

usage() {
  cat <<'HELP'
sys-install [--dry-run]           Build the Niri system for this storage profile
sys-readiness                     Verify the booted system and show open user setup steps
sys-readiness SYSTEM REVISION     Verify the install receipt
sys-update                        Show current system generation and checkout
sys-update --upgrade              Fetch newer pinned versions, build them, commit flake.lock
sys-update --apply                Stage the clean checkout for the next boot
sys-update-log                    Show the log of the newest update, upgrade or rollback
sys-update rollback GENERATION    Select that generation once at next boot
sys-cleanup [--apply]             Report or clean caches, retaining generations
--dry-run (sys-update, sys-cleanup)  Change nothing; wins over every other flag
HELP
}

die() { printf 'FAIL  %s\n' "$*" >&2; exit 1; }

# The active system may be a child of the system profile. Match closures so
# the same command works with either base graphics or any named specialisation.
variant_of() {
  local base=$1 running=$2 item
  if [[ $base == "$running" ]]; then printf '\n'; return; fi
  for item in "$base"/specialisation/*; do
    if [[ -L $item && $(readlink -e "$item") == "$running" ]]; then
      basename "$item"
      return
    fi
  done
  return 1
}

variant_system() {
  local base=$1 variant=$2 dir
  dir=$(readlink -e "${base}${variant:+/specialisation/$variant}") && [[ -x $dir/init ]] || return 1
  printf '%s\n' "$dir"
}

# The pinned systemd-boot builder writes the generation number as the BLS
# version and the closure in the init option. A display title can span
# generations. nixpkgs has changed this format before; the storage rehearsal
# guest runs sys-update rollback against the real builder to catch the next.
entry_id() {
  local target=$1 generation=$2
  jq -er --arg init "init=$target/init" --arg generation "$generation" '
    [.[] | select(
      (.id // "" | test("^nixos-[a-zA-Z0-9._-]+\\.conf$")) and
      (.version // "") == $generation and
      (.options // "" | split(" ") | index($init) != null)
    ) | .id] | if length == 1 then .[0] else error("no unique matching NixOS boot entry") end'
}

# Keep the working entry selected while an update writes boot files.
# "preferred" comes before "default" and is the one that systemd-boot skips
# after the tries of an entry are used up. So the working entry gets both, and
# at the end only "preferred" moves to the new system: if that fails to start
# three times, the computer starts the working entry again (T-0103).
pin_entry() {
  sudo bootctl --esp-path=/boot set-default "$1" && sudo bootctl --esp-path=/boot set-preferred "$1"
}

# True when every try of that generation's entry for this system was used up.
start_failed() {
  jq -e --arg id "$1" 'any(.[]; .id == $id and .triesLeft == 0)' >/dev/null
}

entries() { sudo bootctl --esp-path=/boot --json=short list; }

# Flake output for the storage profile a system closure names; pass '' for
# the running system. ext4 systems carry no marker (ADR-0051).
storage_output() {
  local marker=$1/etc/app-configs/storage-profile
  if [[ ! -e $marker && ! -L $marker ]]; then echo linux-niri; return; fi
  [[ $(cat "$marker") == btrfs ]] || return 1
  echo linux-niri-btrfs
}

boot_free_mib() { df --output=avail -B1M /boot | tail -n1 | tr -d ' '; }

# Nothing removes old boot files on this host, and one update can add about
# 72 MB (two initrds and a kernel). Stop before building, not halfway through.
require_boot_space() {
  local free
  free=$(boot_free_mib) && [[ $free =~ ^[0-9]+$ ]] || die 'Cannot read the free space on /boot. Nothing was changed.'
  (( free >= 200 )) || die "Only $free MB free on /boot; an update needs 200. Nothing was changed. Next: remove one old system generation, never the running or last verified one (ADR-0063)."
}

clean_revision() {
  local changes
  changes=$(git -C "$1" status --porcelain --untracked-files=normal) || return 1
  [[ -z $changes ]] || { printf 'Review and commit checkout changes before staging.\n' >&2; return 1; }
  git -C "$1" rev-parse --verify HEAD
}

# What an update would change, before anything is staged. Never decides the result.
package_changes() {
  printf 'INFO  Package changes, installed system -> this build:\n'
  nix store diff-closures "$1" "$2" 2>/dev/null ||
    printf 'INFO  The package changes could not be listed.\n'
}

# sys-update --upgrade. Needs: a clean checkout on main and the network.
# May change: nix/flake.lock, and one commit that holds only that file.
# Must stay true: the lock is committed only when the system builds with it;
# in every other case the lock file is put back. Nothing is installed here.
upgrade_lock() {
  local repo=$1 installed=$2 output candidate start
  start=$(clean_revision "$repo") || die 'The checkout has changes. Nothing was changed.'
  [[ $(git -C "$repo" symbolic-ref --short HEAD 2>/dev/null) == main ]] ||
    die 'Switch the checkout to main first. Nothing was changed.'
  output=$(storage_output '') || die 'Unknown storage profile on this system.'
  put_back() { git -C "$repo" restore --source=HEAD --staged --worktree -- nix/flake.lock; }
  trap 'put_back; die "Interrupted. The lock file was put back; nothing else was changed."' INT TERM
  nix flake update --flake "$repo/nix" ||
    { put_back; die 'The newer versions could not be fetched. The lock file was put back; nothing else was changed.'; }
  if git -C "$repo" diff --quiet -- nix/flake.lock; then
    trap - INT TERM
    echo 'PASS  The pinned versions are already the newest. Nothing was changed.'
    return
  fi
  candidate=$(awake nix build --no-write-lock-file --max-jobs 1 --cores 2 --no-link --print-out-paths \
    "$repo/nix#nixosConfigurations.$output.config.system.build.toplevel") ||
    { put_back; die 'The system does not build with the newer versions. The lock file was put back; nothing else was changed.'; }
  package_changes "$installed" "$candidate"
  # The build is long. Commit only onto the checkout that was checked.
  [[ $(git -C "$repo" rev-parse HEAD) == "$start" &&
    $(git -C "$repo" symbolic-ref --short HEAD 2>/dev/null) == main ]] ||
    { put_back; die 'The checkout changed during the build. The lock file was put back; nothing else was changed.'; }
  # From here an interruption must not claim that nothing changed.
  trap - INT TERM
  git -C "$repo" commit -q -m 'chore(nix): update flake.lock' -- nix/flake.lock ||
    { put_back; die 'The lock file could not be committed. It was put back; nothing else was changed.'; }
  printf 'PASS  flake.lock updated and committed as %s. Nothing is installed yet.\n' \
    "$(git -C "$repo" rev-parse --short HEAD)"
  printf '      Install it: sys-update --apply\n'
}

# A long build or the boot-file write must not be cut off by sleep or a closed
# lid. The flags are those of librephoenix/nixos-config
# (modules/system/phoenix/default.nix at 7b11edde). Shutdown stays possible.
awake() {
  systemd-inhibit --what=sleep:idle:handle-lid-switch --who=sys-update \
    --why='A system update is running' "$@"
}

stage_update() {
  local repo=$1 base=$2 variant=$3 running=$4 generation=$5 profile=$6
  local revision flake path expected target old_id new_id current new_gen manifest failure_message
  local staged output kept_id rebuilt=1 booted failed_id
  local unread='The boot entries could not be read; the reason is above. Nothing was changed.
      if sudo got no password in time, run again and stay near for the question: sys-update --apply'
  staged=$(readlink -e "$profile")
  revision=$(clean_revision "$repo") || return 1
  output=$(storage_output '') || die 'Unknown storage profile on this system.'
  app-configs-verify-first-boot --storage-only || die 'Storage verification failed.'
  require_boot_space
  path=$(jq -nr --arg path "$repo" '$path | split("/") | map(@uri) | join("/")')
  flake="git+file://$path?dir=nix&rev=$revision"
  expected=$(awake nix build --no-update-lock-file --no-write-lock-file --max-jobs 1 --cores 2 --no-link --print-out-paths \
    "$flake#nixosConfigurations.$output.config.system.build.toplevel") ||
    die 'The system could not be built; the reason is above. Nothing was changed.'
  # sys-update never changes the filesystem layout under a running system.
  [[ $(storage_output "$expected") == "$output" ]] ||
    die 'The candidate belongs to another storage profile. Nothing was changed.'
  target=$(variant_system "$expected" "$variant") || die 'Candidate lacks the booted specialisation or init.'
  if [[ $staged != "$base" && $staged != "$expected" ]]; then
    # After a fallback the failed system is still the profile. A corrected
    # build may replace it; one that was never tried may not.
    manifest=$(entries) || die "$unread"
    if ! failed_id=$(entry_id "$(variant_system "$staged" "$variant")" "$(generation_number "$profile")" <<< "$manifest") ||
      ! start_failed "$failed_id" <<< "$manifest"; then
      die 'A different system is already staged. Restart into it, or inspect bootctl list before updating.'
    fi
    printf 'INFO  Generation %s failed to start. This build replaces it.\n' "$(generation_number "$profile")"
  fi
  if [[ $staged == "$base" && $expected == "$base" ]]; then
    echo 'PASS  This revision already builds the installed system.'
    return
  fi
  package_changes "$base" "$expected"
  # Recheck after the potentially long build, before any privileged operation.
  app-configs-verify-first-boot --storage-only || die 'Storage verification failed.'
  [[ $(readlink -e "$profile") == "$staged" ]] || die 'System profile changed during build.'
  manifest=$(entries) || die "$unread"
  # Several generations can hold the same system. Use the one that was booted.
  booted=$(jq -r --arg init "init=$running/init" '
    [.[] | select(.isSelected and (.options // "" | split(" ") | index($init) != null)) | .version // ""] |
    .[0] // ""' <<< "$manifest")
  if [[ $booted =~ ^[1-9][0-9]*$ && $(variant_system "$profile-$booted-link" "$variant") == "$running" ]]; then
    generation=$booted
  fi
  old_id=$(entry_id "$running" "$generation" <<< "$manifest") ||
    die 'Cannot find the boot entry of the running system. Nothing was changed.'
  jq -e --arg id "$old_id" 'any(.[]; .id == $id and .isSelected)' <<< "$manifest" >/dev/null ||
    die 'Cannot confirm the selected boot entry.'
  failure_message='Staging incomplete. Inspect bootctl list, then retry the same revision.'
  # nixos-rebuild moves the profile before it writes the boot files. If that
  # second step failed, a retry has to run it again.
  if [[ $staged == "$base" ]] ||
    ! entry_id "$target" "$(generation_number "$profile")" <<< "$manifest" >/dev/null 2>&1; then
    # A new installation leaves the plain variant as the default, also when the
    # owner started nvidia-open. Same generation, same system: pinning the
    # running variant below loses nothing. An entry whose tries are used up is
    # still listed as the default, although it is skipped: not a choice either.
    # Any other difference is one.
    jq -e --arg id "$old_id" --arg generation "$generation" --arg init "init=$base/init" '
      any(.[]; .isDefault and (.id == $id or .triesLeft == 0 or
        ((.version // "" | tostring) == $generation and
         (.options // "" | split(" ") | index($init) != null))))' <<< "$manifest" >/dev/null ||
      die 'Selected and default boot entries differ. Nothing was changed.
      Usual cause: you started another entry than the default from the boot menu.
      look: sudo bootctl --esp-path=/boot list
      if the running system is the one to keep, run: sudo bootctl --esp-path=/boot set-preferred @current
      then run: sys-update --apply'
    # Pin the working entry before changing the system profile or loader.conf.
    pin_entry "$old_id" || die 'Could not preserve the working boot entry.'
    printf 'INFO  Rollback entry: %s (generation %s)\n' "$old_id" "$generation"
    awake nixos-rebuild boot --sudo --max-jobs 1 --cores 2 --no-update-lock-file --no-write-lock-file --flake "$flake#$output" || rebuilt=0
    # The builder names an entry after its content, which includes the change
    # date of the store folder. So the rebuild can rename the working entry.
    manifest=$(entries) || die "$failure_message"
    kept_id=$(entry_id "$running" "$generation" <<< "$manifest") || die "$failure_message"
    if [[ $kept_id != "$old_id" ]] &&
      jq -e --arg id "$old_id" 'any(.[]; .isDefault and .id != $id) | not' <<< "$manifest" >/dev/null; then
      pin_entry "$kept_id" || die 'Could not preserve the working boot entry.'
      printf 'INFO  Rollback entry: %s (generation %s)\n' "$kept_id" "$generation"
    fi
    (( rebuilt )) || die "$failure_message"
  fi
  current=$(readlink -e "$profile")
  [[ $current == "$expected" ]] || die 'The staged system differs from the reviewed build.'
  new_gen=$(generation_number "$profile")
  manifest=$(entries) || die "$failure_message"
  new_id=$(entry_id "$target" "$new_gen" <<< "$manifest") || die "$failure_message"
  if start_failed "$new_id" <<< "$manifest"; then
    die "This build already failed to start three times, so it is not selected again. The working system stays selected.
      If you only switched off at the disk passphrase, start it once more: sys-update rollback $new_gen
      Otherwise correct the cause and commit it, then run: sys-update --apply"
  fi
  # Only resume the exact requested build, while either the old entry or the
  # requested one is default. Preserve deliberate boot choices by the operator.
  jq -e --arg old "$old_id" --arg kept "${kept_id:-$old_id}" --arg next "$new_id" '
    any(.[]; .id == $old and .isSelected) and
    any(.[]; (.id == $kept or .id == $next) and .isDefault)
  ' <<< "$manifest" >/dev/null || die 'The boot selection changed. Review bootctl list.'
  sudo bootctl --esp-path=/boot set-preferred "$new_id" || die "$failure_message"
  entries | jq -e --arg id "$new_id" 'any(.[]; .id == $id and .isDefault)' >/dev/null ||
    die 'Could not verify the EFI default. Review bootctl list before rebooting.'
  printf 'PASS  Staged generation %s (%s), commit %s\n' "$new_gen" "${variant:-base}" "$revision"
  printf '      Reboot when ready. If it misses the login screen three times, generation %s starts again by itself.\n' "$generation"
  printf '      Recovery by hand: sys-update rollback %s\n' "$generation"
}

generation_number() {
  local link
  link=$(readlink "$1") || return 1
  [[ ${link##*/} =~ ^system-([0-9]+)-link$ ]] || return 1
  printf '%s\n' "${BASH_REMATCH[1]}"
}

# What niri-setup leaves open, asked again on each run. Read-only: every probe
# is the check of the step itself, and its output is never shown, because it can
# hold names of accounts and files. The exit status stays that of the system.
user_setup() {
  local repo=$1 name need state list
  local -a done_steps=() required=() optional=() unknown=()
  probe() { timeout 20 "$@" </dev/null >/dev/null 2>&1; }
  # Each answers 0 = done, 1 = open, anything else = could not be checked.
  dotfiles_state() (
    # shellcheck source=/dev/null
    source "$repo/ops/lib/chezmoi-source.sh" 2>/dev/null || exit 2
    chezmoi_source_set "$repo"
    probe chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} verify && exit 0
    # verify fails for a difference and for an error; only status tells them apart.
    probe chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} status --no-tty && exit 1
    exit 2
  )
  extensions_state() {
    local out
    out=$(timeout 20 bash "$repo/ops/vscode-extensions.sh" --dry-run </dev/null 2>/dev/null) || return 2
    # The dry run also ends with 0 when there is no VS Code to ask.
    case $out in
      *' already installed'*) return 0 ;;
      *'would install '*) return 1 ;;
      *) return 2 ;;
    esac
  }
  github_state() {
    probe gh auth status --hostname github.com && return 0
    command -v gh >/dev/null || return 2
    # Without network the status fails too, although a login is stored.
    if probe gh auth token --hostname github.com; then return 2; else return 1; fi
  }
  while IFS='|' read -r need name list; do
    state=0
    # shellcheck disable=SC2086 # a function, or bash with one script and a flag
    case $list in
      ops/*) if [[ -f $repo/${list%% *} ]]; then probe bash "$repo/"$list || state=$?; else state=2; fi ;;
      *) "$list" || state=$? ;;
    esac
    case $state:$need in
      0:*) done_steps+=("$name") ;;
      1:required) required+=("$name") ;;
      1:*) optional+=("$name") ;;
      *) unknown+=("$name") ;;
    esac
  done <<'STEPS'
required|dotfiles|dotfiles_state
required|Git hooks|ops/install-git-hooks.sh --check
required|QMD|ops/install-qmd.sh --check
optional|VS Code extensions|extensions_state
optional|GitHub login|github_state
STEPS
  joined() { local all; printf -v all '%s, ' "$@"; printf '%s' "${all%, }"; }
  (( ! ${#done_steps[@]} )) || printf 'PASS  User setup, done: %s\n' "$(joined "${done_steps[@]}")"
  (( ! ${#required[@]} )) || printf 'WARN  User setup, required and still open: %s. Run: niri-setup\n' "$(joined "${required[@]}")"
  (( ! ${#optional[@]} )) || printf 'INFO  User setup, optional and still open: %s. Run: niri-setup\n' "$(joined "${optional[@]}")"
  (( ! ${#unknown[@]} )) || printf 'UNKNOWN  User setup, not checked: %s\n' "$(joined "${unknown[@]}")"
  [[ -n ${NIRI_SOCKET:-} ]] || echo 'INFO  The desktop was not checked: run sys-readiness inside Niri'
}

main() {
  local cmd=$1 repo="$HOME/Projects/app-configs" profile=/nix/var/nix/profiles/system
  local generation base running variant target id revision parent lock_fd running_output target_output run_log
  local dry=0 arg args=()
  shift
  # --dry-run is taken in any position. sys-install keeps its own.
  if [[ $cmd == update || $cmd == cleanup ]]; then
    for arg; do
      case $arg in
        --dry-run) dry=1 ;;
        *) args+=("$arg") ;;
      esac
    done
    if (( dry )); then
      set -- ${args[@]+"${args[@]}"}
    fi
  fi
  case ${1:-} in -h|--help) usage; return;; esac
  [[ $EUID != 0 && -r /etc/app-configs/linux-niri && ! -e /etc/app-configs/linux-niri-toplevel ]] ||
    die 'Run as the normal user on the installed linux-niri system.'
  if [[ $cmd == cleanup && " $* " == *' --gc '* ]]; then
    printf 'FAIL  sys-cleanup  --gc could delete the only working system here\n      run: sys-cleanup\n' >&2
    return 2
  fi
  # A dry run is the command without --apply.
  if (( dry )) && [[ $# == 1 && $1 == --apply ]]; then shift; fi
  case "$cmd:$#:${1:-}" in
    install:0:|install:1:--dry-run) exec bash "$repo/ops/install.sh" --host linux-niri "$@" ;;
    cleanup:0:|cleanup:1:--apply) exec bash "$repo/ops/cleanup.sh" "$@" ;;
    readiness:0:)
      revision=$(/run/booted-system/sw/bin/nixos-version --configuration-revision)
      local status=0
      app-configs-verify-first-boot --current-profile "$revision" || status=$?
      user_setup "$repo"
      return "$status" ;;
    readiness:2:*) exec app-configs-verify-first-boot "$@" ;;
    update:0:|update:1:--apply|update:1:--upgrade|update:2:rollback) ;;
    *) usage >&2; return 2 ;;
  esac
  generation=$(generation_number "$profile") || die 'Cannot identify the system profile generation.'
  base=$(readlink -e "$profile")
  running=$(readlink -e /run/booted-system)
  if [[ $# == 0 ]]; then
    printf 'Booted system: %s\nSystem profile (generation %s): %s\n' "$running" "$generation" "$base"
    git -C "$repo" status --short --branch
    if (( dry )); then echo 'INFO  Dry run: nothing was changed.'; fi
    return
  fi
  if (( ! dry )); then
    [[ -n ${XDG_RUNTIME_DIR:-} && -d $XDG_RUNTIME_DIR && -O $XDG_RUNTIME_DIR ]] ||
      die 'Run from a normal logged-in user session.'
    exec {lock_fd}>>"$XDG_RUNTIME_DIR/app-configs-maintenance.lock"
    flock -n "$lock_fd" || die 'Another Niri maintenance command is active.'
    # sys-update-log shows the newest of these. Private: it names store paths.
    # A home that cannot be written must not stop a rollback, or hide the
    # storage fault that the checks below report.
    run_log="${SYS_UPDATE_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/sys-update}/runs"
    if (umask 077; mkdir -p "$run_log" && : > "$run_log/$(date -u +%Y%m%dT%H%M%SZ).log") 2>/dev/null; then
      run_log=$(printf '%s\n' "$run_log"/*.log | tail -n 1)
      exec > >(tee -a "$run_log") 2>&1
    else
      printf 'WARN  This run has no log: %s cannot be written.\n' "$run_log" >&2
    fi
  fi
  if [[ $1 == --upgrade ]]; then
    if (( dry )); then
      echo 'INFO  Would fetch newer pinned versions, build the system with them and commit nix/flake.lock.'
      echo 'INFO  Dry run: nothing was changed.'
      return
    fi
    upgrade_lock "$repo" "$running"
    return
  fi
  # A staged profile or a one-shot rollback may differ from the booted one.
  # Resolve the origin of the working closure from retained system generations.
  if ! variant=$(variant_of "$base" "$running"); then
    base=''
    for parent in "$profile"-*-link; do
      [[ -L $parent ]] || continue
      if variant=$(variant_of "$(readlink -e "$parent")" "$running"); then
        base=$(readlink -e "$parent")
        [[ ${parent##*/} =~ ^system-([0-9]+)-link$ ]] || die 'Invalid system generation link.'
        generation=${BASH_REMATCH[1]}
        break
      fi
    done
    [[ -n $base ]] || die 'Cannot identify the booted generation and variant.'
  fi
  if [[ $1 == rollback ]]; then
    [[ $2 =~ ^[1-9][0-9]*$ && -L $profile-$2-link ]] || die 'Choose an existing numeric generation.'
    target=$(variant_system "$profile-$2-link" "$variant") || die 'That generation lacks the booted variant.'
    running_output=$(storage_output "$running") || die 'Unknown storage profile on the booted system.'
    target_output=$(storage_output "$target") || die 'Unknown storage profile on that generation.'
    [[ $target_output == "$running_output" ]] || die 'That generation belongs to another storage profile. Nothing was changed.'
    if (( dry )); then
      printf 'INFO  Would select generation %s (%s) for the next boot.\n' "$2" "${variant:-base}"
      echo 'INFO  Dry run: nothing was changed. Storage and the boot entry were not checked.'
      return
    fi
    app-configs-verify-first-boot --storage-only || die 'Storage verification failed.'
    id=$(entries | entry_id "$target" "$2") || die 'Cannot resolve that rollback entry.'
    sudo bootctl --esp-path=/boot set-oneshot "$id" ||
      die "Generation $2 could not be selected; the reason is above. Check: sudo bootctl --esp-path=/boot list"
    printf 'PASS  Generation %s (%s) selected for the next boot only.\n' "$2" "${variant:-base}"
    return
  fi
  stage_update "$repo" "$base" "$variant" "$running" "$generation" "$profile"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then main "$@"; fi
