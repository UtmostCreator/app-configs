#!/usr/bin/env bash
# shellcheck shell=bash
# Preflight checks shared by install.sh, bootstrap.sh, update-all.sh and the
# other mutating ops scripts. Each caller must invoke the relevant guards.
#
# Contract for callers: define fail "<message>" (print and exit non-zero) and
# warn "<message>" before calling the functions that report through them.
#
#   preflight_bats_guard TAG WHAT REPO_ROOT   check the repo and home paths under Bats
#   preflight_bats_path_guard TAG WHAT PATH   refuse a write outside the test scratch dir
#   preflight_ensure_nix_features             enable nix-command/flakes for this run
#                                             when this Nix lacks them (once)
#   preflight_check_login_user REPO_ROOT      login user == `nix eval` username
#                                             (enables the features first)
#   preflight_wsl_check REPO_ROOT PROFILE     refuse WSL1, and WSL2 without systemd
#   preflight_host_checks REPO_ROOT PROFILE [MODE]
#                                             WSL refusals + username check. With
#                                             nix: nix eval. Without nix: a sed
#                                             match; MODE "fail" (default) stops
#                                             on a mismatch, "warn" only warns,
#                                             anything else fails closed.
#   preflight_personal_yaml REPO_ROOT PROFILE RUNNER...
#                                             seed personal.yaml when missing
#   preflight_host_data_drift REPO_ROOT PROFILE  warning lines on stdout (exit 1) when
#                                             personal.yaml disagrees with the host
#   preflight_refresh_nix_path                make fresh nix-profile tools visible

# The suffix preserves trailing newlines in path names across command substitution.
_preflight_physical_dir() (
  CDPATH='' cd -P -- "$1" 2>/dev/null && printf '%s.' "$PWD"
)

