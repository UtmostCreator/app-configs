#!/usr/bin/env bash
# Idempotent installer for chezmoi, mise, Nix, Home Manager and Lefthook.
# It asks before its first change, and again, with the changes shown, before it
# writes dotfiles and switches. --yes answers these two questions; without a
# terminal it is needed. No check is skipped by it. First runs can also ask for
# the host and the profile. On NixOS it uses the Nix of the system.
#
# It is idempotent: re-running installs only what is missing and re-applies the
# declared state. Every step is logged. Any required step that fails aborts
# with a non-zero exit and a clear [install:error] line.
#
# Tools handled, in order:
#   1. preflight: doctor.sh --preflight (required commands and files), then the first question
#   2. nix          (skipped on NixOS; Determinate installer only on non-NixOS)
#   3. base tools   (chezmoi, mise, lefthook via nix profile; home-manager comes with the switch)
#   4. ops/flake-check.sh ./nix (nix flake check, one process for each part)
#   4b. install selection: a local selection file, --profile, or (on a TTY with
#       no file) the profile and group prompts; always before chezmoi or a switch
#   4c. build the new version and check it for package conflicts; nothing is switched yet
#   5. chezmoi init + copy existing managed files and symlinks, the second question, chezmoi apply
#   6. home-manager switch  OR  darwin-rebuild switch  (per host)
#   7. mise trust + mise install   (runtimes come from Nix on NixOS; near no-op)
#   8. VS Code extensions (if code CLI is present)
#   9. git hooks     (ops/install-git-hooks.sh)
#  10. ssh-agent-setup.sh (non-WSL)
#  10b. github-login.sh (non-WSL; asks, and only on a terminal)
#  11. doctor.sh (must pass)
#  12. ops/install-git-hooks.sh --check
#
# Usage:
#   bash ops/install.sh                 # install, with selection prompts if needed
#   bash ops/install.sh --yes           # do not ask for approval (needed without a terminal)
#   bash ops/install.sh --replace=~/.profile   # replace this file of yours; once for each
#                                       # file. Without it the install stops at a file that
#                                       # you wrote or edited, also with --yes. A copy is kept
#   bash ops/install.sh --dry-run       # preview only, may use temp files and caches
#   DRY_RUN=1 bash ops/install.sh       # same as --dry-run (DRY_RUN must be 0 or 1)
#   HOST_PROFILE=linux-cli bash ops/install.sh
#   bash ops/install.sh --profile work  # write profile = work (group overrides are
#                                       # dropped), skip profile prompts
#   bash ops/install.sh --reconfigure   # ask again (needs a TTY; exit 1 without one)
#   bash ops/install.sh --host linux-cli  # remember linux-cli (or linux-desktop) for this
#                                       # machine, skip host prompt (plain Linux only)
# TODO(niri-trial): pending test and removal, see T-0032.
#   bash ops/install.sh                 # on the Niri laptop: runs ops/niri/setup.sh
#   bash ops/install.sh --host linux-niri  # build the pinned NixOS system only
#   bash ops/install.sh --host linux-niri --dry-run  # preview that build
# The Niri target takes no --profile or --reconfigure. The build does not
# select a profile for this machine. See docs/platforms/nixos/niri-install.md.
#
# Remembered host (T-0044): on plain Linux the host is linux-desktop or
# linux-cli, remembered in the host file (path: bash ops/detect-host.sh
# --host-file; format and precedence: the header of ops/detect-host.sh). Only
# this script writes it. With no file on a TTY it asks once (default from a
# graphical-session check, or a valid HOST_PROFILE_DEFAULT when no host file
# exists yet), then writes it; --reconfigure asks again, before the
# selection questions. --host saves the choice without a host prompt. With
# no explicit choice, file or TTY, it prints a hint and skips saving the host.
# HOST_PROFILE, WSL2 and macOS
# never read or write the file, and --host is refused there (exit 2). q or end of
# input at the question stops the install (exit 1) before anything is changed.
# --dry-run can prompt and report the proposed host without saving it.
#
# Install selection without --profile or --reconfigure: with a local file
# selection.toml (default ~/.config/app-configs/selection/) the install uses it
# and skips selection prompts. With no file on a TTY it asks for the profile
# and each group, previews the result and saves only the differences from
# the profile defaults. With no file and no TTY it saves no selection and uses the
# committed default. q or end of input at a prompt stops the install (exit 1)
# before chezmoi and any switch. --dry-run previews without saving the selection.
#
# Exit codes:
#   0  success, or finished with degraded steps (listed instead of
#      "Install complete": VS Code, Syncthing, ssh-agent, a pending NixOS
#      system rebuild)
#   1  a required-step failure ([install:error]), an answer other than y, or no
#      terminal and no --yes; an external command that
#      fails exits with its own code
#   2  bad argument (including an unknown --profile), or DRY_RUN is not 0 or 1
#   3  refused: a bats test tried a real install against the real HOME
#
# macOS apply needs sudo (nix-darwin switch); it is checked before anything
# changes. On Linux and WSL install.sh itself runs no sudo, but the Nix
# installer may ask for it on a fresh non-NixOS host.

set -euo pipefail

DRY_RUN="${DRY_RUN:-0}"
ASSUME_YES=0
OPT_PROFILE=""
OPT_PROFILE_SET=0
OPT_RECONFIGURE=0
OPT_HOST=""
OPT_HOST_SET=0
OPT_REPLACE=()
REPO_ROOT="$(CDPATH='' cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# Arguments. sys-install passes "$@" through; before this parser existed,
# `sys-install --dry-run` silently ran the full install.
ARG_COUNT=$#
set_profile() {
  if ((OPT_PROFILE_SET)) && [[ "$OPT_PROFILE" != "$1" ]]; then
    printf '[install:error] conflicting --profile values: %s and %s\n' "$OPT_PROFILE" "$1" >&2
    exit 2
  fi
  OPT_PROFILE="$1"
  OPT_PROFILE_SET=1
}
while (($#)); do
  case "$1" in
    -n | --dry-run) DRY_RUN=1 ;;
    -y | --yes) ASSUME_YES=1 ;;
    --replace=*) OPT_REPLACE+=("${1#--replace=}") ;;
    --replace)
      printf '[install:error] --replace needs a file, such as --replace=~/.profile (try --help)\n' >&2
      exit 2
      ;;
    --profile)
      if (($# < 2)); then
        printf '[install:error] --profile needs a profile name (try --help)\n' >&2
        exit 2
      fi
      set_profile "$2"
      shift
      ;;
    --profile=*) set_profile "${1#--profile=}" ;;
    --reconfigure) OPT_RECONFIGURE=1 ;;
    --host | --host=*)
      if [[ "$1" == --host ]]; then
        if (($# < 2)); then
          printf '[install:error] --host needs linux-desktop, linux-cli or linux-niri (try --help)\n' >&2
          exit 2
        fi
        shift
        host_arg="$1"
      else
        host_arg="${1#--host=}"
      fi
      if ((OPT_HOST_SET)) && [[ "$OPT_HOST" != "$host_arg" ]]; then
        printf '[install:error] conflicting --host values: %s and %s\n' "$OPT_HOST" "$host_arg" >&2
        exit 2
      fi
      OPT_HOST="$host_arg"
      OPT_HOST_SET=1
      ;;
    -h | --help)
      sed -n '2,/^$/{/^$/!p;}' "${BASH_SOURCE[0]}" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *)
      printf '[install:error] unknown argument: %s (try --help)\n' "$1" >&2
      exit 2
      ;;
  esac
  shift
