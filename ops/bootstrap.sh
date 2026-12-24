#!/usr/bin/env bash
# Cold-start bootstrap for macOS / Linux desktop / Linux CLI / WSL2.
#
# Defaults to --dry-run. Load shared helpers, detect the host, run preflight
# and print the plan without installing tools, initialising chezmoi or
# running flake checks. Probes may use temporary files and tool caches.
# With Nix installed the login-user check uses two queries (ops/lib/preflight.sh):
# `nix show-config` and `nix eval --raw -f nix/vars/default.nix username`; if
# this Nix lacks nix-command or flakes they are enabled for that process only
# (NIX_CONFIG), never written to nix.conf. Without Nix the check falls back to
# a sed match of nix/vars/default.nix and stops on a mismatch.
#
# Only the command line enables apply; the MODE environment variable and CI
# are ignored. Apply needs explicit approval:
#   --yes    approved up front, no bootstrap prompt (the only way to apply
#            without a TTY)
#   --apply  asks on a TTY (once up front, again after `chezmoi diff` before
#            `chezmoi apply`); without a TTY it fails and asks for --yes
# macOS apply also needs sudo (nix-darwin switch). It is validated up front:
# `sudo -v` on a TTY, `sudo -n true` without one, so --yes without a TTY needs
# passwordless sudo.
#
# Steps (in order):
#   0. doctor.sh --preflight                (prerequisites; must pass)
#   1. nix          (Determinate Systems installer)
#   2. chezmoi, mise, home-manager, lefthook   (nix profile install)
#   3. ops/flake-check.sh ./nix
#   4. chezmoi init + diff + apply          (snapshot first)
#   5. home-manager switch  OR darwin-rebuild switch (per host; previewed first)
#   6. mise install                         (inside the repo)
#   7. VS Code extensions                   (if code CLI is present; failure = degraded)
#   8. git hooks (ops/install-git-hooks.sh, then --check)
#   9. ops/unix/ssh-agent-setup.sh          (skipped on WSL; failure = degraded)
#  10. ops/doctor.sh                        (must pass)
#
# Usage:
#   bash ops/bootstrap.sh                  # dry-run, default
#   bash ops/bootstrap.sh --dry-run
#   bash ops/bootstrap.sh --apply          # ask on a TTY, then mutate
#   bash ops/bootstrap.sh --yes            # mutate, no prompt (also non-TTY)
#   HOST_PROFILE=wsl bash ops/bootstrap.sh --dry-run
#   HOST_PROFILE_DEFAULT=linux-cli bash ops/bootstrap.sh
#
# Unknown arguments, or --dry-run combined with --apply/--yes, exit 1.
# Exits non-zero on any required step failure; a failed optional step is listed
# as degraded in the final summary instead of "bootstrap complete".

set -euo pipefail

MODE="dry-run"
APPROVED=false
mode_flag=""
for arg in "$@"; do
  case "$arg" in
    --dry-run|--apply|--yes)
      if [[ -n "$mode_flag" ]] \
         && [[ "$mode_flag" != "$arg" ]] \
         && { [[ "$mode_flag" == "--dry-run" ]] || [[ "$arg" == "--dry-run" ]]; }; then
        printf '[bootstrap] conflicting mode flags: %s and %s\n' "$mode_flag" "$arg" >&2
        exit 1
      fi
      mode_flag="$arg"
      [[ "$arg" == "--dry-run" ]] || MODE="apply"
      [[ "$arg" == "--yes" ]] && APPROVED=true
      ;;
    -h|--help)
      awk 'NR==1{next} /^#/{sub(/^# ?/,""); print; next} {exit}' "$0"
      exit 0
      ;;
    *)
      printf '[bootstrap] unknown arg: %s\n' "$arg" >&2
      exit 1
      ;;
  esac
done

log()  { printf '[bootstrap:%s] %s\n' "$MODE" "$*"; }
warn() { printf '[bootstrap:warn] %s\n' "$*" >&2; }
fail() { printf '[bootstrap:error] %s\n' "$*" >&2; exit 1; }
# Dry-run aware command wrapper for the shared preflight (it prints instead of
# running when MODE=dry-run).
run() {
  if [[ "$MODE" == "dry-run" ]]; then log "would run: $*"; else log "+ $*"; "$@"; fi
}