# Resolve the existing part of an absolute destination. Missing components
# are allowed, but unresolved links and parent traversals fail closed.
_preflight_under() {
  local path="$1" root="$2" real parent target links=0
  [[ "$path" == /* && "/${path#/}/" != */../* ]] || return 1
  root="$(_preflight_physical_dir "$root")" || return 1
  root="${root%.}"
  while [[ "$path" != / && "$path" == */ ]]; do path="${path%/}"; done
  while [[ ! -d "$path" ]]; do
    parent="${path%/*}"
    parent="${parent:-/}"
    if [[ -L "$path" ]]; then
      ((links += 1))
      ((links <= 40)) || return 1
      [[ -e "$path" ]] || return 1
      parent="$(_preflight_physical_dir "$parent")" || return 1
      parent="${parent%.}"
      target="$(readlink "$path" && printf .)" || return 1
      target="${target%$'\n.'}"
      case "$target" in
        /*) path="$target" ;;
        *) path="$parent/$target" ;;
      esac
    else
      path="$parent"
    fi
  done
  real="$(_preflight_physical_dir "$path")" || return 1
  real="${real%.}"
  [[ "$real" == "$root" || "$real" == "$root"/* ]]
}

# Under bats a mutating run must stay inside the test's scratch directory:
# both HOME and the repository it mutates. An install test that forgot
# --dry-run once switched Home Manager on the developer's machine, and a test
# that pointed HOME at scratch but ran the real repo would still rewrite it.
# Call this only for a run that would mutate. Exit status 3.
preflight_bats_guard() {
  local tag="$1" what="$2" repo_root="$3"
  [[ -n "${BATS_TEST_TMPDIR:-}" ]] || return 0
  if _preflight_under "$HOME" "$BATS_TEST_TMPDIR" && _preflight_under "$repo_root" "$BATS_TEST_TMPDIR"; then
    return 0
  fi
  printf '[%s] refusing %s from a bats test (HOME=%s, repo=%s); use a dry run, or a scratch HOME and a repo copy under $BATS_TEST_TMPDIR\n' \
    "$tag" "$what" "$HOME" "$repo_root" >&2
  exit 3
}

# Under bats a file this run would write must be inside the test's scratch
# directory (a pinned path such as APP_CONFIGS_HOST_FILE), never the
# developer's real one. This checks the current path, so callers still need
# controlled fixtures. Exit status 3, like preflight_bats_guard.
preflight_bats_path_guard() {
  local tag="$1" what="$2" path="$3"
  [[ -n "${BATS_TEST_TMPDIR:-}" ]] || return 0
  if _preflight_under "$path" "$BATS_TEST_TMPDIR"; then
    return 0
  fi
  printf '[%s] refusing to write %s %s from a bats test; pin its path under $BATS_TEST_TMPDIR\n' "$tag" "$what" "$path" >&2
  exit 3
}

# Enable nix-command/flakes for this run if missing. Commands that inherit
# NIX_CONFIG see these settings. The user's nix.conf is unchanged.
# Runs once. preflight_check_login_user
# calls it before the first `nix eval`. If the probe itself fails, treat the
# features as missing. No-op without nix.
PREFLIGHT_NIX_FEATURES_DONE=0
preflight_ensure_nix_features() {
  command -v nix >/dev/null 2>&1 || return 0
  ((PREFLIGHT_NIX_FEATURES_DONE == 0)) || return 0
  PREFLIGHT_NIX_FEATURES_DONE=1
  local features
  features="$(nix show-config 2>/dev/null | sed -n 's/^experimental-features = //p')" || true
  if [[ " $features " != *" nix-command "* || " $features " != *" flakes "* ]]; then
    warn "nix-command and flakes are not both enabled in this Nix; enabling them for this run only"
    export NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}extra-experimental-features = nix-command flakes"
  fi
}

# Home Manager builds for the username in nix/vars/default.nix. A different
# login user (common on WSL, where the distro asks for a new name) would only
# fail later inside home-manager switch, so stop here with the fix. The value
# is evaluated by Nix, not scraped with sed, so any valid way of writing the
# attribute works and a broken file is an error, not "no check". Needs nix.
preflight_check_login_user() {
  local repo_root="$1" nix_user login_user err why
  preflight_ensure_nix_features
  err="$(mktemp)" || fail "cannot create a temp file"
  if ! nix_user="$(nix eval --raw -f "$repo_root/nix/vars/default.nix" username 2>"$err")"; then
    why="$(tail -n 3 "$err" | tr '\n' ' ')"
    rm -f "$err"
    fail "cannot read username from nix/vars/default.nix (nix eval failed: $why)"
  fi
  rm -f "$err"
  [[ -n "$nix_user" ]] || fail "nix/vars/default.nix has an empty username"
  login_user="${USER:-$(id -un)}"
  if [[ "$login_user" != "$nix_user" ]]; then
    fail "login user '$login_user' does not match username '$nix_user' in nix/vars/default.nix. Log in as '$nix_user' (WSL: create that user and set it as [user] default in /etc/wsl.conf), or change username and homeDirectory there."
  fi
}

# The wsl profile means WSL2 with systemd. Refuse WSL1, and WSL2 without
# systemd, before installing anything: managed services and timers need it.
# A host that is not WSL ("none") may still preview the wsl profile.
# PREFLIGHT_PROC1_COMM overrides /proc/1/comm for tests.
preflight_wsl_check() {
  local repo_root="$1" profile="$2" version
  [[ "$profile" == wsl ]] || return 0
  version="$(bash "$repo_root/ops/detect-host.sh" --wsl-version)" || version=""
  if [[ "$version" == 1 ]]; then
    fail "WSL1 is not supported (no systemd, no real Linux kernel for Nix). Convert from PowerShell: wsl --set-version <distro> 2   (list distros: wsl --list --verbose)"
  fi
  [[ "$version" != none ]] || return 0
  if [[ "$(head -n1 "${PREFLIGHT_PROC1_COMM:-/proc/1/comm}" 2>/dev/null)" != systemd ]]; then
    fail "Systemd is disabled in this WSL distro. This setup requires it for managed services and timers. Set systemd=true under [boot] in /etc/wsl.conf, save your work in all WSL distros, run wsl --shutdown in PowerShell, reopen the distro and retry."
  fi
}

# The username line of nix/vars/default.nix, as an ERE (indent of spaces, then
# `username = "<name>";`; a CRLF line still matches). tests/bash/nix-identity.bats
# reads this literal and checks that it matches the vars file exactly once.
PREFLIGHT_USERNAME_RE='^ *username = "([^"]+)";'

# Combined host preflight (install.sh and bootstrap.sh): WSL refusals, then the
# login-user check. With Nix installed the user is read with `nix eval`. Without
# Nix (fresh machine) the authoritative check has to wait until Nix exists, so a
# best-effort sed match of nix/vars/default.nix runs instead. MODE, the third
# argument, says what a mismatch does there: "fail" (the default, bootstrap)
# stops; "warn" (install.sh, which re-checks after its Nix step) only warns.
# Any other MODE is a caller bug and fails closed.
preflight_host_checks() {
  local repo_root="$1" profile="$2" mode="${3:-fail}"
  case "$mode" in
    fail | warn) ;;
    *) fail "preflight_host_checks: unknown mode '$mode' (use fail or warn)" ;;
  esac
  preflight_wsl_check "$repo_root" "$profile"
  if command -v nix >/dev/null 2>&1; then
    preflight_check_login_user "$repo_root"
    return 0
  fi
  local early_user login_user="${USER:-$(id -un)}"
  early_user="$(sed -nE "s/${PREFLIGHT_USERNAME_RE}.*/\\1/p" "$repo_root/nix/vars/default.nix" 2>/dev/null || true)"
  [[ -n "$early_user" && "$login_user" != "$early_user" ]] || return 0
  if [[ "$mode" == warn ]]; then
    warn "login user '$login_user' differs from username '$early_user' in nix/vars/default.nix (best-effort early warning; the authoritative check runs once Nix is installed)"
  else
    fail "login user '$login_user' does not match username '$early_user' in nix/vars/default.nix. Log in as '$early_user' (WSL: create that user and set it as [user] default in /etc/wsl.conf), or change username and homeDirectory there."
  fi
}