done

# An empty value is a mistake (an unset shell variable), not "no flag".
if ((OPT_PROFILE_SET)) && [[ -z "$OPT_PROFILE" ]]; then
  printf '[install:error] --profile needs a profile name, got an empty value (try --help)\n' >&2
  exit 2
fi
if ((OPT_PROFILE_SET && OPT_RECONFIGURE)); then
  printf '[install:error] conflicting options: --profile sets the profile, --reconfigure asks for it\n' >&2
  exit 2
fi

# DRY_RUN is a switch, not a truthy string: DRY_RUN=true used to mean "apply".
case "$DRY_RUN" in
  0 | 1) ;;
  *)
    printf '[install:error] DRY_RUN must be 0 or 1 (got: %s)\n' "$DRY_RUN" >&2
    exit 2
    ;;
esac

# Set inside a Git hook, or by `git -c`, these would send the commands below to
# another repository, or to other hooks.
unset GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_PREFIX

# shellcheck source=ops/lib/preflight.sh
source "$REPO_ROOT/ops/lib/preflight.sh"
# shellcheck source=ops/lib/bootstrap-nix.sh
source "$REPO_ROOT/ops/lib/bootstrap-nix.sh"

# Test guard (ops/lib/preflight.sh): under bats, never mutate the real home or
# the real repository.
[[ "$DRY_RUN" == 1 ]] || preflight_bats_guard install "a real install" "$REPO_ROOT"

