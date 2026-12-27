#!/usr/bin/env bash
# readiness.sh — one command to answer "am I all set?".
#
# Read-only. Checks required tools, a sample of apps on PATH, dotfiles,
# repository health and, on NixOS, selected active system settings.
#
# Usage:
#   bash ops/readiness.sh         # full report, exit 0 only when ALL SET
#
# Exit 0 = all required checks passed, no TODO items.
# Exit 1 = a required check failed.
# Exit 2 = required checks passed and NixOS system settings need attention.
# Exit 3 = required checks passed and other TODO items remain.
# Exit 64 = bad arguments.

set -uo pipefail

for arg in "$@"; do
  case "$arg" in
    -h | --help)
      echo "Usage: bash ops/readiness.sh [-h|--help]"
      echo "Read-only report on required tools, sampled apps on PATH, dotfiles,"
      echo "repository health and selected active NixOS settings."
      echo "Exit 0: all required checks passed and no TODO items remain."
      echo "Exit 1: a required check failed. Exit 2: NixOS settings need attention."
      echo "Exit 3: other TODO items remain. Exit 64: invalid arguments."
      exit 0
      ;;
  esac
  echo "readiness.sh: unknown argument: $arg (usage: readiness.sh)" >&2
  exit 64
done

REPO_ROOT="$(CDPATH='' cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || {
  printf '  [MISS] Could not locate the readiness repository.\n' >&2
  exit 1
}
# shellcheck source=ops/lib/chezmoi-source.sh
source "$REPO_ROOT/ops/lib/chezmoi-source.sh" || {
  printf '  [MISS] Could not load the chezmoi source helper.\n' >&2
  exit 1
}

pass=0 warn=0 err=0
ok()   { printf '  [OK]   %s\n' "$*"; pass=$((pass+1)); }
note() { printf '  [TODO] %s\n' "$*"; warn=$((warn+1)); }
bad()  { printf '  [MISS] %s\n' "$*"; err=$((err+1)); }
hdr()  { printf '\n== %s ==\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }
# READINESS_ASSUME_NIXOS is a test seam that skips the host OS probe: 1 means
# NixOS, 0 means not NixOS; unset probes the host.
is_nixos() {
  case "${READINESS_ASSUME_NIXOS:-}" in 1) return 0 ;; 0) return 1 ;; esac
  [[ -f /etc/NIXOS ]] || grep -qi '^ID=nixos' /etc/os-release 2>/dev/null
}

hdr "Core tooling"
for t in nix home-manager chezmoi mise lefthook git jq yq; do
  if have "$t"; then ok "$t present"; else bad "$t missing (run: sys-install)"; fi
done

if ! HOST_SOURCE="$(bash "$REPO_ROOT/ops/detect-host.sh" --source)" ||
   ! HOST_PROFILE="$(bash "$REPO_ROOT/ops/detect-host.sh")" ||
   [[ -z "$HOST_SOURCE" || -z "$HOST_PROFILE" ]]; then
  bad "Host profile could not be verified."
  HOST_PROFILE='' HOST_SOURCE=''
fi

hdr "Secret scanner (pre-push policy: fail closed)"
if have gitleaks; then ok "gitleaks present"
elif have trufflehog; then ok "trufflehog present"
elif [[ "${APP_CONFIGS_ALLOW_MISSING_SCANNER:-}" == 1 ]]; then
  note "No secret scanner found. The override (APP_CONFIGS_ALLOW_MISSING_SCANNER=1) allows pushes without secret scanning. Restore scanner availability: sys-update."
else bad "no secret scanner (need gitleaks or trufflehog; the pre-push hook blocks without one; run: sys-update)"; fi

hdr "Applications & CLI (sample of the declared set)"
sample=(fish nvim rg fd bat eza fzf zoxide starship atuin tmux lazygit delta
        gh node npm php docker stripe)
# GUI apps are only declared for GUI hosts (gui.nix / Homebrew casks).
case "$HOST_PROFILE" in
  macos|linux-desktop) sample+=(firefox code ghostty) ;;
esac
[[ "$HOST_PROFILE" == linux-desktop ]] && sample+=(flameshot)
for t in "${sample[@]}"; do
  if have "$t"; then ok "$t"; else note "$t not on PATH (run: sys-update)"; fi
done

hdr "Dotfiles (chezmoi)"
if have chezmoi; then
  # `chezmoi init --source=<repo>` does not persist sourceDir (ops/install.sh),
  # so a plain verify fails on such hosts: ops/lib/chezmoi-source.sh decides
  # whether the call needs --source=<repo>.
  chezmoi_source_set "$REPO_ROOT"
  if chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} verify >/dev/null 2>&1; then ok "all managed dotfiles match"
  else note "Could not confirm that managed dotfiles match. Inspect: chezmoi $(chezmoi_source_hint)diff"; fi
