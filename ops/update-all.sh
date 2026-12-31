#!/usr/bin/env bash
# Update the selected host profile, dotfiles and supporting tools.
#
# An apply takes the update lock and creates run state before PRECHECK.
#
#   PRECHECK  repository, Git state, upstream, tools and disk. Less than 2 GiB
#             free blocks the update; low or unknown space produces a warning.
#   PLAN      what would run (this is all report mode does)
#   PULL      git pull --ff-only; if it brought new commits the run restarts
#             in the pulled script (same lock, run id and log) before anything
#             is snapshotted or configured
#   SNAPSHOT  dotfiles, flake.lock, Home Manager generation (pinned by a GC
#             root), tool versions
#   PREPARE   in a private copy: update pins, check, build, list the changes
#   CONFIRM   declining does not install prepared pins or activate managed files;
#             pulled commits and snapshots remain. A yes installs the pins unless the
#             repository changed meanwhile.
#   ACTIVATE  apply dotfiles, switch and check the profile target.
#             On failure the exit handler attempts guarded pin recovery.
#             Dotfiles or the profile may have changed. Review the run log
#             and use sys-update rollback for the supported recovery steps.
#   VERIFY    browser gate on linux-desktop unless --skip-verify is set.
#             Other profiles have no runtime gate.
#   COMMIT    attempt to commit changed pins after activation and any required
#             runtime gate. Hook installation, hook checks and commit failures
#             currently produce warnings.
#   MAINTAIN  Homebrew on macOS, nix profile, mise and Syncthing ignores
#   CHECKS    managed files, required commands, user services (advisory)
#   CLEANUP   ops/cleanup.sh, including old versions with --gc
#   SUMMARY   package delta, warnings worth acting on, rollback handle
#
# Command output is captured to a run log; the terminal keeps one line per
# step. Failures and --verbose bring the raw text back.
#
# Usage:
#   bash ops/update-all.sh                 # report only (default)
#   bash ops/update-all.sh --apply         # update; asks once, after the build
#   bash ops/update-all.sh --apply --yes   # unattended
#   bash ops/update-all.sh --apply --dry-run   # preview: --dry-run wins
#   bash ops/update-all.sh rollback        # recover supported parts of the last run
#     Restores supported recorded pins and the previous Home Manager generation.
#     Dotfile snapshots and macOS system activation require manual recovery.
#   bash ops/update-all.sh --selection-diff          # what the next --apply would change
#   bash ops/update-all.sh --selection-diff --json   # the same, as one JSON envelope
#
# Flags:
#   --apply           actually update (default is report-only)
#   --dry-run         change nothing: no lock, pull, lock-file change,
#                     activation or cleanup. It wins over --apply in any order
#                     (the wrappers put --apply first), and with rollback it
#                     only shows what would be restored; with --selection-diff
#                     it runs the selection diff instead
#   --yes, -y         skip the question, never a safety check
#   --allow-dirty     update even though the worktree has local changes
#   --no-pull         never fast-forward the repo from its upstream
#   --full-check      nix flake check --all-systems (every platform)
#   --replace=PATH    replace this file of yours, such as --replace=~/.profile. Once
#                     for each file. A file that you wrote or edited is never
#                     replaced without it, also not with --yes. A copy is kept
#   --gc              also remove old Home Manager versions, by count and only
#                     when verified ones are recorded (ops/cleanup.sh --help)
#   --no-cleanup      skip the cleanup phase (same as NO_CLEANUP=1)
#   --skip-verify     skip the VERIFY gate and the CHECKS (the profile target
#                     check still runs)
#   --verbose, -v     mirror command output to the terminal
#   --selection-diff  read-only comparison of the declared state (the committed
#                     profile and your local selection) with what is installed:
#                     what the next --apply would add, remove or change. It
#                     uses temporary files and tools may update caches. It takes
#                     no update lock, skips pull, install and cleanup, and overrides --apply
#                     (so `sys-update --selection-diff` is a diff, although the
#                     wrapper adds --apply). --yes, --no-pull and --verbose are
#                     accepted and ignored; rollback, --replace, --gc,
#                     --allow-dirty, --skip-verify, --full-check and
#                     --no-cleanup are usage errors with it.
#   --json            with --selection-diff only: one JSON envelope on stdout
#                     (changed items only, unchanged ones as counts); the
#                     diagnostics stay on stderr
#
# Exit codes:
#   0    success (warnings allowed); with --selection-diff: in sync
#   1    a failed step, a no to the question or an incomplete rollback; with
#        --selection-diff: nix missing or the declared state does not evaluate
#   2    usage error (unknown argument, or a flag that does not fit)
#   3    refused: bats test running against the real HOME or repository
#   4    host detection failed (set HOST_PROFILE)
#   5    another sys-update holds the lock
#   10   changes pending (--selection-diff only): any add, remove or change
#   11   action required (--selection-diff only): any conflict, an incomplete
#        assessment (a component that is unknown or error, such as missing
#        machine-local data), an unfinished or failed last run
#   129  hung up (SIGHUP)
#   130  interrupted (SIGINT)
#   131  quit (SIGQUIT)
#   141  broken pipe (SIGPIPE)
#   143  terminated (SIGTERM)

set -uo pipefail

# TODO(niri-trial): pending test and removal, see T-0032.
if [[ -e /etc/app-configs/linux-niri ]]; then
  echo "This host uses integrated Home Manager. Run /run/current-system/sw/bin/sys-update." >&2
  exit 2
fi

# Re-exec contract. After a pull that moved HEAD, an apply restarts itself from
# the pulled tree, before any configuration is touched, so the code that runs
# the update is the code that was just fetched:
#   SYS_UPDATE_REEXEC=1 SYS_UPDATE_RUN_ID=<run id> SYS_UPDATE_PULLED_FROM=<old HEAD>
#   ops/update-all.sh <args> --no-pull --yes
# Every version of this script keeps these promises, so an old parent can start
# a new child and the reverse:
#   - the child accepts --no-pull and --yes and the three variables above;
#   - the child never pulls when SYS_UPDATE_REEXEC=1;
#   - the --yes in <args> is the contract's, not the owner's: the child asks
#     its question unless --yes is there twice;
#   - the child adopts the parent's lock (the inherited flock descriptor 9, or
#     the mkdir lock whose owner is this pid and that run id) and its run id,
#     else it is a fresh run;
#   - the child appends to the parent's run log;
#   - the child exits 2 on invalid arguments before changing anything.
# The variables are read once and unset at once, so no step command inherits
# them.
ORIG_ARGS=("$@")
REEXEC_CHILD="${SYS_UPDATE_REEXEC:-}"
PARENT_RUN_ID="${SYS_UPDATE_RUN_ID:-}"
PULLED_FROM="${SYS_UPDATE_PULLED_FROM:-}"
unset SYS_UPDATE_REEXEC SYS_UPDATE_RUN_ID SYS_UPDATE_PULLED_FROM

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
# shellcheck source=ops/lib/update-facts.sh
source "$REPO_ROOT/ops/lib/update-facts.sh"
# shellcheck source=ops/lib/preflight.sh
source "$REPO_ROOT/ops/lib/preflight.sh"
# shellcheck source=ops/lib/state-lock.sh
source "$REPO_ROOT/ops/lib/state-lock.sh"
# shellcheck source=ops/lib/to-disk.sh
source "$REPO_ROOT/ops/lib/to-disk.sh"
# hm-switch.sh also sources profile-conflicts.sh (profile_hm_conflicts).
# shellcheck source=ops/lib/hm-switch.sh
source "$REPO_ROOT/ops/lib/hm-switch.sh"
# shellcheck source=ops/lib/selection.sh
source "$REPO_ROOT/ops/lib/selection.sh"
# shellcheck source=ops/lib/install-record.sh
source "$REPO_ROOT/ops/lib/install-record.sh"
# shellcheck source=ops/lib/update-ui.sh
source "$REPO_ROOT/ops/lib/update-ui.sh"
# shellcheck source=ops/lib/chezmoi-source.sh
source "$REPO_ROOT/ops/lib/chezmoi-source.sh"
# shellcheck source=ops/lib/update-stage.sh
source "$REPO_ROOT/ops/lib/update-stage.sh"
# shellcheck source=ops/update-version-report.sh
source "$REPO_ROOT/ops/update-version-report.sh"

MODE="report"
SUBCOMMAND=""
ASSUME_YES=0
ALLOW_DIRTY=0
DO_PULL=1
FULL_CHECK=0
DO_GC=0
DO_CLEANUP=1
DO_VERIFY=1
VERBOSE=0
SELECTION_DIFF=0
JSON_OUT=0
DRY_RUN=0
DIFF_INCOMPATIBLE=()   # the flags given that --selection-diff refuses
[[ "${NO_CLEANUP:-0}" == 1 ]] && DO_CLEANUP=0

# Started from a Git hook or `rebase --exec`, these would send every Git command
# below, also the one that fills the private copy, to that other repository. The
# last two carry the settings of `git -c`: other hooks, other addresses.
unset GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_PREFIX

STATE_DIR="$(sys_update_state_dir)"
RUN_ID="$(date -u +%Y%m%dT%H%M%SZ)-$$"
# 1 only for a process that created the run record it writes to: report mode,
# rollback and a refused run never write to a run's metadata.
RUN_META_OWNED=0
PREVIOUS_RUN=""
# Where an apply is, for the EXIT handler: precheck, snapshot, prepare,
# activate, verify, commit, maintain, checks, cleanup, summary.
PHASE=precheck
RUN_DIR="$STATE_DIR/runs"
# Everything a run owns is named "<run id>.*"; an adopted run id (re-exec) moves them.
set_run_paths() {
  RUN_LOG="$RUN_DIR/$RUN_ID.log"
  RUN_META="$RUN_DIR/$RUN_ID.meta"
  LOCK_BACKUP="$RUN_DIR/$RUN_ID.flake.lock"
}
set_run_paths
ADOPTED=0      # 1 when this process continues a parent's run after a re-exec
HM_PROFILE_DIR_OK=1
HM_PROFILE="$(selection_hm_profile)" || {
  HM_PROFILE_DIR_OK=0
  HM_PROFILE="${XDG_STATE_HOME:-$HOME/.local/state}/nix/profiles/home-manager"
}
HM_PROFILE_DIR="${HM_PROFILE%/home-manager}"
LOCK_FILE="$STATE_DIR/lock"
LOCK_DIR="$STATE_DIR/lock.d"

# ── lock ────────────────────────────────────────────────────────────────────
# The lock directory coordinates both updaters. The legacy flock descriptor
# supports re-exec from an older updater and is closed by run_step before
# invoking commands that might leave descendants running.

# show_process <pid>: the PID, start time and command, or that it has ended.
show_process() {
  local started
  started="$(ps -p "$1" -o lstart= 2>/dev/null)"
  if [[ -z "$started" ]]; then printf '    pid %s: not running\n' "$1"; return; fi
  printf '    pid %s, started %s\n      %s\n' "$1" "$started" "$(ps -p "$1" -o command= 2>/dev/null | cut -c1-160)"
}

lock_refuse_flock() {
  local pids="" pid
  if have fuser; then pids="$(fuser "$LOCK_FILE" 2>/dev/null)"
  elif have lsof; then pids="$(lsof -t "$LOCK_FILE" 2>/dev/null)"; fi
  {
    printf 'sys-update: another sys-update is running (lock: %s)\n' "$LOCK_FILE"
    if [[ -n "${pids//[[:space:]]/}" ]]; then
      printf '  held by:\n'
      for pid in $pids; do show_process "$pid"; done
    else
      printf '  held by: could not be found out (fuser and lsof are missing, or show no process)\n'
    fi
    printf '  Wait for it to finish; the lock is released when that process exits.\n'
    printf '  A killed run can leave a process behind. Stop one only when its command above belongs to an update that you know has ended, and check it again right before: ps -p <pid> -o lstart=,command=\n'
  } >&2
}

lock_refuse_mkdir() {
  local owner_pid="" owner_run=""
  read -r owner_pid owner_run _ <<< "$(state_lock_owner "$STATE_DIR")"
  {
    printf 'sys-update: another sys-update holds the lock (%s)\n' "$LOCK_DIR"
    if [[ "$owner_pid" =~ ^[0-9]+$ ]]; then
      printf '  owner:   pid %s, run %s\n' "$owner_pid" "${owner_run:-?}"
      printf '  process now:\n'; show_process "$owner_pid"
      printf '  Note: a pid can be reused, so a live process of that pid is not proof the owner is alive.\n'
    else
      printf '  owner:   unknown (no readable owner file)\n'
    fi
    printf '  If you are sure no update is running, remove the lock yourself:\n'
    printf '    rm -rf %q\n' "$LOCK_DIR"
  } >&2
}

# A re-exec keeps the PID. An older flock-only parent also needs a lock.d
# owner before the child can continue.
adopt_lock() {
  [[ "$REEXEC_CHILD" == 1 && "$PARENT_RUN_ID" =~ ^[0-9]{8}T[0-9]{6}Z-[0-9]+$ ]] || return 1
  if ! state_lock_owned "$STATE_DIR" "$PARENT_RUN_ID"; then
    state_lock_use_flock || return 1
    [[ -e /proc/$$/fd/9 && /proc/$$/fd/9 -ef "$LOCK_FILE" ]] || return 1
    flock -n 9 || return 1
    acquire_state_lock_dir "$STATE_DIR" "$PARENT_RUN_ID" flock || return 1
  fi
  RUN_ID="$PARENT_RUN_ID"
  set_run_paths
  ADOPTED=1
}

# acquire_lock exits 5 when the lock is held, 1 when it cannot be set up.
acquire_lock() {
  local rc=0
  adopt_lock && return 0
  acquire_state_lock "$STATE_DIR" "$RUN_ID" || rc=$?
  case "$rc" in
    0) ;;
    5)
      if [[ -d "$LOCK_DIR" ]]; then lock_refuse_mkdir; else lock_refuse_flock; fi
      exit 5 ;;
    *) printf 'sys-update: cannot set up the lock in %s\n' "$STATE_DIR" >&2; exit 1 ;;
  esac
}

# run_step <label> <command...>: ui_run with the lock descriptor closed.
run_step() { ui_run "$@" 9>&-; }

have() { command -v "$1" >/dev/null 2>&1; }
# Paths read better as ~/… and the home prefix is never the interesting part.
# The backslash matters: an unescaped ~ in the replacement is tilde-expanded
# back to the real home directory before it is ever substituted.
tilde() { printf '%s\n' "${1/#$HOME/\~}"; }
hm_generation() {
  local link; link="$(readlink "$HM_PROFILE" 2>/dev/null)" || return 1
  [[ "$link" =~ -([0-9]+)-link$ ]] && printf '%s\n' "${BASH_REMATCH[1]}"
}
# meta_put returns the write status: a record that cannot be written is a
# rollback handle that does not exist.
meta_put() { [[ "$RUN_META_OWNED" == 1 && -n "${RUN_META:-}" ]] || return 1; printf '%s=%s\n' "$1" "$2" >> "$RUN_META"; }
meta_get() { sed -n "s/^$2=//p" "$1" | tail -1; }
# to_disk: the snapshot, the run record, Git objects and new programs must
# survive a power cut.
# Where it is called, and why: before the first change (the way back exists),
# before the switch (so do the new programs), before the commit, and before
# success is reported (it is still true after a restart).
to_disk() { files_to_disk "$HOME" "$STATE_DIR" "$REPO_ROOT" /nix/store || ui_warn "disk" "the latest files are not yet on the disk; do not cut the power now"; }
# An empty profile manifest requires inspection before attempting recovery.
damaged_profile_hint() {
  local link="$HOME/.nix-profile"
  [[ -f "$link/manifest.json" && ! -s "$link/manifest.json" ]] || return 0
  printf '      the Nix profile manifest is empty; the cause is unknown.\n'
  printf '      Inspect previous profile generations before attempting recovery.\n'
}
meta_failed() {
  ui_err "metadata" "cannot write '$1' to $(tilde "$RUN_META") — refusing to apply without a rollback record"
  exit 1
}

# Git itself, not its link on PATH: it can come from Home Manager, and a switch
# that stops halfway takes the link away just before the pins must go back.
GIT_KEPT="$(readlink -f -- "$(command -v git)" 2>/dev/null)"

