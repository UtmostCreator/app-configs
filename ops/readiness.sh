#!/usr/bin/env bash
# readiness.sh — one command to answer "am I all set?".
#
# Read-only. Verifies the whole stack is installed and usable, and tells you
# exactly what (if anything) is left — including whether a system
# `nixos-rebuild switch` is still needed.
#
# Usage:
#   bash ops/readiness.sh         # full report, exit 0 only when ALL SET
#
# Exit 0 = ALL SET: nothing missing and no TODO left. Exit 3 = user
# environment ready but TODO items remain. Exit 2 = ready but optional system
# rebuild pending. Exit 1 = something required is missing. Exit 64 = bad
# arguments.

set -uo pipefail

for arg in "$@"; do
  case "$arg" in
    -h | --help)
      echo "Usage: bash ops/readiness.sh [-h|--help]"
      echo "Read-only readiness report; takes no other arguments."
      exit 0
      ;;
  esac
  echo "readiness.sh: unknown argument: $arg (usage: readiness.sh)" >&2
  exit 64
done

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=ops/lib/chezmoi-source.sh
source "$REPO_ROOT/ops/lib/chezmoi-source.sh"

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

HOST_SOURCE="env"
if [[ -z "${HOST_PROFILE:-}" ]]; then
  HOST_SOURCE="$(bash "$REPO_ROOT/ops/detect-host.sh" --source 2>/dev/null || echo unknown)"
  HOST_PROFILE="$(bash "$REPO_ROOT/ops/detect-host.sh" 2>/dev/null || echo unknown)"
fi

hdr "Secret scanner (pre-push policy: fail closed)"
if have gitleaks; then ok "gitleaks present"
elif have trufflehog; then ok "trufflehog present"
elif [[ "${APP_CONFIGS_ALLOW_MISSING_SCANNER:-}" == 1 ]]; then
  note "no secret scanner (allowed by APP_CONFIGS_ALLOW_MISSING_SCANNER=1; run: sys-update)"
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
  else note "dotfiles differ, or could not be checked; look first: chezmoi $(chezmoi_source_hint)diff"; fi
fi

hdr "Maintenance commands usable"
for c in sys-update sys-cleanup sys-install; do
  if have "$c" || [[ -x "$HOME/.local/bin/$c" ]]; then ok "$c available"
  else note "$c not found (open a new shell; ~/.local/bin)"; fi
done

hdr "Git aliases"
n=$(git config --global --get-regexp '^alias\.' 2>/dev/null | wc -l)
if [[ "$n" -gt 0 ]]; then ok "$n git aliases active"; else note "no git aliases (run: chezmoi apply)"; fi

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
# running systemd user manager). A restart loop may show as activating
# between failures, so also check NRestarts.
# Skipped without output on macOS, without systemctl, with no user manager
# (show prints nothing) and when the unit is not installed (LoadState=not-found).
if [[ "$(uname -s 2>/dev/null)" == Linux ]] && have systemctl; then
  cbm_unit=codebase-memory-mcp-ui.service
  cbm_state="" cbm_restarts=0 cbm_load=""
  while IFS='=' read -r k v; do
    case "$k" in
      ActiveState) cbm_state="$v" ;;
      NRestarts) cbm_restarts="$v" ;;
      LoadState) cbm_load="$v" ;;
    esac
  done < <(systemctl --user show -p ActiveState,NRestarts,LoadState "$cbm_unit" 2>/dev/null)
  [[ "$cbm_restarts" =~ ^[0-9]+$ ]] || cbm_restarts=0
  if [[ -n "$cbm_state" && "$cbm_load" != not-found ]]; then
    hdr "Codebase Memory MCP UI (systemd user unit)"
    if [[ "$cbm_state" == active ]]; then ok "$cbm_unit active"
    elif [[ "$cbm_state" == failed ]]; then
      note "$cbm_unit failed (see: journalctl --user -u codebase-memory-mcp-ui)"
    elif [[ "$cbm_state" == activating && "$cbm_restarts" -gt 0 ]]; then
      note "$cbm_unit is restart-looping (activating, $cbm_restarts restarts; see: journalctl --user -u codebase-memory-mcp-ui)"
    elif [[ "$cbm_state" == activating ]]; then
      # First start, no restart yet: not a problem and nothing to run.
      printf '  [INFO] %s is starting (activating, no restarts yet)\n' "$cbm_unit"
    else
      note "$cbm_unit $cbm_state (run: systemctl --user start codebase-memory-mcp-ui)"
    fi
  fi