# The same marker as in ops/install.sh and ops/update-all.sh: a standalone Home
# Manager switch would work against the one inside the NixOS system.
if [[ -e /etc/app-configs/linux-niri ]]; then
  fail "This host uses integrated Home Manager. Run /run/current-system/sw/bin/sys-update."
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=ops/lib/hm-switch.sh
source "$REPO_ROOT/ops/lib/hm-switch.sh"
# shellcheck source=ops/lib/selection.sh
source "$REPO_ROOT/ops/lib/selection.sh"
# shellcheck source=ops/lib/preflight.sh
source "$REPO_ROOT/ops/lib/preflight.sh"
# shellcheck source=ops/lib/bootstrap-nix.sh
source "$REPO_ROOT/ops/lib/bootstrap-nix.sh"
# shellcheck source=ops/lib/chezmoi-source.sh
source "$REPO_ROOT/ops/lib/chezmoi-source.sh"

# Test guard (ops/lib/preflight.sh): an apply run under bats must stay inside
# the test's scratch HOME and repo copy.
[[ "$MODE" == "apply" ]] && preflight_bats_guard bootstrap "to apply" "$REPO_ROOT"
# detect-host validates HOST_PROFILE, rejects WSL1/ambiguity and explains why
# on stderr; a failure here must stop the run.
HOST_PROFILE="$(bash "$REPO_ROOT/ops/detect-host.sh")" \
  || fail "host detection failed (see message above)"

log "Repo: $REPO_ROOT"
log "Host: $HOST_PROFILE"

case "$HOST_PROFILE" in
  macos|linux-desktop|linux-cli|wsl) ;;
  *) fail "Unsupported HOST_PROFILE: $HOST_PROFILE" ;;
esac

for cmd in git bash curl; do
  command -v "$cmd" >/dev/null 2>&1 || fail "Missing required command: $cmd"
done

# ─── 0. Preflight (read-only) ───────────────────────────────────────────────
[[ -f "$REPO_ROOT/ops/doctor.sh" ]] || fail "ops/doctor.sh missing"
log "Preflight: doctor.sh --preflight"
bash "$REPO_ROOT/ops/doctor.sh" --preflight || fail "preflight failed; fix the errors above first"

# Same guards as ops/install.sh: WSL1 refusal, login user vs nix username.
preflight_host_checks "$REPO_ROOT" "$HOST_PROFILE"

# A host read from the host file can disagree with personal.yaml (chezmoi renders
# from it). Warn here without prompting for or writing the host choice.
if [[ "$(bash "$REPO_ROOT/ops/detect-host.sh" --source 2>/dev/null)" == file ]]; then
  if ! host_drift="$(preflight_host_data_drift "$REPO_ROOT" "$HOST_PROFILE")"; then
    while IFS= read -r host_drift_line; do warn "$host_drift_line"; done <<<"$host_drift"
  fi
fi

# ─── Approval (apply only) ──────────────────────────────────────────────────
# Only --yes approves non-interactively. CI and a missing TTY never approve.
# Prompts go to stderr so redirected stdout cannot hide them.
confirm() {
  local ans
  printf '%s [y/N] ' "$1" >&2
  read -r ans || fail "no answer; aborted"
  [[ "$ans" == "y" || "$ans" == "Y" ]]
}

if [[ "$MODE" == "apply" ]] && ! $APPROVED; then
  [[ -t 0 ]] || fail "--apply needs a TTY to ask for approval; pass --yes to approve non-interactively"
  confirm "Apply bootstrap to this machine (installs tools, then asks again before applying dotfiles)?" \
    || fail "aborted by user"
fi

# macOS switches via sudo: fail now, before any mutation, not halfway through.
if [[ "$MODE" == "apply" && "$HOST_PROFILE" == "macos" ]]; then
  if [[ -t 0 ]]; then
    sudo -v || fail "macOS switch needs sudo; authentication failed"
  else
    sudo -n true || fail "macOS switch needs sudo; run on a TTY or configure sudo"
  fi
fi

# A missing personal.yaml fails the flake and chezmoi later. Seed it only after
# the approval: it is written once, so a declined host would stay in it.
preflight_personal_yaml "$REPO_ROOT" "$HOST_PROFILE" run

DEGRADED=()

# ─── 1. Nix ──────────────────────────────────────────────────────────────────
fresh_nix=false
if ! command -v nix >/dev/null 2>&1; then
  if [[ "$MODE" == "dry-run" ]]; then
    log "would: install Determinate Nix $BOOTSTRAP_NIX_VERSION (SHA-256 verified)"
  else
    [[ -e /etc/NIXOS ]] && fail "NixOS but 'nix' not on PATH — open a login shell and re-run"
    log "Installing Determinate Nix $BOOTSTRAP_NIX_VERSION…"
    bootstrap_install_nix
    fresh_nix=true
  fi
else
  log "nix: $(nix --version 2>/dev/null | head -n1)"
fi