# Personal data must exist (chezmoi + flake need it). Create it from the
# example when missing so installation can proceed unattended. The Git template
# treats the example identity as unset until the user replaces it. RUNNER is
# the caller's dry-run-aware command wrapper (it prints instead of running in
# a dry run).
preflight_personal_yaml() {
  local repo_root="$1" profile="$2"; shift 2
  local target="$repo_root/home/.chezmoidata/personal.yaml"
  local example="$repo_root/home/personal.yaml.example"
  [[ -f "$target" ]] && return 0
  [[ -f "$example" ]] || fail "no personal.yaml and no example to seed from"
  warn "home/.chezmoidata/personal.yaml missing; seeding from example for host '$profile'. Git identity remains unset until you edit it."
  "$@" bash "$repo_root/ops/seed-personal-yaml.sh" "$example" "$target" "$profile"
}

# Drift between the remembered host and personal.yaml. chezmoi renders from
# home/.chezmoidata/personal.yaml (hostProfile, gui), not from the host file, so
# a host chosen through the host file can disagree with it. Call this only when
# `detect-host.sh --source` says file (install.sh: also after --host or the
# question, which write the file). It reads only the ^hostProfile: and ^gui: keys
# with sed, never prints other keys and never edits the file (seed-personal-yaml
# stays write-once). A missing or empty hostProfile counts as linux-desktop (the
# home/.chezmoiignore default), a missing gui as false. gui is expected true for
# linux-desktop and false for linux-cli, the values seed-personal-yaml.sh writes.
# Prints nothing and returns 0 when consistent (or there is no personal.yaml);
# prints the warning lines on stdout and returns 1 on drift. Each caller shows
# the lines its own way and must show them before any chezmoi apply.
preflight_host_data_drift() {
  local repo_root="$1" profile="$2" f cfg_profile cfg_gui want_gui shown_profile shown_gui
  f="$repo_root/home/.chezmoidata/personal.yaml"
  [[ -f "$f" ]] || return 0
  case "$profile" in
    linux-desktop) want_gui=true ;;
    linux-cli) want_gui=false ;;
    *) return 0 ;;
  esac
  cfg_profile="$(sed -n -E 's/^hostProfile:[[:space:]]*["'\'']?([A-Za-z0-9_-]*).*/\1/p' "$f" | head -n1)"
  cfg_gui="$(sed -n -E 's/^gui:[[:space:]]*["'\'']?([A-Za-z]*).*/\1/p' "$f" | head -n1 | tr 'A-Z' 'a-z')"
  shown_profile="\"$cfg_profile\""
  shown_gui="$cfg_gui"
  if [[ -z "$cfg_profile" ]]; then cfg_profile=linux-desktop; shown_profile='"linux-desktop" (not set; the chezmoi default)'; fi
  if [[ -z "$cfg_gui" ]]; then cfg_gui=false; shown_gui='false (not set; the chezmoi default)'; fi
  [[ "$cfg_profile" != "$profile" || "$cfg_gui" != "$want_gui" ]] || return 0
  printf 'host mismatch: detected host: %s (from the host file), but home/.chezmoidata/personal.yaml has hostProfile: %s and gui: %s\n' "$profile" "$shown_profile" "$shown_gui"
  printf 'chezmoi renders from personal.yaml, so a chezmoi apply would deploy the %s dotfiles on this %s machine\n' "$cfg_profile" "$profile"
  printf 'fix (nothing was edited): set hostProfile: "%s" and gui: %s in home/.chezmoidata/personal.yaml, then run chezmoi apply\n' "$profile" "$want_gui"
  return 1
}

# Refresh PATH so freshly installed nix-profile tools are visible. Tests set
# NIX_PATH_REFRESH=0 so a real system Nix cannot shadow their PATH stubs.
preflight_refresh_nix_path() {
  [[ "${NIX_PATH_REFRESH:-1}" == 0 ]] && return 0
  # INSTALL_NIX_DEFAULT_PROFILE / INSTALL_ETC_PROFILE_D are further test seams:
  # they point at scratch paths so a host's real Nix profile cannot shadow the
  # PATH stubs in the bats tests.
  local f default_profile="${INSTALL_NIX_DEFAULT_PROFILE:-/nix/var/nix/profiles/default}"
  for f in "$default_profile/etc/profile.d/nix-daemon.sh" \
           "$HOME/.nix-profile/etc/profile.d/nix.sh" "${INSTALL_ETC_PROFILE_D:-/etc/profile.d}/nix.sh"; do
    # shellcheck disable=SC1090
    [[ -r "$f" ]] && . "$f" || true
  done
  export PATH="$HOME/.nix-profile/bin:$default_profile/bin:$PATH"
}