fi

rebuild_needed=0
if is_nixos; then
  hdr "NixOS system layer (live state)"
  # Check the LIVE, activated system — authoritative regardless of which file
  # the settings live in (configuration.nix vs an imported module like
  # /etc/nixos/app-configs-extra.nix written by sys-setup).
  cur_user="${USER:-$(id -un)}"
  cur_shell="$({ getent passwd "$cur_user" 2>/dev/null || true; } | cut -d: -f7)"
  cur_shell="${cur_shell:-${SHELL:-unknown}}"
  if [[ "$cur_shell" == *fish* ]]; then ok "login shell is fish ($cur_shell)"
  else note "login shell is $cur_shell, not fish — run: sudo sys-setup --apply"; rebuild_needed=1; fi

  if nix show-config 2>/dev/null | grep -qE "trusted-users\s*=.*\b${cur_user}\b"; then
    printf '  [INFO] Nix trusts your user, which is equal to root. Nothing here needs it; to stop: sudo TRUST_USER=0 sys-setup --apply\n'
  fi

  # This whole block is NixOS-only, hence Linux-only (systemd timers).
  # nix-optimise only joins identical files; it never removes unused ones.
  if systemctl is-active nix-gc.timer >/dev/null 2>&1; then
    ok "store clean-up timer (nix-gc) active"
  elif systemctl is-active nix-optimise.timer >/dev/null 2>&1; then
    ok "store optimise timer active"
    printf '  [INFO] clean-up timer (nix-gc) is not active; unused store files stay\n'
  else note "no active system GC timer — run: sudo sys-setup --apply"; rebuild_needed=1; fi

  cur_timezone="$(bash "$REPO_ROOT/ops/detect-timezone.sh")"
  if [[ "$cur_timezone" == "Europe/London" ]]; then ok "system time zone is Europe/London"
  else note "system time zone is ${cur_timezone:-unknown}, not Europe/London — run: sudo sys-setup --apply"; rebuild_needed=1; fi

  # Tailscale is personal-only (ADR-0029): sys-setup defaults ENABLE_TAILSCALE=1
  # only on linux-desktop, so a missing daemon elsewhere must not make a
  # rebuild pending.
  if [[ "$HOST_SOURCE" == default ]]; then
    note "host profile not recorded — run: sys-install --host <profile>"
  elif [[ "$HOST_PROFILE" == linux-desktop ]]; then
    if systemctl is-active tailscaled >/dev/null 2>&1; then ok "Tailscale daemon active"
    else note "Tailscale daemon inactive — run: sudo sys-setup --apply"; rebuild_needed=1; fi
  fi
fi

hdr "Summary"
printf '  OK: %d   TODO: %d   MISSING: %d\n' "$pass" "$warn" "$err"
if [[ "$err" -gt 0 ]]; then
  echo "  -> NOT READY. Fix [MISS] items above (start: sys-install)."
  exit 1
elif [[ "$rebuild_needed" == 1 ]]; then
  echo "  -> User environment READY. System settings are not applied yet; see [TODO] lines above."
  echo "     Preview: sys-setup   Apply: sudo sys-setup --apply   Then open a new terminal."
  exit 2
elif [[ "$warn" -gt 0 ]]; then
  echo "  -> User environment READY, $warn TODO item(s) left; see [TODO] lines above."
  exit 3
else
  echo "  -> ALL SET. Everything installed and usable."
  exit 0
fi
