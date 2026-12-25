#!/usr/bin/env bash
# shellcheck shell=bash
# sys-update and the Codebase Memory MCP updater share lock.d in the same
# state directory. When flock and /proc/self/fd are available and mkdir-only
# mode is disabled, they also take the legacy flock lock on fd 9.
# Callers release lock.d in their EXIT handler. Flock users can recover a
# dead flock-mode owner, and any owner from before this start of the computer.
# Another abandoned mkdir-only owner needs manual recovery.

sys_update_state_dir() {
  printf '%s\n' "${SYS_UPDATE_STATE_DIR:-${XDG_STATE_HOME:-$HOME/.local/state}/sys-update}"
}

state_lock_use_flock() {
  [[ "${SYS_UPDATE_FORCE_MKDIR_LOCK:-0}" != 1 && -d /proc/self/fd ]] &&
    command -v flock >/dev/null 2>&1
}

# 1: setup failed; 5: another process holds the lock.
acquire_state_lock() {
  local dir="$1" run_id="$2" mode="" rc=0
  mkdir -p "$dir" || return 1
  if state_lock_use_flock; then
    exec 9>>"$dir/lock" || return 1
    flock -n 9 || { exec 9>&-; return 5; }
    mode=flock
    if state_lock_dead_flock_owner "$dir" || state_lock_before_start "$dir"; then
      # The descriptor serializes recovery. mkdir-only callers still see the
      # directory as held until rmdir and must race us for the new mkdir.
      if ! state_lock_clear "$dir"; then
        exec 9>&-
        return 1
      fi
    fi
  fi
  acquire_state_lock_dir "$dir" "$run_id" "$mode" || rc=$?
  if ((rc != 0)) && [[ "$mode" == flock ]]; then exec 9>&-; fi
  return "$rc"
}

acquire_state_lock_dir() {
  local lock_dir="$1/lock.d" run_id="$2" mode="${3:-}"
  if ! mkdir "$lock_dir" 2>/dev/null; then
    if [[ -d "$lock_dir" ]]; then return 5; fi
    return 1
  fi
  # The name says it, not the content: after a power cut a new file can be empty.
  local boot; boot="$(state_lock_boot_id)"
  [[ -z "$boot" ]] || : > "$lock_dir/boot-$boot" || true
  if ! { printf '%s %s%s\n' "$$" "$run_id" "${mode:+ $mode}" > "$lock_dir/owner.$$" &&
    mv -f "$lock_dir/owner.$$" "$lock_dir/owner"; }; then
    rm -f -- "$lock_dir/owner.$$"
    state_lock_clear "$1"
    return 1
  fi
}

state_lock_owner() {
  local owner="$1/lock.d/owner"
  [[ ! -L "${owner%/*}" && -f "$owner" && ! -L "$owner" ]] || return 1
  cat "$owner"
}

state_lock_owned() {
  local owner
  owner="$(state_lock_owner "$1")" || return 1
  [[ "$owner" == "$$ $2" || "$owner" == "$$ $2 flock" ]]
}

release_state_lock() {
  if state_lock_owned "$1" "$2"; then
    state_lock_clear "$1"
  fi
}

# Only treat a dead owner as reclaimable once a flock probe succeeds. A
# surviving descendant can still hold that descriptor after its parent dies.
state_lock_dead_flock_owner() {
  local owner pid run_id mode
  owner="$(state_lock_owner "$1")" || return 1
  read -r pid run_id mode <<< "$owner"
  [[ "$mode" == flock && "$pid" =~ ^[1-9][0-9]*$ && -n "$run_id" && ! -d "/proc/$pid" ]]
}

# Linux gives each start of the computer an id.
state_lock_boot_id() { cat /proc/sys/kernel/random/boot_id 2>/dev/null || true; }

# Remove only what this file writes: anything else keeps the directory, and the lock.
state_lock_clear() {
  rm -f -- "$1/lock.d/owner" "$1"/lock.d/boot-* && rmdir -- "$1/lock.d"
}

# No program outlives a restart, so a lock with the id of another start is free,
# also when the power cut left its owner file empty. Never judged by its date, as a
# clock can jump. Without an id, or with more than one, the lock counts as held.
state_lock_before_start() {
  local boot marks
  boot="$(state_lock_boot_id)"
  marks=("$1"/lock.d/boot-*)
  [[ -n "$boot" && ! -L "$1/lock.d" && ${#marks[@]} == 1 && -f "${marks[0]}" && "${marks[0]##*/boot-}" != "$boot" ]]
}

# Probe only existing state. Use 75 to distinguish contention from I/O errors.
state_lock_is_held() {
  local dir="$1" lock_rc=0
  if state_lock_use_flock && [[ -f "$dir/lock" ]]; then
    { flock -n -E 75 8 8<"$dir/lock"; } 2>/dev/null || lock_rc=$?
    if ((lock_rc == 75)); then return 0; fi
    if ((lock_rc == 0)) && { state_lock_dead_flock_owner "$dir" || state_lock_before_start "$dir"; }; then return 1; fi
  fi
  [[ -d "$dir/lock.d" ]]
}
