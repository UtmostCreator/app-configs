#!/usr/bin/env bash
# system-setup.sh — automate the NixOS SYSTEM layer that standalone Home
# Manager cannot set: fish as login shell, your user in trusted-users, a
# declarative non-destructive GC timer, the system time zone, the Docker
# daemon and, on linux-desktop, private Tailscale access and the desktop stability
# baseline (fwupd discovery, smartd; zram opt-in; nix/modules/nixos/
# desktop-stability.nix). Then runs `nixos-rebuild switch`.
#
# Apply requires root to edit /etc/nixos and rebuild the system.
#   - Skip settings detected in configuration.nix.
#   - Before editing, record each managed configuration file (content,
#     mode, owner, symlink, or absent) in <nixos dir>.app-configs-backup-<stamp>/
#     and copy configuration.nix to a timestamped .bak.
#   - Run dry-build before rebuilding. On failure, file recovery is best
#     effort and does not roll back the running generation. For switch exits
#     2 and 4 the profile may have moved or activation may be partial. Keep
#     the new files, report the failure and print manual recovery steps.
#     This classification assumes nixos-rebuild-ng forwards activation exit
#     codes. A legacy exit 1 takes the file recovery path.
#   - Print a plan by default. Pass --apply to make changes.
#   - A setting that is not given stays as an earlier run set it. The settings
#     you gave are listed at the top of app-configs-extra.nix.
#   - When it is stopped before the switch starts, restore the files as after a
#     failed build. A started switch ends first.
#
# NixOS-WSL (HOST_PROFILE=wsl, or detect-host says wsl): the same, plus the
# wsl module (wsl.defaultUser) and programs.nix-ld.enable, Docker and Tailscale OFF by default
# (ENABLE_DOCKER=1 opts in; DOCKER_GROUP=1 adds the docker group user,
# DOCKER_ROOTLESS=1 runs the daemon rootless; Docker is refused next to Docker
# Desktop integration), and `nixos-rebuild boot` instead of `switch` while the
# target user does not exist yet. configuration.nix must already be NixOS-WSL
# (it mentions nixos-wsl and sets wsl.enable = true); no wsl.* line is edited.
#
# Usage:
#   bash ops/system-setup.sh                 # report only (no sudo needed)
#   sudo bash ops/system-setup.sh --apply    # apply + nixos-rebuild switch
#   sudo USER_NAME=youruser bash ops/system-setup.sh --apply
#   sudo ENABLE_DOCKER=0 bash ops/system-setup.sh --apply   # skip docker daemon
#   sudo ENABLE_TAILSCALE=0 bash ops/system-setup.sh --apply # skip Tailscale (default on only on linux-desktop)
#   sudo ENABLE_TAILSCALE=1 bash ops/system-setup.sh --apply # opt in on another host
#   sudo ENABLE_DESKTOP_STABILITY=0 bash ops/system-setup.sh --apply # skip stability baseline
#   sudo DESKTOP_STABILITY_ZRAM=1 bash ops/system-setup.sh --apply   # also zram swap (opt-in)
#
# Exit non-zero on failure. NixOS only.

set -uo pipefail

MODE="report"
for a in "$@"; do
  case "$a" in
    --apply) MODE="apply" ;;
    -h|--help) sed -n '2,/^# Exit non-zero on failure/p' "$0"; exit 0 ;;
    *) printf '[system-setup] unknown arg: %s\n' "$a" >&2; exit 1 ;;
  esac
done

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=ops/lib/preflight.sh
source "$REPO_ROOT/ops/lib/preflight.sh"
log()  { printf '[system-setup:%s] %s\n' "$MODE" "$*"; }

# Backup and restore of managed configuration files (see snapshot_state). The
# globals are filled in by snapshot_state; until then restore_state does nothing.
BACKUP_DIR=""
CREATED_FILES=()
SWITCH_STARTED=0
BOOT_STARTED=0
SNIPPET=""

# Attempt to restore recorded files and symlinks with cp -a, remove paths
# previously absent and clean up this run's .bak files.
restore_state() {
  [[ -n "$BACKUP_DIR" && -f "$BACKUP_DIR/manifest.tsv" ]] || return 0
  local bd="$BACKUP_DIR" p st mode own name tgt f rc=0
  BACKUP_DIR=""
  while IFS=$'\t' read -r p st mode own name tgt; do
    rm -f -- "$p"
    case "$st" in
      file | symlink) cp -a -- "$bd/files/$name" "$p" || rc=1 ;;
    esac
  done < "$bd/manifest.tsv"
  for f in "${CREATED_FILES[@]+"${CREATED_FILES[@]}"}"; do rm -f -- "$f"; done
  if (( rc == 0 )); then
    printf '[system-setup:error] restored every touched file under %s to its recorded state (backup kept in %s)\n' "$NIXOS_DIR" "$bd" >&2
  else
    printf '[system-setup:error] RESTORE FAILED for at least one file; the originals are in %s\n' "$bd" >&2
  fi
}

fail() {
  # A second signal, or a closed output, must not end the restore halfway.
  trap '' HUP INT TERM PIPE
  printf '[system-setup:error] %s\n' "$*" >&2
  [[ -z "$SNIPPET" ]] || rm -f -- "$SNIPPET"
  restore_state
  if (( SWITCH_STARTED == 1 )); then
    printf '[system-setup:error] a nixos-rebuild switch had started; to return to the previous generation run: sudo nixos-rebuild switch --rollback\n' >&2
  fi
  if (( BOOT_STARTED == 1 )); then
    printf '[system-setup:error] a nixos-rebuild boot had started; to drop it from the next boot run: sudo nixos-rebuild boot --rollback\n' >&2
  fi
  exit "${EXIT_CODE:-1}"
}

# A signal ends the run like a failure: files back, then the exit code of the
# signal. Bash handles it when the running command has ended. rebuild_system
# lets a started switch end first, so that the files match the system.
stopped() { EXIT_CODE="$1"; fail "stopped before it finished"; }
# PIPE: `--apply | tee log` or a pager that ends before the run does.
stop_on_signal() {
  trap 'stopped 129' HUP; trap 'stopped 130' INT; trap 'stopped 143' TERM
  [[ "$MODE" != apply ]] || trap 'stopped 141' PIPE
}
stop_on_signal

# The test seams below point the script at fixtures. Report mode honours them
# anywhere. --apply honours SYSTEM_SETUP_NIXOS_DIR / SYSTEM_SETUP_ASSUME_NIXOS
# only under bats, with the directory inside $BATS_TEST_TMPDIR (no ".."): that
# is APPLY_SEAM=1, which also needs a stub nixos-rebuild on PATH from the same
# temp dir and refuses to run as root. preflight_bats_guard (below) then insists
# on a scratch HOME and a repo copy.
APPLY_SEAM=0
if [[ "$MODE" == apply && -n "${SYSTEM_SETUP_NIXOS_DIR:-}${SYSTEM_SETUP_ASSUME_NIXOS:-}" ]]; then
  if [[ -n "${BATS_TEST_TMPDIR:-}" && -n "${SYSTEM_SETUP_NIXOS_DIR:-}" \
    && "$SYSTEM_SETUP_NIXOS_DIR" != */../* && "$SYSTEM_SETUP_NIXOS_DIR" != */.. ]] \
    && _preflight_under "$SYSTEM_SETUP_NIXOS_DIR" "$BATS_TEST_TMPDIR"; then
    APPLY_SEAM=1
  else
    fail "--apply is refused while SYSTEM_SETUP_NIXOS_DIR / SYSTEM_SETUP_ASSUME_NIXOS is set (report-mode only test seams; under bats a fixture directory inside \$BATS_TEST_TMPDIR also works)"
  fi
fi
# Test guard: an apply run under bats must stay inside the test's scratch dir.
[[ "$MODE" == "apply" ]] && preflight_bats_guard system-setup "to apply" "$REPO_ROOT"

# SYSTEM_SETUP_ASSUME_NIXOS=1 is a test seam: it skips the host OS probe so the
# detection logic can be exercised against fixture configs on any host.
[[ "${SYSTEM_SETUP_ASSUME_NIXOS:-0}" == 1 ]] || [[ -f /etc/NIXOS ]] \
  || grep -qi '^ID=nixos' /etc/os-release 2>/dev/null \
  || fail "not NixOS — this script only applies to NixOS systems"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# The host profile (macos | linux-desktop | linux-cli | wsl). `wsl` switches the