fi

hdr "Maintenance commands usable"
for c in sys-update sys-cleanup sys-install; do
  if have "$c" || [[ -x "$HOME/.local/bin/$c" ]]; then ok "$c available"
  else note "$c not found (open a new shell; ~/.local/bin)"; fi
done

hdr "Git aliases"
if aliases="$(git config --global --name-only --get-regexp '^alias\.' 2>/dev/null)"; then
  n=$(wc -l <<<"$aliases")
  ok "$n git aliases active"
elif [[ $? == 1 ]]; then
  note "no git aliases (run: chezmoi apply)"
else
  note "Could not read global Git aliases. Inspect: git config --global --name-only --get-regexp '^alias\.'"
fi

hdr "Git hooks (no-stash guard)"
if [[ ! -e "$REPO_ROOT/.git" ]]; then note "not a git checkout; no hooks to check"
elif bash "$REPO_ROOT/ops/install-git-hooks.sh" --check >/dev/null 2>&1; then ok "git hooks installed and intact"
else bad "git hooks not intact (run: bash ops/install-git-hooks.sh from the main worktree)"; fi

hdr "Health checks"
if bash "$REPO_ROOT/ops/doctor.sh" >/dev/null 2>&1; then ok "doctor passes"; else bad "doctor failed (run: bash ops/doctor.sh)"; fi
if bash "$REPO_ROOT/ops/validate-config.sh" >/dev/null 2>&1; then ok "validate-config passes"; else bad "validate-config failed (run: bash ops/validate-config.sh)"; fi

if [[ "$HOST_PROFILE" == wsl ]]; then
  hdr "WSL2"
  # No answer is not a good answer.
  wsl_lines="$(bash "$REPO_ROOT/ops/wsl-check.sh" 2>/dev/null)" && [[ -n "$wsl_lines" ]] \
    || wsl_lines="${wsl_lines:+$wsl_lines$'\n'}TODO the WSL2 check did not finish (run: bash ops/wsl-check.sh)"
  while read -r level msg; do
    case "$level" in
      OK) ok "$msg" ;;
      *) note "$msg" ;;
    esac
  done <<<"$wsl_lines"
fi

# The CBM UI unit exists only where Home Manager installed it (Linux with a
# running systemd user manager). NRestarts distinguishes activation after
# a restart from activation with no recorded restarts.
# Skipped without output on macOS, without systemctl, with no user manager
# (show prints nothing) and when the unit is not installed (LoadState=not-found).
if [[ -n "$HOST_PROFILE" && "$(uname -s 2>/dev/null)" == Linux ]] && have systemctl; then
  cbm_unit=codebase-memory-mcp-ui.service
  cbm_state="" cbm_restarts="" cbm_load=""
  if cbm_properties="$(systemctl --user show -p ActiveState,NRestarts,LoadState "$cbm_unit" 2>/dev/null)"; then
    while IFS='=' read -r k v; do
      case "$k" in
        ActiveState) cbm_state="$v" ;;
        NRestarts) cbm_restarts="$v" ;;
        LoadState) cbm_load="$v" ;;
      esac
    done <<<"$cbm_properties"
    if [[ -z "$cbm_state" && "$cbm_load" != not-found ]]; then
      note "Could not verify $cbm_unit. Inspect: systemctl --user status $cbm_unit"
    fi
  elif [[ -n "$cbm_properties" ]] || systemctl --user show -p Version >/dev/null 2>&1; then
    note "Could not verify $cbm_unit. Inspect: systemctl --user status $cbm_unit"
  fi
  if [[ "$cbm_load" != not-found && -n "$cbm_state" ]]; then
    hdr "Codebase Memory MCP UI (systemd user unit)"
    if [[ "$cbm_state" == active ]]; then ok "$cbm_unit active"
    elif [[ "$cbm_state" == failed ]]; then
      note "$cbm_unit failed (see: journalctl --user -u codebase-memory-mcp-ui)"
    elif [[ "$cbm_state" == activating && "$cbm_restarts" =~ ^[1-9][0-9]*$ ]]; then
      note "$cbm_unit is starting after $cbm_restarts restarts. Inspect logs: journalctl --user -u $cbm_unit"
    elif [[ "$cbm_state" == activating && "$cbm_restarts" == 0 ]]; then
      # First start, no restart yet: not a problem and nothing to run.
      printf '  [INFO] %s is starting (activating, no restarts yet)\n' "$cbm_unit"
    elif [[ "$cbm_state" == activating ]]; then
      note "$cbm_unit is starting; restart count unavailable. Inspect: systemctl --user status $cbm_unit"
    else
      note "$cbm_unit $cbm_state (run: systemctl --user start codebase-memory-mcp-ui)"
    fi
  fi