# set_status <value>: the run's phase marker, read by rollback.
set_status() { meta_put status "$1"; }
# update_file_key <repo-relative path>: the run-record key of the hash this
# run recorded after writing that file.
update_file_key() {
  case "$1" in
    nix/flake.lock) echo flake_lock_hash_written ;;
    nix/packages/brave/release.json) echo brave_release_hash_written ;;
  esac
}
# left_by_unfinished_update: true when every changed file is a pin, exactly as the
# last update wrote it before it was cut off, so before its commit.
left_by_unfinished_update() {
  local meta file changed=()
  meta="$(cat "$STATE_DIR/last-run" 2>/dev/null)" && [[ -f "$meta" ]] || return 1
  [[ "$(meta_get "$meta" repo)" -ef "$REPO_ROOT" ]] || return 1
  case "$(meta_get "$meta" status)" in prepared | activating | activated | verified | verify-skipped) ;; *) return 1 ;; esac
  while IFS= read -r file; do changed+=("${file:3}"); done < <(git -C "$REPO_ROOT" status --porcelain --untracked-files=all)
  ((${#changed[@]})) || return 1
  for file in "${changed[@]}"; do
    case "$file" in nix/flake.lock | nix/packages/brave/release.json) ;; *) return 1 ;; esac
    [[ "$(meta_get "$meta" "$(update_file_key "$file")")" == "$(git hash-object -- "$REPO_ROOT/$file" 2>/dev/null)" ]] || return 1
  done
}

# restore_guarded <meta> <label> <file> <backup> <hash key> <started key>
#
# Check for evidence that the updater wrote the file. If interrupted before
# recording a hash, the clean-start fallback can replace a later edit. Even
# a matching hash cannot exclude a concurrent edit between check and rename.
#   file equals the backup                   -> nothing to do
#   a hash was recorded (<hash key>)         -> restore only if the file still has it
#   writer started, no hash recorded         -> restore only if lock_was_clean=1
#   neither recorded                         -> not this run's file: keep it, return 3
#   anything else                            -> keep the file and warn
# The safety of this guard rests on the .failed copy of what was replaced, kept
# next to the backup: other agent sessions may edit this repo concurrently, and
# the sys-update lock does not stop them.
# Returns 0 for no recorded backup, a match or a successful restore, 1 when
# it was kept, 2 when the restore itself failed (including a missing .failed copy
# and a recorded backup that is missing or not whole),
# 3 when this run never recorded writing the file (left untouched, not an error).
# Sets RESTORED=1 only when it put the backup back.
# shellcheck disable=SC2329  # reached from on_exit

restore_guarded() {
  local meta="$1" label="$2" file="$3" backup="$4" key="$5" started_key="$6" hash cur tmp="$3.tmp.$$"
  RESTORED=0
  [[ -n "$backup" ]] || return 0
  cmp -s -- "$backup" "$file" 2>/dev/null && return 0
  hash="$(meta_get "$meta" "$key")"
  if [[ -z "$hash" && -z "$(meta_get "$meta" "$started_key")" ]]; then
    ui_skip "$label" "not restored: this run never wrote it (current content kept)"
    return 3
  fi
  local problem=""
  if [[ ! -f "$backup" ]]; then problem="missing"
  elif ! have jq; then
    # A previous generation can lack jq. Keep both files for a later retry.
    ui_err "$label" "restore failed"
    return 2
  elif ! jq -se 'length == 1 and (.[0] | type == "object")' "$backup" >/dev/null 2>&1; then
    problem="not usable (empty or cut off)"
  fi
  if [[ -n "$problem" ]]; then
    ui_err "$label" "not restored: its saved copy is $problem: $(tilde "$backup")"
    printf '  Earlier versions are in Git: git -C %q log -- %q\n' "$REPO_ROOT" "${file#"$REPO_ROOT"/}"
    return 2
  fi
  if [[ -n "$hash" ]]; then
    cur="$(git hash-object -- "$file" 2>/dev/null || "$GIT_KEPT" hash-object -- "$file" 2>/dev/null || true)"
    if [[ "$cur" != "$hash" ]]; then
      ui_warn "$label" "changed since the update wrote it; left in place (previous content: $(tilde "$backup"))"
      return 1
    fi
  elif [[ "$(meta_get "$meta" lock_was_clean)" != 1 ]]; then
    ui_warn "$label" "had local edits before the update and no record of what it wrote; left in place (previous content: $(tilde "$backup"))"
    return 1
  fi
  # Save existing content before replacing it. A missing file can be recreated.
  if [[ -e "$file" ]] && ! cp -- "$file" "$backup.failed" 2>/dev/null; then
    # A failure, not "kept": the caller must not report this as an edit by someone else.
    ui_err "$label" "could not keep a copy of the current content ($(tilde "$backup.failed")); left in place, not restored"
    return 2
  fi
  if cp -- "$backup" "$tmp" && mv -f -- "$tmp" "$file"; then
    ui_ok "$label" "restored"
    RESTORED=1
    return 0
  fi
  rm -f -- "$tmp"
  ui_err "$label" "restore failed"
  return 2
}

# The files this run's update writes, restored from this run's backups.
# shellcheck disable=SC2329  # reached from on_exit

restore_run_files() {
  restore_guarded "$RUN_META" "flake.lock" "$REPO_ROOT/nix/flake.lock" "$(meta_get "$RUN_META" flake_lock_backup)" flake_lock_hash_written flake_lock_writer_started
  restore_guarded "$RUN_META" "Brave release" "$REPO_ROOT/nix/packages/brave/release.json" \
    "$(meta_get "$RUN_META" brave_release_backup)" brave_release_hash_written brave_release_writer_started
  return 0
}

# point_last_run <record>: moves the rollback pointer atomically (temp file and
# rename), so a reader never sees a half-written one.
point_last_run() {
  { [[ ! -d "$STATE_DIR/last-run" ]] && printf '%s\n' "$1" > "$STATE_DIR/last-run.tmp.$$" \
      && mv -f "$STATE_DIR/last-run.tmp.$$" "$STATE_DIR/last-run"; } 2>/dev/null && return 0
  rm -f "$STATE_DIR/last-run.tmp.$$"
  return 1
}

# A no, or an interrupt at the question. The run never happened: its record goes
# and the pointer returns to the run before, which stays the one to roll back.
# shellcheck disable=SC2329  # reached from on_exit
cancel_run() {
  printf '\nCancelled: nothing was installed. Your lock file, programs and dotfiles are as they were.\n'
  [[ "$PULLED_FROM" =~ ^[0-9a-f]{7,64}$ ]] && printf '  The commits from git pull stay in the repository.\n'
  [[ -n "${SNAPSHOT_DIR:-}" ]] && printf '  A dotfiles snapshot was taken and stays: %s\n' "$(tilde "$SNAPSHOT_DIR")"
  RUN_META_OWNED=0
  if [[ -n "$PREVIOUS_RUN" ]]; then point_last_run "$PREVIOUS_RUN" || { ui_warn "last-run" "still names this cancelled run"; return 0; }
  else rm -f -- "$STATE_DIR/last-run"; fi
  rm -f -- "$RUN_META" "$LOCK_BACKUP" "$RUN_DIR/$RUN_ID.brave.json"
  rm -rf -- "${STATE_DIR:?}/gcroots/${RUN_ID:?}"
}

# say_undo_or_keep: the pins of an active update are not committed. Both ways on.
# shellcheck disable=SC2329  # reached from on_exit
say_undo_or_keep() {
  printf '    undo it:  sys-update rollback\n'
  printf '    keep it:  git -C %q commit --only -m "chore(nix): update flake inputs" -- %s\n' \
    "$REPO_ROOT" "${UPDATE_FILES[*]}"
}

# What a failed or interrupted run leaves behind, by phase. Idempotent: the
# EXIT trap is the only caller.
# shellcheck disable=SC2329  # reached from on_exit

run_failed() {
  case "$PHASE" in
    snapshot) set_status failed:snapshot ;;
    prepare)  restore_run_files; set_status failed:prepare ;;
    confirm)  cancel_run ;;
    activate) restore_run_files; set_status failed:activate
              printf '  Roll back with: sys-update rollback   (Home Manager generation %s)\n' "${HM_GEN_BEFORE:-unknown}" ;;
    verify)   set_status failed:verify
              printf '  The update is activated but did not pass verification; flake.lock was kept. Choose one:\n'
              say_undo_or_keep ;;
    *)        ui_warn "update" "stopped during the $PHASE phase; the update itself was already committed or applied"
              if left_by_unfinished_update; then
                printf '  The new versions are active, but their pins are not committed. Choose one:\n'
                say_undo_or_keep
              fi ;;
  esac
}

# EXIT, INT, TERM, HUP, QUIT and PIPE are trapped before anything can take the lock or start a
# background job.
# shellcheck disable=SC2329  # invoked through the EXIT trap
on_exit() {
  local rc=$?
  trap - EXIT
  # Finish once started: a second Ctrl-C, or a closed output pipe (`| tee` ends
  # with the same Ctrl-C), must not stop the restore or keep the lock.
  trap '' INT TERM HUP QUIT PIPE
  # Background jobs first: the _ui_progress ticker is a forked subshell that
  # keeps a copy of the lock descriptor and survives SIGINT. Left alive it
  # would hold the lock after this process is gone.
  # shellcheck disable=SC2046
  kill $(jobs -p) 2>/dev/null; wait 2>/dev/null
  # An interrupt during the snapshot leaves its stderr temp file behind.
  [[ -n ${SNAPSHOT_ERR:-} ]] && rm -f -- "$SNAPSHOT_ERR"
  stage_remove
  # A half-done copy of write_pins or a rollback: untracked, it would stop the
  # next update.
  rm -f -- "$REPO_ROOT/nix/flake.lock.tmp.$$" "$REPO_ROOT/nix/packages/brave/release.json.tmp.$$"
  if [[ "$RUN_META_OWNED" == 1 ]]; then
    ((rc == 0)) || run_failed
    meta_put exit_code "$rc" 2>/dev/null
  fi
  ui_cleanup
  # Frees only a lock that names this process and run, so it needs no flag that a
  # stop right after taking the lock could leave unset.
  release_state_lock "$STATE_DIR" "$RUN_ID"
  # Stopped before adopt_lock: the lock of the run that restarted this one.
  if [[ "$REEXEC_CHILD" == 1 ]]; then release_state_lock "$STATE_DIR" "$PARENT_RUN_ID"; fi
  exit "$rc"
}
trap on_exit EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
trap 'exit 129' HUP
trap 'exit 131' QUIT
trap 'exit 141' PIPE

YES_COUNT=0
for arg in "$@"; do
  case "$arg" in
    rollback)      SUBCOMMAND="rollback"; DIFF_INCOMPATIBLE+=("$arg") ;;
    --apply)       MODE="apply" ;;
    --dry-run)     DRY_RUN=1 ;;
    --yes|-y)      ASSUME_YES=1; YES_COUNT=$((YES_COUNT + 1)) ;;
    --allow-dirty) ALLOW_DIRTY=1; DIFF_INCOMPATIBLE+=("$arg") ;;
    --no-pull)     DO_PULL=0 ;;
    --full-check)  FULL_CHECK=1; DIFF_INCOMPATIBLE+=("$arg") ;;
    --replace=*)
      yours_allow "${arg#--replace=}" || { printf 'sys-update: %s is not a file in your home; example: --replace=~/.profile\n' "$arg" >&2; exit 2; }
      DIFF_INCOMPATIBLE+=("$arg") ;;
    --force)
      printf 'sys-update: --force is gone: it replaced every file you had edited. Name each file: --replace=~/.profile\n  without it, sys-update names each file and changes none\n' >&2
      exit 2 ;;
    --gc)          DO_GC=1; DIFF_INCOMPATIBLE+=("$arg") ;;
    --no-cleanup)  DO_CLEANUP=0; DIFF_INCOMPATIBLE+=("$arg") ;;
    --skip-verify) DO_VERIFY=0; DIFF_INCOMPATIBLE+=("$arg") ;;
    --verbose|-v)  VERBOSE=1 ;;
    --selection-diff) SELECTION_DIFF=1 ;;
    --json)        JSON_OUT=1 ;;
    -h|--help)     awk 'NR > 1 { if (!/^#/) exit; sub(/^# ?/, ""); print }' "$0"; exit 0 ;;
    *) printf 'sys-update: unknown argument: %s (try --help)\n' "$arg" >&2; exit 2 ;;
  esac
done

# A dry run is the report mode, whichever side of --apply the flag is on. A
# rollback has no report mode: do_rollback stops after its preview.
[[ "$DRY_RUN" == 1 ]] && MODE="report"

# --json belongs to --selection-diff, and --selection-diff is read-only: it
# refuses what mutates or what only an apply or a rollback means. Then it
# overrides --apply whatever the argument order, as rollback already does,
# because both wrappers (sys-update, the fish function) prepend --apply.
if [[ "$JSON_OUT" == 1 && "$SELECTION_DIFF" != 1 ]]; then
  printf 'sys-update: --json is only valid with --selection-diff (try --help)\n' >&2
  exit 2