log()  { printf '[install] %s\n' "$*"; }
step() { printf '\n[install] ── %s ──\n' "$*"; }
warn() { printf '[install:warn] %s\n' "$*" >&2; }
fail() { printf '[install:error] %s\n' "$*" >&2; exit 1; }
run()  {
  if [[ "$DRY_RUN" == "1" ]]; then
    printf '[install:dry-run] would run: %s\n' "$*"
  else
    log "+ $*"
    local rc=0
    # [RUN_LABEL="<name>"] RUN_EXPECT="<duration>" run ...: a long step. Say so first and keep a
    # heartbeat going (ops/lib/wait-feedback.sh, T-0050).
    if [[ -n "${RUN_EXPECT:-}" ]]; then
      local what="${RUN_LABEL:-$*}"
      ((${#what} <= 70)) || what="${what:0:67}..."
      wait_run "$what" "$RUN_EXPECT" "$@" || rc=$?
    else
      "$@" || rc=$?
    fi
    # An external failure must end in the same [install:error] line as our own.
    ((rc == 0)) || { printf '[install:error] command failed (exit %s): %s\n' "$rc" "$*" >&2; exit "$rc"; }
  fi
}

# shellcheck source=ops/lib/wait-feedback.sh
source "$REPO_ROOT/ops/lib/wait-feedback.sh"
# shellcheck source=ops/lib/to-disk.sh
source "$REPO_ROOT/ops/lib/to-disk.sh"

# TODO(niri-trial): pending test and removal, see T-0032.
# This marker belongs to the installed NixOS generation. A standalone install
# writes its own Home Manager profile and would advise changing /etc/nixos.
# Without options this is still the one command that sets up a computer: the
# system is installed already, so only the user part is left.
if [[ -e /etc/app-configs/linux-niri && "$OPT_HOST" != linux-niri ]]; then
  if ((ARG_COUNT == 0 && DRY_RUN == 0)) && [[ -z "${HOST_PROFILE:-}" ]]; then
    exec bash "$REPO_ROOT/ops/niri/setup.sh"
  fi
  fail "the Niri laptop is set up without options: bash ops/install.sh. The only other use here builds the system: --host linux-niri; see docs/platforms/nixos/niri-install.md"
fi

# shellcheck source=ops/lib/hm-switch.sh
source "$REPO_ROOT/ops/lib/hm-switch.sh"
# shellcheck source=ops/lib/selection.sh
source "$REPO_ROOT/ops/lib/selection.sh"
# shellcheck source=ops/lib/install-record.sh
source "$REPO_ROOT/ops/lib/install-record.sh"
# shellcheck source=ops/lib/selection-facts.sh
source "$REPO_ROOT/ops/lib/selection-facts.sh"
# shellcheck source=ops/lib/selection-preview.sh
source "$REPO_ROOT/ops/lib/selection-preview.sh"

for one in ${OPT_REPLACE[@]+"${OPT_REPLACE[@]}"}; do
  yours_allow "$one" || { printf '[install:error] --replace=%s is not a file in your home; example: --replace=~/.profile\n' "$one" >&2; exit 2; }
done

# collect_yours: every file of yours that the dotfiles or Home Manager would replace,
# in CHEZMOI_CONFLICTS and HM_YOURS.
collect_yours() {
  local status target kept=()
  status="$(chezmoi --source="$REPO_ROOT" status --no-tty)" \
    || fail "chezmoi status failed, so the files to replace are unknown; none was replaced"
  CHEZMOI_SOURCE_ARGS=(--source="$REPO_ROOT")
  chezmoi_collect_conflicts "$status"
  # You deleted it: nothing to replace, and an install writes it again.
  DELETED=()
  for target in ${CHEZMOI_CONFLICTS[@]+"${CHEZMOI_CONFLICTS[@]}"}; do
    if [[ -e "$HOME/$target" || -L "$HOME/$target" ]]; then kept+=("$target"); else DELETED+=("$HOME/$target"); fi
  done
  CHEZMOI_CONFLICTS=(${kept[@]+"${kept[@]}"})
  HM_YOURS=()
  if [[ -n "$NEW_HOME" ]]; then
    hm_collect_yours "$NEW_HOME" || fail "cannot read which files the new version holds; no dotfile was changed"
  fi
}

# stop_at_yours: a y at the question or --yes does not cover a file of yours; its name does.
stop_at_yours() {
  local one all=()
  for one in ${CHEZMOI_CONFLICTS[@]+"${CHEZMOI_CONFLICTS[@]}"} ${HM_YOURS[@]+"${HM_YOURS[@]}"}; do
    _yours_in "$one" ${all[@]+"${all[@]}"} || all+=("$one")
  done
  yours_blocked ${all[@]+"${all[@]}"}
  if ((${#YOURS_BLOCKED[@]})); then
    if [[ "$DRY_RUN" == 1 ]]; then warn "these files of yours are in the way (${#YOURS_BLOCKED[@]}); the install will stop at them:"
    else printf '[install:error] these files of yours are in the way (%s); no dotfile was changed and nothing was switched\n' "${#YOURS_BLOCKED[@]}" >&2; fi
    yours_say "sys-install$( ((!ASSUME_YES)) || echo ' --yes')" "${YOURS_BLOCKED[@]}" >&2
    [[ "$DRY_RUN" == 1 ]] || exit 1
  fi
  chezmoi_yours_unknown "$NEW_HOME" ${all[@]+"${all[@]}"}
  ((${#YOURS_UNUSED[@]} == 0)) || fail "--replace: not a file of yours that the install would replace: ${YOURS_UNUSED[*]}. No dotfile was changed"
}

# check_copies SNAPSHOT: each file that you named has a copy, before it is replaced.
check_copies() {
  local snapshot="$1" target
  for target in ${CHEZMOI_CONFLICTS[@]+"${CHEZMOI_CONFLICTS[@]}"}; do
    if _yours_in "$target" ${CHEZMOI_RIGHTS[@]+"${CHEZMOI_RIGHTS[@]}"}; then continue; fi
    # A linked folder: the snapshot holds the files in it, not the link.
    [[ -n "$snapshot" && ( -L "$snapshot/$target" || ( -e "$snapshot/$target" && ! -L "$HOME/$target" ) ) ]] \
      || fail "no copy of ~/$target was made; no dotfile was replaced"
  done
  ((${#CHEZMOI_CONFLICTS[@]} == 0)) || warn "replacing ${#CHEZMOI_CONFLICTS[@]} files of yours, as you asked; copies are in $snapshot"
}

# approve QUESTION: a change needs a y at the terminal, or --yes.
approve() {
  local ans=""
  [[ "$DRY_RUN" != 1 && "$ASSUME_YES" != 1 ]] || return 0
  selection_read ans "$1 [y/N] " || true
  [[ "$ans" == y || "$ans" == Y ]]
}

SELECTION_REPO_ROOT="$REPO_ROOT"
SELECTION_HOST=""   # set from HOST_PROFILE once it is known (Preflight)

# Prompts read stdin and write stderr: both must be a terminal.
have_tty() { [[ -t 0 && -t 2 ]]; }

# selection_read VAR PROMPT: the one place anything is read from the terminal.
# ops/lib/selection.sh, selection-facts.sh and selection-preview.sh never read (a test in
# hm-switch.bats keeps it so); the prompts call this function, which only
# install.sh defines. Prompt on stderr, one line from stdin into VAR; returns 1
# at end of input (a closed terminal, ^D).
selection_read() {
  local __sel_ans
  printf '%s' "$2" >&2
  IFS= read -r __sel_ans || { printf '\n' >&2; return 1; }
  printf -v "$1" '%s' "$__sel_ans"
}

# The selection flags are checked before the first step, so a bad one changes
# nothing: an unknown profile is a usage error, --reconfigure needs someone to ask.
if [[ -n "$OPT_PROFILE" ]] && ! selection_valid_profile "$OPT_PROFILE"; then
  printf '[install:error] unknown profile %s (known: %s)\n' "'$OPT_PROFILE'" "$(selection_profiles | paste -sd, - | sed 's/,/, /g')" >&2
  exit 2
fi
# TODO(niri-trial): pending test and removal, see T-0032.
if [[ "$OPT_HOST" == linux-niri ]] && ((OPT_PROFILE_SET || OPT_RECONFIGURE)); then
  printf '[install:error] --host linux-niri builds the system; --profile and --reconfigure select a standalone home profile\n' >&2
  exit 2
fi
if ((OPT_RECONFIGURE)) && ! have_tty; then
  fail "--reconfigure needs a terminal to ask on (stdin and stderr); nothing was changed"
fi

# --host is checked here too, so a bad one is a usage error (exit 2) that
# changes nothing: an unknown value, a conflicting HOST_PROFILE, or a host that
# is detected as macOS or WSL2 (the host file is never used there). The probe
# points the file at a path that cannot exist, so an invalid file (the one
# --host exists to repair) does not stop it.
if ((OPT_HOST_SET)); then
  case "$OPT_HOST" in
    linux-desktop | linux-cli | linux-niri) ;;
    *)
      printf '[install:error] --host needs linux-desktop, linux-cli or linux-niri, got %s (try --help)\n' "'$OPT_HOST'" >&2
      exit 2
      ;;
  esac
  if [[ -n "${HOST_PROFILE:-}" && "$HOST_PROFILE" != "$OPT_HOST" ]]; then
    printf '[install:error] --host %s conflicts with HOST_PROFILE=%s; unset one of them\n' "$OPT_HOST" "$HOST_PROFILE" >&2
    exit 2
  fi
  # Always probe, also with HOST_PROFILE set (equal to --host): the probe clears
  # it, so a macOS or WSL2 host is refused either way.
  host_probe="$(HOST_PROFILE='' APP_CONFIGS_HOST_FILE=/dev/null/none bash "$REPO_ROOT/ops/detect-host.sh" --source)" \
    || fail "ops/detect-host.sh failed; set HOST_PROFILE explicitly"
  if [[ "$host_probe" == detected ]]; then
    printf '[install:error] --host is for plain Linux only; this host is detected as macOS or WSL2 and has no host file. Nothing was changed\n' >&2
    exit 2
  fi
fi

# TODO(niri-trial): pending test and removal, see T-0032.
if [[ "$OPT_HOST" == linux-niri ]]; then
  niri_output=$(
    # shellcheck source=nix/hosts/linux-niri/maintenance.sh
    source "$REPO_ROOT/nix/hosts/linux-niri/maintenance.sh" && storage_output ''
  ) || fail "Unknown storage profile on this system."
  RUN_EXPECT="several minutes on a first build" run nix build \
    --extra-experimental-features 'nix-command flakes' --max-jobs 1 --cores 2 \
    --no-update-lock-file --no-link "$REPO_ROOT/nix#nixosConfigurations.$niri_output.config.system.build.toplevel"
  exit 0
fi

[[ "$DRY_RUN" == 1 || "$ASSUME_YES" == 1 ]] || have_tty \
  || fail "no terminal to ask for approval on; nothing was changed. Add --yes to install without questions, or --dry-run to see the plan"

# host_guess: the default answer for the host question. A graphical session
# (the same test as ops/update-all.sh uses for the browser check) means
# linux-desktop; `systemctl get-default` printing graphical.target is one more
# signal, not the only one; otherwise linux-cli.
host_guess() {
  case "${XDG_SESSION_TYPE:-}" in
    x11 | wayland | mir) echo linux-desktop; return 0 ;;
  esac
  if [[ -n "${WAYLAND_DISPLAY:-}" || -n "${DISPLAY:-}" ]]; then echo linux-desktop; return 0; fi
  if [[ "$(systemctl get-default 2>/dev/null || true)" == graphical.target ]]; then echo linux-desktop; return 0; fi
  echo linux-cli
}

# host_choice_write FILE VALUE: the only writer of the host file. The temp file
# is in the same directory for atomic replacement. Under Bats check the
# destination with preflight_bats_path_guard.
host_choice_write() {
  local file="$1" value="$2" dir tmp
  preflight_bats_path_guard install "the host file" "$file"
  # -d follows symlinks. mv -f would otherwise move the temp file INTO the
  # directory and report success (mv -T is GNU-only, not on macOS).
  if [[ -d "$file" ]]; then
    printf '[install:error] %s is a directory but a file is required. Inspect its contents and move it to a safe location before retrying.\n' "$file" >&2
    return 1
  fi
  dir="$(dirname "$file")"
  mkdir -p "$dir" || return 1
  tmp="$(mktemp "$dir/.host.XXXXXX")" || return 1
  CLEANUP+=("$tmp")
  if printf '%s\n' "$value" >"$tmp" && mv -f "$tmp" "$file"; then return 0; fi
  rm -f "$tmp"
  return 1
}

# host_choice_commit FILE VALUE: write it, or say so in a dry run.
host_choice_commit() {
  if [[ "$DRY_RUN" == 1 ]]; then
    log "dry run: would write $1 ($2)"
    return 0
  fi
  host_choice_write "$1" "$2" || fail "cannot write the host file $1"
  log "Host file: wrote $1 ($2)"
}

# host_choice_ask VAR DEFAULT: ask which host this is, through selection_read.
# Empty takes DEFAULT, an unknown answer is asked again, q or end of input
# stops the install before anything changed.
host_choice_ask() {
  local __hc_var="$1" __hc_default="$2" __hc_ans
  while :; do
    selection_read __hc_ans "Host type (linux-desktop|linux-cli; q quits) [$__hc_default]: " || __hc_ans=q
    __hc_ans="${__hc_ans#"${__hc_ans%%[![:space:]]*}"}"
    __hc_ans="${__hc_ans%"${__hc_ans##*[![:space:]]}"}"
    case "$__hc_ans" in
      '') __hc_ans="$__hc_default"; break ;;
      linux-desktop | linux-cli) break ;;
      q | Q | quit)
        printf '[install] cancelled at the host question: nothing was changed, no host file written\n' >&2
        exit 1
        ;;
      *) printf 'please answer linux-desktop, linux-cli or q\n' >&2 ;;
    esac
  done
  printf -v "$__hc_var" '%s' "$__hc_ans"
}

# INSTALL_NIXOS_MARKER / INSTALL_OS_RELEASE are test seams (same idea as the
# DETECT_HOST_* overrides in ops/detect-host.sh).
is_nixos() {
  [[ -f "${INSTALL_NIXOS_MARKER:-/etc/NIXOS}" ]] \
    || grep -qi '^ID=nixos' "${INSTALL_OS_RELEASE:-/etc/os-release}" 2>/dev/null
}
have()     { command -v "$1" >/dev/null 2>&1; }

# Optional steps may fail without aborting; each failure is recorded here and
# listed in the final summary, so a partial install never ends in "Install
# complete".
DEGRADED=()
degrade() { DEGRADED+=("$1"); warn "$2"; }

# Temp files and dirs created below, removed on exit.
CLEANUP=()
cleanup() { ((${#CLEANUP[@]} == 0)) || rm -rf -- "${CLEANUP[@]}"; }
trap cleanup EXIT

# ── 1. preflight ────────────────────────────────────────────────────────────
step "Preflight"
bash "$REPO_ROOT/ops/doctor.sh" --preflight || fail "this computer is not ready (see above); nothing was changed"
HOST_SOURCE="env"
host_save=""   # the host file to write, once approved
if [[ -n "$OPT_HOST" ]]; then
  HOST_PROFILE="$OPT_HOST"
  HOST_SOURCE="flag"
  host_save="$(bash "$REPO_ROOT/ops/detect-host.sh" --host-file)"
elif [[ -z "${HOST_PROFILE:-}" ]]; then
  HOST_PROFILE="$(bash "$REPO_ROOT/ops/detect-host.sh")" \
    || fail "ops/detect-host.sh failed; set HOST_PROFILE explicitly"
  HOST_SOURCE="$(bash "$REPO_ROOT/ops/detect-host.sh" --source)" \
    || fail "ops/detect-host.sh --source failed; set HOST_PROFILE explicitly"
  # Ask once: no remembered host on a TTY, or --reconfigure with a remembered
  # host or none. Never on macOS, WSL2 or with HOST_PROFILE (source detected/env).
  host_ask_reason=""
  if ((OPT_RECONFIGURE)) && [[ "$HOST_SOURCE" == file || "$HOST_SOURCE" == default ]]; then
    host_ask_reason="--reconfigure: asking which host this is again (the selection questions follow)"
  elif [[ "$HOST_SOURCE" == default ]] && have_tty; then
    host_ask_reason="no remembered host: asking once which host this is"
  elif [[ "$HOST_SOURCE" == default ]]; then
    log "no remembered host; using $HOST_PROFILE. Run: sys-install --host linux-cli (or linux-desktop) to remember it; nothing was written"
  fi
  if [[ -n "$host_ask_reason" ]]; then
    host_file="$(bash "$REPO_ROOT/ops/detect-host.sh" --host-file)"
    log "$host_ask_reason (file: $host_file)"
    if [[ "$HOST_SOURCE" == file ]]; then
      host_default="$HOST_PROFILE"
    elif [[ "${HOST_PROFILE_DEFAULT:-}" == linux-desktop || "${HOST_PROFILE_DEFAULT:-}" == linux-cli ]]; then
      # A valid HOST_PROFILE_DEFAULT is the user's stated fallback; it wins over the guess.
      host_default="$HOST_PROFILE_DEFAULT"
      log "default from HOST_PROFILE_DEFAULT ($HOST_PROFILE_DEFAULT)"
    else
      host_default="$(host_guess)"
    fi
    host_choice_ask HOST_PROFILE "$host_default"
    HOST_SOURCE="prompt"
    host_save="$host_file"
  fi
fi
case "$HOST_PROFILE" in
  macos|linux-desktop|linux-cli|wsl) ;;
  *) fail "unsupported HOST_PROFILE: $HOST_PROFILE" ;;
esac
# nix-darwin installs the apps with Homebrew but never installs Homebrew: the
# switch would stop halfway, after the dotfiles were already applied.
if [[ "$HOST_PROFILE" == macos ]] && ! have brew && [[ ! -x /opt/homebrew/bin/brew && ! -x /usr/local/bin/brew ]]; then
  if [[ "$DRY_RUN" == 1 ]]; then warn "Homebrew is missing; install it from https://brew.sh before the real run"
  else fail "Homebrew is missing, so nothing was changed. Install it from https://brew.sh, open a new terminal, then run this again"; fi
fi
approve "Install app-configs on this computer as $HOST_PROFILE? It adds missing tools, and asks again before it replaces a dotfile." \
  || fail "not approved; nothing was changed"
[[ -z "$host_save" ]] || host_choice_commit "$host_save" "$HOST_PROFILE"
# macOS switches via sudo: fail now, before any mutation, not halfway through.
# A dry run never asks.
if [[ "$DRY_RUN" != 1 && "$HOST_PROFILE" == macos ]]; then
  if [[ -t 0 ]]; then
    sudo -v || fail "macOS switch needs sudo; authentication failed"
  else
    sudo -n true || fail "macOS switch needs sudo; run on a TTY or configure sudo"
  fi
fi
# WSL1 refusal and the login-user check live in ops/lib/preflight.sh. Nix may
# not be installed yet (fresh machine): the authoritative user check then runs
# right after the Nix step, once Nix exists.
# Until then the sed check only warns.
USER_CHECKED=0
# Nix can be installed but not on PATH: in the terminal of the first install, or
# under sudo. Look before step 2 installs it over the existing one.
have nix || preflight_refresh_nix_path
if have nix; then
  preflight_ensure_nix_features
  USER_CHECKED=1
fi
preflight_host_checks "$REPO_ROOT" "$HOST_PROFILE"
log "Repo:  $REPO_ROOT"
log "Host:  $HOST_PROFILE"
log "Source: $HOST_SOURCE"
log "NixOS: $(is_nixos && echo yes || echo no)"
log "Mode:  $([[ "$DRY_RUN" == 1 ]] && echo dry-run || echo APPLY)"

preflight_personal_yaml "$REPO_ROOT" "$HOST_PROFILE" run

# The host came from the host file (read, or just written by --host or the
# question): warn, before any chezmoi apply, when personal.yaml disagrees.
case "$HOST_SOURCE" in
  file | flag | prompt)
    if ! host_drift="$(preflight_host_data_drift "$REPO_ROOT" "$HOST_PROFILE")"; then
      while IFS= read -r host_drift_line; do warn "$host_drift_line"; done <<<"$host_drift"
    fi
    ;;
esac

# ── 2. Nix ──────────────────────────────────────────────────────────────────
step "Nix"
fresh_nix=false
if have nix; then
  log "nix present: $(nix --version 2>/dev/null | head -n1)"
elif is_nixos; then
  fail "NixOS but 'nix' not on PATH — open a login shell and re-run"
else
  warn "Nix not found; installing Determinate Nix $BOOTSTRAP_NIX_VERSION (SHA-256 verified)."
  run bootstrap_install_nix
  [[ "$DRY_RUN" == 1 ]] || fresh_nix=true
fi

# Test seams INSTALL_NIX_DEFAULT_PROFILE / INSTALL_ETC_PROFILE_D / NIX_PATH_REFRESH=0
# are honoured inside preflight_refresh_nix_path (ops/lib/preflight.sh).
preflight_refresh_nix_path
if $fresh_nix; then bootstrap_verify_nix || fail "installed Nix verification failed"; fi
have nix || { [[ "$DRY_RUN" == 1 ]] || fail "nix still not on PATH after install"; }
if ((USER_CHECKED == 0)); then
  if have nix; then
    preflight_ensure_nix_features
    preflight_check_login_user "$REPO_ROOT"
  else
    warn "nix is not installed (dry-run); the login-user check will run after a real install"
  fi
fi

preflight_ensure_nix_features   # no-op when the preflight already did it

# ── 3. base tools ───────────────────────────────────────────────────────────
step "Base tools (chezmoi, mise, lefthook)"
# Install only what is missing: re-installing a tool that is already in the
# profile (or provided another way) makes `nix profile install` conflict.
# home-manager is NOT installed here: Home Manager ships it itself
# (programs.home-manager.enable), so a profile copy collides with the first
# switch (ops/lib/hm-switch.sh). The switch runs it through `nix run` when it is
# not on PATH, and removes a copy an earlier install left behind.
# Not `path:`: it also copies files that Git ignores into the store, where every user can read them.
base_ref="$REPO_ROOT/nix"
missing_base=()
for t in chezmoi mise lefthook; do have "$t" || missing_base+=("$base_ref#$t"); done
if (( ${#missing_base[@]} )); then
  RUN_EXPECT="1-5 minutes (downloads)" run nix profile install --no-update-lock-file --no-write-lock-file "${missing_base[@]}"
else
  log "base tools already present"
fi

# ── 4. flake check ──────────────────────────────────────────────────────────
step "Validate flake"
RUN_LABEL="flake check" RUN_EXPECT="1-10 minutes on a first install (evaluates every profile)" run bash "$REPO_ROOT/ops/flake-check.sh" --no-update-lock-file --no-write-lock-file "$REPO_ROOT/nix"

# ── 4b. install selection ───────────────────────────────────────────────────
# Which groups and profile this host installs (nix/profiles/*.toml, the local
# selection.toml, ops/lib/selection.sh, ops/lib/selection-preview.sh). Everything here comes before chezmoi or
# any switch, and a selection that does not evaluate stops the install here.
step "Selection"
SELECTION_HOST="$HOST_PROFILE"
# The flake check above has downloaded the inputs (a dry run skips it).
[[ "$DRY_RUN" == 1 ]] || SEL_FACTS_PARALLEL=1
SELECTION_WORK="$(mktemp -d)" || fail "cannot create a temp dir"
CLEANUP+=("$SELECTION_WORK")
selection_args || fail "the saved choice of groups cannot be read: $SELECTION_DIR/selection.toml; no dotfiles applied, no switch run"
sel_file="$SELECTION_DIR/selection.toml"

# Quit and end of input stop the install. What did not happen depends on the mode:
# a dry run changed nothing at all; a real run already installed Nix and the base
# tools in the steps above, and says so.
selection_cancel() {
  if [[ "$DRY_RUN" == 1 ]]; then
    printf '[install] cancelled at the selection step (dry run): nothing was changed\n' >&2
  else
    printf '[install] cancelled at the selection step: no selection saved, no dotfiles applied, no switch run; what earlier steps did (Nix, base tools, preflight seeding of personal.yaml) remains\n' >&2
  fi
  exit 1
}

# selection_commit PROFILE [group=value ...]: write the selection, or say so.
selection_commit() {
  if [[ "$DRY_RUN" == 1 ]]; then
    log "dry run: would write $sel_file"
    log "dry run: the real run then passes $(selection_override_text "$SELECTION_DIR") to the switch"
    return 0
  fi
  selection_write "$SELECTION_DIR" "$@" || fail "cannot write $sel_file"
  selection_args || fail "the saved choice of groups cannot be read: $SELECTION_DIR/selection.toml"
  log "Selection: wrote $sel_file (profile $1)"
}

# selection_facts_or_stop [lenient]: evaluate before printing anything. 2 (no
# nix, no helper) is only acceptable in a dry run; the message is already out.
facts_rc=0
selection_facts_or_stop() {
  facts_rc=0
  selection_facts "$@" || facts_rc=$?
  case "$facts_rc" in
    0 | 2) ;;
    *) fail "the install selection cannot be evaluated (see the error above); nothing was written" ;;
  esac
  if ((facts_rc == 2)) && [[ "$DRY_RUN" != 1 ]]; then fail "cannot preview the selection (see above); nothing was written"; fi
  return 0
}

selection_mode=default
if [[ -n "$OPT_PROFILE" ]]; then
  selection_mode=profile
elif ((OPT_RECONFIGURE)); then
  selection_mode=prompt
elif [[ -f "$sel_file" ]]; then
  selection_mode=existing
elif have_tty; then
  selection_mode=prompt
fi

case "$selection_mode" in
  profile)
    # No question, even on a TTY: the flag is the answer. It replaces the group
    # overrides, and the preview says so.
    SEL_REPLACE=1
    selection_facts_or_stop lenient
    if ((facts_rc == 0)); then
      selection_propose "$OPT_PROFILE" || fail "the proposed selection cannot be evaluated; nothing was written"
      selection_preview proposal
    fi
    selection_commit "$OPT_PROFILE"
    ;;
  existing)
    log "Selection: $sel_file (profile $(selection_profile_of "$sel_file"))"
    if [[ "$DRY_RUN" == 1 ]]; then
      selection_facts_or_stop
      if ((facts_rc == 0)); then selection_preview; fi
    else
      # Only the evaluation, no comparison: an unknown key, group or profile
      # stops the install here, before chezmoi and the switch.
      selection_validate || fail "the local selection $sel_file is invalid (see the error above); nothing was applied"
    fi
    ;;
  prompt)
    selection_facts_or_stop lenient
    prompt_rc=0
    selection_prompt_loop || prompt_rc=$?
    case "$prompt_rc" in
      0) selection_commit "$SEL_ANS_PROFILE" ${SEL_ANS_GROUPS[@]+"${SEL_ANS_GROUPS[@]}"} ;;
      3) selection_cancel ;;
      *) fail "the proposed selection cannot be evaluated; nothing was written" ;;
    esac
    ;;
  *)
    log "Selection: no local selection; using the committed default (nothing written)"
    if [[ "$DRY_RUN" == 1 ]]; then
      # Informational only: there is no local file to validate, and the committed
      # default was checked by the flake check above. A failed evaluation here
      # must not turn a dry run into an error.
      facts_rc=0
      selection_facts || facts_rc=$?
      case "$facts_rc" in
        0) selection_preview ;;
        2) ;;
        *) printf 'preview unavailable: the committed default could not be evaluated (see the error above)\n' ;;
      esac
    fi
    ;;