# IS_WSL branches; linux-desktop (confirmed) turns on Tailscale and desktop
# stability by default; every other profile leaves both off.
#
# Under sudo, HOME is root's, so detect-host.sh would find no host file and fall
# back to linux-desktop. Run it with the invoking user's HOME instead, so it
# resolves and reads that user's host file (detect-host.sh owns the path). When the profile still
# comes from that built-in default (source `default`, root or not), the
# profile-dependent toggles (Tailscale, desktop stability) are preserved: neither
# added nor dropped, whatever the managed module has stays (see below). An
# explicit ENABLE_TAILSCALE / ENABLE_DESKTOP_STABILITY always wins.
PROFILE_UNCONFIRMED=0
TS_EXPLICIT="${ENABLE_TAILSCALE:+x}"
STAB_EXPLICIT="${ENABLE_DESKTOP_STABILITY:+x}"
# detect-host.sh also checks a given HOST_PROFILE. When it fails, stop: a guessed
# profile would drop settings, or the NixOS-WSL module.
if [[ -n "${HOST_PROFILE:-}" ]]; then
  HOST_PROFILE="$HOST_PROFILE" bash "$SCRIPT_DIR/detect-host.sh" >/dev/null \
    || fail "ops/detect-host.sh failed; set HOST_PROFILE explicitly"
else
  unset HOST_PROFILE   # exported but empty: the value found below would look like a given one
  detect_env=()
  if [[ -n "${SUDO_USER:-}" && "$SUDO_USER" != root && -z "${APP_CONFIGS_HOST_FILE:-}" ]]; then
    sudo_home="$(getent passwd "$SUDO_USER" 2>/dev/null | cut -d: -f6)"
    [[ -n "$sudo_home" ]] && detect_env=(HOME="$sudo_home" XDG_CONFIG_HOME="$sudo_home/.config")
  fi
  HOST_PROFILE="$(env "${detect_env[@]}" bash "$SCRIPT_DIR/detect-host.sh")" \
    || fail "ops/detect-host.sh failed; set HOST_PROFILE explicitly"
  [[ "$(env "${detect_env[@]}" bash "$SCRIPT_DIR/detect-host.sh" --source 2>/dev/null)" == default ]] \
    && PROFILE_UNCONFIRMED=1
fi
IS_WSL=0
[[ "$HOST_PROFILE" == wsl ]] && IS_WSL=1
# SYSTEM_SETUP_NIXOS_DIR is a test seam (default /etc/nixos); tests point it at
# a fixture directory (report mode, or apply under bats: see APPLY_SEAM).
NIXOS_DIR="${SYSTEM_SETUP_NIXOS_DIR:-/etc/nixos}"
SYS="$NIXOS_DIR/configuration.nix"
MODULE="$NIXOS_DIR/app-configs-extra.nix"
FLAKE="$NIXOS_DIR/flake.nix"
[[ -f "$SYS" ]] || fail "$SYS not found"
# An unreadable file would look like "nothing is configured" and produce a wrong
# list of missing settings. Older runs wrote $MODULE readable by root only.
for _f in "$SYS" "$MODULE" "$FLAKE" "$NIXOS_DIR"/app-configs-{docker,wsl,stability}.nix; do
  [[ ! -e "$_f" || -r "$_f" ]] || fail "cannot read $_f, so the settings were not checked; run: sudo bash $REPO_ROOT/ops/system-setup.sh"
done
USER_GIVEN="${USER_NAME:-}"
USER_NAME="${USER_NAME:-${SUDO_USER:-$USER}}"
FLAKE_ARG=""
[[ -f "$NIXOS_DIR/flake.nix" ]] && FLAKE_ARG="--flake $NIXOS_DIR#nixos"

log "Target user: $USER_NAME"
log "System config: $SYS"

# `boot` instead of `switch` on NixOS-WSL while the target user does not exist
# yet: activating a system whose wsl.defaultUser is missing would fail or hang
# mid-switch, so the new generation only becomes the next boot's.
# SYSTEM_SETUP_USER_EXISTS=0|1 is a test seam, honoured only under bats: it pins
# the answer so a test does not depend on the host's users or on getent.
user_exists() {
  if [[ -n "${BATS_TEST_TMPDIR:-}" && -n "${SYSTEM_SETUP_USER_EXISTS:-}" ]]; then
    [[ "$SYSTEM_SETUP_USER_EXISTS" == 1 ]]
    return
  fi
  # wsl.nix makes its own user the default one, whoever starts this run.
  local u
  for u in "$USER_NAME" "$(sed -n 's/^ *wsl\.defaultUser = lib\.mkForce "\(.*\)";$/\1/p' "$SCRIPT_DIR/../nix/modules/nixos/wsl.nix")"; do
    [[ -z "$u" ]] || getent passwd "$u" >/dev/null 2>&1 || return 1
  done
}
REBUILD_VERB=switch
if (( IS_WSL == 1 )) && ! user_exists; then
  REBUILD_VERB=boot
fi
log "Rebuild cmd: nixos-rebuild $REBUILD_VERB ${FLAKE_ARG:-(non-flake)} (validated first with nixos-rebuild dry-build)"