fi
if [[ "$SELECTION_DIFF" == 1 ]]; then
  if ((${#DIFF_INCOMPATIBLE[@]})); then
    printf 'sys-update: %s cannot be combined with --selection-diff, which is read-only (try --help)\n' "${DIFF_INCOMPATIBLE[0]}" >&2
    exit 2
  fi
  MODE="selection-diff"
fi

# A re-exec'd child never pulls: the parent already did.
[[ "$REEXEC_CHILD" == 1 ]] && DO_PULL=0

# Test guard (ops/lib/preflight.sh), before anything else: under bats an apply
# or rollback run must stay inside the test's scratch HOME and repo copy (an
# install test once switched Home Manager on the dev machine). Exit 3.
if [[ "$MODE" == apply || ( "$SUBCOMMAND" == rollback && "$DRY_RUN" != 1 ) ]]; then
  preflight_bats_guard sys-update "to apply" "$REPO_ROOT"
  preflight_bats_path_guard sys-update "the state directory" "$STATE_DIR"
fi

# detect-host.sh validates an explicit HOST_PROFILE too and explains a failure
# on stderr; there is no silent fallback to a desktop profile.
# Rollback takes the host from the run record and detects it only for records
# that predate it.
if [[ "$SUBCOMMAND" != rollback ]] && ! HOST_PROFILE="$(bash "$REPO_ROOT/ops/detect-host.sh")"; then
  printf 'sys-update: host detection failed; set HOST_PROFILE to macos, linux-desktop, linux-cli or wsl\n' >&2
  exit 4
fi
# An explicit HOST_PROFILE is echoed back unchecked; WSL1 is refused under every
# name. No profile is passed: hm_attr below refuses other WSL distros, and an
# installed system without systemd only gets a warning in the checks.
if [[ "$SUBCOMMAND" != rollback ]]; then
  # shellcheck disable=SC2329  # called by preflight_wsl_check
  (fail() { printf 'sys-update: %s\n' "$1" >&2; exit 4; }; preflight_wsl_check "$REPO_ROOT" "") || exit 4
fi

# The Home Manager flake output for this host, computed ONCE and used by the
# host build and the switch (wsl is wsl-nixos). hm_attr fails closed for
# every profile: no answer stops the run (exit 4) before anything is changed.
# --selection-diff is read-only and reports through the selection facts instead
# (they use the same hm_attr). Rollback can detect the host for older records.
HM_ATTR="${HOST_PROFILE:-}"
if [[ "$SUBCOMMAND" != rollback && "$MODE" != selection-diff && "$HOST_PROFILE" != macos ]] \
  && ! HM_ATTR="$(hm_attr "$HOST_PROFILE")"; then
  printf 'sys-update: cannot choose the Home Manager output for host %s\n' "$HOST_PROFILE" >&2
  exit 4
fi

# sudo_check <report function> <what needs root>: asked for here, where the question
# can be seen.
sudo_check() {
  if ! have sudo; then
    "$1" "sudo" "not found: $2 needs root"
  elif [[ -t 0 ]]; then
    sudo -v || "$1" "sudo" "authentication failed: $2 needs root (run: sudo -v, then retry)"
  else
    sudo -n true 2>/dev/null || "$1" "sudo" "$2 needs root: run on a TTY or refresh sudo first (sudo -v)"
  fi
}

# A WSL computer whose NixOS system this repository describes (ADR-0092). WSL starts what
# this profile points to, so a new system waits for the next start of WSL.
SYSTEM_PROFILE="${SYS_UPDATE_SYSTEM_ROOT:-}/nix/var/nix/profiles/system"
OWNS_SYSTEM=0
[[ "${HOST_PROFILE:-}" != wsl || ! -e "$SYSTEM_PROFILE/etc/app-configs/wsl-nixos" ]] || OWNS_SYSTEM=1
# set_next_system PATH: one link moves, so it is the old system or the new one.
# A sudo login that ran out meanwhile is asked for here: run_step would hide the question.
set_next_system() {
  [[ "$UI_DRY_RUN" == 1 ]] || sudo -n true 2>/dev/null || { [[ -t 0 ]] && sudo -v; } || return 1
  run_step "system" sudo nix-env --profile "$SYSTEM_PROFILE" --set "$1" && profile_on_target "$SYSTEM_PROFILE" "$1"
}
say_restart_wsl() { ui_info "system" "starts with the next start of WSL; in PowerShell: wsl --terminate ${WSL_DISTRO_NAME:-<distribution>}"; }

# --selection-diff may read saved state but skips locking, recovery, ui_init
# and re-exec. Its subshell cleans up the temporary work directory on exit.
if [[ "$MODE" == "selection-diff" ]]; then
  # shellcheck source=ops/lib/selection-facts.sh
  source "$REPO_ROOT/ops/lib/selection-facts.sh"
  # shellcheck source=ops/lib/selection-diff.sh
  source "$REPO_ROOT/ops/lib/selection-diff.sh"
  ( selection_diff_run )
  exit $?
fi

[[ "$MODE" == apply || ( "$SUBCOMMAND" == rollback && "$DRY_RUN" != 1 ) ]] && acquire_lock
# The parent of an adopted run added one --yes of its own, which is no answer to
# the question asked after the build.
[[ "$ADOPTED" == 1 ]] && ((YES_COUNT < 2)) && ASSUME_YES=0

# ── rollback ────────────────────────────────────────────────────────────────
# Takes the same exclusive lock as an apply (above): a rollback refused while
# an update runs changes nothing, and two rollbacks cannot run at once.

# profile_on_target <profile link> <closure path>: the profile resolves to it.
profile_on_target() {
  [[ -n "$1" && -n "$2" && "$(readlink -f -- "$1" 2>/dev/null)" == "$(readlink -f -- "$2" 2>/dev/null)" ]]
}

# rollback_restore_files <meta> — the guarded restore of what the update wrote.
# Sets ROLLBACK_KEPT=1 when a file was left alone and ROLLBACK_FAILED=1 when a
# restore itself failed. ROLLBACK_RESTORED lists the repo-relative files that
# were actually put back: only those are the rollback's to commit.
rollback_restore_files() {
  local meta="$1" rc lock brave
  ROLLBACK_RESTORED=()
  lock="$(meta_get "$meta" flake_lock_backup)"
  brave="$(meta_get "$meta" brave_release_backup)"
  if [[ -n "$lock" ]]; then
    restore_guarded "$meta" "flake.lock" "$REPO_ROOT/nix/flake.lock" "$lock" flake_lock_hash_written flake_lock_writer_started; rc=$?
    ((rc == 1)) && ROLLBACK_KEPT=1
    ((rc == 2)) && ROLLBACK_FAILED=1
    ((RESTORED == 1)) && ROLLBACK_RESTORED+=(nix/flake.lock)
  else
    ui_skip "flake.lock" "no backup recorded"
  fi
  if [[ -n "$brave" ]]; then
    restore_guarded "$meta" "Brave release" "$REPO_ROOT/nix/packages/brave/release.json" "$brave" brave_release_hash_written brave_release_writer_started; rc=$?
    ((rc == 1)) && ROLLBACK_KEPT=1
    ((rc == 2)) && ROLLBACK_FAILED=1
    ((RESTORED == 1)) && ROLLBACK_RESTORED+=(nix/packages/brave/release.json)
  fi
  return 0
}

# rollback_repo_hint <meta>: if a file that is back differs from HEAD (the update
# had been committed), say how to settle the repository. An earlier rollback that
# was stopped before its commit counts too. Not when the files had own edits
# before the update: those were never committed, and a checkout would delete them.
rollback_repo_hint() {
  local f backup files=()
  [[ -e "$REPO_ROOT/.git" && "$(meta_get "$1" lock_was_clean)" != 0 ]] || return 0
  for f in nix/flake.lock nix/packages/brave/release.json; do
    case "$f" in
      nix/flake.lock) backup="$(meta_get "$1" flake_lock_backup)" ;;
      *) backup="$(meta_get "$1" brave_release_backup)" ;;
    esac
    if [[ -f "$backup" ]] && cmp -s -- "$backup" "$REPO_ROOT/$f" \
      && ! git -C "$REPO_ROOT" diff --quiet HEAD -- "$f" 2>/dev/null; then files+=("$f"); fi
  done
  ((${#files[@]})) || return 0
  printf '  The restored files now differ from HEAD (the update had been committed). Choose one:\n'
  printf '    keep the rollback:  git -C %q commit --only -m "chore(nix): roll back flake inputs" -- %s\n' "$REPO_ROOT" "${files[*]}"
  printf '    undo the restore:   git -C %q checkout HEAD -- %s\n' "$REPO_ROOT" "${files[*]}"
}

# restore_hint <snapshot>: how to put the dotfiles back by hand.
restore_hint() {
  ui_info "dotfiles" "not restored; the copies are in $1"
  printf '  Restoring overwrites every later edit to these files. See which ones differ now:\n'
  printf '  Files created since the snapshot remain. Review differences and back up current files before restoring.\n'
  printf '    diff -rq %q %q\n' "$1" "$HOME"
}

do_rollback() {
  local last meta gen hm_path run_status host snapshot hm_profile darwin_path system_path
  last="$STATE_DIR/last-run"
  [[ -f "$last" ]] || { printf 'sys-update: no recorded run to roll back (looked in %s)\n' "$STATE_DIR" >&2; exit 1; }
  meta="$(cat "$last")"
  [[ -f "$meta" ]] || { printf 'sys-update: recorded run is gone: %s\n' "$meta" >&2; exit 1; }

  gen="$(meta_get "$meta" hm_gen_before)"
  hm_path="$(meta_get "$meta" hm_path_before)"
  # The pins to put back are in the checkout that was updated, not in this one.
  local repo; repo="$(meta_get "$meta" repo)"
  if [[ -n "$repo" && ! "$repo" -ef "$REPO_ROOT" ]]; then
    printf 'sys-update: rollback refused; nothing was changed.\n  updated from: %s\n  this one is: %s\n' "$repo" "$REPO_ROOT" >&2
    if [[ -f "$repo/ops/update-all.sh" ]]; then printf '  Run: bash %q rollback\n' "$repo/ops/update-all.sh" >&2
    else
      printf '  That checkout is gone, so its pins cannot be put back.\n' >&2
      [[ -z "$hm_path" ]] || printf '  To go back to the earlier programs only, run: %q\n' "$hm_path/activate" >&2
    fi
    exit 1
  fi
  snapshot="$(meta_get "$meta" snapshot_dir)"
  run_status="$(meta_get "$meta" status)"
  host="$(meta_get "$meta" host)"
  hm_profile="$(meta_get "$meta" hm_profile)"
  darwin_path="$(meta_get "$meta" darwin_system_before)"
  system_path="$(meta_get "$meta" system_before)"
  # Records from before the host and profile were recorded: detect them now.
  if [[ -z "$host" ]] && ! host="$(bash "$REPO_ROOT/ops/detect-host.sh")"; then
    printf 'sys-update: host detection failed; set HOST_PROFILE to macos, linux-desktop, linux-cli or wsl\n' >&2
    exit 4
  fi
  [[ -n "$hm_profile" ]] || hm_profile="$HM_PROFILE"
  ROLLBACK_KEPT=0; ROLLBACK_FAILED=0; ROLLBACK_RESTORED=()

  ui_init "" "$VERBOSE"
  printf '%sROLLBACK · %s%s\n' "$UI_C_BOLD" "$(meta_get "$meta" run_id)" "$UI_C_OFF"
  ui_section "Will restore"
  ui_info "run status" "${run_status:-none recorded}"

  # Where the run got to decides what there is to undo.
  local full=1
  case "$run_status" in
    started|failed:snapshot|failed:prepare) full=0 ;;
    prepared|activating|activated|verified|verify-skipped|failed:activate|failed:verify|committed|commit-skipped|commit-failed|done|rolled-back) ;;
    *) ui_err "rollback" "unknown update status '$run_status'; changes cannot be determined. Inspect the run log."; exit 1 ;;
  esac

  if [[ "$full" == 0 ]]; then
    ui_info "home-manager" "nothing was activated by this run"
  elif [[ "$host" == macos ]]; then
    ui_info "darwin" "${darwin_path:-none recorded}"
  elif [[ -n "$hm_path" ]]; then
    ui_info "home-manager" "generation ${gen:-?} ($hm_path)"
  fi
  # With no earlier version to return to, restoring only the files would leave
  # them describing other programs than the active ones. So nothing is done.
  if [[ "$full" == 1 && ( ( "$host" == macos && -z "$darwin_path" ) || ( "$host" != macos && -z "$hm_path" ) ) ]]; then
    local link="$hm_profile" active
    [[ "$host" != macos ]] || link="${SYS_UPDATE_DARWIN_SYSTEM_LINK:-/run/current-system}"
    active="$(readlink -f -- "$link" 2>/dev/null)"
    printf '\n'
    ui_err "rollback" "no earlier version was recorded; nothing was rolled back"
    if [[ -n "$active" && -e "$active" ]]; then printf '  Still active: %s\n' "$(tilde "$active")"
    else printf '  No active version was found at %s\n' "$(tilde "$link")"; fi
    printf '  nix/flake.lock and the Brave release file were left as they are.\n'
    exit 1
  fi
  [[ "$full" == 0 || -z "$system_path" ]] || ui_info "system" "$system_path"
  [[ -n "$(meta_get "$meta" flake_lock_backup)" ]] && ui_info "flake.lock" "$(tilde "$(meta_get "$meta" flake_lock_backup)")"
  [[ -n "$snapshot" && "$full" == 1 ]] && ui_info "dotfiles" "$(tilde "$snapshot") (restored manually, see below)"

  # Before the first change: files of yours where the earlier version has its own.
  if [[ "$full" == 1 && "$host" != macos && -d "$hm_path" ]]; then
    if ! hm_collect_yours "$hm_path"; then
      ui_err "home-manager" "cannot read which files the earlier version holds ($hm_path); nothing was rolled back"
      exit 1
    fi
    yours_blocked ${HM_YOURS[@]+"${HM_YOURS[@]}"}
    if ((${#YOURS_BLOCKED[@]})); then
      ui_err "home-manager" "${#YOURS_BLOCKED[@]} file(s) of yours are in the way of the earlier version; nothing was rolled back"
      yours_say "sys-update rollback" "${YOURS_BLOCKED[@]}"
      exit 1
    fi
  fi

  if [[ "$DRY_RUN" == 1 ]]; then
    printf '\nDry run: nothing was changed.\n'
    exit 0
  fi

  if [[ "$ASSUME_YES" != 1 ]]; then
    printf '\nProceed with rollback? [y/N] '
    read -r ans
    [[ "$ans" == y || "$ans" == Y ]] || { echo "Aborted: nothing was changed."; exit 1; }
  fi

  # A system that cannot be returned must show before the first change.
  if [[ "$full" == 1 && -n "$system_path" ]] && ! profile_on_target "$SYSTEM_PROFILE" "$system_path"; then
    local stop=0
    # shellcheck disable=SC2329  # called by sudo_check
    rollback_stop() { ui_err "$1" "$2; nothing was rolled back"; stop=1; }
    [[ -d "$system_path" ]] || rollback_stop "system" "the previous system is gone from the store ($system_path)"
    [[ "$stop" == 1 ]] || sudo_check rollback_stop "the previous WSL system"
    [[ "$stop" == 0 ]] || exit 1
  fi

  ui_section "Rolling back"
  if [[ "$full" == 0 ]]; then
    rollback_restore_files "$meta"
    printf '\n'
    if [[ "$ROLLBACK_FAILED" == 1 ]]; then
      ui_err "rollback" "incomplete: a file of the failed run could not be restored"
      exit 1
    elif [[ "$ROLLBACK_KEPT" == 1 ]]; then
      ui_ok "rollback" "nothing to roll back; files edited since the failed run were left in place"
    else
      ui_ok "rollback" "nothing to roll back; the failed run's file changes were restored"
    fi
    exit 0
  fi

  if [[ "$host" == macos ]]; then
    if [[ ! -d "$darwin_path" ]]; then
      ui_err "darwin" "the previous system is gone from the store (${darwin_path:-not recorded}); nothing was restored"
      exit 1
    fi
    # No automated darwin rollback: the previous system is only rooted by path.
    rollback_restore_files "$meta"
    ui_err "darwin" "not rolled back automatically; switch back by hand: sudo $darwin_path/activate"
    [[ -n "$snapshot" && -d "$snapshot" ]] && restore_hint "$snapshot"
    rollback_repo_hint "$meta"
    exit 1
  fi

  local failed=0

  # An activation of the same version never moves the profile, but it does take
  # the packages off PATH for a moment. So a switch of the update that did not
  # finish counts too, until a rollback has activated the old version.
  local unfinished; unfinished="$(meta_get "$meta" rollback_activation)"
  [[ -n "$unfinished" ]] || unfinished="$(meta_get "$meta" hm_switch)"
  if [[ ! -d "$hm_path" ]]; then
    ui_err "home-manager" "the previous generation is gone from the store ($hm_path)"
    failed=1
  elif profile_on_target "$hm_profile" "$hm_path" && [[ "$unfinished" != started ]]; then
    ui_ok "home-manager" "already on generation ${gen:-?}; nothing to switch"
  else
    # The profile moves in the middle of an activation: files and packages come
    # after it. So one that failed or was stopped is recorded, and runs again
    # the next time, although the profile then looks right.
    if [[ -x "$hm_path/activate" ]]; then
      # Not a reason to stop: this may be the only way back.
      local recorded=1
      nix_to_disk
      printf 'rollback_activation=started\n' 2>/dev/null >> "$meta" || { recorded=0; ui_warn "metadata" "could not record rollback_activation"; }
      if run_step "home-manager" hm_with_files "$hm_path" "$hm_path/activate"; then
        printf 'rollback_activation=done\n' >> "$meta" 2>/dev/null || ui_warn "metadata" "could not record rollback_activation"
      else
        ui_err "home-manager" "activate returned non-zero"
        damaged_profile_hint
        [[ "$recorded" == 1 ]] || ui_err "metadata" "a second rollback would not repeat it; run: $hm_path/activate"
        failed=1
      fi
    fi
    if [[ "$failed" == 0 ]] && ! profile_on_target "$hm_profile" "$hm_path" && have nix-env; then
      # The old generation's activate script does not always move the profile.
      run_step "home-manager profile" nix-env --profile "$hm_profile" --set "$hm_path" \
        || ui_warn "home-manager profile" "nix-env --set returned non-zero"
    fi
    if [[ "$failed" == 1 ]]; then
      :   # already reported above
    elif profile_on_target "$hm_profile" "$hm_path"; then
      ui_ok "home-manager" "generation ${gen:-?} is active again"
    else
      ui_err "home-manager" "the profile still does not point at the previous generation ($hm_path)"
      failed=1
    fi
  fi

  if [[ "$failed" == 0 && -n "$system_path" ]]; then
    if profile_on_target "$SYSTEM_PROFILE" "$system_path"; then ui_ok "system" "already the previous one"
    elif set_next_system "$system_path"; then ui_ok "system" "the previous one is set for the next start"; say_restart_wsl
    else ui_err "system" "the profile does not point at the previous system ($system_path)"; failed=1; fi
  fi

  # The update committed its new locks, so restoring the old ones leaves the
  # worktree dirty and the next sys-update would refuse. Remember now, before
  # touching them, which candidate files had local edits: a restored file is the
  # rollback's to commit only if it was clean. This needs git, which the
  # activation above can have brought back. Which files are restored at all is
  # decided by the ownership rule in restore_guarded.
  local dirty_before=() cand=() f lock_backup brave_backup
  lock_backup="$(meta_get "$meta" flake_lock_backup)"
  brave_backup="$(meta_get "$meta" brave_release_backup)"
  [[ -n "$lock_backup" && -f "$lock_backup" ]] && cand+=(nix/flake.lock)
  [[ -n "$brave_backup" && -f "$brave_backup" ]] && cand+=(nix/packages/brave/release.json)
  if ((${#cand[@]})) && git -C "$REPO_ROOT" rev-parse --git-dir >/dev/null 2>&1; then
    for f in "${cand[@]}"; do
      git -C "$REPO_ROOT" diff --quiet HEAD -- "$f" 2>/dev/null || dirty_before+=("$f")
    done
  else
    dirty_before=("${cand[@]}")
  fi

  # The files follow the profile: with the profile not rolled back, the new
  # lock still matches what is active, so it stays.
  if [[ "$failed" == 0 ]]; then
    rollback_restore_files "$meta"
    [[ "$ROLLBACK_FAILED" == 1 ]] && failed=1
  else
    ui_skip "flake.lock" "kept: not everything was rolled back"
  fi

  # Commit only files this rollback actually restored, and never after a
  # failed restore or a kept file: that state is for the user to settle.
  if ((${#ROLLBACK_RESTORED[@]})) && [[ "$failed" == 0 ]] \
    && ! git -C "$REPO_ROOT" diff --quiet HEAD -- "${ROLLBACK_RESTORED[@]}" 2>/dev/null; then
    local restored_dirty=0
    for f in "${ROLLBACK_RESTORED[@]}"; do
      [[ " ${dirty_before[*]} " == *" $f "* ]] && restored_dirty=1
    done
    if [[ "$ROLLBACK_KEPT" == 1 ]]; then
      ui_warn "locks" "not committed (a file was left in place, settle it first): ${ROLLBACK_RESTORED[*]}"
    elif [[ "$restored_dirty" == 1 ]]; then
      ui_warn "locks" "not committed (they had local edits before the rollback): ${ROLLBACK_RESTORED[*]}"
    elif run_step "locks" "${GIT_TO_DISK[@]}" -C "$REPO_ROOT" commit --only -m "chore(nix): roll back flake inputs" -- "${ROLLBACK_RESTORED[@]}"; then
      ui_ok "locks" "committed ($(git -C "$REPO_ROOT" rev-parse --short HEAD))"
    else
      ui_warn "locks" "restored but the commit failed; commit them before the next sys-update"
    fi
  fi

  if [[ -n "$snapshot" && -d "$snapshot" ]]; then
    restore_hint "$snapshot"
  fi

  printf '\n'
  if [[ "$failed" == 0 ]]; then
    rollback_repo_hint "$meta"
    printf 'status=rolled-back\n' >> "$meta" 2>/dev/null || ui_warn "metadata" "could not record status=rolled-back"
    to_disk
    if [[ "$ROLLBACK_KEPT" == 1 ]]; then ui_ok "rollback" "done (files that changed since the update were left in place)"
    else ui_ok "rollback" "done"; fi
    exit 0
  fi
  ui_err "rollback" "incomplete"; exit 1
}

[[ "$SUBCOMMAND" == "rollback" ]] && do_rollback

# ── header ──────────────────────────────────────────────────────────────────

if [[ "$MODE" == "apply" ]]; then
  mkdir -p "$RUN_DIR" 2>/dev/null || true
  if [[ "$ADOPTED" == 1 ]]; then
    # The parent's log already holds its part of this run: append, never truncate.
    ui_init "" "$VERBOSE"
    UI_LOG="$RUN_LOG"
  else
    ui_init "$RUN_LOG" "$VERBOSE"
  fi
else
  ui_init "" "$VERBOSE"
  UI_DRY_RUN=1
fi

printf '%sSYSTEM UPDATE · %s%s' "$UI_C_BOLD" "$HOST_PROFILE" "$UI_C_OFF"
[[ "$MODE" == "report" ]] && printf '%s   (report — nothing will be changed)%s' "$UI_C_DIM" "$UI_C_OFF"
printf '\n'

# ── 1. PRECHECK ─────────────────────────────────────────────────────────────

ui_section "Preflight"
if [[ "$MODE" == "report" ]] && state_lock_is_held "$STATE_DIR"; then
  ui_info "lock" "another sys-update is running (this report takes no lock)"
fi
PRECHECK_FAILED=0
precheck_fail() { ui_err "$1" "$2"; PRECHECK_FAILED=1; }

ui_ok "repo" "$(tilde "$REPO_ROOT")"
# One canonical identity: chezmoi's source directory is only ever shown as an
# alias, never as a second repository.
CHEZMOI_SRC="$HOME/.local/share/chezmoi"
if [[ -e "$CHEZMOI_SRC" ]] && [[ "$(readlink -f "$CHEZMOI_SRC" 2>/dev/null)" == "$REPO_ROOT"* ]] && [[ "$VERBOSE" == 1 ]]; then
  ui_info "source alias" "$(tilde "$CHEZMOI_SRC") → $(tilde "$REPO_ROOT")"
fi

IFS=$'\t' read -r GIT_STATE GIT_MODIFIED GIT_UNTRACKED <<< "$(git_worktree_state "$REPO_ROOT")"
GIT_BRANCH="$(git -C "$REPO_ROOT" rev-parse --abbrev-ref HEAD 2>/dev/null || echo '?')"
GIT_UPSTREAM="$(git_upstream "$REPO_ROOT")"
# git_upstream: 0 with empty output = no upstream, 1 = configured but not
# resolvable, 2 = not a repository (see ops/lib/update-facts.sh).
GIT_UPSTREAM_RC=$?

if [[ "$GIT_STATE" == "no-repo" ]]; then
  ui_info "git" "not a git repository; repo self-update disabled"
  DO_PULL=0
else
  case "$GIT_UPSTREAM_RC" in
    0)
      if [[ -n "$GIT_UPSTREAM" ]]; then
        ui_ok "branch" "$GIT_BRANCH → $GIT_UPSTREAM"
      else
        ui_info "branch" "$GIT_BRANCH (no upstream; repo self-update disabled)"
        DO_PULL=0
      fi ;;
    1)
      DO_PULL=0
      if [[ "$MODE" == "apply" ]]; then
        precheck_fail "upstream" "$GIT_BRANCH has an upstream that cannot be resolved (check: git -C $(printf '%q' "$REPO_ROOT") status -sb)"
      else
        ui_warn "upstream" "$GIT_BRANCH has an upstream that cannot be resolved; repo self-update disabled"
      fi ;;
    *)
      DO_PULL=0
      ui_info "branch" "$GIT_BRANCH (upstream unknown; repo self-update disabled)" ;;
  esac
  case "$GIT_STATE" in
    error)
      # Fail closed: when git itself cannot say, the tree is not known to be clean.
      DO_PULL=0
      precheck_fail "worktree" "could not read the worktree status (git status failed)" ;;
    clean)
      ui_ok "worktree" "clean" ;;
    dirty)
      # Fail closed. Updating on top of local changes mixes three unrelated
      # sources of conflict (your edits, upstream commits, a new lock), which
      # is exactly what you do not want to untangle later.
      if [[ "$ALLOW_DIRTY" == 1 ]]; then
        # Git-backed flakes omit untracked files. Report them before a missing
        # import can break evaluation.
        if ! untracked_nix="$(git -C "$REPO_ROOT" ls-files --others --exclude-standard -- nix/ 2>/dev/null)"; then
          precheck_fail "flake" "could not check for untracked files under nix/"
        elif [[ -n "$untracked_nix" ]]; then
          _nix_files=""
          while IFS= read -r _nix_file; do _nix_files+=" $(printf '%q' "$_nix_file")"; done <<< "$untracked_nix"
          precheck_fail "flake" "Git-backed flakes omit untracked files under nix/; if these are yours, run: git -C $(printf '%q' "$REPO_ROOT") add --$_nix_files"
        fi
        ui_warn "worktree" "$GIT_MODIFIED modified, $GIT_UNTRACKED untracked — updating anyway (--allow-dirty)"
        if [[ "$MODE" == apply ]]; then ui_note warn git "updated from a dirty worktree: $GIT_MODIFIED modified, $GIT_UNTRACKED untracked"
        else
          _dirty_names="$(git -C "$REPO_ROOT" diff --name-only HEAD 2>/dev/null | awk 'NR <= 5 { printf "%s%s", sep, $0; sep = ", " } END { if (NR > 5) printf " and %d more", NR - 5 }')"
          ui_note warn git "would build with uncommitted changes: $GIT_MODIFIED modified${_dirty_names:+ ($_dirty_names)}; $GIT_UNTRACKED untracked are left out"
        fi
        DO_PULL=0
      else
        precheck_fail "worktree" "$((GIT_MODIFIED + GIT_UNTRACKED)) uncommitted changes ($GIT_MODIFIED modified, $GIT_UNTRACKED untracked)"
      fi ;;
  esac
fi

# The host read from the host file can disagree with personal.yaml (chezmoi renders
# from it). Warn here, in the Preflight section, so it shows in report and apply
# output before the chezmoi step. Warning only; personal.yaml is never edited.
if [[ "$SUBCOMMAND" != rollback && "$(bash "$REPO_ROOT/ops/detect-host.sh" --source 2>/dev/null)" == file ]]; then
  if ! _host_drift="$(preflight_host_data_drift "$REPO_ROOT" "$HOST_PROFILE")"; then
    _host_drift_first=1
    while IFS= read -r _host_drift_line; do
      if [[ "$_host_drift_first" == 1 ]]; then ui_warn "host file" "$_host_drift_line"; _host_drift_first=0
      else ui_info "host file" "$_host_drift_line"; fi
    done <<<"$_host_drift"
  fi
fi

# Required tools. In report mode a missing tool is information, not a failure:
# the point of a report is to show what the update would do.
REQUIRED=(git nix chezmoi)
[[ "$HOST_PROFILE" == linux-desktop && -f "$REPO_ROOT/nix/packages/brave/release.json" ]] && REQUIRED+=(curl jq)
if [[ "$HOST_PROFILE" == "macos" ]]; then REQUIRED+=(darwin-rebuild); else REQUIRED+=(home-manager); fi
MISSING=()
for t in "${REQUIRED[@]}"; do have "$t" || MISSING+=("$t"); done
if [[ "${#MISSING[@]}" -eq 0 ]]; then
  ui_ok "tools" "${REQUIRED[*]}"
elif [[ "$MODE" == "apply" ]]; then
  precheck_fail "tools" "missing: ${MISSING[*]} (run: sys-install)"
else
  ui_warn "tools" "missing: ${MISSING[*]} (run: sys-install)"
fi

# Check sudo and Homebrew before the macOS switch. Maintenance later runs
# brew update and upgrades formulae and casks.
if [[ "$MODE$OWNS_SYSTEM" == apply1 ]]; then sudo_check precheck_fail "the new WSL system"; fi
if [[ "$HOST_PROFILE" == "macos" ]]; then
  if [[ "$MODE" == "apply" ]]; then sudo_check precheck_fail "the macOS switch"; fi
  case "$(uname -m)" in arm64) _brew_prefix_default=/opt/homebrew ;; *) _brew_prefix_default=/usr/local ;; esac
  _brew_prefix="${SYS_UPDATE_BREW_PREFIX:-$_brew_prefix_default}"
  if [[ -n "${SYS_UPDATE_BREW+set}" ]]; then _brew_bin="$SYS_UPDATE_BREW"; else _brew_bin="$(command -v brew 2>/dev/null || true)"; fi
  if [[ -z "$_brew_bin" && -x "$_brew_prefix/bin/brew" ]]; then _brew_bin="$_brew_prefix/bin/brew"; fi
  if [[ -z "$_brew_bin" ]]; then
    if [[ "$MODE" == "apply" ]]; then
      precheck_fail "homebrew" "not found (expected $_brew_prefix/bin/brew for this architecture): install Homebrew yourself from https://brew.sh; sys-update does not install it"
    else
      ui_warn "homebrew" "not found (expected $_brew_prefix/bin/brew for this architecture)"
    fi
  elif [[ "$_brew_bin" != "$_brew_prefix"/* ]]; then
    ui_warn "homebrew" "$_brew_bin is not under $_brew_prefix, the prefix for this architecture"
  else
    ui_ok "homebrew" "$_brew_bin"
  fi
fi

# Git makes these files while it writes. After a power cut they stay, and each
# later commit fails. A Git that runs now needs them, so they are only named.
GIT_LOCKS=()
git_locks() {
  local path branch
  branch="$(git -C "$REPO_ROOT" symbolic-ref -q HEAD)" || branch=HEAD
  GIT_LOCKS=()
  while IFS= read -r path; do
    [[ ! -e "$path" ]] || GIT_LOCKS+=("$path")
  done < <(git -C "$REPO_ROOT" rev-parse --path-format=absolute --git-path index.lock --git-path HEAD.lock --git-path "$branch.lock" 2>/dev/null)
  ((${#GIT_LOCKS[@]}))
}
if [[ "$MODE" == apply && "$GIT_STATE" != no-repo ]] && git_locks; then
  # An editor or a prompt holds one for a moment.
  for ((_i = 0; _i < ${SYS_UPDATE_GIT_WAIT:-20}; _i++)); do sleep 0.1; git_locks || break; done
  if ((${#GIT_LOCKS[@]})); then precheck_fail "git lock" "Git is running in this repository, or was cut off: ${GIT_LOCKS[*]##*/}"; fi
fi

# Home Manager's profile directory (not used on macOS, which has no HM profile).
if [[ "$HM_PROFILE_DIR_OK" == 0 && "$HOST_PROFILE" != "macos" ]]; then
  if [[ "$MODE" == "apply" ]]; then
    precheck_fail "home-manager profile" "no profile directory found (looked in $HM_PROFILE_DIR and ${NIX_STATE_DIR:-/nix/var/nix}/profiles/per-user/${USER:-$(id -un)})"
  else
    ui_warn "home-manager profile" "no profile directory found (looked in $HM_PROFILE_DIR and ${NIX_STATE_DIR:-/nix/var/nix}/profiles/per-user/${USER:-$(id -un)})"
  fi
fi

# Check for hand-edited targets before applying with --no-tty. The live audit
# uses the same conflict rules, including the exemption for modify_ scripts.
CHEZMOI_CONFLICTS=()
CHEZMOI_STATUS_OK=1
if have chezmoi; then
  # Every plain chezmoi call needs --source=<repo> where sourceDir is not
  # persisted (ops/lib/chezmoi-source.sh); empty where chezmoi is configured.
  chezmoi_source_set "$REPO_ROOT"
  # Applying from a checkout other than the one chezmoi is configured for would
  # bake this checkout's path into the rendered files (sourceDir in templates).
  if [[ "$MODE" == "apply" && "$CHEZMOI_SOURCE_STATE" == other ]]; then
    precheck_fail "managed files" "chezmoi is configured for $CHEZMOI_SOURCE_PATH; run sys-update from that checkout"
  elif [[ "$CHEZMOI_SOURCE_STATE" == other ]]; then
    ui_warn "managed files" "--apply will refuse: chezmoi is configured for $CHEZMOI_SOURCE_PATH; run sys-update from that checkout"
  fi
  # A failing `chezmoi status` is not "no conflicting local edits": it means unknown.
  if _chezmoi_status="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} status 2>/dev/null)"; then
    chezmoi_collect_conflicts "$_chezmoi_status"
  else
    CHEZMOI_STATUS_OK=0
    if [[ "$MODE" == "apply" ]]; then
      precheck_fail "managed files" "chezmoi status failed, so local edits cannot be ruled out (run: chezmoi $(chezmoi_source_hint)status)"
    else
      ui_warn "managed files" "chezmoi status failed, so local edits cannot be ruled out (run: chezmoi $(chezmoi_source_hint)status)"
    fi
  fi
  if [[ "$CHEZMOI_STATUS_OK" == 0 ]]; then
    :   # already reported above
  elif [[ "${#CHEZMOI_CONFLICTS[@]}" -eq 0 ]]; then
    ui_ok "managed files" "no conflicting local edits"
  else
    yours_blocked "${CHEZMOI_CONFLICTS[@]}"
    if [[ "${#YOURS_BLOCKED[@]}" -eq 0 ]]; then
      ui_warn "managed files" "${#CHEZMOI_CONFLICTS[@]} of yours will be replaced, as you asked: ${CHEZMOI_CONFLICTS[*]}"
      [[ "$MODE" != apply ]] || ui_note warn chezmoi "replaced your files, as you asked: ${CHEZMOI_CONFLICTS[*]}"
    elif [[ "$MODE" == "apply" ]]; then
      precheck_fail "managed files" "${#YOURS_BLOCKED[@]} of yours, edited, deleted or never written by chezmoi: ${YOURS_BLOCKED[*]}"
    else
      ui_warn "managed files" "${#YOURS_BLOCKED[@]} of yours, edited, deleted or never written by chezmoi: ${YOURS_BLOCKED[*]}"
      yours_say "sys-update" "${YOURS_BLOCKED[@]}"
    fi
  fi
fi

# A NixOS system with its own lock in /etc/nixos falls behind silently: this
# update never touches it. A warning only; it never stops the update.
_system_age_rc=0
[[ "$OWNS_SYSTEM" == 1 ]] || _system_age="$(system_packages_age "${SYS_UPDATE_SYSTEM_ROOT:-}")" || _system_age_rc=$?
if [[ "$_system_age_rc" == 1 ]]; then
  ui_info "system packages" "age unknown: no date in the system version or in /etc/nixos/flake.lock"
elif [[ "$OWNS_SYSTEM$_system_age_rc" == 00 ]] && (( _system_age > 30 )); then
  ui_warn "system packages" "$_system_age days old; sys-update does not update them"
  printf '%29s%s\n' "" "To update: docs/platforms/nixos/rebuild.md"
fi

# Disk. A Nix update that runs out of space mid-build is a bad afternoon.
DISK_TARGET="/nix"; [[ -d "$DISK_TARGET" ]] || DISK_TARGET="$HOME"
DISK_FREE_KB="$(df -Pk "$DISK_TARGET" 2>/dev/null | awk 'NR==2 {print $4}')"
if [[ -n "${DISK_FREE_KB:-}" ]]; then
  DISK_FREE_GIB=$((DISK_FREE_KB / 1024 / 1024))
  if (( DISK_FREE_KB < 2 * 1024 * 1024 )); then
    precheck_fail "disk" "${DISK_FREE_GIB} GiB free on $DISK_TARGET — too little for a Nix build"
  elif (( DISK_FREE_KB < 10 * 1024 * 1024 )); then
    ui_warn "disk" "${DISK_FREE_GIB} GiB free on $DISK_TARGET (tight; consider sys-cleanup --gc)"
  else
    ui_ok "disk" "${DISK_FREE_GIB} GiB free on $DISK_TARGET"
  fi
else
  ui_warn "disk" "free space on $DISK_TARGET is unknown (df failed); a build needs at least 2 GiB"
fi

[[ -f "$REPO_ROOT/nix/flake.nix" ]] || precheck_fail "flake" "$REPO_ROOT/nix/flake.nix not found"

if [[ "$PRECHECK_FAILED" == 1 ]]; then
  printf '\n%sUpdate stopped before package updates or activation.%s\n\n' "$UI_C_BOLD" "$UI_C_OFF"
  if ((${#GIT_LOCKS[@]})); then
    printf '  Git lock:  if no Git command and no editor is working in this repository, run:\n            '
    printf ' %q' rm -- "${GIT_LOCKS[@]}"; printf '\n\n'
  fi
  if [[ "$GIT_STATE" == "dirty" && "$ALLOW_DIRTY" != 1 ]]; then
    # Name the files: a bare count sends people to --allow-dirty instead of
    # committing (or porting) the actual change.
    printf '  Changed:\n'
    git -C "$REPO_ROOT" status --short --untracked-files=all 2>/dev/null |
      awk 'NR <= 10 {print "    " $0} END {if (NR > 10) printf "    … and %d more\n", NR - 10}'
    if left_by_unfinished_update; then
      printf '  This is from an update that did not finish.\n  Go back:   sys-update rollback\n  Or keep it:\n'
    fi
    printf '  Resolve:   git -C %q status\n' "$REPO_ROOT"
    printf '             git -C %q add -- <your files> && git -C %q commit -m "chore(config): local changes" -- <your files>\n' "$REPO_ROOT" "$REPO_ROOT"
    printf '             Save and verify your local changes before restoring tracked files. Back up untracked files separately.\n'
    printf '             (name only the files you changed: another session may own the rest)\n'
    printf '             (never git stash: it is shared by every worktree; untracked files must be moved aside or committed by hand)\n'
    printf '  Override:  sys-update --allow-dirty\n\n'
  fi
  yours_blocked ${CHEZMOI_CONFLICTS[@]+"${CHEZMOI_CONFLICTS[@]}"}
  if [[ "${#YOURS_BLOCKED[@]}" -gt 0 ]]; then
    _conflict_paths="$(printf ' ~/%q' "${YOURS_BLOCKED[@]}")"
    printf '  Inspect:   chezmoi %sdiff%s\n' "$(chezmoi_source_hint)" "$_conflict_paths"
    printf '  Keep:      port the edit into the repo source, then: chezmoi %sapply%s\n' "$(chezmoi_source_hint)" "$_conflict_paths"
    printf '  Replace:   sys-update'
    printf ' --replace=~/%q' ${YOURS_ALLOWED[@]+"${YOURS_ALLOWED[@]}"} "${YOURS_BLOCKED[@]}"
    printf '\n             (the repo version wins; keep only the files you want replaced; a copy is kept)\n\n'
  fi
  exit 1
fi

# ── 2. PULL ────────────────────────────────────────────────────────────────
# Before the snapshot and before anything is configured: if the pull brings in
# a newer updater, the run restarts in it (see the re-exec contract at the top),
# so the PRECHECK that gated this run is repeated by the code that will run it.

# reexec_updated <old HEAD> — hands this run (lock, run id, run log) to the
# updated script. A failed exec is a failed update, not a silent continuation
# in the stale updater.
reexec_updated() {
  ui_info "git pull" "the updater changed; restarting in the updated version"
  ui_cleanup
  # An exec drops EXIT traps. Use the running updater's lock functions
  # until the pulled script installs its own trap, even if it cannot load.
  local cleanup
  cleanup="$(declare -f state_lock_owner state_lock_owned state_lock_clear release_state_lock)" || exit 1
  export SYS_UPDATE_REEXEC=1 SYS_UPDATE_RUN_ID="$RUN_ID" SYS_UPDATE_PULLED_FROM="$1"
  shopt -s execfail
  # shellcheck disable=SC2016 # The new shell expands its own arguments.
  exec bash -c "$cleanup"'
    restart_dir=$1 restart_id=$2
    shift 2
    release_restart_lock() { release_state_lock "$restart_dir" "$restart_id"; }
    trap release_restart_lock EXIT
    source "$0"
  ' "$REPO_ROOT/ops/update-all.sh" "$STATE_DIR" "$RUN_ID" \
    ${ORIG_ARGS[@]+"${ORIG_ARGS[@]}"} --no-pull --yes
  ui_err "git pull" "cannot restart the updated updater (exec failed)"
  exit 1
}

# pull_failure: why the pull failed, as far as the repository shows it. Git
# empties FETCH_HEAD before a fetch and fills it when the fetch succeeds.
pull_failure() {
  local fetched up="$GIT_UPSTREAM"
  fetched="$(git -C "$REPO_ROOT" rev-parse --path-format=absolute --git-path FETCH_HEAD 2>/dev/null)"
  if [[ -f "$fetched" && ! -s "$fetched" ]]; then
    printf 'could not fetch from %s' "$up"
  elif ! git -C "$REPO_ROOT" merge-base --is-ancestor HEAD "$up" 2>/dev/null \
    && ! git -C "$REPO_ROOT" merge-base --is-ancestor "$up" HEAD 2>/dev/null; then
    printf 'local commits and %s have diverged' "$up"
  else
    printf 'could not fast-forward to %s' "$up"
  fi
}

if [[ "$MODE" == "apply" && "$ASSUME_YES" != 1 ]]; then
  ui_info "question" "comes after the build; nothing is installed before you say yes"
fi

if [[ "$MODE" == "apply" && "$DO_PULL" == 1 ]]; then
  PHASE=pull
  ui_section "Repository"
  HEAD_BEFORE="$(git -C "$REPO_ROOT" rev-parse HEAD 2>/dev/null || true)"
  if run_step "git pull" "${GIT_TO_DISK[@]}" -C "$REPO_ROOT" pull --ff-only; then
    HEAD_AFTER="$(git -C "$REPO_ROOT" rev-parse HEAD 2>/dev/null || true)"
    if [[ "$HEAD_BEFORE" == "$HEAD_AFTER" ]]; then
      ui_ok "git pull" "already current"
    else
      ui_ok "git pull" "$(git -C "$REPO_ROOT" rev-list --count "$HEAD_BEFORE..$HEAD_AFTER" 2>/dev/null || echo some) new commit(s)"
      reexec_updated "$HEAD_BEFORE"
    fi
  else
    # Offline or diverged must not stop a local-config update.
    _why="$(pull_failure)"
    ui_warn "git pull" "$_why; continuing with the local revision ${HEAD_BEFORE:0:8}, which may be out of date"
    ui_note warn git "$_why (see the run log)"
  fi
fi

# ── 3. SNAPSHOT ─────────────────────────────────────────────────────────────

HM_PKGS_BEFORE=""; PROFILE_PKGS_BEFORE=""; MISE_BEFORE=""; MISE_OK=0
HM_GEN_BEFORE=""; HM_PATH_BEFORE=""; SNAPSHOT_DIR=""; BUILD_OUT=""
PLAN_REMOVED=unknown
# The snapshot script's stderr file; on_exit removes it if the run stops mid-snapshot.
SNAPSHOT_ERR=""

# Only a lock that matches HEAD is ours to commit afterwards; local edits to it
# (possible under --allow-dirty) are the user's to keep or discard. Decided
# here so the run record can carry it (it is also what a restore will trust).
LOCK_WAS_CLEAN=0
UPDATE_FILES=(nix/flake.lock)
[[ -f "$REPO_ROOT/nix/packages/brave/release.json" ]] && UPDATE_FILES+=(nix/packages/brave/release.json)
if [[ "$GIT_STATE" != "no-repo" ]] \
  && git -C "$REPO_ROOT" ls-files --error-unmatch nix/flake.lock >/dev/null 2>&1 \
  && git -C "$REPO_ROOT" diff --quiet HEAD -- "${UPDATE_FILES[@]}" 2>/dev/null; then
  LOCK_WAS_CLEAN=1
fi

if [[ "$MODE" == "apply" ]]; then
  ui_section "Snapshot"
  PHASE=snapshot
  RUN_META_OWNED=1
  # Every record is checked: a rollback handle that could not be written must
  # stop the run here, before anything is changed.
  meta_put run_id "$RUN_ID" || meta_failed run_id
  meta_put repo "$REPO_ROOT" || meta_failed repo
  meta_put host "$HOST_PROFILE" || meta_failed host
  meta_put hm_profile "$HM_PROFILE" || meta_failed hm_profile
  meta_put log "$RUN_LOG" || meta_failed log
  meta_put lock_was_clean "$LOCK_WAS_CLEAN" || meta_failed lock_was_clean

  HM_GEN_BEFORE="$(hm_generation || true)"
  HM_PATH_BEFORE="$(profile_target "$HM_PROFILE")"
  if [[ -n "$HM_GEN_BEFORE" ]]; then meta_put hm_gen_before "$HM_GEN_BEFORE" || meta_failed hm_gen_before; fi
  if [[ -n "$HM_PATH_BEFORE" ]]; then meta_put hm_path_before "$HM_PATH_BEFORE" || meta_failed hm_path_before; fi

  # GC roots: the closures a rollback needs must survive nix-gc.timer,
  # sys-cleanup --gc and nix-collect-garbage while this run is the last one.
  # Without --indirect on purpose: the symlink is the root, and Nix registers
  # it for us. Rooting is fail-closed, before anything is changed. Moving
  # SYS_UPDATE_STATE_DIR afterwards leaves these roots dangling.
  GCROOT_DIR="$STATE_DIR/gcroots/$RUN_ID"
  # root_closure <label> <store path> <root name> <meta key>
  root_closure() {
    if have nix-store && mkdir -p "$GCROOT_DIR" && run_step "gc root" nix-store --realise "$2" --add-root "$GCROOT_DIR/$3"; then
      meta_put "$4" "$GCROOT_DIR/$3" || meta_failed "$4"
      ui_ok "gc root" "$1 pinned"
    else
      ui_err "gc root" "cannot pin the current $1 — refusing to apply without a way back"
      exit 1
    fi
  }
  if [[ -n "$HM_PATH_BEFORE" ]]; then root_closure "Home Manager generation" "$HM_PATH_BEFORE" hm gcroot
  else meta_put gcroot none || meta_failed gcroot; fi
  if [[ "$HOST_PROFILE" == macos ]]; then
    DARWIN_LINK="${SYS_UPDATE_DARWIN_SYSTEM_LINK:-/run/current-system}"
    DARWIN_BEFORE="$(readlink -f -- "$DARWIN_LINK" 2>/dev/null || true)"
    if [[ -n "$DARWIN_BEFORE" && -d "$DARWIN_BEFORE" ]]; then
      meta_put darwin_system_before "$DARWIN_BEFORE" || meta_failed darwin_system_before
      root_closure "darwin system" "$DARWIN_BEFORE" darwin darwin_gcroot
    fi
  fi
  if [[ "$OWNS_SYSTEM" == 1 ]]; then
    SYSTEM_BEFORE="$(profile_target "$SYSTEM_PROFILE")"
    meta_put system_before "$SYSTEM_BEFORE" || meta_failed system_before
    root_closure "WSL system" "$SYSTEM_BEFORE" system system_gcroot
  fi
  HM_PKGS_BEFORE="$(packages_in_profile "$HM_PROFILE")"
  PROFILE_PKGS_BEFORE="$(packages_in_profile "$HOME/.nix-profile")"
  if MISE_BEFORE="$(cd -- "$HOME" && mise_versions)"; then MISE_OK=1; fi
  if [[ -z "$HM_PKGS_BEFORE" && -e "$HM_PROFILE" ]]; then ui_warn "package state" "the installed packages could not be listed; the summary cannot name what changed"
  else ui_ok "package state" "$(printf '%s\n' "$HM_PKGS_BEFORE" | grep -cvFx -e "$UVR_EMPTY_SET" -e "") Home Manager packages recorded"; fi

  if [[ -f "$REPO_ROOT/nix/flake.lock" ]]; then
    if cp "$REPO_ROOT/nix/flake.lock" "$LOCK_BACKUP" 2>/dev/null; then
      meta_put flake_lock_backup "$LOCK_BACKUP" || meta_failed flake_lock_backup
      ui_ok "flake.lock" "backed up"
    else
      ui_err "flake.lock" "backup failed"; exit 1
    fi
  fi

  if [[ -f "$REPO_ROOT/nix/packages/brave/release.json" ]]; then
    if cp "$REPO_ROOT/nix/packages/brave/release.json" "$RUN_DIR/$RUN_ID.brave.json"; then
      meta_put brave_release_backup "$RUN_DIR/$RUN_ID.brave.json" || meta_failed brave_release_backup
    else
      ui_err "Brave release" "backup failed"; exit 1
    fi
  fi

  # Fail closed: no snapshot script, or a failed snapshot, means no way back.
  # --print-dir keeps stdout to the directory alone; stderr is shown on
  # failure and always appended to the run log.
  if [[ ! -x "$REPO_ROOT/ops/snapshot-home.sh" ]]; then
    ui_err "dotfiles" "snapshot script missing or not executable — refusing to apply without a way back"
    exit 1
  fi
  SNAPSHOT_ERR="$(mktemp "${TMPDIR:-/tmp}/sys-update-snapshot.XXXXXX")"
  if SNAPSHOT_DIR="$("$REPO_ROOT/ops/snapshot-home.sh" --print-dir 2>"$SNAPSHOT_ERR" < /dev/null)" \
      && [[ -n "$SNAPSHOT_DIR" && -d "$SNAPSHOT_DIR" ]]; then
    cat "$SNAPSHOT_ERR" >> "$RUN_LOG"
    rm -f -- "${SNAPSHOT_ERR:?}"
    meta_put snapshot_dir "$SNAPSHOT_DIR" || meta_failed snapshot_dir
    ui_ok "dotfiles" "snapshot → $(tilde "$SNAPSHOT_DIR")"
  else
    cat "$SNAPSHOT_ERR" >> "$RUN_LOG"
    UI_LAST_LOG="$SNAPSHOT_ERR"
    ui_err "dotfiles" "snapshot failed — refusing to apply without a way back"
    [[ -n ${SNAPSHOT_ERR:-} ]] && rm -f -- "$SNAPSHOT_ERR"; UI_LAST_LOG=""
    exit 1
  fi

  # The pointer moves only now, once the record is complete, and atomically
  # (temp file + rename): a reader never sees a half-written or premature one.
  meta_put status started || meta_failed status
  [[ -f "$STATE_DIR/last-run" ]] && PREVIOUS_RUN="$(sed -n 1p "$STATE_DIR/last-run")"
  if ! point_last_run "$RUN_META"; then
    ui_err "last-run" "cannot write $(tilde "$STATE_DIR/last-run") — refusing to apply without a rollback pointer"
    exit 1
  fi

  PHASE=prepare
fi

# Only once this run goes ahead: a cancelled one removes nothing older.
prune_old_runs() {
  local old_meta old_id old_file old_root
  # Keep the last N runs. Logs are cheap, but not unbounded. Everything a run
  # owns is named "<run id>.*"; the run last-run points at is never pruned.
  KEEP_RUNS="${SYS_UPDATE_KEEP_RUNS:-20}"
  while IFS= read -r old_meta; do
    [[ "$old_meta" == "$RUN_META" ]] && continue
    old_id="$(basename "$old_meta" .meta)"
    [[ -n "$old_id" ]] || continue
    for old_file in "$RUN_DIR/$old_id".*; do
      [[ -e "$old_file" ]] && rm -f -- "$old_file"
    done
    rm -rf -- "${STATE_DIR:?}/gcroots/$old_id"
  done < <(find "$RUN_DIR" -maxdepth 1 -name '*.meta' -type f 2>/dev/null \
    | LC_ALL=C sort -r | tail -n "+$((KEEP_RUNS + 1))")
  # A cancelled run leaves only its log.
  while IFS= read -r old_file; do
    [[ -e "${old_file%.log}.meta" || "$old_file" == "$RUN_LOG" ]] || rm -f -- "$old_file"
  done < <(find "$RUN_DIR" -maxdepth 1 -name '*.log' -type f 2>/dev/null \
    | LC_ALL=C sort -r | tail -n "+$((KEEP_RUNS + 1))")
  # GC roots also expire with age (KEEP_DAYS, default 14; the generations themselves stay), except
  # the one of the run last-run now points at.
  GCROOT_KEEP_DAYS="${KEEP_DAYS:-14}"
  [[ "$GCROOT_KEEP_DAYS" =~ ^[0-9]+$ ]] || GCROOT_KEEP_DAYS=14
  while IFS= read -r -d '' old_root; do
    [[ -n "$old_root" ]] && rm -rf -- "$old_root"
  done < <(find "$STATE_DIR/gcroots" -mindepth 1 -maxdepth 1 -type d \
    -mtime "+$((10#$GCROOT_KEEP_DAYS))" ! -name "$RUN_ID" -print0 2>/dev/null)
}

# ── 4. PREPARE ────────────────────────────────────────────────────────────────

ui_section "$([[ "$MODE" == apply ]] && echo Updating || echo Plan)"
STEP_FAILED=0
step_fail() { ui_err "$1" "$2"; STEP_FAILED=1; }
# phase_status <value>: record a phase marker; a lost marker is a warning here,
# because only "activating" (set_status ... || meta_failed) must not be lost.
phase_status() { set_status "$1" || ui_warn "metadata" "could not record status=$1"; }
# update_failed [what did or did not change]
update_failed() {
  printf '\n%sUpdate failed.%s%s Full log: %s\n' "$UI_C_ERR" "$UI_C_OFF" "${1:+ $1}" "${RUN_LOG:-n/a}"
}

# git pull ------------------------------------------------------------------
# An apply has already pulled (see PULL above); report mode only shows the step.
if [[ "$MODE" == "report" && "$DO_PULL" == 1 ]]; then
  run_step "git pull" git -C "$REPO_ROOT" pull --ff-only
elif [[ "$DO_PULL" != 1 && "$GIT_STATE" != "no-repo" ]]; then
  if [[ "$REEXEC_CHILD" == 1 ]]; then
    _pull_why="pulled by the run that restarted this updater"
    [[ "$PULLED_FROM" =~ ^[0-9a-f]{7,64}$ ]] && _pull_why="$_pull_why (repo was at ${PULLED_FROM:0:12})"
  elif [[ "$GIT_STATE" == dirty ]]; then _pull_why="worktree has local changes"
  elif [[ "$GIT_UPSTREAM_RC" == 0 && -n "$GIT_UPSTREAM" ]]; then _pull_why="--no-pull"
  else _pull_why="no upstream configured"; fi
  ui_skip "git pull" "$_pull_why"
fi

# chezmoi_plan: sets CHEZMOI_LIST (what chezmoi would write now, or "unknown")
# and CHEZMOI_SEEN, that list with a hash of the contents, to notice a change.
# Only the hash is kept: the contents can be private.
# Returns 1 when the changes cannot be read: a later edit would go unnoticed.
chezmoi_plan() {
  local seen
  CHEZMOI_LIST=""; CHEZMOI_SEEN=""
  have chezmoi || return 0
  CHEZMOI_LIST="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} status 2>/dev/null)" || CHEZMOI_LIST=unknown
  seen="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} diff --no-pager 2>/dev/null | git hash-object --stdin)" || return 1
  CHEZMOI_SEEN="$CHEZMOI_LIST $seen"
}

# home_files_check: files of yours where the new version puts its own, and a --replace
# that names no such file: a wrong name must not look like it worked.
HOME_VERSION=""
home_files_check() {
  HOME_VERSION="$BUILD_OUT"
  if [[ "$HOST_PROFILE" == macos ]]; then
    HOME_VERSION="$(nix-store -qR "$BUILD_OUT" 2>/dev/null | grep -- '-home-manager-generation$' | tail -n1)" || HOME_VERSION=""
  fi
  if ! hm_collect_yours "$HOME_VERSION"; then
    step_fail "home files" "cannot read which files the new version holds, so files of yours could be in the way"
    return
  fi
  yours_blocked ${HM_YOURS[@]+"${HM_YOURS[@]}"}
  if ((${#YOURS_BLOCKED[@]})); then
    step_fail "home files" "${#YOURS_BLOCKED[@]} of yours are in the way of Home Manager"
    yours_say "sys-update" "${YOURS_BLOCKED[@]}"
    return
  fi
  if ((${#HM_YOURS[@]})); then ui_warn "home files" "${#HM_YOURS[@]} of yours will be moved to <file>.hm-bak, as you asked: ${HM_YOURS[*]}"; fi
  chezmoi_yours_unknown "$HOME_VERSION" ${HM_YOURS[@]+"${HM_YOURS[@]}"} ${CHEZMOI_CONFLICTS[@]+"${CHEZMOI_CONFLICTS[@]}"}
  if ((${#YOURS_UNUSED[@]})); then
    step_fail "--replace" "not a file of yours that this update would replace: ${YOURS_UNUSED[*]}"
  fi
}

# flake inputs --------------------------------------------------------------
lock_inputs() {
  [[ -f "$1" ]] && have jq || return 0
  jq -r '.nodes | to_entries[] | [.key, (.value.locked.rev // .value.locked.narHash // "")] | @tsv' "$1" 2>/dev/null
}
LOCK_BEFORE="$(lock_inputs "$REPO_ROOT/nix/flake.lock")"

# Everything up to the question works on this copy (ops/lib/update-stage.sh).
# A preview runs nothing, so it names the repository itself.
STAGE="$REPO_ROOT"
if [[ "$MODE" == apply ]]; then
  if ! FINGERPRINT="$(repo_fingerprint "$REPO_ROOT" "${UPDATE_FILES[@]}")" || ! stage_create "$REPO_ROOT"; then
    ui_err "private copy" "cannot copy the repository to ${TMPDIR:-/tmp}"
    update_failed "Nothing was changed."; exit 1
  fi
  STAGE="$STAGE_DIR"
fi

# Record a writer's output hash even on step failure when available.
# restore_guarded checks this hash or uses its interrupted-writer fallback.
record_written_hash() {
  [[ "$MODE" == apply && -f "$2" ]] || return 0
  local hash
  if ! hash="$(git hash-object -- "$2")" || ! meta_put "$1" "$hash"; then
    step_fail "metadata" "cannot record $1 — a restore could not tell whose edit the file holds"
  fi
}

# record_writer_started <meta key>: written BEFORE the writer runs, so a failure
# path knows this run is the one that may have changed the file. An unrecorded
# marker stops the run before the writer starts.
record_writer_started() {
  [[ "$MODE" == apply ]] || return 0
  meta_put "$1" 1 || meta_failed "$1"
}

run_step "flake inputs" nix flake update --flake "$STAGE/nix"; FLAKE_UPDATE_RC=$?
if [[ "$FLAKE_UPDATE_RC" == 0 && "$MODE" == apply ]] && grep -qF -- "$STAGE" "$STAGE/nix/flake.lock" 2>/dev/null; then
  step_fail "flake inputs" "the new lock file names the private copy, which is deleted after the run"
elif [[ "$FLAKE_UPDATE_RC" == 0 ]]; then
  if [[ "$MODE" == "apply" ]]; then
    LOCK_AFTER="$(lock_inputs "$STAGE/nix/flake.lock")"
    if [[ -n "$LOCK_BEFORE" && -n "$LOCK_AFTER" ]]; then
      read -r _ n_up n_add n_rm _ <<< "$(package_delta "$LOCK_BEFORE" "$LOCK_AFTER" | grep '^summary' | tr '\t' ' ')"
      if (( n_up + n_add + n_rm == 0 )); then ui_ok "flake inputs" "already current"
      else ui_ok "flake inputs" "$((n_up + n_add)) input(s) updated"; fi
    else
      ui_ok "flake inputs" "refreshed"
    fi
  fi
  ui_scan_warnings
else
  step_fail "flake inputs" "nix flake update failed"
fi

# Linux Brave is packaged here because nixpkgs no longer provides it. Refresh
# the binary lock alongside flake inputs so browser security updates continue.
if [[ "$STEP_FAILED" == 0 && "$HOST_PROFILE" == linux-desktop ]] \
  && [[ -f "$REPO_ROOT/nix/packages/brave/release.json" ]]; then
  run_step "Brave release" bash "$STAGE/ops/update-brave.sh"; BRAVE_UPDATE_RC=$?
  if [[ "$BRAVE_UPDATE_RC" == 0 ]]; then
    [[ "$MODE" == apply ]] && ui_ok "Brave release" "official stable release checked"
  else
    step_fail "Brave release" "could not verify the latest official release — nothing was applied"
  fi
fi

# flake check ---------------------------------------------------------------
if [[ "$STEP_FAILED" == 0 ]]; then
  CHECK_ARGS=("$STAGE/nix")
  [[ "$FULL_CHECK" == 1 ]] && CHECK_ARGS=(--all-systems "${CHECK_ARGS[@]}")
  if run_step "flake check" bash "$REPO_ROOT/ops/flake-check.sh" "${CHECK_ARGS[@]}"; then
    ui_scan_warnings
    if [[ "$MODE" == "apply" ]]; then
      if [[ "$FULL_CHECK" == 1 ]]; then
        ui_ok "flake check" "all systems"
      else
        CHECK_SYSTEM="$(nix eval --impure --raw --expr builtins.currentSystem 2>/dev/null)"
        ui_ok "flake check" "${CHECK_SYSTEM:-this host} (use --full-check for every platform)"
      fi
    fi
  else
    step_fail "flake check" "the updated lock does not evaluate — nothing was applied"
  fi
fi

# selection_seen: the local selection as Nix gets it, to notice a change.
selection_seen() {
  printf '%s ' "${SELECTION_ARGS[*]-}"
  if ((${#SELECTION_ARGS[@]})); then git hash-object -- "$SELECTION_DIR/selection.toml"; fi
}

# Build the actual host closure before applying dotfiles or activating it.
# flake check alone does not validate arbitrary homeConfigurations outputs.
if [[ "$STEP_FAILED" == 0 ]]; then
  if [[ "$HOST_PROFILE" == macos ]]; then
    BUILD_TARGET="darwinConfigurations.macos.system"
  else
    BUILD_TARGET="homeConfigurations.$HM_ATTR.activationPackage"
  fi
  # The local selection (ops/lib/selection.sh) applies here and at the switch
  # below; the flake check above and CI keep evaluating the committed default.
  # An invalid selection fails this build, before anything is activated.
  if ! selection_args; then
    step_fail "selection" "the saved choice of groups cannot be read: $SELECTION_DIR/selection.toml"
  elif SELECTION_SEEN="$(selection_seen)"; run_step "host build" nix build --no-link "$STAGE/nix#$BUILD_TARGET" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"}; then
    [[ "$MODE" == apply ]] && ui_ok "host build" "$HOST_PROFILE ready to activate"
  else
    step_fail "host build" "build failed — dotfiles and active generation were not changed"
  fi
fi

# build_system FLAKE: sets SYSTEM_OUT. It names a folder, or the build failed.
SYSTEM_TARGET=nixosConfigurations.wsl-nixos.config.system.build.toplevel
SYSTEM_OUT=""
build_system() {
  SYSTEM_OUT="$(nix build --no-link --print-out-paths "$1#$SYSTEM_TARGET" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"} 2>/dev/null | tail -n1)"
  [[ -n "$SYSTEM_OUT" && -d "$SYSTEM_OUT" ]]
}
if [[ "$STEP_FAILED" == 0 && "$OWNS_SYSTEM" == 1 ]]; then
  if ! run_step "system build" nix build --no-link "$STAGE/nix#$SYSTEM_TARGET" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"}; then
    step_fail "system build" "build failed — nothing was activated"
  elif [[ "$MODE" == apply ]]; then
    if build_system "$STAGE/nix"; then ui_ok "system build" "WSL system ready"
    else step_fail "system build" "could not resolve the built system — nothing was activated"; fi
  fi
fi

# A hand-installed `nix profile` package that ships a file Home Manager now
# also ships makes the switch fail after home-manager-path is already gone
# (git drops off PATH). Stop here instead, with the exact fix.
if [[ "$STEP_FAILED" == 0 && "$MODE" == apply ]]; then
  # Fail closed: a build that exits non-zero, prints nothing or names a path
  # that is not a directory cannot be checked for collisions, so it stops here.
  BUILD_OUT=""
  if _build_paths="$(nix build --no-link --print-out-paths "$STAGE/nix#$BUILD_TARGET" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"} 2>/dev/null)"; then
    BUILD_OUT="$(printf '%s\n' "$_build_paths" | tail -n1)"
  fi
  if [[ -z "$BUILD_OUT" || ! -d "$BUILD_OUT" ]]; then
    step_fail "host build" "could not resolve the built closure (nix build --print-out-paths failed or printed no directory) — nothing was applied"
  elif [[ "$HOST_PROFILE" != macos ]]; then
    if ! hm_collect_conflicts "$HOME/.nix-profile/manifest.json" "$BUILD_OUT/home-path"; then
      step_fail "nix profile" "cannot check nix-profile conflicts: inspect the manifest with nix profile list"
      damaged_profile_hint
    elif ((${#HM_CONFLICTS[@]})); then
      step_fail "nix profile" "${#HM_CONFLICT_PKGS[@]} hand-installed package(s) collide with Home Manager: ${HM_CONFLICTS[*]//$'\t'/ ships }"
      printf '  Fix:       nix profile remove %s   (Home Manager now provides it), then sys-update\n' "${HM_CONFLICT_PKGS[*]}"
    fi
  fi
fi

if [[ "$STEP_FAILED" == 0 && "$MODE" == apply ]]; then
  if [[ "$HOST_PROFILE" == macos ]]; then _active="${DARWIN_BEFORE:-}"; else _active="$HM_PATH_BEFORE"; fi
  ui_section "Plan"
  report_planned_changes "$_active" "$BUILD_OUT"
  chezmoi_plan || step_fail "managed files" "chezmoi diff failed, so an edit during the update could not be noticed; see: chezmoi $(chezmoi_source_hint)diff"
  CHEZMOI_PLAN="$CHEZMOI_SEEN"
  if [[ "$CHEZMOI_LIST" == unknown ]]; then step_fail "managed files" "chezmoi status failed, so files of yours could be in the way; see: chezmoi $(chezmoi_source_hint)status"
  else ui_info "managed files" "$(grep -c '^.[^ ]' <<< "$CHEZMOI_LIST" || true) to write"
    # The build takes long enough for an edit by hand since Preflight. chezmoi
    # would stop at that file, with the ones before it already written.
    chezmoi_collect_conflicts "$CHEZMOI_LIST"
    yours_blocked ${CHEZMOI_CONFLICTS[@]+"${CHEZMOI_CONFLICTS[@]}"}
    if [[ "${#YOURS_BLOCKED[@]}" -gt 0 ]]; then
      step_fail "managed files" "${#YOURS_BLOCKED[@]} of yours, edited, deleted or never written by chezmoi: ${YOURS_BLOCKED[*]}"
    fi
  fi
  home_files_check
  if [[ "$OWNS_SYSTEM" == 1 ]]; then
    if [[ "$SYSTEM_OUT" == "$SYSTEM_BEFORE" ]]; then ui_info "system" "no change"
    else ui_info "system" "a new version, for the next start of WSL; to compare: nix store diff-closures $SYSTEM_BEFORE $SYSTEM_OUT"; fi
  fi
  ui_info "not listed" "new versions from mise and nix profile$([[ "$HOST_PROFILE" == macos ]] && echo ' and Homebrew'); they come after this step"
elif [[ "$MODE" == report ]]; then
  ui_info "removals" "not known in this preview; to see them, run: sys-update --selection-diff"
fi

# ── 4b. CONFIRM ─────────────────────────────────────────────────────────────

confirm_plan() {
  local ask="Install this version on $HOST_PROFILE?" ans=""
  [[ "$ASSUME_YES" == 1 ]] && return 0
  case "$PLAN_REMOVED" in
    0) ;;
    1) ask+=" 1 package entry will be removed." ;;
    unknown) ask+=" The package changes are unknown." ;;
    *) ask+=" $PLAN_REMOVED package entries will be removed." ;;
  esac
  [[ "$DO_GC" != 1 || "$DO_CLEANUP" != 1 ]] \
    || ask+=" Afterwards, old Home Manager versions that are not protected and unused store files are deleted for good (--gc)."
  # Keep the build while the question waits: a garbage collection may run.
  run_step "gc root" nix-store --realise "$BUILD_OUT" --add-root "$GCROOT_DIR/next" \
    || ui_warn "gc root" "cannot pin the new version; a garbage collection now could remove it"
  [[ "$OWNS_SYSTEM" != 1 ]] || run_step "gc root" nix-store --realise "$SYSTEM_OUT" --add-root "$GCROOT_DIR/next-system" \
    || ui_warn "gc root" "cannot pin the new system; a garbage collection now could remove it"
  PHASE=confirm
  printf '\n%s [y/N] ' "$ask"
  read -r ans
  # A cancel ends in cancel_run (on_exit), like an interrupt here.
  [[ "$ans" == y || "$ans" == Y ]] || exit 1
  printf '\n'
  PHASE=prepare
}

# write_pins: puts the pins that were built and shown into the repository.
# What is applied must be what was shown, so it stops when somebody changed the
# pins, the managed files or the build result meanwhile. --yes does not skip it.
write_pins() {
  local file backup key now out recheck=0 write=()
  for file in "${UPDATE_FILES[@]}"; do
    case "$file" in nix/flake.lock) backup="$LOCK_BACKUP" ;; *) backup="$RUN_DIR/$RUN_ID.brave.json" ;; esac
    if [[ ! -f "$STAGE/$file" ]] || cmp -s -- "$STAGE/$file" "$backup"; then
      # Not changed by this run; an edit by somebody else can still change the build.
      if [[ -f "$backup" ]] && ! cmp -s -- "$backup" "$REPO_ROOT/$file"; then recheck=1; fi
      continue
    fi
    if [[ -e "$REPO_ROOT/$file" || -f "$backup" ]] && ! cmp -s -- "$backup" "$REPO_ROOT/$file"; then
      step_fail "$file" "changed while the update was prepared; it was kept. Run sys-update again"
      return
    fi
    write+=("$file")
  done
  if ! chezmoi_plan || [[ "$CHEZMOI_SEEN" != "$CHEZMOI_PLAN" ]]; then
    step_fail "managed files" "changed while the update was prepared. Run sys-update again"
    return
  fi
  for file in ${write[@]+"${write[@]}"}; do
    key="$(update_file_key "$file")"
    record_writer_started "${key/hash_written/writer_started}"
    if ! cp -- "$STAGE/$file" "$REPO_ROOT/$file.tmp.$$" || ! mv -f -- "$REPO_ROOT/$file.tmp.$$" "$REPO_ROOT/$file"; then
      rm -f -- "$REPO_ROOT/$file.tmp.$$"
      step_fail "$file" "cannot be written"
      return
    fi
    record_written_hash "$key" "$REPO_ROOT/$file"
  done
  home_files_check
  [[ "$STEP_FAILED" == 0 ]] || return
  # The same files give the same build. If others were edited meanwhile, ask Nix.
  selection_args || { step_fail "selection" "changed while the update was prepared. Run sys-update again"; return; }
  [[ "$(selection_seen)" == "$SELECTION_SEEN" ]] || recheck=1
  if ! now="$(repo_fingerprint "$REPO_ROOT" "${UPDATE_FILES[@]}")" || [[ "$recheck" == 1 || "$now" != "$FINGERPRINT" ]]; then
    out="$(nix build --no-link --print-out-paths "$REPO_ROOT/nix#$BUILD_TARGET" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"} 2>/dev/null | tail -n1)"
    local planned="$SYSTEM_OUT" same=1
    [[ "$out" == "$BUILD_OUT" ]] || same=0
    if [[ "$OWNS_SYSTEM" == 1 ]]; then build_system "$REPO_ROOT/nix" && [[ "$SYSTEM_OUT" == "$planned" ]] || same=0; fi
    [[ "$same" == 1 ]] \
      || step_fail "repository" "was edited while the update was prepared, and the result no longer matches the plan. Run sys-update again"
  fi
}

# ── 5. ACTIVATE ────────────────────────────────────────────────────────────
# Activation has not started. On failure the exit handler attempts guarded
# recovery of flake.lock and the Brave release file.
if [[ "$STEP_FAILED" == 1 ]]; then update_failed "Nothing was activated."; exit 1; fi
if [[ "$MODE" == "apply" ]]; then
  confirm_plan
  # The build can outlast the sudo login (5 minutes by default). During the
  # switch the question would be hidden, with the dotfiles already written.
  if [[ "$HOST_PROFILE" == macos ]]; then sudo_check step_fail "the macOS switch"; fi
  if [[ "$OWNS_SYSTEM" == 1 ]]; then sudo_check step_fail "the new WSL system"; fi
  to_disk
  if [[ "$STEP_FAILED" == 0 ]]; then write_pins; fi
  if [[ "$STEP_FAILED" == 1 ]]; then update_failed "Nothing was activated."; exit 1; fi
  prune_old_runs
  phase_status prepared
  # Recorded before anything is applied: rollback reads it to know the profile
  # may have moved. PHASE is still "prepare", so a failed write restores the lock.
  set_status activating || meta_failed status
  PHASE=activate
fi

# check_activated_target — the activation is only real if the profile now is
# the closure PREPARE built (a switch can exit 0 and leave the old generation).
check_activated_target() {
  local link want got
  if [[ "$HOST_PROFILE" == macos ]]; then link="${SYS_UPDATE_DARWIN_SYSTEM_LINK:-/run/current-system}"
  else link="$HM_PROFILE"; fi
  want="$(readlink -f -- "$BUILD_OUT" 2>/dev/null || true)"
  got="$(readlink -f -- "$link" 2>/dev/null || true)"
  if [[ -n "$want" && "$got" == "$want" ]]; then return 0; fi
  step_fail "activation" "$(tilde "$link") does not point at the built closure (expected ${want:-nothing}, found ${got:-nothing})"
  return 1
}

# chezmoi -------------------------------------------------------------------
if [[ "$STEP_FAILED" == 0 ]] && have chezmoi; then
  chezmoi_source_set "$REPO_ROOT"
  if PENDING="$(chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} status 2>/dev/null)"; then
    _pending_files="$PENDING"
    PENDING="$(grep -c . <<< "$PENDING" || true)"
  else
    PENDING=unknown; _pending_files="chezmoi status failed"
  fi
  CHEZMOI_ARGS=()
  [[ "${#CHEZMOI_SOURCE_ARGS[@]}" -gt 0 ]] && CHEZMOI_ARGS+=("${CHEZMOI_SOURCE_ARGS[@]}")
  CHEZMOI_ARGS+=(apply --no-tty)
  # Log which files change before applying them, not their contents: those can
  # be private, and a log gets shared. "chezmoi diff" shows them before a run.
  [[ "$MODE" == "apply" ]] && { ui_log_only ""; ui_log_only "\$ chezmoi status"; ui_log_only "$_pending_files"; }
  # The files of yours that you named, and then the rest without --force: chezmoi
  # stops at one that it wrote and you edited meanwhile, not at one that it merges.
  _named_ok=1
  if [[ "$MODE" == apply && "${#CHEZMOI_CONFLICTS[@]}" -gt 0 ]]; then
    run_step "chezmoi --replace" chezmoi_apply_named || _named_ok=0
  fi
  if [[ "$_named_ok" == 1 ]] && run_step "chezmoi" chezmoi "${CHEZMOI_ARGS[@]}"; then
    [[ "$MODE" != apply ]] || chezmoi_ours_save || ui_warn "chezmoi" "could not save which dotfiles are from this repository; the next run can ask for them again"
    if [[ "$MODE" == apply ]]; then
      case "$PENDING" in
        unknown) ui_ok "chezmoi" "applied; how many files changed is unknown (chezmoi status failed)" ;;
        0) ui_ok "chezmoi" "already in sync" ;;
        *) ui_ok "chezmoi" "$PENDING file(s) applied" ;;
      esac
    fi
  else
    step_fail "chezmoi" "not all dotfiles were applied; see what differs: chezmoi $(chezmoi_source_hint)diff"
  fi
fi

# home-manager / darwin-rebuild ---------------------------------------------
if [[ "$STEP_FAILED" == 0 ]]; then
  if [[ "$HOST_PROFILE" == "macos" ]]; then
    if run_step "darwin-rebuild" hm_with_files "$HOME_VERSION" sudo darwin-rebuild switch --flake "$REPO_ROOT/nix#macos" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"}; then
      ui_scan_warnings
      if [[ "$MODE" == "apply" ]] && check_activated_target; then ui_ok "darwin-rebuild" "switched"; fi
    else
      step_fail "darwin-rebuild" "switch failed"
    fi
  else
    # hm_switch_raw is the shared `home-manager switch` (ops/lib/hm-switch.sh);
    # the conflict check already ran above.
    # record_hm_switch <started|done|unchanged>: a rollback activates again after
    # "started". Without that word it could miss a half-finished switch, so there
    # is no switch then. The other two only save it an activation.
    record_hm_switch() { [[ "$MODE" != apply ]] || meta_put hm_switch "$1"; }
    record_hm_switch started || meta_failed hm_switch
    [[ "$MODE" != apply ]] || { nix_to_disk; to_disk; }
    _packages_before="$(profile_target "$HOME/.nix-profile")"
    if run_step "home-manager" hm_switch_raw "$REPO_ROOT/nix" "$HM_ATTR" "$BUILD_OUT"; then
      record_hm_switch "done" || ui_warn "metadata" "could not record hm_switch"
      ui_scan_warnings
      if [[ "$MODE" == "apply" ]] && check_activated_target; then
        ui_ok "home-manager" "generation $(hm_generation || echo '?')"
      fi
    else
      # Say whether the failed switch got as far as moving the profile.
      _hm_now="$(profile_target "$HM_PROFILE")"
      # Stopped before it changed anything, by a file in the way: nothing to repair.
      if [[ -n "$_packages_before" && "$(profile_target "$HOME/.nix-profile")" == "$_packages_before" && "$_hm_now" == "$HM_PATH_BEFORE" ]]; then
        record_hm_switch unchanged || ui_warn "metadata" "could not record hm_switch"
      fi
      if [[ -n "$_hm_now" && "$_hm_now" != "$HM_PATH_BEFORE" ]]; then
        step_fail "home-manager" "switch failed — the profile moved to $(tilde "$_hm_now"); roll back with: sys-update rollback"
      else
        step_fail "home-manager" "switch failed — the previous generation is still active"
      fi
    fi
  fi
fi

# The system comes last: when an earlier step fails, it stays as it is.
if [[ "$STEP_FAILED" == 0 && "$OWNS_SYSTEM" == 1 ]]; then
  if [[ "$MODE" != apply ]]; then set_next_system "<the built system>" || true
  elif [[ "$SYSTEM_OUT" == "$SYSTEM_BEFORE" ]]; then ui_ok "system" "no change"
  elif set_next_system "$SYSTEM_OUT"; then ui_ok "system" "set for the next start"; say_restart_wsl
  else step_fail "system" "not changed or not known; go back with: sys-update rollback"; fi
fi

if [[ "$STEP_FAILED" == 1 ]]; then update_failed; exit 1; fi
if [[ "$MODE" == "apply" ]]; then
  phase_status activated
  PHASE=verify
fi

# ── 6. VERIFY (the gate) ────────────────────────────────────────────────────
# What must hold for the update to be committed. The profile target check
# above is part of it and cannot be skipped; --skip-verify skips what follows
# (and the CHECKS), and the run then says it was not runtime-verified.
#
# Hard: on linux-desktop `brave --version` runs, and the default-browser MIME
# mappings equal brave-browser.desktop, or a choice in your own list. Advisory
# only when xdg-mime is missing, a query comes back empty, or there is no
# graphical session: the mapping cannot be judged there.

BROWSER_MIMES=(x-scheme-handler/http x-scheme-handler/https text/html application/pdf)

# browser_yours MIME: did you decide about this type yourself? Your list names another program
# first, or it says that Brave is not for this type. Only these two parts of the list count.
browser_yours() {
  local list desktops desktop
  IFS=: read -ra desktops <<<"${XDG_CURRENT_DESKTOP:-}"
  for desktop in ${desktops[@]+"${desktops[@]}"} ""; do
    # Not ${desktop,,}: macOS has Bash 3.2.
    desktop="$(printf %s "$desktop" | tr '[:upper:]' '[:lower:]')"
    list="${XDG_CONFIG_HOME:-$HOME/.config}/${desktop:+$desktop-}mimeapps.list"
    [[ -r "$list" ]] || continue
    ! awk -v mime="$1" '
      { sub(/\r$/, "") }
      /^\[/ { part = $0; next }
      index($0, mime "=") == 1 {
        value = substr($0, length(mime) + 2); gsub(/^[; ]+/, "", value); split(value, program, ";")
        if (part == "[Default Applications]" && program[1] != "" && program[1] != "brave-browser.desktop") yours = 1
        if (part == "[Removed Associations]" && index(";" value ";", ";brave-browser.desktop;")) yours = 1
      }
      END { exit !yours }' "$list" || return 0
  done
  return 1
}

# verify_browser — prints findings itself; returns 1 on a hard failure.
verify_browser() {
  local mime got graphical=1 empty=0 wrong=() yours=() hard=0
  [[ -z "${WAYLAND_DISPLAY:-}" && -z "${DISPLAY:-}" && ( -z "${XDG_SESSION_TYPE:-}" || "${XDG_SESSION_TYPE:-}" == tty ) ]] && graphical=0
  if ! brave --version 9>&- >/dev/null 2>&1; then
    ui_err "default browser" "brave --version failed: Brave is unavailable"
    return 1
  fi
  if ! have xdg-mime; then
    ui_warn "default browser" "Brave runs; xdg-mime is not installed, so the default associations were not checked"
    ui_note warn verify "default browser associations were not checked (no xdg-mime)"
    return 0
  fi
  for mime in "${BROWSER_MIMES[@]}"; do
    got="$(xdg-mime query default "$mime" 9>&- 2>/dev/null)"
    if [[ -z "$got" ]]; then empty=1
    elif [[ "$got" == brave-browser.desktop ]]; then :
    # A preference of yours, which nothing replaces.
    elif browser_yours "$mime"; then yours+=("$mime=$got")
    else wrong+=("$mime=$got"); fi
  done
  if ((${#wrong[@]} == 0 && empty == 0 && ${#yours[@]})); then
    ui_ok "default browser" "Brave runs; your own default stays for: ${yours[*]}"
    return 0
  fi
  if ((${#wrong[@]} == 0 && empty == 0)); then
    ui_ok "default browser" "Brave (HTTP, HTTPS, HTML, PDF)"
    return 0
  fi
  if [[ "$graphical" == 0 || "$empty" == 1 ]]; then
    ui_warn "default browser" "Brave runs; the default associations could not be judged ($([[ "$graphical" == 0 ]] && echo 'no graphical session' || echo 'an xdg-mime query returned nothing'))"
    ui_note warn verify "default browser associations were not checked here"
    return 0
  fi
  hard=1
  ui_err "default browser" "default associations did not apply: ${wrong[*]}"
  printf '  None of your own lists (~/.config/*mimeapps.list) holds this choice.\n'
  return "$hard"
}

if [[ "$MODE" == "apply" ]]; then
  if [[ "$DO_VERIFY" == 1 ]]; then
    if [[ "$HOST_PROFILE" == linux-desktop ]]; then
      ui_section "Verification"
      if ! verify_browser; then
        printf '\nUpdate verification failed. Full log: %s\n' "$RUN_LOG"
        exit 1
      fi
      meta_put runtime_verified 1 || ui_warn "metadata" "could not record runtime_verified"
    else
      # No runtime gate exists for this host profile: not verified, not skipped.
      meta_put runtime_verified n/a || ui_warn "metadata" "could not record runtime_verified"
      ui_info "verify" "no runtime verification gate for $HOST_PROFILE"
    fi
    phase_status verified
  else
    meta_put runtime_verified 0 || ui_warn "metadata" "could not record runtime_verified"
    phase_status verify-skipped
    ui_warn "verify" "skipped (--skip-verify): this update is not runtime-verified"
    ui_note warn verify "the update was applied without runtime verification (--skip-verify)"
  fi
fi

# git hooks -----------------------------------------------------------------
# Before COMMIT: the first apply installs the guard before it commits the lock.
if [[ "$STEP_FAILED" == 0 ]] && have lefthook && [[ -e "$REPO_ROOT/.git" ]]; then
  # Not `lefthook install`: its hooks fail open and stash (T-0051). The
  # installer cds to its own repo; the path is an argument, never spliced into
  # a command string. It copies from the committed HEAD, so it runs after the
  # pull, and --check proves the result.
  if run_step "git hooks" bash "$REPO_ROOT/ops/install-git-hooks.sh" \
    && run_step "git hooks check" bash "$REPO_ROOT/ops/install-git-hooks.sh" --check; then
    [[ "$MODE" == "apply" ]] && ui_ok "git hooks" "synced"
  else
    ui_warn "git hooks" "git hook install or check failed (run: bash ops/install-git-hooks.sh)"
  fi
fi

# ── 7. COMMIT ───────────────────────────────────────────────────────────────
# Attempt to commit changed pins after activation and any enabled gate.
# Uncommitted changes can trip the next run's dirty-worktree check.

if [[ "$MODE" == "apply" ]]; then
  PHASE=commit
  to_disk   # the commit says that these versions are active
  COMMIT_STATE=commit-skipped
  if [[ "$GIT_STATE" != "no-repo" ]] \
    && ! git -C "$REPO_ROOT" diff --quiet HEAD -- "${UPDATE_FILES[@]}" 2>/dev/null; then
    # A file that differs from HEAD but not by what this run wrote was changed
    # by somebody else while the update ran; it is theirs to commit.
    FOREIGN_EDITS=()
    for _f in "${UPDATE_FILES[@]}"; do
      git -C "$REPO_ROOT" diff --quiet HEAD -- "$_f" 2>/dev/null && continue
      _want="$(meta_get "$RUN_META" "$(update_file_key "$_f")")"
      _have="$(git hash-object -- "$REPO_ROOT/$_f" 2>/dev/null || true)"
      [[ -n "$_want" && "$_have" == "$_want" ]] || FOREIGN_EDITS+=("$_f")
    done
    COMMIT_ARGS=(-m "chore(nix): update flake inputs")
    [[ "$DO_VERIFY" == 1 ]] || COMMIT_ARGS+=(-m "Not runtime-verified: applied with sys-update --skip-verify.")
    if [[ "$LOCK_WAS_CLEAN" != 1 ]]; then
      ui_warn "flake.lock" "not committed (it had local edits before the update)"
      ui_note warn git "flake.lock not committed: it had local edits before the update"
    elif ((${#FOREIGN_EDITS[@]})); then
      ui_warn "flake.lock" "not committed: ${FOREIGN_EDITS[*]} changed during the update by something else"
      ui_note warn git "${FOREIGN_EDITS[*]} changed during the update by something else; it was not committed"
    # --only commits the changed flake lock and Brave pin independently of other staged files.
    elif run_step "flake.lock" "${GIT_TO_DISK[@]}" -C "$REPO_ROOT" commit --only "${COMMIT_ARGS[@]}" -- "${UPDATE_FILES[@]}"; then
      ui_ok "flake.lock" "committed ($(git -C "$REPO_ROOT" rev-parse --short HEAD))"
      COMMIT_STATE=committed
    else
      ui_warn "flake.lock" "commit failed; the new lock is left uncommitted (see the run log)"
      ui_note warn git "flake.lock not committed — commit it before the next sys-update"
      COMMIT_STATE=commit-failed
    fi
  fi
  phase_status "$COMMIT_STATE"
  # Record applied state after the commit phase, even if committing was
  # skipped or only warned. A record write failure also warns.
  if [[ "$HOST_PROFILE" == macos ]]; then
    _rec_kind=darwin-system; _rec_link="${SYS_UPDATE_DARWIN_SYSTEM_LINK:-/run/current-system}"
  else
    _rec_kind=home-manager; _rec_link="$HM_PROFILE"
  fi
  INSTALL_RECORD_RUN_ID="$RUN_ID" install_record_write sys-update "$HOST_PROFILE" "$_rec_kind" "$_rec_link" "$REPO_ROOT" \
    || ui_warn "applied-state record" "not written; sys-update --selection-diff will not know the causes of pending changes"
  PHASE=maintain
fi

# ── 8. MAINTAIN ─────────────────────────────────────────────────────────────
# Housekeeping follows the commit attempt. Failures here produce warnings.
# homebrew ------------------------------------------------------------------
# nix-darwin no longer upgrades Homebrew (autoUpdate/upgrade = false), so this
# is the only place formulae and casks get upgraded. A failure warns rather
# than blocking the later steps.
if [[ "$STEP_FAILED" == 0 && "$HOST_PROFILE" == "macos" ]]; then
  # The brew that Preflight found, also when it is not on PATH.
  if [[ -n "$_brew_bin" ]]; then
    if run_step "brew update" "$_brew_bin" update && run_step "brew upgrade" "$_brew_bin" upgrade --formula \
       && run_step "brew cask upgrade" "$_brew_bin" upgrade --cask; then
      ui_scan_warnings
      [[ "$MODE" == "apply" ]] && ui_ok "homebrew" "formulae and casks upgraded"
    else
      ui_warn "homebrew" "upgrade returned non-zero (see the run log)"
    fi
  else
    ui_skip "homebrew" "brew not on PATH"
  fi
fi

# nix profile ---------------------------------------------------------------
# Only elements this profile genuinely owns: `home-manager-path` is installed
# by Home Manager and cannot be upgraded here, so asking is just noise.
if [[ "$STEP_FAILED" == 0 ]]; then
  PROFILE_ELEMENTS=()
  if have jq && [[ -f "$HOME/.nix-profile/manifest.json" ]]; then
    while IFS= read -r el; do [[ -n "$el" ]] && PROFILE_ELEMENTS+=("$el"); done < <(
      jq -r '.elements | if type == "object"
               then to_entries[] | select(.value.originalUrl != null) | .key
               else .[] | select(.originalUrl != null) | (.attrPath // empty) end' \
        "$HOME/.nix-profile/manifest.json" 2>/dev/null)
  fi
  if [[ "${#PROFILE_ELEMENTS[@]}" -eq 0 ]]; then
    ui_skip "nix profile" "no flake-installed entries to upgrade"
  elif run_step "nix profile" nix profile upgrade "${PROFILE_ELEMENTS[@]}"; then
    ui_scan_warnings
    [[ "$MODE" == "apply" ]] && ui_ok "nix profile" "${#PROFILE_ELEMENTS[@]} element(s) checked"
  else
    ui_warn "nix profile" "upgrade returned non-zero (see the run log)"
  fi
fi

# mise ----------------------------------------------------------------------
if [[ "$STEP_FAILED" == 0 ]]; then
  if have mise; then
    # Keep the command shown in previews and logs. Only mise changes directory.
    # shellcheck disable=SC2329  # invoked through run_step and ui_run
    mise() (cd -- "$HOME" && command mise "$@")
    if run_step "mise" mise upgrade; then
      ui_scan_warnings
      [[ "$MODE" == "apply" ]] && ui_ok "mise" "tools upgraded"
    else
      ui_warn "mise" "upgrade returned non-zero (see the run log)"
      ui_note warn mise "mise upgrade did not complete cleanly"
    fi
    unset -f mise
  else
    ui_skip "mise" "not on PATH"
  fi
fi

# Syncthing ignores ---------------------------------------------------------
if [[ "$STEP_FAILED" == 0 && -x "$REPO_ROOT/ops/syncthing-obsidian-stignore.sh" ]]; then
  if run_step "syncthing" bash "$REPO_ROOT/ops/syncthing-obsidian-stignore.sh" --apply; then
    if [[ "$MODE" == "apply" ]]; then
      SYNC_SEEN="$(grep -c '^\[stignore\] \.stignore ' "$UI_LAST_LOG")"
      SYNC_CHANGED="$(grep -oE 'Updated [0-9]+ folder' "$UI_LAST_LOG" | grep -oE '[0-9]+' | head -1)"
      if [[ "${SYNC_CHANGED:-0}" -gt 0 ]]; then
        ui_ok "syncthing" "${SYNC_CHANGED} folder(s) updated — rescan in the Syncthing UI"
      elif [[ "$SYNC_SEEN" == 0 ]]; then
        ui_skip "syncthing" "no Syncthing folder was found, so no .stignore was checked"
      else
        ui_ok "syncthing" ".stignore unchanged"
      fi
      # The helper only reports conflict files; it never deletes them.
      SYNC_CONFLICTS="$(grep -oE '[0-9]+ conflict file\(s\) left in place' "$UI_LAST_LOG" | tail -1 | grep -oE '^[0-9]+')"
      SYNC_YOURS="$(grep -c '^\[stignore\]\[WARN\] left as it is' "$UI_LAST_LOG")"
      if [[ "${SYNC_YOURS:-0}" -gt 0 ]]; then
        ui_warn "syncthing" "${SYNC_YOURS} .stignore of yours without our rules, left as it is (bash ops/syncthing-obsidian-stignore.sh shows how to add them)"
      fi
      if [[ "${SYNC_CONFLICTS:-0}" -gt 0 ]]; then
        ui_warn "syncthing" "${SYNC_CONFLICTS} conflict file(s) kept — resolve by hand (bash ops/syncthing-obsidian-stignore.sh lists them)"
      fi
    fi
  else
    ui_warn "syncthing" ".stignore refresh returned non-zero"
  fi
fi

# ── 9. CHECKS (advisory) ────────────────────────────────────────────────────
# Advisory checks follow activation even when no commit was made.

if [[ "$MODE" == "apply" && "$DO_VERIFY" == 1 ]]; then
  PHASE=checks
  ui_section "Checks"

  if [[ "$HOST_PROFILE" != "macos" ]]; then
    HM_GEN_AFTER="$(hm_generation || true)"
    if [[ -n "$HM_GEN_AFTER" && -d "$(profile_target "$HM_PROFILE")" ]]; then
      if [[ -n "$HM_GEN_BEFORE" && "$HM_GEN_AFTER" == "$HM_GEN_BEFORE" ]]; then
        ui_ok "home-manager" "generation $HM_GEN_AFTER (unchanged — nothing to rebuild)"
      else
        ui_ok "home-manager" "generation ${HM_GEN_BEFORE:-?} → $HM_GEN_AFTER"
      fi
    else
      ui_warn "home-manager" "no active generation found"
    fi
  fi

  if have chezmoi; then
    chezmoi_source_set "$REPO_ROOT"
    if chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} verify >/dev/null 2>&1; then ui_ok "managed files" "no drift"
    else ui_warn "managed files" "dotfiles differ, or could not be checked; look first: chezmoi $(chezmoi_source_hint)diff"
         ui_note warn chezmoi "dotfiles differ, or could not be checked; look first: chezmoi $(chezmoi_source_hint)diff"; fi
  fi


  VERIFY_MISSING=()
  for t in nix git chezmoi mise fish rg fd jq; do have "$t" || VERIFY_MISSING+=("$t"); done
  if [[ "${#VERIFY_MISSING[@]}" -eq 0 ]]; then ui_ok "core commands" "all present"
  else ui_warn "core commands" "not on PATH: ${VERIFY_MISSING[*]} (open a new shell?)"; fi

  if have mise; then
    if ! MISE_MISSING="$(cd -- "$HOME" && mise ls --missing 2>/dev/null)"; then
      ui_warn "mise" "not checked: mise ls failed"
      ui_note warn mise "missing tools were not checked: mise ls failed"
    elif MISE_MISSING="$(grep -c . <<< "$MISE_MISSING")"; [[ "$MISE_MISSING" -eq 0 ]]; then ui_ok "mise" "no missing tools"
    else ui_warn "mise" "$MISE_MISSING tool(s) not installed (run: mise install)"
         ui_note warn mise "$MISE_MISSING pinned tool(s) are not installed — run: mise install"; fi
  fi

  if have systemctl; then
    # Without a user manager (WSL2 with systemd off), list-units prints nothing
    # and would read as "no failed units" (T-0045). is-system-running exits
    # non-zero for degraded too, so its printed state decides, not its status.
    SD_STATE="$(systemctl --user is-system-running 2>/dev/null || true)"
    case "$SD_STATE" in
      running|degraded|starting|initializing|maintenance|stopping)
        if ! FAILED_UNITS="$(systemctl --user list-units --state=failed --no-legend --plain 2>/dev/null | awk '{print $1}' | paste -sd' ' -)"; then
          ui_warn "user services" "not checked: systemctl could not list the failed units"
          ui_note warn systemd "failed user units were not checked: systemctl --user list-units failed"
        elif [[ -z "$FAILED_UNITS" ]]; then ui_ok "user services" "no failed units"
        else ui_warn "user services" "failed: $FAILED_UNITS"
             ui_note warn systemd "failed user units: $FAILED_UNITS (systemctl --user status <unit>)"; fi ;;
      *)
        ui_warn "user services" "systemd user manager not running (state: ${SD_STATE:-unknown}); timers and services cannot run"
        if [[ "$HOST_PROFILE" == wsl ]]; then
          if [[ "$(head -n1 "${WSL_CHECK_PROC1_COMM:-/proc/1/comm}" 2>/dev/null)" == systemd ]]; then
            ui_note warn systemd "systemd user manager not running (state: ${SD_STATE:-unknown}); see: systemctl status user@$UID"
          else
            ui_note warn systemd "systemd is off — set [boot] systemd=true in /etc/wsl.conf, then run wsl --shutdown from Windows (it stops every distro: save your work first)"
          fi
        else
          ui_note warn systemd "systemd user manager not running (state: ${SD_STATE:-unknown}) — no user systemd bus in this session (sudo -i or a container?)"
        fi ;;
    esac
  fi

  # How long until Claude Code / Codex need an interactive login again, so it
  # happens at home rather than failing while away (nix/modules/home/ai-cli-updates.nix).
  if have ai-auth-status; then
    if AI_AUTH="$(ai-auth-status --summary 2>/dev/null)"; then ui_ok "AI logins" "$AI_AUTH"
    else ui_warn "AI logins" "${AI_AUTH:-status unknown}"
         ui_note warn ai-auth "${AI_AUTH:-AI CLI login status unknown} — log in again before you travel (run: ai-auth-status)"; fi
  fi
fi

if [[ "$MODE" == "apply" ]]; then PHASE=cleanup; fi

# ── 10. CLEANUP ──────────────────────────────────────────────────────────────

if [[ "$DO_CLEANUP" == 1 && -x "$REPO_ROOT/ops/cleanup.sh" ]]; then
  ui_section "Cleanup"
  CLEAN_ARGS=(--apply --yes); [[ "$DO_GC" == 1 ]] && CLEAN_ARGS+=(--gc)
  # The generation this run replaced is the rollback target: cleanup keeps it.
  [[ "$HM_GEN_BEFORE" =~ ^[0-9]+$ ]] && CLEAN_ARGS+=(--protect-hm-generation "$HM_GEN_BEFORE")
  CLEAN_STEP=(run_step cleanup)
  # Destructive cleanup runs as a direct child with our lock descriptor.
  # It verifies ownership and rechecks the rollback target under this lock.
  if [[ "$DO_GC" == 1 ]]; then
    CLEAN_STEP=(ui_run cleanup exec env "APP_CONFIGS_CLEANUP_UPDATE_RUN_ID=$RUN_ID")
  fi
  if "${CLEAN_STEP[@]}" bash "$REPO_ROOT/ops/cleanup.sh" "${CLEAN_ARGS[@]}"; then
    if [[ "$MODE" == "apply" ]]; then
      RECLAIMED="$(grep -oE 'freed [0-9.]+ [KMG]iB' "$UI_LAST_LOG" | tail -1)"
      [[ -n "$RECLAIMED" ]] || ! grep -q 'no measurable space reclaimed' "$UI_LAST_LOG" || RECLAIMED="finished; no measurable space freed"
      ui_ok "cleanup" "${RECLAIMED:-finished}"
      [[ "$DO_GC" == 1 ]] || ui_info "generations" "all kept (preview what could go: sys-cleanup --gc --dry-run)"
    fi
  else
    ui_warn "cleanup" "returned non-zero (see the run log)"
  fi
elif [[ "$DO_CLEANUP" != 1 ]]; then
  ui_section "Cleanup"
  ui_skip "cleanup" "disabled (NO_CLEANUP / --no-cleanup)"
fi

# Whatever cleanup (or an earlier GC) did, say if the rollback target is gone.
if [[ "$MODE" == "apply" && -n "$HM_PATH_BEFORE" && ! -e "$HM_PATH_BEFORE/activate" ]]; then
  ui_warn "rollback" "the previous generation is no longer in the store; sys-update rollback cannot restore it"
  ui_note warn rollback "the previous Home Manager generation was collected; rollback is not possible"
  meta_put rollback_handle lost || true
fi

# ── 11. SUMMARY ──────────────────────────────────────────────────────────────

if [[ "$MODE" == "apply" ]]; then
  ui_section "Changes"
  render_package_delta "Home Manager" "$HM_PKGS_BEFORE" "$(packages_in_profile "$HM_PROFILE")"
  printf '\n'
  render_package_delta "nix profile" "$PROFILE_PKGS_BEFORE" "$(packages_in_profile "$HOME/.nix-profile")"
  printf '\n'
  MISE_AFTER=""
  if [[ "$MISE_OK" == 1 ]]; then MISE_AFTER="$(cd -- "$HOME" && mise_versions)" || MISE_OK=0; fi
  report_mise_changes "$MISE_BEFORE" "$MISE_AFTER" "$MISE_OK"

  ui_notes_report

  ui_section "Rollback"
  ui_info "generation" "${HM_GEN_BEFORE:-unknown}"
  [[ -n "$SNAPSHOT_DIR" ]] && ui_info "dotfiles" "$(tilde "$SNAPSHOT_DIR")"
  [[ -f "$LOCK_BACKUP" ]] && ui_info "flake.lock" "saved"
  ui_info "command" "sys-update rollback"

  meta_put status "done" || ui_warn "metadata" "could not record status=done"
  # Again: nix profile, mise and Homebrew came after the commit.
  to_disk
  printf '\n'
  # A note marked info needs no action, so it does not make this a warning.
  if (( UI_COUNT_WARN > 0 )) || printf '%s\n' ${UI_NOTES[@]+"${UI_NOTES[@]}"} | grep -E '^(warn|error)' >/dev/null; then
    ui_warn "updated" "with warnings · $(ui_counts_line)"
  elif [[ "$HOST_PROFILE" != linux-desktop ]]; then
    ui_ok "updated" "(no runtime verification gate for $HOST_PROFILE) · $(ui_counts_line)"
  else
    ui_ok "updated" "and verified · $(ui_counts_line)"
  fi
  printf '  %sfull log: %s%s\n' "$UI_C_DIM" "$(tilde "$RUN_LOG")" "$UI_C_OFF"
else
  ui_notes_report
  if [[ "$DRY_RUN" == 1 ]]; then _report_end="Dry run: nothing was changed."
  else _report_end="Report only — nothing was changed. Re-run with --apply."; fi
  printf '\n  %s%s%s\n' "$UI_C_DIM" "$_report_end" "$UI_C_OFF"
fi

exit 0