esac

# ── 4c. build ───────────────────────────────────────────────────────────────
# Before the dotfiles: a version that cannot be built or switched to must not
# leave new dotfiles beside the old programs.
step "Build the new version (nothing is switched yet)"
if [[ "$HOST_PROFILE" == macos ]]; then
  build_target=darwinConfigurations.macos.system
else
  build_attr="$(hm_attr "$HOST_PROFILE")" || fail "cannot choose the Home Manager output for host $HOST_PROFILE"
  build_target="homeConfigurations.$build_attr.activationPackage"
fi
selection_args || fail "the saved choice of groups cannot be read: $SELECTION_DIR/selection.toml"
RUN_EXPECT="1-30 minutes on a first install, seconds when cached" run nix build --no-link "$(_hm_flake_ref "$REPO_ROOT/nix")#$build_target" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"}
if [[ "$HOST_PROFILE" != macos && "$DRY_RUN" != 1 ]]; then
  hm_ready "$REPO_ROOT/nix" "$HOST_PROFILE" || fail "the switch would fail (see above); no dotfile was changed"
fi
# The version to switch to, for the files it brings. A preview has not built it.
NEW_HOME=""
if [[ "$DRY_RUN" != 1 ]]; then
  if [[ "$HOST_PROFILE" == macos ]]; then
    NEW_HOME="$(nix build --no-link --print-out-paths "$(_hm_flake_ref "$REPO_ROOT/nix")#$build_target" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"} | tail -n1)" \
      && NEW_HOME="$(nix-store -qR "$NEW_HOME" | grep -- '-home-manager-generation$' | tail -n1)" && [[ -n "$NEW_HOME" ]] \
      || fail "cannot find the Home Manager part of the new version; no dotfile was changed"
  else NEW_HOME="$HM_GENERATION"; fi
