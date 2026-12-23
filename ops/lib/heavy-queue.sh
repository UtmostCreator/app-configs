# shellcheck shell=bash
# The queue for heavy jobs (ADR-0068). Terminals and AI sessions share one memory
# budget: a full check started among them slows them all down. Sourced by
# ops/ci.sh and ops/ci-local.sh; written for Bash 3.2, because ops/ci.sh runs on macOS.

# queue_heavy COMMAND...: on a desktop that has the queue, replace this process by
# COMMAND running in it. Returns when there is no queue or this is already in it.
queue_heavy() {
  [[ -e "${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/app-heavy.slice" ]] || return 0
  if grep -qF '/app-heavy.slice/' "${HEAVY_RUN_CGROUP_FILE:-/proc/self/cgroup}" 2>/dev/null; then return 0; fi
  if ! command -v heavy-run >/dev/null 2>&1; then
    printf 'FAIL  heavy-run  not found, so this check would slow down every terminal\n      run: sys-update\n' >&2
    exit 69
  fi
  if [[ -z "${RUN_BATS_JOBS:-}" ]]; then
    RUN_BATS_JOBS="$(nproc)"
    ((RUN_BATS_JOBS <= 8)) || RUN_BATS_JOBS=8   # leave the rest to the desktop
  fi
  export RUN_BATS_JOBS
  # Measured: up to 9.7 GB for one Nix evaluation, and the tests beside it.
  local needs=(--needs 11G)
  if [[ "$(heavy-run --help 2>/dev/null)" != *--needs* ]]; then
    printf 'WARN  heavy-run  the installed version starts without checking the free memory\n      run: sys-update\n' >&2
    needs=()
  fi
  exec heavy-run ${needs[@]+"${needs[@]}"} --env RUN_BATS_JOBS --env CI_BUILD_PROFILES -- "$@"
}