# Approximate active Nix text with a line filter, without parsing strings.
# lines whose first non-blank character is `#`, and `/* ... */` blocks that
# START a line, are ignored; everything else counts (so a "/home/*/.cache"
# glob or a URL #fragment inside a string can never hide a real setting). A
# trailing `# comment` after code is therefore still searched — an accepted
# trade-off. The text is collapsed to one line so multi-line lists match.
#   - ANY `opt = ...` assignment means the USER owns the option; a literal
#     `false` is additionally reported ("disabled in configuration.nix; not
#     overriding"). We never override, since a second definition would conflict
#     at NixOS eval time.
#   - Edge: a line inside a '' string that starts with `/*` is treated as a
#     block-comment start and skipped (strings are not parsed).
#   - trusted-users must name the target user (or @wheel); another user's
#     entry does not make $USER_NAME trusted.
active_nix() {
  [[ -f "$1" ]] || return 0
  awk '
    inblock { if (index($0, "*/")) inblock = 0; next }
    /^[[:space:]]*#/ { next }
    /^[[:space:]]*\/\*/ { if (!index($0, "*/")) inblock = 1; next }
    { print }
  ' "$1" | tr '\n' ' '
}
in_text()   { local t; t="$(active_nix "$1")"; grep -Eq "$2" <<<"$t"; }
# Drops `home-manager... = ...;`: those settings are the user's, not the system's. Without
# a clear end (an open brace in a string) the text stays as it is.
without_home_manager() {
  awk '{
    out = ""; rest = $0
    while (match(rest, /(^|[^A-Za-z0-9_.-])home-manager(\.[A-Za-z0-9_."${}-]+)?[[:space:]]*=/)) {
      depth = end = 0
      for (i = RSTART + RLENGTH; i <= length(rest) && !end; i++) {
        c = substr(rest, i, 1)
        if (c ~ /[[({]/) depth++
        else if (c ~ /[])}]/) depth--
        else if (c == ";" && depth == 0) end = i
      }
      if (!end) break
      out = out substr(rest, 1, RSTART); rest = substr(rest, end + 1)
    }
    print out rest
  }'
}
# In `nix = { gc... = ...; }` the options count as nix.gc and nix.optimise.
sys_text() {
  local t; t="$(active_nix "$SYS")"
  [[ "$t" != *home-manager* ]] || t="$(without_home_manager <<<"$t")"
  if [[ "$t" =~ [[:space:]{\;]nix[[:space:]]*=[[:space:]]*\{ ]]; then
    t="$(sed -E 's/([{;[:space:]])((gc|optimise)(\.[A-Za-z]+)?[[:space:]]*=)/\1nix.\2/g' <<<"$t")"
  fi
  printf '%s\n' "$t"
}
# Read once: the plan checks these files dozens of times. Emptied before the first
# write, and from then on every check reads the file again.
SYS_TEXT="$(sys_text)"
MODULE_TEXT="$(active_nix "$MODULE")"
in_sys()    { grep -Eq "$1" <<<"${SYS_TEXT:-$(sys_text)}"; }
in_module() { [[ -f "$MODULE" ]] && grep -Eq "$1" <<<"${MODULE_TEXT:-$(active_nix "$MODULE")}"; }

# Settings the caller gives are recorded in $MODULE as `# Your choices: NAME=value ...`.
# choose NAME DEFAULT [IN_MODULE]: the value given now, or the recorded one, or
# what an older $MODULE without a record shows, or the default. So a setting that
# is not given stays as it is, and "turned off" differs from "not given".
CHOICES=""
recorded_choices() { [[ ! -f "$MODULE" ]] || sed -n 's/^# Your choices: //p' "$MODULE" | head -n 1; }
choose() {
  local name="$1" default="$2" value="${!1:-}" pair
  if [[ -z "$value" ]]; then
    for pair in $(recorded_choices); do [[ "$pair" != "$name="* ]] || value="${pair#*=}"; done
  fi
  # The default needs no record, except where it depends on a host profile that is a guess.
  if [[ -n "$value" ]] && { [[ "$value" != "$default" ]] \
    || [[ "$PROFILE_UNCONFIRMED" == 1 && "$name" =~ ^ENABLE_(TAILSCALE|DESKTOP_STABILITY)$ ]]; }; then
    CHOICES+="${CHOICES:+ }$name=$value"
  fi
  printf -v "$name" '%s' "${value:-${3:-$default}}"
}
module_has() { if in_module "$1"; then echo 1; fi; }

choose SYSTEM_TIMEZONE Europe/London \
  "$(active_nix "$MODULE" | sed -n 's/.*time\.timeZone[^;"]*"\([^"]*\)".*/\1/p')"
# The zone is written into Nix text, so it must look like Area/City (or UTC):
# letters, digits, _ + - in slash-separated parts, no empty part.
[[ "$SYSTEM_TIMEZONE" =~ ^[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*$ ]] \
  || fail "invalid SYSTEM_TIMEZONE '$SYSTEM_TIMEZONE' (expected Area/City, for example Europe/London or America/Los_Angeles)"
cur_timezone="$(bash "$SCRIPT_DIR/detect-timezone.sh")"

# Docker daemon (system service). A NixOS flake in /etc/nixos evaluates in PURE
# mode, which forbids importing an absolute path outside the flake dir (the repo
# lives under $HOME). So instead of importing the repo module by absolute path,
# we COPY the self-contained module into /etc/nixos and import it by RELATIVE
# path (./). The module (nix/modules/nixos/docker.nix) declares its own
# myConfig.docker options + config, so a standalone copy is complete.
# SCRIPT_DIR is <repo>/ops, so the module is one level up.
DOCKER_MODULE_SRC="$(cd "$SCRIPT_DIR/.." && pwd)/nix/modules/nixos/docker.nix"
DOCKER_MODULE_NAME="app-configs-docker.nix"     # basename inside /etc/nixos
DOCKER_MODULE_DST="$NIXOS_DIR/${DOCKER_MODULE_NAME}"

# NixOS-WSL module (nix/modules/nixos/wsl.nix): wsl.defaultUser,
# copied next to configuration.nix like the Docker module, for the same
# pure-eval reason, and imported by relative path.
WSL_MODULE_SRC="$(cd "$SCRIPT_DIR/.." && pwd)/nix/modules/nixos/wsl.nix"
WSL_MODULE_NAME="app-configs-wsl.nix"
WSL_MODULE_DST="$NIXOS_DIR/${WSL_MODULE_NAME}"

# On by default here so `sys-setup --apply` provisions docker.service; disable
# for a host that must not run the daemon with: sudo ENABLE_DOCKER=0 sys-setup --apply
# Off by default on NixOS-WSL (ENABLE_DOCKER=1 opts in).
choose ENABLE_DOCKER "$(( IS_WSL == 1 ? 0 : 1 ))" "$(module_has "${DOCKER_MODULE_NAME//./\\.}")"
# NixOS-WSL only: DOCKER_GROUP=1 adds the target user to the docker group
# (default: myConfig.docker.user = null, no group management), DOCKER_ROOTLESS=1
# runs the daemon rootless. Both are ignored on every other host.
choose DOCKER_GROUP 0 "$(module_has 'myConfig\.docker\.user\s*=\s*"')"
choose DOCKER_ROOTLESS 0 "$(module_has 'myConfig\.docker\.rootless\s*=\s*true')"

# Desktop stability baseline (nix/modules/nixos/desktop-stability.nix): fwupd
# discovery and smartd, all lib.mkDefault so any value in configuration.nix wins;
# zram swap only with DESKTOP_STABILITY_ZRAM=1. Copied and imported like the
# Docker module. On by default only on linux-desktop (never on WSL unless
# ENABLE_DESKTOP_STABILITY=1); ENABLE_DESKTOP_STABILITY=0 removes it.
STABILITY_MODULE_SRC="$(cd "$SCRIPT_DIR/.." && pwd)/nix/modules/nixos/desktop-stability.nix"
STABILITY_MODULE_NAME="app-configs-stability.nix"
STABILITY_MODULE_DST="$NIXOS_DIR/${STABILITY_MODULE_NAME}"
choose ENABLE_DESKTOP_STABILITY "$([[ "$HOST_PROFILE" == linux-desktop && "$PROFILE_UNCONFIRMED" == 0 ]] && echo 1 || echo 0)"
choose DESKTOP_STABILITY_ZRAM 0 "$(module_has 'myConfig\.desktopStability\.zram\.enable\s*=\s*true')"

# Tailscale provides the private transport for loopback-only developer tools.
# The daemon is enabled here; joining a tailnet and configuring `tailscale
# serve` remain explicit, one-time user actions.
# Personal-only (ADR-0029): on by default only on a confirmed linux-desktop,
# never on a work host (linux-cli, WSL). ENABLE_TAILSCALE=1 opts in anywhere;
# =0 drops it from the managed module on the next run.
choose ENABLE_TAILSCALE "$([[ "$HOST_PROFILE" == linux-desktop && "$PROFILE_UNCONFIRMED" == 0 ]] && echo 1 || echo 0)"

# Two distinct questions, kept separate to make re-runs idempotent:
#
#   need_*  = should this setting be WRITTEN into the module we own ($MODULE)?
#             True when it is absent from the user's own configuration.nix ($SYS).
#             We deliberately ignore $MODULE here: $MODULE is fully regenerated
#             every run, so each managed setting must be re-emitted or it would be
#             dropped.
#
#   have_*  = is this setting ALREADY satisfied on the live system or in $MODULE?
#             Used only for the "nothing to do" early exit.
# Host profile not recorded (source `default`): leave Tailscale and desktop
# stability as the managed module has them, in report and apply alike. A host
# file under a custom XDG_CONFIG_HOME is not found under sudo and lands here too.
if (( PROFILE_UNCONFIRMED == 1 )); then
  log "host profile not recorded; Tailscale/desktop stability left as they are — record it with: sys-install --host <profile>"
  if [[ -z "$TS_EXPLICIT" && "$CHOICES" != *ENABLE_TAILSCALE=* ]]; then
    ENABLE_TAILSCALE=0
    in_module 'services\.tailscale\.enable\s*=\s*true' && ENABLE_TAILSCALE=1
  fi
  if [[ -z "$STAB_EXPLICIT" && "$CHOICES" != *ENABLE_DESKTOP_STABILITY=* ]]; then
    ENABLE_DESKTOP_STABILITY=0
    in_module "${STABILITY_MODULE_NAME//./\\.}" && ENABLE_DESKTOP_STABILITY=1
  fi
fi
# Regexes for "<dotted.option> = true" / "= false" / either (dots escaped).
# opt_start: `programs.fish.enable` is not `home-manager.users.x.programs.fish.enable`.
opt_start='(^|[^A-Za-z0-9_.-])(config\.)?'
opt_enabled()  { local o="$opt_start${1//./\\.}"; printf '%s\\s*=\\s*true' "$o"; }
# Off also as `services.tailscale = { enable = false; }`.
opt_disabled() {
  local o="$opt_start${1//./\\.}"
  printf '%s\\s*=\\s*false|%s\\s*=\\s*\\{([^{}]*[;[:space:]])?%s\\s*=\\s*false' "$o" "${o%\\.*}" "${1##*.}"
}
# opt_set: ANY assignment (true, false, lib.mkForce false, config.x ...) is
# user-owned; emitting our own definition next to it would conflict at eval time.
# `true` in block form merges with ours, so it does not count.
opt_set()      { local o="$opt_start${1//./\\.}"; printf '%s\\s*=|%s' "$o" "$(opt_disabled "$1")"; }
# nix.gc: any definition is user-owned; "off" via the dotted or the block form.
gc_disabled_re='nix\.gc\.automatic\s*=\s*false|nix\.gc\s*=\s*\{[^}]*automatic\s*=\s*false'
# trusted-users must list the target user (or the wheel group); [^;]* stays
# inside one assignment but spans lines.
trusted_re() { printf 'trusted-users[^;]*("%s"|"@wheel")' "$USER_NAME"; }

# NixOS-WSL only. configuration.nix must already be a NixOS-WSL config: it
# looks for nixos-wsl and wsl.enable = true with the text filter above.
# Inline comments or strings can match. No wsl.* line is edited. Re-checked after
# the wiring so a bad edit is caught before any rebuild.
wsl_guard() {
  local t; t="$(active_nix "$SYS")"
  grep -Eiq 'nixos-wsl' <<<"$t" && grep -Eq 'wsl\.enable[[:space:]]*=[[:space:]]*true' <<<"$t"
}
if (( IS_WSL == 1 )); then
  wsl_guard || fail "HOST_PROFILE=wsl, but $SYS is not a NixOS-WSL configuration (it must mention nixos-wsl and set wsl.enable = true). Nothing was changed."
  # Docker next to Docker Desktop's WSL integration would run two daemons.
  # The directory is overridable only under bats (SYSTEM_SETUP_DOCKER_DESKTOP_DIR).
  docker_desktop_dir=/mnt/wsl/docker-desktop
  [[ -n "${BATS_TEST_TMPDIR:-}" && -n "${SYSTEM_SETUP_DOCKER_DESKTOP_DIR:-}" ]] \
    && docker_desktop_dir="$SYSTEM_SETUP_DOCKER_DESKTOP_DIR"
  if (( ENABLE_DOCKER == 1 )) \
    && { [[ -e "$docker_desktop_dir" ]] \
         || { in_sys "$(opt_set wsl.docker-desktop.enable)" && ! in_sys "$(opt_disabled wsl.docker-desktop.enable)"; }; }; then
    fail "Docker Desktop's WSL integration is present (/mnt/wsl/docker-desktop or wsl.docker-desktop.enable); refusing ENABLE_DOCKER=1 so two Docker daemons do not clash. Use ENABLE_DOCKER=0."
  fi
fi

# Tell the user when their own config disables something we would manage.
note_disabled() { in_sys "$2" && log "$1 disabled in configuration.nix; not overriding"; return 0; }
note_disabled programs.fish "$(opt_disabled programs.fish.enable)"
note_disabled nix.gc "$gc_disabled_re"
(( ENABLE_DOCKER == 1 )) && note_disabled docker "$(opt_disabled virtualisation.docker.enable)"
(( ENABLE_TAILSCALE == 1 )) && note_disabled tailscale "$(opt_disabled services.tailscale.enable)"
# Stability baseline: the module only sets lib.mkDefault values, so an option the
# user already assigns stays theirs (no eval conflict). Say so in the report.
if (( ENABLE_DESKTOP_STABILITY == 1 )); then
  for o in services.fwupd services.smartd zramSwap; do
    in_sys "${o//./\\.}[.[:space:]=]" && log "$o is set in configuration.nix; your value wins over the stability module's lib.mkDefault"
  done
fi

need_fish=1; need_trusted=1; need_gc=1; need_timezone=1
# owned_by_sys OPTION MODULE_RE: configuration.nix sets the option, and our module
# gives it up. Exception: a literal `true` agrees with a module that has it already,
# and the parts that only our module sets (login shell, docker group) must stay.
owned_by_sys() { in_sys "$(opt_set "$1")" && ! { in_sys "$(opt_enabled "$1")" && in_module "$2"; }; }
# nix-ld (NixOS-WSL only): user-owned when configuration.nix assigns it at all.
need_nixld=0
need_flakes=0
if (( IS_WSL == 1 )); then
  need_nixld=1
  in_sys "$(opt_set programs.nix-ld.enable)" && need_nixld=0
  # Flakes for ops/install.sh and sys-update; a list option, so a user-owned
  # setting is left alone rather than merged.
  need_flakes=1
  in_sys 'nix\.settings\.experimental-features|experimental-features\s*=' && need_flakes=0
fi
owned_by_sys programs.fish.enable "$(opt_enabled programs.fish.enable)" && need_fish=0
# Both set in configuration.nix: a second login shell would conflict.
in_sys "$(opt_set programs.fish.enable)" \
  && in_sys 'users\.users\."?'"${USER_NAME//./\\.}"'"?(\.shell|\s*=\s*\{[^}]*\sshell)\s*=' && need_fish=0
in_sys "$(trusted_re)" && need_trusted=0
# nix.gc in configuration.nix is user-owned, but what our module has stays when
# nothing clashes: all of it, or (gc_on) only `automatic` next to a user's dates.
gc_on=0
if in_sys 'nix\.gc'; then
  if ! in_module 'nix\.gc' || in_sys 'nix\.gc\s*=\s*([^{[:space:]]|\{[^}]*automatic\s*=)' \
    || owned_by_sys nix.gc.automatic 'nix\.gc'; then
    need_gc=0
  elif in_sys 'nix\.gc(\.dates|\s*=\s*\{[^}]*\sdates\s*=)'; then
    need_gc=0
    in_sys "$(opt_set nix.gc.automatic)" || gc_on=1
  fi
fi
need_optimise=0
if (( need_gc == 1 )) || in_module "$(opt_set nix.optimise.automatic)"; then
  need_optimise=1
  in_sys "$(opt_set nix.optimise.automatic)" && need_optimise=0
fi
# Timezone: only let configuration.nix own it if it ALREADY pins our target zone;
# a stale `time.timeZone = "America/New_York"` must NOT suppress our module entry.
if in_sys "time\\.timeZone\\s*=\\s*\"${SYSTEM_TIMEZONE}\""; then
  need_timezone=0
fi
# Docker: only skip re-emitting the copied-module import + toggle if
# configuration.nix already provides docker itself (its own docker import or a
# direct virtualisation.docker.enable).
need_docker=0
docker_on_re="$(opt_set virtualisation.docker.enable)|virtualisation\\.docker\\s*=\\s*\\{([^{}]*[;[:space:]])?enable\\s*="
if (( ENABLE_DOCKER == 1 )); then
  need_docker=1
  # Rootless: our module turns the normal daemon off, so a literal `true` conflicts.
  { { [[ "$IS_WSL$DOCKER_ROOTLESS" == 11 ]] && in_sys "$docker_on_re"; } \
    || owned_by_sys virtualisation.docker.enable "$(opt_enabled myConfig.docker.enable)" \
    || in_sys "${DOCKER_MODULE_NAME//./\\.}"; } && need_docker=0
fi
# Options of the copied modules that configuration.nix sets are its own. The import
# stays: it declares them.
docker_toggle=1; docker_user=1
in_sys "$(opt_set myConfig.docker.enable)" && ! in_sys "$(opt_enabled myConfig.docker.enable)" && docker_toggle=0
docker_user_re='myConfig\.docker(\.user|\s*=\s*\{[^}]*\suser)\s*='
in_sys "$docker_user_re" && docker_user=0
rootless_line="$DOCKER_ROOTLESS"
in_sys 'myConfig\.docker(\.rootless|\s*=\s*\{[^}]*\srootless)\s*=' && rootless_line=0
if (( ENABLE_DOCKER == 1 && need_docker == 0 )) && in_sys 'myConfig\.docker[.[:space:]=]' \
  && ! in_sys "${DOCKER_MODULE_NAME//./\\.}"; then
  need_docker=1; docker_toggle=0
fi
zram_line="$DESKTOP_STABILITY_ZRAM"
in_sys 'myConfig\.desktopStability(\.zram|\s*=\s*\{[^}]*\szram)(\.enable)?\s*=' && zram_line=0
# Stability: skipped when configuration.nix already imports the copy or turns the
# toggle on itself. When our module has the import, it stays: without it the
# toggle in configuration.nix is an option that does not exist.
need_stability=0; stability_toggle=1
if (( ENABLE_DESKTOP_STABILITY == 1 )); then
  need_stability=1
  if in_sys "${STABILITY_MODULE_NAME//./\\.}"; then
    need_stability=0
  elif owned_by_sys myConfig.desktopStability.enable "$(opt_enabled myConfig.desktopStability.enable)"; then
    stability_toggle=0
    in_module "${STABILITY_MODULE_NAME//./\\.}" || need_stability=0
  fi
fi
need_tailscale=0
if (( ENABLE_TAILSCALE == 1 )); then
  need_tailscale=1
  in_sys "$(opt_set services.tailscale.enable)" && need_tailscale=0
fi
# Lingering keeps user services (update timers, codebase-memory) running after
# logout. It was emitted with Tailscale; it is now separate and is emitted on
# every non-WSL host (including an explicit ENABLE_TAILSCALE=0, which used to
# drop it) and wherever Tailscale is explicitly enabled.
need_linger=0
if (( IS_WSL == 0 || ENABLE_TAILSCALE == 1 )); then
  need_linger=1
  in_sys 'users\.users\."?'"${USER_NAME//./\\.}"'"?(\.linger|\s*=\s*\{[^}]*\slinger)\s*=' && need_linger=0
fi

# Already fully applied? (live state or already in the module we manage)
have_fish=0; have_trusted=0; have_gc=0; have_timezone=0; have_docker=1; have_tailscale=1; have_wsl=1; have_stability=1
{ in_sys "$(opt_set programs.fish.enable)" || in_module "$(opt_enabled programs.fish.enable)"; } && have_fish=1
{ in_sys "$(trusted_re)" || in_module "$(trusted_re)"; } && have_trusted=1
# An older run wrote an age limit into $MODULE; that one must be rewritten.
{ (( need_gc == 0 )) || { in_module 'nix\.gc\s*=' && ! in_module 'delete-older-than'; }; } && have_gc=1
(( need_gc == 0 )) || in_sys "$(opt_set nix.optimise.automatic)" \
  || in_module "$(opt_set nix.optimise.automatic)" || have_gc=0
# What runs now counts only while we have no module. Next to one that lacks the
# setting, it comes from a configuration.nix line that is gone: the rebuild drops it.
live() { [[ ! -f "$MODULE" ]] && "$@" >/dev/null 2>&1; }
# A zone in our module wins over everything else, so it must be the wanted one.
if in_module 'time\.timeZone'; then
  in_module "time\\.timeZone[^;]*\"${SYSTEM_TIMEZONE//+/\\+}\"" && have_timezone=1
elif (( need_timezone == 0 )) || live test "$cur_timezone" = "$SYSTEM_TIMEZONE"; then
  have_timezone=1
fi
# A new choice must be recorded, also when it changes nothing else today.
have_choices=1
[[ "$(recorded_choices)" == "$CHOICES" ]] || have_choices=0
# Docker is satisfied when configuration.nix declares it, or our module imports a
# current copy with the wanted options, or (without either) the daemon is live.
if (( ENABLE_DOCKER == 1 )); then
  have_docker=0
  if (( need_docker == 0 )); then
    have_docker=1
  elif in_module "${DOCKER_MODULE_NAME//./\\.}"; then
    { (( docker_toggle == 0 )) || in_module "$(opt_enabled myConfig.docker.enable)"; } && cmp -s "$DOCKER_MODULE_SRC" "$DOCKER_MODULE_DST" \
      && { (( docker_user == 0 )) || in_module 'myConfig\.docker\.user\s*='; } \
      && { (( IS_WSL == 0 )) \
           || { { (( docker_user == 0 )) || [[ "$(module_has 'myConfig\.docker\.user\s*=\s*"')" == "${DOCKER_GROUP/#0/}" ]]; } \
                && [[ "$(module_has 'myConfig\.docker\.rootless\s*=\s*true')" == "${rootless_line/#0/}" ]]; }; } \
      && have_docker=1
  elif live systemctl is-active docker; then
    have_docker=1
  fi
elif in_module "${DOCKER_MODULE_NAME//./\\.}"; then
  # Disabled now, but our module still imports it: regenerate to drop it.
  have_docker=0
fi
if (( ENABLE_TAILSCALE == 1 )); then
  have_tailscale=0
  { live systemctl is-active tailscaled \
    || in_sys "$(opt_set services.tailscale.enable)" \
    || in_module "$(opt_enabled services.tailscale.enable)"; } && have_tailscale=1
elif in_module "$(opt_enabled services.tailscale.enable)"; then
  # Disabled now, but our module still enables it: regenerate to drop it.
  have_tailscale=0
fi
have_linger=1
if (( need_linger == 1 )); then
  in_module 'linger\s*=\s*true' || have_linger=0
fi

# Stability: satisfied when configuration.nix owns it, or our module imports the
# copy, turns it on, and the copy matches the repo (so module updates propagate).
if (( ENABLE_DESKTOP_STABILITY == 1 )); then
  have_stability=0
  { (( need_stability == 0 )) \
    || { in_module "${STABILITY_MODULE_NAME//./\\.}" \
         && { (( stability_toggle == 0 )) || in_module "$(opt_enabled myConfig.desktopStability.enable)"; } \
         && [[ -f "$STABILITY_MODULE_DST" ]] && cmp -s "$STABILITY_MODULE_SRC" "$STABILITY_MODULE_DST" \
         && { in_module "$(opt_enabled myConfig.desktopStability.zram.enable)" && zram_on=1 || zram_on=0; (( zram_on == zram_line )); }; }; } && have_stability=1
elif in_module "${STABILITY_MODULE_NAME//./\\.}"; then
  # Disabled now, but our module still imports it: regenerate to drop it.
  have_stability=0
fi

# NixOS-WSL: satisfied when the wsl module is imported and its copy is current.
if (( IS_WSL == 1 )); then
  have_wsl=0
  { in_module "${WSL_MODULE_NAME//./\\.}" && [[ -f "$WSL_MODULE_DST" ]] \
    && cmp -s "$WSL_MODULE_SRC" "$WSL_MODULE_DST" \
    && in_module 'environment\.systemPackages[^[]*\[[^]]*\bgit\b[^]]*\bcurl\b' \
    && { (( need_nixld == 0 )) || in_module "$(opt_enabled programs.nix-ld.enable)"; } \
    && { (( need_flakes == 0 )) || in_module 'experimental-features'; }; } && have_wsl=1
fi

# A module that nothing imports has no effect: configuration.nix was replaced, or
# an older run took a commented-out line for the import.
have_import=1
if [[ -f "$MODULE" ]] && ! in_sys 'app-configs-extra\.nix' \
  && ! { [[ -n "$FLAKE_ARG" ]] && in_text "$FLAKE" 'app-configs-extra\.nix'; }; then
  have_import=0
fi

# configuration.nix now sets an option that our module still defines: rewrite the
# module without it, or the two definitions conflict in every build.
have_owner=1
given_up() { if in_sys "$1" && in_module "$2"; then have_owner=0; fi; }
(( need_fish == 1 )) || given_up "$(opt_set programs.fish.enable)" "$(opt_set programs.fish.enable)"
(( need_gc == 1 )) || given_up 'nix\.gc\.(automatic|dates)|nix\.gc\s*=' 'nix\.gc\s*='
(( need_gc == 1 || gc_on == 1 )) || given_up 'nix\.gc\.automatic|nix\.gc\s*=' 'nix\.gc\.automatic'
given_up "$(opt_set nix.optimise.automatic)" "$(opt_set nix.optimise.automatic)"
given_up "$(opt_set programs.nix-ld.enable)" "$(opt_set programs.nix-ld.enable)"
(( need_docker == 1 )) || given_up "$docker_on_re" "$(opt_set myConfig.docker.enable)"
(( docker_toggle == 1 )) || given_up 'myConfig\.docker[.[:space:]=]' "$(opt_set myConfig.docker.enable)"
given_up "$docker_user_re" 'myConfig\.docker\.user\s*='
(( need_stability == 1 && stability_toggle == 1 )) \
  || given_up "$(opt_set myConfig.desktopStability.enable)" "$(opt_set myConfig.desktopStability.enable)"
given_up "$(opt_set services.tailscale.enable)" "$(opt_set services.tailscale.enable)"
(( need_linger == 1 )) || given_up 'linger\s*=' 'linger\s*='

# A user who is given must be the one that our module sets up.
have_user=1
if [[ -n "$USER_GIVEN" && -f "$MODULE" ]]; then
  user_re="users\\.users\\.\"${USER_NAME//./\\.}\"\\."
  (( need_fish == 0 )) || in_module "${user_re}shell" || have_user=0
  (( need_linger == 0 )) || in_module "${user_re}linger" || have_user=0
  ! in_module 'myConfig\.docker\.user\s*=\s*"' \
    || in_module "myConfig\\.docker\\.user\\s*=\\s*\"${USER_NAME//./\\.}\"" || have_user=0
fi

# Apply-mode environment. A real run needs root. The bats fixture run (APPLY_SEAM)
# refuses root and requires the nixos-rebuild path to resolve inside the
# Bats scratch directory at check time.
require_apply_env() {
  if (( APPLY_SEAM == 1 )); then
    [[ "$(id -u)" -ne 0 ]] || fail "the fixture apply (bats seam) refuses to run as root"
    local nr; nr="$(command -v nixos-rebuild || true)"
    if [[ -z "$nr" || "$nr" == */../* ]] || ! _preflight_under "$nr" "$BATS_TEST_TMPDIR"; then
      fail "fixture apply needs a stub nixos-rebuild on PATH from inside \$BATS_TEST_TMPDIR (found: ${nr:-none})"
    fi
  else
    [[ "$(id -u)" -eq 0 ]] || fail "--apply needs root: sudo bash ops/system-setup.sh --apply"
  fi
}

# Validate with dry-build before rebuilding. Switch exits 2 and 4 require
# manual recovery. Other rebuild failures trigger a file restore attempt.
rebuild_system() {
  log "Validating with nixos-rebuild dry-build…"
  # shellcheck disable=SC2086
  nixos-rebuild dry-build $FLAKE_ARG || fail "nixos-rebuild dry-build failed (nothing was activated; files restored if this run changed any)"
  log "Running nixos-rebuild $REBUILD_VERB…"
  [[ "$REBUILD_VERB" == switch ]] && SWITCH_STARTED=1
  [[ "$REBUILD_VERB" == boot ]] && BOOT_STARTED=1
  local rc=0
  # Ignored, not only caught: Ctrl-C reaches nixos-rebuild too, and it inherits this.
  trap '' HUP INT TERM PIPE
  # shellcheck disable=SC2086
  nixos-rebuild "$REBUILD_VERB" $FLAKE_ARG || rc=$?
  if (( rc == 4 || rc == 2 )) && [[ "$REBUILD_VERB" == switch ]]; then
    # Activated (4: units failed; 2: the activate script failed after the profile
    # moved). Keep the files (BACKUP_DIR cleared so fail() does not restore) and
    # still fail the run with the same code; it is never ignored.
    local kept="$BACKUP_DIR"
    BACKUP_DIR=""; SWITCH_STARTED=0
    printf '[system-setup:error] nixos-rebuild switch activated the new generation, but not cleanly (exit %s: failed units or a failed activate script). The new files in %s stay: they match the running system.\n' "$rc" "$NIXOS_DIR" >&2
    [[ -z "$kept" ]] || printf '[system-setup:error] the originals are kept in %s\n' "$kept" >&2
    printf '[system-setup:error] failed units (systemctl --failed):\n' >&2
    systemctl --failed --no-legend 2>&1 | sed 's/^/[system-setup:error]   /' >&2
    printf '[system-setup:error] to return to the previous generation run: sudo nixos-rebuild switch --rollback\n' >&2
    [[ -z "$kept" ]] || printf '[system-setup:error] after that rollback, restore /etc/nixos from %s (manifest.tsv lists every file, its state and its copy under files/)\n' "$kept" >&2
    exit "$rc"
  fi
  (( rc == 0 )) || fail "nixos-rebuild $REBUILD_VERB failed (exit $rc; check the error above)"
  SWITCH_STARTED=0; BOOT_STARTED=0
}

if (( have_fish == 1 && have_trusted == 1 && have_gc == 1 && have_timezone == 1 && have_docker == 1 && have_tailscale == 1 && have_linger == 1 && have_wsl == 1 && have_stability == 1 && have_choices == 1 && have_import == 1 && have_owner == 1 && have_user == 1 )); then
  log "All recommended system settings already present."
  if [[ "$MODE" == "apply" ]]; then
    require_apply_env
    log "Running nixos-rebuild to ensure system is current…"
    rebuild_system
  fi
  log "Nothing to add. Done."
  exit 0
fi

# Build the snippet. Every setting not owned by configuration.nix is (re)emitted
# so the regenerated $MODULE is always complete and never drops a prior setting.
# The zone that an older $MODULE shows is recorded too: configuration.nix may set the
# same one, and then the new module does not show it any more.
record="$CHOICES"
[[ "$SYSTEM_TIMEZONE" == Europe/London || "$CHOICES" == *SYSTEM_TIMEZONE=* ]] \
  || record="SYSTEM_TIMEZONE=$SYSTEM_TIMEZONE${CHOICES:+ $CHOICES}"
SNIPPET="$(mktemp)" || exit 1
{
  echo ""
  echo "# ─── Added by app-configs ops/system-setup.sh ───"
  echo "# Module form: merges with your existing configuration."
  [[ -z "$record" ]] || {
    echo "# A later run keeps these. To change one, give it again."
    echo "# Your choices: $record"
  }
  echo "{ config, pkgs, lib, ... }:"
  echo "{"
  # ONE imports list: a second `imports =` in the same attrset is a Nix error.
  imports_list=""
  (( need_docker == 1 )) && imports_list="./$DOCKER_MODULE_NAME"
  (( IS_WSL == 1 )) && imports_list="${imports_list:+$imports_list }./$WSL_MODULE_NAME"
  (( need_stability == 1 )) && imports_list="${imports_list:+$imports_list }./$STABILITY_MODULE_NAME"
  (( need_docker == 1 )) && {
    echo "  # Docker daemon via the self-contained module copied next to this file"
    echo "  # (./$DOCKER_MODULE_NAME). Copied rather than imported by absolute path"
    echo "  # because a pure-eval flake forbids importing outside /etc/nixos."
    if (( IS_WSL == 1 )) && [[ "$DOCKER_GROUP" != 1 ]]; then
      echo "  # myConfig.docker.enable turns on the daemon; no docker group membership"
      echo "  # on NixOS-WSL (DOCKER_GROUP=1 adds ${USER_NAME}). ENABLE_DOCKER=0 removes it."
    else
      echo "  # myConfig.docker.enable turns on the daemon and adds ${USER_NAME} to the"
      echo "  # docker group. Disable with ENABLE_DOCKER=0 when re-running this script."
    fi
  }
  (( IS_WSL == 1 )) && {
    echo "  # NixOS-WSL: wsl.defaultUser from the module copied next to this"
    echo "  # file (./$WSL_MODULE_NAME). wsl.* lines in configuration.nix are never edited."
  }
  (( need_stability == 1 )) && {
    echo "  # Desktop stability baseline from the module copied next to this file"
    echo "  # (./$STABILITY_MODULE_NAME): fwupd discovery and smartd, all lib.mkDefault."
    echo "  # Disable with ENABLE_DESKTOP_STABILITY=0 when re-running this script."
  }
  [[ -z "$imports_list" ]] || echo "  imports = [ $imports_list ];"
  (( need_stability == 1 )) && {
    (( stability_toggle == 1 )) && echo "  myConfig.desktopStability.enable = true;"
    [[ "$zram_line" == 1 ]] && echo "  myConfig.desktopStability.zram.enable = true;"
  }
  (( need_docker == 1 )) && {
    (( docker_toggle == 0 )) || echo "  myConfig.docker.enable = true;"
    if (( docker_user == 0 )); then
      :
    elif (( IS_WSL == 1 )) && [[ "$DOCKER_GROUP" != 1 ]]; then
      echo "  myConfig.docker.user = null;"
    else
      echo "  myConfig.docker.user = \"${USER_NAME}\";"
    fi
    (( IS_WSL == 1 )) && [[ "$rootless_line" == 1 ]] && echo "  myConfig.docker.rootless = true;"
  }
  (( need_nixld == 1 )) && {
    echo "  # Lets prebuilt binaries (the claude and codex CLIs) run on NixOS-WSL."
    echo "  programs.nix-ld.enable = true;"
  }
  (( IS_WSL == 1 )) && {
    echo "  # A bare NixOS-WSL has no git or curl, which ops/install.sh, ops/doctor.sh and"
    echo "  # sys-update need before Home Manager exists."
    echo "  environment.systemPackages = with pkgs; [ git curl ];"
  }
  (( need_flakes == 1 )) && {
    echo "  # Flakes for ops/install.sh and sys-update."
    echo "  nix.settings.experimental-features = [ \"nix-command\" \"flakes\" ];"
  }
  (( need_fish == 1 ))    && {
    echo "  programs.fish.enable = true;"
    echo "  users.users.\"${USER_NAME}\".shell = pkgs.fish;"
  }
  (( need_trusted == 1 )) && echo "  nix.settings.trusted-users = [ \"root\" \"${USER_NAME}\" ];"
  (( need_gc == 1 ))      && {
    echo "  # Removes only store files nothing refers to. No age limit: that would"
    echo "  # delete rollback generations (ADR-0063)."
    echo "  nix.gc = { automatic = true; dates = \"weekly\"; };"
  }
  (( gc_on == 1 )) && echo "  nix.gc.automatic = true;"
  # A user-defined nix.optimise.automatic must not get a second definition.
  (( need_optimise == 1 )) && echo "  nix.optimise.automatic = true;"
  (( need_timezone == 1 )) && {
    echo "  # Europe/London is the shipped default. mkForce makes this win over"
    echo "  # the stock installer line in /etc/nixos/configuration.nix (often"
    echo "  # America/New_York) without editing that file by hand. Override by"
    echo "  # re-running with SYSTEM_TIMEZONE=Area/City if this host needs a different zone."
    echo "  time.timeZone = lib.mkForce \"${SYSTEM_TIMEZONE}\";"
  }
  (( need_tailscale == 1 )) && {
    echo "  # Private remote access for loopback-only developer services."
    echo "  services.tailscale.enable = true;"
  }
  (( need_linger == 1 )) && {
    echo "  # Keep user services available after logout and across headless boots."
    echo "  users.users.\"${USER_NAME}\".linger = true;"
  }
  echo "}"
} > "$SNIPPET"

log "Would add the following to a new module imported by your system:"
sed 's/^/    /' "$SNIPPET"

if [[ "$MODE" != "apply" ]]; then
  log "Report only. Re-run with: sudo bash ops/system-setup.sh --apply"
  rm -f "$SNIPPET"
  exit 0
fi

require_apply_env
SYS_TEXT="" MODULE_TEXT=""

# Record managed configuration paths for restore_state before editing them.
# Keep the stamped backup beside the nixos directory (outside the flake, as a
# pure flake copies its directory into the store). manifest.tsv columns, tab
# separated: path, state (file|symlink|absent), mode, owner:group, name of the
# copy under files/, symlink target ("-" when none). cp -a keeps a symlink a
# symlink and keeps mode, owner and times.
snapshot_state() {
  BACKUP_DIR="${NIXOS_DIR%/}.app-configs-backup-${STAMP}"
  local p st mode own name tgt manifest="$BACKUP_DIR/manifest.tsv"
  mkdir -m 700 "$BACKUP_DIR" "$BACKUP_DIR/files" 2>/dev/null \
    || { BACKUP_DIR=""; fail "cannot create the backup directory ${NIXOS_DIR%/}.app-configs-backup-${STAMP}"; }
  : > "$manifest"
  for p in "$SYS" "$FLAKE" "$MODULE" "$DOCKER_MODULE_DST" "$WSL_MODULE_DST" "$STABILITY_MODULE_DST" \
           "$NIXOS_DIR/flake.lock" "${SYS}.tmp" "${FLAKE}.tmp"; do
    name="$(basename "$p")"; mode="-"; own="-"; tgt="-"
    if [[ -L "$p" ]]; then
      st="symlink"; tgt="$(readlink "$p")"
    elif [[ -f "$p" ]]; then
      st="file"
    elif [[ -e "$p" ]]; then
      fail "$p exists but is neither a file nor a symlink; refusing to touch $NIXOS_DIR"
    else
      st="absent"; name="-"
    fi
    if [[ "$st" != absent ]]; then
      mode="$(stat -c '%a' "$p")"; own="$(stat -c '%U:%G' "$p")"
      cp -a -- "$p" "$BACKUP_DIR/files/$name" \
        || { rm -f "$manifest"; fail "cannot back up $p"; }
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$p" "$st" "$mode" "$own" "$name" "$tgt" >> "$manifest"
  done
  log "Recorded the state of every touched file in $BACKUP_DIR"
}

# Write as a SEPARATE module to avoid mangling the user's configuration.nix,
# and import it from configuration.nix if not already imported. ($MODULE is
# defined near the top alongside the detection logic.)
STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
# Two runs in the same second must not share a backup dir or .bak names.
while [[ -e "${NIXOS_DIR%/}.app-configs-backup-${STAMP}" || -e "${SYS}.bak-${STAMP}" ]]; do STAMP="${STAMP}x"; done
snapshot_state
cp -a "$SYS" "${SYS}.bak-${STAMP}" || fail "backup failed"
CREATED_FILES+=("${SYS}.bak-${STAMP}")
log "Backed up $SYS -> ${SYS}.bak-${STAMP}"
# --remove-destination: never write through a symlink to somewhere else.
cp --remove-destination "$SNIPPET" "$MODULE" || fail "could not write $MODULE"
# mktemp made it private; it holds no secret, and a report without root reads it.
chmod 0644 "$MODULE" || fail "could not set the mode of $MODULE"
rm -f "$SNIPPET"; SNIPPET=""
log "Wrote $MODULE"

# Readable without root under every umask, as $MODULE.
copy_module() { cp --remove-destination "$1" "$2" && chmod 0644 "$2"; }

# Docker module: keep the copied ./app-configs-docker.nix in sync with the repo
# so the relative import in $MODULE always resolves under pure evaluation.
if (( ENABLE_DOCKER == 1 )); then
  [[ -f "$DOCKER_MODULE_SRC" ]] || fail "docker module not found at $DOCKER_MODULE_SRC"
  copy_module "$DOCKER_MODULE_SRC" "$DOCKER_MODULE_DST" || fail "could not write $DOCKER_MODULE_DST"
  log "Copied docker module -> $DOCKER_MODULE_DST"
elif ! in_sys "${DOCKER_MODULE_NAME//./\\.}" && [[ -e "$DOCKER_MODULE_DST" || -L "$DOCKER_MODULE_DST" ]]; then
  # Docker disabled this run and $MODULE no longer imports it: drop the stale
  # copy so no orphaned file lingers in /etc/nixos.
  rm -f "$DOCKER_MODULE_DST"
  log "Removed stale $DOCKER_MODULE_DST (ENABLE_DOCKER=0)"
fi

# Stability module, same reason as the Docker copy. Removed when this run no
# longer imports it, so no orphaned file lingers in /etc/nixos.
if (( need_stability == 1 )); then
  [[ -f "$STABILITY_MODULE_SRC" ]] || fail "stability module not found at $STABILITY_MODULE_SRC"
  copy_module "$STABILITY_MODULE_SRC" "$STABILITY_MODULE_DST" || fail "could not write $STABILITY_MODULE_DST"
  log "Copied stability module -> $STABILITY_MODULE_DST"
elif (( ENABLE_DESKTOP_STABILITY == 0 )) && ! in_sys "${STABILITY_MODULE_NAME//./\\.}" \
  && [[ -e "$STABILITY_MODULE_DST" || -L "$STABILITY_MODULE_DST" ]]; then
  rm -f "$STABILITY_MODULE_DST"
  log "Removed stale $STABILITY_MODULE_DST (ENABLE_DESKTOP_STABILITY=0)"
fi

# NixOS-WSL module, same reason as the Docker copy.
if (( IS_WSL == 1 )); then
  [[ -f "$WSL_MODULE_SRC" ]] || fail "wsl module not found at $WSL_MODULE_SRC"
  copy_module "$WSL_MODULE_SRC" "$WSL_MODULE_DST" || fail "could not write $WSL_MODULE_DST"
  log "Copied wsl module -> $WSL_MODULE_DST"
fi

# Wire the module in. Strategy, most robust first:
#   1. flake systems: add to the flake's `modules = [ ... ]` (clean, flake-native)
#   2. else: add to configuration.nix `imports = [ ... ]` — handles BOTH the
#      same-line form (`imports = [`) and the common multi-line form
#      (`imports =\n  [ ...`) by inserting after the first `[` that follows
#      an `imports =` token. Uses awk for multi-line safety (sed is line-based).
wired=0

if [[ -n "$FLAKE_ARG" && -f "$FLAKE" ]]; then
  if in_text "$FLAKE" 'app-configs-extra\.nix'; then
    wired=1; log "flake already imports the module"
  elif grep -qE '^[^#]*modules\s*=\s*\[' "$FLAKE"; then
    cp -a "$FLAKE" "${FLAKE}.bak-${STAMP}"
    CREATED_FILES+=("${FLAKE}.bak-${STAMP}")
    # Insert right after the `[` of an active `modules = [`, which may close on the
    # same line: the one inside `nixos = ...;` (the system that is built, not
    # another host or a home configuration), or else the one in the helper that
    # `nixos` calls. Neither, or `nixos` has a list that opens on a later line, or
    # names ./configuration.nix: that file is wired below. A flake that does not
    # name `nixos` (`nixosConfigurations.${host}`): the first list after a
    # `nixosSystem {`, or else the first list.
    # cp -p first: the new file keeps the mode and owner.
    cp -p "$FLAKE" "${FLAKE}.tmp" && awk -v line="$(awk '
      # The line of the first list inside `name = ...;`, or 0. Sets seen, has (a
      # list, or configuration.nix) and head (the first word of the value).
      function list_of(name,    n, i, c, rest, word, open, depth, lets, own) {
        seen = has = open = own = 0; head = ""
        for (n = 1; n <= NR; n++) {
          rest = text[n]
          if (!open && match(rest, "(^|[^A-Za-z0-9_-])\"?" name "\"?[[:space:]]*=")) {
            seen = open = 1; depth = lets = 0; rest = substr(rest, RSTART + RLENGTH)
          }
          if (!open) continue
          if (head == "" && match(rest, /[A-Za-z0-9_.-]+/)) head = substr(rest, RSTART, RLENGTH)
          word = ""
          for (i = 1; i <= length(rest) + 1 && open; i++) {
            c = substr(rest, i, 1)
            if (c ~ /[A-Za-z0-9_.-]/) { word = word c; continue }
            # The `;` of `let x = 1; in` and `with lib;` does not end the value.
            if (depth <= 0 && word ~ /^(let|with|assert)$/) { lets++; if (word != "let") semi = 1 }
            if (depth <= 0 && word == "in") lets--
            word = ""
            if (c != "" && index("([{", c)) depth++
            else if (c != "" && index(")]}", c)) depth--
            else if (c == ";" && depth <= 0) {
              if (semi) { semi = 0; lets-- }
              else if (lets <= 0) open = 0
            }
          }
          if (substr(rest, 1, i) ~ /modules[[:space:]]*=|[[:space:]]\.\/configuration\.nix/) has = 1
          if (!own && substr(rest, 1, i) ~ /modules[[:space:]]*=[[:space:]]*\[/) own = n
        }
        return own
      }
      # Comment lines are skipped as in active_nix.
      !inblock && /^[[:space:]]*\/\*/ { inblock = 1 }
      { text[NR] = inblock || /^[[:space:]]*#/ ? "" : $0 }
      inblock && index($0, "*/") { inblock = 0 }
      text[NR] ~ /nixosSystem([[:space:]]+rec)?[[:space:]]*(\{|$)/ { builds = 1 }
      text[NR] ~ /modules[[:space:]]*=[[:space:]]*\[/ {
        if (!first) first = NR
        if (builds && !system_list) system_list = NR
        builds = 0
      }
      END {
        at = list_of("nixos")
        if (!seen) at = system_list ? system_list : first + 0
        else if (!at && !has) { sub(/.*\./, "", head); at = head == "" ? 0 : list_of(head) }
        print at
      }
    ' "$FLAKE")" '
      # The space keeps our path and the next entry apart in `[./a.nix]`.
      NR==line { sub(/modules[[:space:]]*=[[:space:]]*\[/, /modules[[:space:]]*=[[:space:]]*\[[^[:space:]]/ ? "& ./app-configs-extra.nix " : "& ./app-configs-extra.nix") }
      { print }
    ' "$FLAKE" > "${FLAKE}.tmp" && mv "${FLAKE}.tmp" "$FLAKE"
    in_text "$FLAKE" 'app-configs-extra\.nix' && { wired=1; log "Added ./app-configs-extra.nix to flake modules in $FLAKE (backup ${FLAKE}.bak-${STAMP})"; }
  fi
fi

if [[ "$wired" -eq 0 ]]; then
  if in_sys 'app-configs-extra\.nix'; then
    wired=1; log "configuration.nix already imports the module"
  else
    # Insert after the first '[' behind `imports =`, on the same or a later line.
    # A `;` before it ends an `imports` without a list: a later '[' is another
    # option's. The `;` of `let ... in` and `with ...;` does not end it.
    # Comment lines are skipped as in active_nix.
    # cp -p first: the new file keeps the mode and owner.
    # The space keeps our path and the next entry apart in `[./a.nix]`.
    cp -p "$SYS" "${SYS}.tmp" && awk '
      !inblock && /^[[:space:]]*\/\*/ { inblock = 1 }
      inblock { if (index($0, "*/")) inblock = 0; print; next }
      done || /^[[:space:]]*#/ { print; next }
      {
        before = ""; rest = $0
        if (!open && match(rest, /imports[[:space:]]*=/)) {
          before = substr(rest, 1, RSTART + RLENGTH - 1); rest = substr(rest, RSTART + RLENGTH)
          open = 1; value = ""
        }
        if (open) {
          at = index(rest, "[")
          code = at ? substr(rest, 1, at - 1) : rest
          sub(/#.*/, "", code); value = value " " code
          if (index(value, ";") && value !~ /^[[:space:]]*(let|with|assert)[[:space:]]/) open = 0
          else if (at) {
            sub(/\[/, rest ~ /^[^[]*\[[^[:space:]]/ ? "[ ./app-configs-extra.nix " : "[ ./app-configs-extra.nix", rest)
            done = 1
          }
        }
        print before rest
      }
    ' "$SYS" > "${SYS}.tmp" && mv "${SYS}.tmp" "$SYS"
    in_sys 'app-configs-extra\.nix' && { wired=1; log "Added ./app-configs-extra.nix to imports in $SYS"; }
  fi
fi

[[ "$wired" -eq 1 ]] || fail "could not wire app-configs-extra.nix into flake.nix or configuration.nix; add it to an imports/modules list manually then re-run"

# The wiring must not have broken the NixOS-WSL configuration.
if (( IS_WSL == 1 )); then
  wsl_guard || fail "$SYS no longer looks like a NixOS-WSL configuration after wiring the module"
fi

rebuild_system

log "Done. Open a NEW terminal to land in fish."
log "Confirm: nixos-rebuild list-generations | head ; systemctl --failed"