fi

# ── 5. chezmoi ──────────────────────────────────────────────────────────────
step "chezmoi (init + snapshot + apply)"
# `chezmoi init --source` does not persist the source directory, so every later
# chezmoi call must carry --source too; otherwise diff/managed/apply read
# ~/.local/share/chezmoi instead of this checkout.
# Without a .git (a downloaded archive), init only runs `git init`: Nix then sees
# an empty checkout and the switch fails.
[[ ! -e "$REPO_ROOT/.git" ]] || run chezmoi init --source="$REPO_ROOT"
if [[ "$DRY_RUN" == 1 ]]; then
  run sh -c 'chezmoi --source="$1" diff || true' sh "$REPO_ROOT"
  # Before the first `chezmoi init` it cannot say which files it would write.
  if have nix && have chezmoi && chezmoi --source="$REPO_ROOT" status --no-tty >/dev/null 2>&1; then collect_yours; stop_at_yours
  else log "not known in this preview: files of yours in the way. The install names them and stops before it replaces one"; fi
  log "would: snapshot \$HOME then chezmoi apply"
else
  [[ -x "$REPO_ROOT/ops/snapshot-home.sh" ]] \
    || fail "ops/snapshot-home.sh missing or not executable"
  collect_yours
  stop_at_yours
  # snapshot-home.sh runs `chezmoi managed` itself, so give it a chezmoi that
  # always carries --source. The shim text is constant; the paths travel in
  # the environment, never inside the script.
  chezmoi_shim="$(mktemp -d)" || fail "cannot create a temp dir"
  CLEANUP+=("$chezmoi_shim")
  # shellcheck disable=SC2016  # the shim must expand these when it runs
  printf '%s\n' '#!/bin/sh' 'exec "$INSTALL_REAL_CHEZMOI" --source="$INSTALL_REPO_ROOT" "$@"' >"$chezmoi_shim/chezmoi"
  chmod +x "$chezmoi_shim/chezmoi"
  log "+ bash $REPO_ROOT/ops/snapshot-home.sh --print-dir"
  snapshot_dir="$(INSTALL_REAL_CHEZMOI="$(command -v chezmoi)" INSTALL_REPO_ROOT="$REPO_ROOT" PATH="$chezmoi_shim:$PATH" \
    bash "$REPO_ROOT/ops/snapshot-home.sh" --print-dir)" \
    || fail "ops/snapshot-home.sh failed, so there is no copy of your dotfiles; none was replaced"
  check_copies "$snapshot_dir"
  if [[ "$ASSUME_YES" != 1 ]]; then
    run chezmoi --source="$REPO_ROOT" diff
    approve "Write these dotfiles and switch to the new version?" \
      || fail "not approved; no dotfile was changed and nothing was switched. The tools installed above stay"
  fi
  # Again: the question can wait for hours. After this chezmoi itself stops at a file that
  # it wrote and you edited, but not at one that you make or that it merges in that moment.
  collect_yours
  stop_at_yours
  check_copies "$snapshot_dir"
  # --force only for the files that you named, and for those you had deleted.
  chezmoi_apply_named || fail "a file that you named could not be written; nothing was switched"
  ((${#DELETED[@]} == 0)) || run chezmoi --source="$REPO_ROOT" apply --no-tty --force --parent-dirs -- "${DELETED[@]}"
  run chezmoi --source="$REPO_ROOT" apply --no-tty
  chezmoi_ours_save || warn "could not save which dotfiles are from this repository; the next run can ask for them again"
fi

# ── 6. Home Manager / nix-darwin ────────────────────────────────────────────
step "Home Manager / nix-darwin switch"
if [[ "$HOST_PROFILE" == "macos" ]]; then
  # The switch needs root, and darwin-rebuild
  # does not exist on a first run, so use the pinned flake output instead.
  # sudo resets the environment, so NIX_CONFIG (the features enabled earlier)
  # does not reach it: pass the features on the command line. darwin-rebuild
  # adds them itself (flakeFlags in nix-darwin's darwin-rebuild.sh).
  # The selection directory is made absolute here, before sudo changes HOME
  # (ops/lib/selection.sh); the override goes after `--` for darwin-rebuild.
  selection_args || fail "the saved choice of groups cannot be read: $SELECTION_DIR/selection.toml"
  with=()
  [[ "$DRY_RUN" == 1 ]] || with=(hm_with_files "$NEW_HOME")
  if have darwin-rebuild; then
    RUN_EXPECT="2-15 minutes on a first install" run ${with[@]+"${with[@]}"} sudo darwin-rebuild switch --flake "$REPO_ROOT/nix#macos" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"}
  else
    RUN_EXPECT="5-30 minutes on a first install (builds darwin-rebuild, then the system)" run ${with[@]+"${with[@]}"} sudo nix --extra-experimental-features 'nix-command flakes' run "$REPO_ROOT/nix#darwin-rebuild" -- switch --flake "$REPO_ROOT/nix#macos" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"}
  fi
else
  if [[ "$DRY_RUN" == 1 ]]; then
    run "$(hm_switch_describe "$REPO_ROOT/nix" "$HOST_PROFILE")"
  else
    # Conflict check, then `home-manager switch` (ops/lib/hm-switch.sh).
    log "+ $(hm_switch_describe "$REPO_ROOT/nix" "$HOST_PROFILE")"
    # The switch's own exit code is kept, like run() does for the other steps.
    hm_rc=0
    hm_switch "$REPO_ROOT/nix" "$HOST_PROFILE" || hm_rc=$?
    ((hm_rc == 0)) || {
      printf '[install:error] command failed (exit %s): %s\n' "$hm_rc" "$(hm_switch_describe "$REPO_ROOT/nix" "$HOST_PROFILE")" >&2
      exit "$hm_rc"
    }
  fi
fi

# The applied-state record (ops/lib/install-record.sh, T-0043), only after the
# switch above succeeded (a failure exits earlier) and never on a dry run. A
# write that fails warns; it never fails the install.
if [[ "$DRY_RUN" != 1 ]]; then
  if [[ "$HOST_PROFILE" == "macos" ]]; then
    install_record_write install "$HOST_PROFILE" darwin-system "${SYS_UPDATE_DARWIN_SYSTEM_LINK:-/run/current-system}" "$REPO_ROOT" \
      || warn "applied-state record not written; sys-update --selection-diff will not know the causes of pending changes"
  elif _rec_link="$(selection_hm_profile)"; then
    install_record_write install "$HOST_PROFILE" home-manager "$_rec_link" "$REPO_ROOT" \
      || warn "applied-state record not written; sys-update --selection-diff will not know the causes of pending changes"
  else
    warn "applied-state record not written: no Home Manager profile found"
  fi
fi

# ── 7. mise ─────────────────────────────────────────────────────────────────
step "mise (trust + install)"
run mise trust "$REPO_ROOT"
# On NixOS runtimes come from Nix; this is typically "all tools are installed".
run sh -c 'cd "$1" && mise install' sh "$REPO_ROOT"

# ── 7b. QMD ─────────────────────────────────────────────────────────────────
# The owner wants it on every system (2026-12-30). A network fault here must
# not stop the later steps, so the result says that it is missing.
step "QMD search"
if [[ -x "$REPO_ROOT/ops/install-qmd.sh" ]]; then
  if [[ "$DRY_RUN" == 1 ]]; then
    log "would: bash ops/install-qmd.sh"
  else
    bash "$REPO_ROOT/ops/install-qmd.sh" \
      || degrade "QMD search (re-run: bash ops/install-qmd.sh)" \
           "QMD: ops/install-qmd.sh failed; re-run it after install"
  fi
else
  warn "ops/install-qmd.sh missing or not executable; skipping"
fi

# ── 8. VS Code extensions ───────────────────────────────────────────────────
step "VS Code extensions"
if [[ -x "$REPO_ROOT/ops/vscode-extensions.sh" ]]; then
  if [[ "$DRY_RUN" == 1 ]]; then
    run bash "$REPO_ROOT/ops/vscode-extensions.sh" --dry-run
  else
    # Optional step: one failed extension must not abort lefthook and doctor.
    # Not run(): run() exits on failure and this step is only a warning.
    log "+ bash $REPO_ROOT/ops/vscode-extensions.sh"
    bash "$REPO_ROOT/ops/vscode-extensions.sh" \
      || degrade "VS Code extensions (re-run: bash ops/vscode-extensions.sh)" \
           "VS Code extensions: ops/vscode-extensions.sh failed; re-run it after install"
  fi
else
  warn "ops/vscode-extensions.sh missing or not executable; skipping"
fi

# ── 8b. Syncthing Obsidian .stignore (Linux personal profile) ───────────────
# Stops Syncthing from syncing .obsidian folders by installing the repo-tracked
# managed .stignore block into configured Syncthing folders. The helper is a
# safe no-op when Syncthing folders do not exist yet, so this step never blocks
# the install. Folder config stays user-owned in the Web UI. Linux only: the
# helper writes Linux Syncthing paths, so macOS skips it.
step "Syncthing Obsidian global .stignore"
if [[ "$HOST_PROFILE" == macos ]]; then
  log "skipped (Linux-only helper; host is macOS)"
elif [[ -x "$REPO_ROOT/ops/syncthing-obsidian-stignore.sh" ]]; then
  if [[ "$DRY_RUN" == 1 ]]; then
    run bash "$REPO_ROOT/ops/syncthing-obsidian-stignore.sh"
  else
    bash "$REPO_ROOT/ops/syncthing-obsidian-stignore.sh" --apply \
      || degrade "Syncthing .stignore (re-run: bash ops/syncthing-obsidian-stignore.sh --apply)" \
           "syncthing-obsidian-stignore returned non-zero (review)"
  fi
else
  warn "ops/syncthing-obsidian-stignore.sh missing or not executable; skipping"
fi

# ── 9. lefthook ─────────────────────────────────────────────────────────────
step "git hooks (no-stash guard)"
if [[ -e "$REPO_ROOT/.git" ]]; then
  # Use the guarded hooks and no-stash policy (T-0051). The
  # installer cds to its own repo, and the path is an argument, never part of
  # a script text, so quotes or shell syntax in it cannot break or inject.
  run bash "$REPO_ROOT/ops/install-git-hooks.sh"
else
  warn "not a git checkout; skipping git hook install"
fi

# ── 10. ssh-agent helper (non-WSL) ──────────────────────────────────────────
step "ssh-agent helper"
if [[ "$HOST_PROFILE" != "wsl" ]] && [[ -x "$REPO_ROOT/ops/unix/ssh-agent-setup.sh" ]]; then
  if [[ "$DRY_RUN" == 1 ]]; then
    log "would: bash ops/unix/ssh-agent-setup.sh"
  else
    bash "$REPO_ROOT/ops/unix/ssh-agent-setup.sh" \
      || degrade "ssh-agent-setup (re-run: bash ops/unix/ssh-agent-setup.sh)" \
           "ssh-agent-setup returned non-zero (review)"
  fi
else
  log "skipped (WSL or helper absent)"
fi

# ── 10b. GitHub login (non-WSL: WSL uses the key of Windows) ────────────────
if [[ "$HOST_PROFILE" != wsl && "$DRY_RUN" == 0 && "$ASSUME_YES" == 0 ]]; then
  step "GitHub login"
  bash "$REPO_ROOT/ops/unix/github-login.sh" \
    || degrade "GitHub login (re-run: bash ops/unix/github-login.sh)" "gh auth login did not finish"
fi

# ── 11. doctor ──────────────────────────────────────────────────────────────
step "doctor (health check)"
if [[ "$DRY_RUN" == 1 ]]; then
  log "would: bash ops/doctor.sh"
else
  run bash "$REPO_ROOT/ops/doctor.sh"
fi

# ── 12. git hooks check ─────────────────────────────────────────────────────
step "git hooks (check)"
if [[ ! -e "$REPO_ROOT/.git" ]]; then
  log "skipped (not a git checkout)"
elif [[ "$DRY_RUN" == 1 ]]; then
  log "would: bash ops/install-git-hooks.sh --check"
else
  run bash "$REPO_ROOT/ops/install-git-hooks.sh" --check
fi

# ── NixOS system-rebuild advisory (NOT run automatically — needs sudo) ───────
# The user environment is fully installed above. System-level settings (fish
# login shell, GC timer, time zone) live in /etc/nixos and require an
# explicit, privileged `nixos-rebuild`. On NixOS we never run sudo unattended; instead we
# detect what is missing and print exact next steps. See docs/platforms/nixos/rebuild.md.
if is_nixos; then
  step "NixOS system layer (live-state check)"
  # Check the LIVE activated system, not a specific config file — settings may
  # live in /etc/nixos/app-configs-extra.nix (written by sys-setup) rather than
  # configuration.nix.
  need_rebuild=0
  # getent is not on every PATH (minimal envs); fall back to $SHELL rather
  # than dying under set -e after the install already finished.
  cur_shell="$({ getent passwd "$(id -un)" 2>/dev/null || true; } | cut -d: -f7)"
  cur_shell="${cur_shell:-${SHELL:-unknown}}"
  [[ "$cur_shell" == *fish* ]] || { warn "fish is not yet the system login shell (now: $cur_shell)"; need_rebuild=1; }
  # install.sh itself neither checks nor recommends trusted-users: a trusted
  # user can act as root through the Nix daemon. The remaining risk is outside
  # this file: the sys-setup helper recommended below (ops/system-setup.sh)
  # still manages that setting, and that is a separate decision.
  # nix-optimise.timer only dedups the store; it does not collect garbage.
  systemctl is-active nix-gc.timer >/dev/null 2>&1 \
    || { warn "system nix-gc.timer is not active (nix-optimise.timer alone does not collect garbage)"; need_rebuild=1; }
  cur_timezone="$(bash "$REPO_ROOT/ops/detect-timezone.sh" 2>/dev/null || true)"
  [[ "$cur_timezone" == "Europe/London" ]] \
    || { warn "system time zone is ${cur_timezone:-unknown}, not Europe/London"; need_rebuild=1; }

  if [[ "$need_rebuild" == 1 ]]; then
    DEGRADED+=("system layer (run: sudo bash $REPO_ROOT/ops/system-setup.sh --apply)")
    log "To finish system setup, run the automated helper:"
    log "    sudo bash $REPO_ROOT/ops/system-setup.sh --apply   (alias: sudo sys-setup --apply)"
    log "It writes /etc/nixos/app-configs-extra.nix, wires it in, and runs nixos-rebuild."
    log "Then open a NEW terminal (reboot only if a kernel/driver changed)."
    log "Confirm:  sys-readiness   (or: nixos-rebuild list-generations | head ; systemctl --failed)"
  else
    log "System layer already active (fish login shell + GC timer + time zone). Nothing to do."
  fi

  step "Maintenance"
  log "Update everything (brewup):  bash $REPO_ROOT/ops/update-all.sh --apply   (new terminal: sys-update)"
  log "Safe cleanup (keep rollbacks): bash $REPO_ROOT/ops/cleanup.sh --apply   (new terminal: sys-cleanup)"
  log "See docs/getting-started/install.md and docs/platforms/nixos/rebuild.md."
fi

if [[ "$DRY_RUN" != 1 ]]; then files_to_disk "$HOME" "$REPO_ROOT" /nix/store || warn "the new files are not yet on the disk; do not cut the power now"; fi

# ── Summary ─────────────────────────────────────────────────────────────────
# Printed last, after every step and the NixOS advisory, so "complete" is only
# claimed when nothing was degraded.
step "Done"
if [[ "$DRY_RUN" == 1 ]]; then
  log "Dry run finished; nothing was changed. Re-run without --dry-run to apply."
elif ((${#DEGRADED[@]} > 0)); then
  log "finished with degraded steps (not a clean success):"
  for degraded_step in "${DEGRADED[@]}"; do
    log "  degraded: $degraded_step"
  done
else
  log "Install complete (host=$HOST_PROFILE, mode=apply)."
fi