# Apply only: make freshly installed nix-profile tools visible to this process.
# Only apply sources the Nix profile. ~/.nix-profile/bin is prepended because
# `nix profile install` puts the bootstrap tools there and they must win over
# older copies; the system nix profile dir is only appended.
if [[ "$MODE" == "apply" ]]; then
  if ! command -v nix >/dev/null 2>&1; then
    for source_file in \
      /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh \
      "$HOME/.nix-profile/etc/profile.d/nix.sh" \
      /etc/profile.d/nix.sh; do
      # shellcheck disable=SC1090
      [[ -r "$source_file" ]] && . "$source_file" || true
    done
  fi
  export PATH="$HOME/.nix-profile/bin:$PATH:/nix/var/nix/profiles/default/bin"
fi

have_nix=false
command -v nix >/dev/null 2>&1 && have_nix=true
if $fresh_nix; then bootstrap_verify_nix || fail "installed Nix verification failed"; fi

# ─── 2. Base tools via nix profile ──────────────────────────────────────────
# Keep individual profile entries so Home Manager can take over its executable.
if [[ "$MODE" == "dry-run" ]]; then
  if $have_nix; then
    log "would: install missing locked tools from $REPO_ROOT/nix (chezmoi, mise, home-manager, lefthook)"
  else
    log "missing nix; an apply would install Nix first, then base tools"
  fi
