# shellcheck shell=bash
# bounded <seconds> <command...>: run a command with a time limit; status 124
# when the time ran out. macOS may have no timeout, so fall back to the runner
# the pre-push hook uses. Needs REPO_ROOT.
bounded() {
  if command -v timeout >/dev/null 2>&1; then timeout "$@"
  elif command -v gtimeout >/dev/null 2>&1; then gtimeout "$@"
  else python3 -I "$REPO_ROOT/ops/hooks/pre-push-deadline.py" "$@"
  fi
}