fi

system_todo=0
if [[ -n "$HOST_PROFILE" ]] && is_nixos; then
  hdr "NixOS system layer (live state)"
  # Check the LIVE, activated system — authoritative regardless of which file
  # the settings live in (configuration.nix vs an imported module like
  # /etc/nixos/app-configs-extra.nix written by sys-setup).
  cur_user="$(id -un 2>/dev/null)" || cur_user=''
  if [[ -z "$cur_user" ]] ||
     ! cur_shell="$(getent passwd "$cur_user" 2>/dev/null | cut -s -d: -f7)" ||
     [[ "$cur_shell" != /* || "$cur_shell" == *$'\n'* ]]; then
    note "Could not verify the configured login shell."
  elif [[ "${cur_shell##*/}" == fish ]]; then ok "login shell is fish ($cur_shell)"
  else note "login shell is $cur_shell, not fish. Inspect: sys-setup"; system_todo=1; fi

  # Report direct trust only. Entries prefixed with @ refer to groups.
  trust_status=(1 1)
  if [[ -n "$cur_user" ]]; then
    nix show-config 2>/dev/null | awk -v user="$cur_user" '
      $1 == "trusted-users" && $2 == "=" {
        seen = 1
        for (i = 3; i <= NF; i++) if (($i "") == (user "")) matched = 1
      }
      END { exit (seen ? !matched : 2) }
    '
    trust_status=("${PIPESTATUS[@]}")
  fi
  if (( trust_status[0] != 0 || trust_status[1] > 1 )); then
    printf '  [INFO] Could not verify direct Nix trust.\n'
  elif (( trust_status[1] == 0 )); then
    printf '  [INFO] Your user is explicitly listed in Nix trusted-users, granting root-equivalent privileges.\n'
    printf '         If sys-setup configured it, review removal: TRUST_USER=0 sys-setup\n'
    printf '         If appropriate, apply: sudo TRUST_USER=0 sys-setup --apply\n'
  fi

  # This whole block is NixOS-only, hence Linux-only (systemd timers).
  # nix-optimise only joins identical files; it never removes unused ones.
  if systemctl is-active nix-gc.timer >/dev/null 2>&1; then
    ok "store clean-up timer (nix-gc) active"
  elif systemctl is-active nix-optimise.timer >/dev/null 2>&1; then
    ok "store optimise timer active"
    printf '  [INFO] clean-up timer (nix-gc) is not active; unused store files stay\n'
  else note "Neither nix-gc.timer nor nix-optimise.timer is active. Inspect: sys-setup"; system_todo=1; fi

  cur_timezone="$(bash "$REPO_ROOT/ops/detect-timezone.sh")"
  if [[ "$cur_timezone" == "Europe/London" ]]; then ok "system time zone is Europe/London"
  else note "system time zone is ${cur_timezone:-unknown}, expected Europe/London. Inspect: sys-setup"; system_todo=1; fi

  # Tailscale is personal-only (ADR-0029): sys-setup defaults ENABLE_TAILSCALE=1
  # only on linux-desktop, so a missing daemon elsewhere must not make a
  # rebuild pending.
  if [[ "$HOST_SOURCE" == default ]]; then
    note "host profile not recorded — run: sys-install --host <profile>"
  elif [[ "$HOST_PROFILE" == linux-desktop ]]; then
    if systemctl is-active tailscaled >/dev/null 2>&1; then ok "Tailscale daemon active"
    else note "Tailscale daemon inactive. Inspect: sys-setup"; system_todo=1; fi
  fi
fi

hdr "Summary"
printf '  Passed: %d · TODO: %d · Failed: %d\n' "$pass" "$warn" "$err"
if [[ "$err" -gt 0 ]]; then
  echo "  -> NOT READY — Required checks failed. Resolve the [MISS] items above, then rerun sys-readiness."
  exit 1
elif [[ "$system_todo" == 1 ]]; then
  echo "     Review proposed changes: sys-setup"
  echo "     If appropriate, apply: sudo sys-setup --apply"
  echo "  -> Required checks passed — NixOS system settings need attention. Review all TODO items above."
  exit 2
elif [[ "$warn" -gt 0 ]]; then
  if [[ "$warn" == 1 ]]; then
    echo "  -> Required checks passed — 1 TODO item remains."
  else
    echo "  -> Required checks passed — $warn TODO items remain."
  fi
  exit 3
else
  echo "  -> ALL SET — All required checks passed; no TODO items remain."
  exit 0
fi