else
  $have_nix || fail "nix install completed but 'nix' is still not on PATH (open a new shell and re-run)"
  base_ref="path:$(selection_url_path "$REPO_ROOT/nix")"
  missing_base=()
  for cmd in chezmoi mise home-manager lefthook; do
    command -v "$cmd" >/dev/null 2>&1 || missing_base+=("$base_ref#$cmd")
  done
  if (( ${#missing_base[@]} )); then
    log "Installing missing base tools from the locked flake…"
    nix profile install --no-update-lock-file --no-write-lock-file "${missing_base[@]}"
  fi
  for cmd in chezmoi mise home-manager lefthook; do
    command -v "$cmd" >/dev/null 2>&1 \
      || fail "expected '$cmd' on PATH after nix profile install"
  done
fi

# ─── 3. Validate flake ──────────────────────────────────────────────────────
if [[ "$MODE" == "dry-run" ]]; then
  log "would: ops/flake-check.sh $REPO_ROOT/nix"
else
  log "Validating nix flake (./nix)…"
  bash "$REPO_ROOT/ops/flake-check.sh" --no-update-lock-file --no-write-lock-file "$REPO_ROOT/nix"
fi

# ─── 4. chezmoi ─────────────────────────────────────────────────────────────
if [[ "$MODE" == "dry-run" ]]; then
  log "would: chezmoi init --source=$REPO_ROOT"
  log "would: chezmoi diff"
  log "would: ops/snapshot-home.sh, then chezmoi apply"
else
  command -v chezmoi >/dev/null 2>&1 || fail "chezmoi missing after base-tool install"
  log "chezmoi init --source=$REPO_ROOT"
  chezmoi init --source="$REPO_ROOT"
  # init --source does not persist sourceDir: later calls carry --source too.
  chezmoi_source_set "$REPO_ROOT"
  log "Preview pending chezmoi changes:"
  chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} diff
  if ! $APPROVED && ! confirm "Apply these chezmoi changes?"; then
    fail "aborted before chezmoi apply: nothing was applied; Nix and the bootstrap tools stay installed."
  fi
  if [[ -x "$REPO_ROOT/ops/snapshot-home.sh" ]]; then
    bash "$REPO_ROOT/ops/snapshot-home.sh"
  else
    fail "ops/snapshot-home.sh missing or not executable"
  fi
  chezmoi ${CHEZMOI_SOURCE_ARGS[@]+"${CHEZMOI_SOURCE_ARGS[@]}"} apply
fi

# ─── 5. Home Manager / nix-darwin ───────────────────────────────────────────
# Resolved to an absolute path now, before sudo (ops/lib/selection.sh).
selection_args
if [[ "$HOST_PROFILE" == "macos" ]]; then
  # darwin-rebuild is not installed on a first run: use the pinned flake output.
  # sudo resets the environment (no NIX_CONFIG), so the features go on the
  # command line; darwin-rebuild adds them itself.
  if command -v darwin-rebuild >/dev/null 2>&1; then
    SWITCH_CMD=(sudo darwin-rebuild switch --flake "$REPO_ROOT/nix#macos" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"})
  else
    SWITCH_CMD=(sudo nix --extra-experimental-features "nix-command flakes" run "$REPO_ROOT/nix#darwin-rebuild" -- switch --flake "$REPO_ROOT/nix#macos" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"})
  fi
  DRY_CMD=(nix build --no-link "$REPO_ROOT/nix#darwinConfigurations.macos.system" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"})
  switch_bin=nix
else
  # The flake output (wsl on NixOS is wsl-nixos), the same one hm_switch uses below.
  HM_ATTR="$(hm_attr "$HOST_PROFILE")" || fail "cannot choose the Home Manager output for host $HOST_PROFILE"
  SWITCH_CMD=(home-manager switch -b hm-bak --flake "$REPO_ROOT/nix#$HM_ATTR" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"})
  DRY_CMD=("${SWITCH_CMD[@]}" --dry-run)
  switch_bin=home-manager
fi

if [[ "$MODE" == "dry-run" ]]; then
  log "would: ${DRY_CMD[*]}   (preview; a failure aborts)"
  log "would: ${SWITCH_CMD[*]}"
else
  command -v "$switch_bin" >/dev/null 2>&1 \
    || fail "$switch_bin not on PATH; complete prior steps first"
  log "Previewing: ${DRY_CMD[*]}"
  "${DRY_CMD[@]}" || fail "preview failed; not switching (fix the error above)"
  log "Running: ${SWITCH_CMD[*]}"
  if [[ "$HOST_PROFILE" == "macos" ]]; then
    "${SWITCH_CMD[@]}"
  else
    # Conflict check, then `home-manager switch -b hm-bak` (ops/lib/hm-switch.sh).
    hm_switch "$REPO_ROOT/nix" "$HOST_PROFILE" || fail "home-manager switch failed"
  fi
fi

# ─── 6. mise install ────────────────────────────────────────────────────────
if [[ "$MODE" == "dry-run" ]]; then
  log "would: (cd $REPO_ROOT && mise trust ./mise.toml && mise install)"
else
  command -v mise >/dev/null 2>&1 || fail "mise not on PATH"
  ( cd "$REPO_ROOT" && mise trust ./mise.toml && mise install )
fi

# ─── 7. VS Code extensions ──────────────────────────────────────────────────
if [[ -x "$REPO_ROOT/ops/vscode-extensions.sh" ]]; then
  if [[ "$MODE" == "dry-run" ]]; then
    log "would: bash ops/vscode-extensions.sh"
  elif ! bash "$REPO_ROOT/ops/vscode-extensions.sh"; then
    DEGRADED+=("VS Code extensions (re-run: bash ops/vscode-extensions.sh)")
    warn "VS Code extensions: ops/vscode-extensions.sh failed; re-run it after install"
  fi
fi

# ─── 8. git hooks (no-stash guard) ──────────────────────────────────────────
# Use the repository's guarded hooks and no-stash policy (T-0051).
if [[ -e "$REPO_ROOT/.git" ]]; then
  if [[ "$MODE" == "dry-run" ]]; then
    log "would: bash ops/install-git-hooks.sh (then --check)"
  else
    command -v lefthook >/dev/null 2>&1 || fail "lefthook not on PATH"
    bash "$REPO_ROOT/ops/install-git-hooks.sh" || fail "git hook install failed"
    bash "$REPO_ROOT/ops/install-git-hooks.sh" --check || fail "git hook check failed"
  fi
fi

# ─── 9. ssh-agent helper (Unix non-WSL) ─────────────────────────────────────
if [[ "$HOST_PROFILE" != "wsl" ]] \
   && [[ -x "$REPO_ROOT/ops/unix/ssh-agent-setup.sh" ]]; then
  if [[ "$MODE" == "dry-run" ]]; then
    log "would: bash ops/unix/ssh-agent-setup.sh"
  elif ! bash "$REPO_ROOT/ops/unix/ssh-agent-setup.sh"; then
    DEGRADED+=("ssh-agent-setup (re-run: bash ops/unix/ssh-agent-setup.sh)")
    printf '[bootstrap:warn] ssh-agent-setup failed; continuing in degraded state\n' >&2
  fi
fi

# ─── 10. doctor (must pass) ─────────────────────────────────────────────────
if [[ "$MODE" == "dry-run" ]]; then
  log "would: bash ops/doctor.sh"
else
  log "Running doctor…"
  bash "$REPO_ROOT/ops/doctor.sh" || fail "doctor reported errors"
fi

# ─── Summary ────────────────────────────────────────────────────────────────
if [[ "$MODE" == "dry-run" ]]; then
  log "dry-run only; nothing was changed. To apply: bash ops/bootstrap.sh --apply (it asks first; without a terminal use --yes)."
elif ((${#DEGRADED[@]} > 0)); then
  log "finished with degraded steps (not a clean success):"
  for step in "${DEGRADED[@]}"; do
    log "  degraded: $step"
  done
else
  log "bootstrap complete"
fi
