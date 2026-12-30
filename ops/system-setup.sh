#!/usr/bin/env bash
# system-setup.sh — automate the NixOS SYSTEM layer that standalone Home
# Manager cannot set: fish as login shell, a
# declarative non-destructive GC timer, the system time zone, the Docker
# daemon and, on linux-desktop, private Tailscale access and the desktop stability
# baseline (fwupd discovery, smartd; zram opt-in; nix/modules/nixos/
# desktop-stability.nix). Then runs `nixos-rebuild switch`.
#
# Apply requires root to edit /etc/nixos and rebuild the system.
#   - The settings are in nix/modules/nixos/system-setup.nix, which is copied to
#     /etc/nixos. They are weaker than a value in your configuration.nix. Exceptions:
#     Nix joins some lists, and your own time zone needs lib.mkForce.
#   - Each app-configs-*.nix in /etc/nixos belongs to this script and says so in its
#     first line, with a checksum of the rest. A file without that line is yours, and so
#     is one of ours that was changed since, or that is too old to tell: --apply stops,
#     until you name that file with --replace=NAME. Its backup is compared with it first.
#   - Docker, Tailscale and the desktop stability part stay off when they are off in
#     app-configs-extra.nix, also when they are on by default.
#   - Nix does not trust your user, unless you ask: TRUST_USER=1 (equal to root).
#     An older version did it always; that entry stays until TRUST_USER=0.
#   - Before the build, Nix says whether your system really loads them. If it does
#     not, every file is put back and nothing is built.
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
#   - <nixos dir>.app-configs-unfinished names the backups of runs that did not end,
#     for example after a power cut. The next run says where your original files are.
#
# NixOS-WSL (HOST_PROFILE=wsl, or detect-host says wsl): the same, plus the
# wsl module (wsl.defaultUser) and programs.nix-ld.enable, Docker and Tailscale OFF by default
# (ENABLE_DOCKER=1 opts in; DOCKER_GROUP=1 adds the docker group user,
# DOCKER_ROOTLESS=1 runs the daemon rootless; Docker is refused next to Docker
# Desktop integration), and `nixos-rebuild boot` instead of `switch` while the
# target user does not exist yet. The system must already be NixOS-WSL
# (wsl.enable = true); no wsl.* line is edited.
#
# Usage:
#   bash ops/system-setup.sh                 # report only (no sudo needed)
#   sudo bash ops/system-setup.sh --apply    # apply + nixos-rebuild switch
#   sudo USER_NAME=youruser bash ops/system-setup.sh --apply
#   sudo ENABLE_DOCKER=0 bash ops/system-setup.sh --apply   # skip docker daemon
#   sudo ENABLE_TAILSCALE=0 bash ops/system-setup.sh --apply # skip Tailscale (default on only on linux-desktop)
#   sudo ENABLE_TAILSCALE=1 bash ops/system-setup.sh --apply # opt in on another host
#   sudo ENABLE_DESKTOP_STABILITY=0 bash ops/system-setup.sh --apply # skip stability baseline
#   sudo TRUST_USER=1 bash ops/system-setup.sh --apply      # Nix trusts your user (equal to root)
#   sudo DESKTOP_STABILITY_ZRAM=1 bash ops/system-setup.sh --apply   # also zram swap (opt-in)
#   sudo bash ops/system-setup.sh --apply --replace=app-configs-docker.nix   # replace this file of yours
#
# Exit non-zero on failure. NixOS only.

set -uo pipefail

MODE="report"
REPLACE=" "   # files of yours that may be replaced
for a in "$@"; do
  case "$a" in
    --apply) MODE="apply" ;;
    --replace=app-configs-*.nix) REPLACE+="${a#*=} " ;;
    -h|--help) sed -n '2,/^# Exit non-zero on failure/p' "$0"; exit 0 ;;
    *) printf '[system-setup] unknown arg: %s\n' "$a" >&2; exit 1 ;;
  esac
done

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=ops/lib/preflight.sh
source "$REPO_ROOT/ops/lib/preflight.sh"
# shellcheck source=ops/lib/to-disk.sh
source "$REPO_ROOT/ops/lib/to-disk.sh"
log()  { printf '[system-setup:%s] %s\n' "$MODE" "$*"; }

# Backup and restore of managed configuration files (see snapshot_state). The
# globals are filled in by snapshot_state; until then restore_state does nothing.
BACKUP_DIR=""
CREATED_FILES=()
WROTE=()   # "checksum path" of each file that this run put in place
SWITCH_STARTED=0
BOOT_STARTED=0
EXIT_CODE=1   # of a failure; set here, so that one from the caller does not count
NEW=""   # directory with the files as this run would write them

# Attempt to restore recorded files and symlinks with cp -a, remove paths
# previously absent and clean up this run's .bak files. A file is replaced only
# when its copy is complete: on a full disk the current one stays.
restore_state() {
  [[ -n "$BACKUP_DIR" && -f "$BACKUP_DIR/manifest.tsv" ]] || return 0
  local bd="$BACKUP_DIR" p st mode own name tgt f failed=() where edited=() ours
  # A build takes minutes. What you changed meanwhile is yours, and the files belong
  # together: then none goes back.
  for f in ${WROTE[@]+"${WROTE[@]}"}; do
    [[ ! -L "${f#* }" && "$(checksum <"${f#* }" 2>/dev/null)" == "${f%% *}" ]] \
      || still_as_saved "${f#* }" || edited+=("${f#* }")
  done
  BACKUP_DIR=""
  if (( ${#edited[@]} )); then
    for f in "${CREATED_FILES[@]+"${CREATED_FILES[@]}"}"; do rm -f -- "$f"; done
    printf '[system-setup:error] NOT put back, because this was changed during the run: %s\n[system-setup:error] the files of this run stay in %s; the originals are in %s\n' \
      "${edited[*]}" "$NIXOS_DIR" "$bd/files" >&2
    return 0
  fi
  while IFS=$'\t' read -r p st mode own name tgt; do
    # Only what this run wrote. Nix writes the lock file.
    ours=0
    for f in ${WROTE[@]+"${WROTE[@]}"}; do [[ "${f#* }" != "$p" ]] || ours=1; done
    (( ours == 1 )) || [[ "$p" == */flake.lock ]] || continue
    if [[ "$p" == */flake.lock && -f "$p" && ! -L "$p" ]] && ! cmp -s -- "$p" "$bd/files/flake.lock"; then
      cp -a -- "$p" "$bd/files/flake.lock.of-this-run" || { failed+=("$p"); continue; }
      printf '[system-setup:error] flake.lock changed during the run; the changed one is %s\n' "$bd/files/flake.lock.of-this-run" >&2
    fi
    case "$st" in
      file | symlink)
        rm -f -- "$p.restore-$$"
        { cp -a -- "$bd/files/$name" "$p.restore-$$" && file_to_disk "$p.restore-$$" && mv -fT -- "$p.restore-$$" "$p"; } \
          || { rm -f -- "$p.restore-$$"; failed+=("$p"); } ;;
      *) rm -f -- "$p" || failed+=("$p") ;;
    esac
  done < "$bd/manifest.tsv"
  for f in "${CREATED_FILES[@]+"${CREATED_FILES[@]}"}"; do rm -f -- "$f"; done
  # The mark stays until the old files are on the disk.
  files_to_disk "$NIXOS_DIR" || failed+=("$NIXOS_DIR (not yet on the disk)")
  if (( ${#failed[@]} == 0 )); then
    if where="$(grep -vxF -- "$bd" "$UNFINISHED")"; then put_file "$UNFINISHED" <<<"$where"; else rm -f -- "$UNFINISHED"; fi
    printf '[system-setup:error] restored every touched file under %s to its recorded state (backup kept in %s)\n' "$NIXOS_DIR" "$bd" >&2
  else
    printf '[system-setup:error] RESTORE FAILED for: %s; the originals are in %s\n' "${failed[*]}" "$bd/files" >&2
  fi
}

# writes NEW FILE: remember, before the move, that this run puts NEW there. A signal can
# come right after the move.
writes() { WROTE+=("$(checksum <"$1") $2"); }

# still_as_saved FILE: it is what the backup holds, or absent as it was then.
still_as_saved() {
  local saved="$BACKUP_DIR/files/${1##*/}"
  if [[ -L "$1" || -L "$saved" ]]; then [[ "$(readlink "$1")" == "$(readlink "$saved")" ]]
  elif [[ -e "$1" || -e "$saved" ]]; then cmp -s -- "$1" "$saved"; fi
}

# file_to_disk FILE: wait until it is written. A link has nothing to wait for.
file_to_disk() { [[ -L "$1" ]] || sync -- "$1"; }

# put_file PATH: writes its input there. After a power cut the file is the old one or
# the new one, never half of it. A link of yours is replaced, not written through.
# Readable without root under every umask: it holds no secret, and a report reads it.
put_file() {
  local new
  new="$(mktemp "$1.XXXXXX")" || return 1
  { cat >"$new" && chmod 0644 "$new" && file_to_disk "$new" && mv -fT -- "$new" "$1"; } || { rm -f -- "$new"; return 1; }
}

fail() {
  # A second signal, or a closed output, must not end the restore halfway.
  trap '' HUP INT TERM PIPE
  printf '[system-setup:error] %s\n' "$*" >&2
  [[ -z "$NEW" ]] || rm -rf -- "$NEW"
  restore_state
  if (( SWITCH_STARTED == 1 )); then
    printf '[system-setup:error] a nixos-rebuild switch had started; to return to the previous generation run: sudo nixos-rebuild switch --rollback\n' >&2
  fi
  if (( BOOT_STARTED == 1 )); then
    printf '[system-setup:error] a nixos-rebuild boot had started; to drop it from the next boot run: sudo nixos-rebuild boot --rollback\n' >&2
  fi
  exit "$EXIT_CODE"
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
# A WSL system that this repository describes (ADR-0092) has this file, also when it only
# waits for the next start. Building from /etc/nixos would bring the old system back.
if [[ "$MODE" == apply ]]; then
  root=""
  (( APPLY_SEAM == 0 )) || root="$NIXOS_DIR"
  for system in "$root"/run/current-system "$root"/nix/var/nix/profiles/system; do
    [[ ! -e "$system/etc/app-configs/wsl-nixos" ]] \
      || fail "this repository describes this system (nixosConfigurations.wsl-nixos), and sys-setup would bring the old one back. Nothing was changed."
  done
fi
MODULE="$NIXOS_DIR/app-configs-extra.nix"
FLAKE="$NIXOS_DIR/flake.nix"
# One line for each run that did not end: the folder with the files as they were before it.
UNFINISHED="${NIXOS_DIR%/}.app-configs-unfinished"
OLDEST_BACKUP=""
[[ ! -s "$UNFINISHED" ]] || OLDEST_BACKUP="$(head -n 1 "$UNFINISHED")"

# name_originals: the files that differ from those before the first run that did not end.
name_originals() {
  local p st mode own name tgt n=0
  if [[ ! -r "$OLDEST_BACKUP/manifest.tsv" ]]; then
    log "Your files as they were before it: $OLDEST_BACKUP/files (only root can read it)"; return
  fi
  while IFS=$'\t' read -r p st mode own name tgt; do
    case "$st" in
      file) cmp -s -- "$p" "$OLDEST_BACKUP/files/$name" && [[ ! -L "$p" ]] && continue ;;
      symlink) [[ "$(readlink "$p")" != "$tgt" ]] || continue ;;
      *) continue ;;
    esac
    n=$((n + 1)); log "  $p as it was before: $OLDEST_BACKUP/files/$name"
  done < "$OLDEST_BACKUP/manifest.tsv"
  (( n )) || log "  no file of that time was changed"
}
if [[ -n "$OLDEST_BACKUP" ]]; then
  log "WARN an earlier run did not end, or not cleanly (a power cut, failed units). Your files as they were before it:"
  name_originals
fi
[[ -f "$SYS" ]] || fail "$SYS not found"
# An unreadable file would look like "nothing is configured" and produce a wrong
# list of missing settings. Older runs wrote $MODULE readable by root only.
for _f in "$SYS" "$MODULE" "$FLAKE" "$NIXOS_DIR"/app-configs-{system,docker,wsl,stability}.nix; do
  [[ ! -e "$_f" || -r "$_f" ]] || fail "cannot read $_f, so the settings were not checked; run: sudo bash $REPO_ROOT/ops/system-setup.sh"
done

# What an earlier run wrote. Only our own file is searched as text, never yours.
OURS="# Written by ops/system-setup.sh of app-configs"
# has_our_name FILE: this script wrote it once. Older versions copied a module as it is, and
# the first lines of $MODULE named the script.
has_our_name() {
  head -n 3 "$1" 2>/dev/null | grep -Eq "^$OURS|Added by app-configs ops/system-setup\.sh|^# nix/modules/nixos/(docker|wsl|desktop-stability)\.nix$"
}
checksum() { sha256sum | cut -d' ' -f1; }
# is_ours FILE [SOURCE]: and nobody changed it since. Older versions wrote no checksum;
# then only a copy that equals its source in the repository is certain.
is_ours() {
  local sum
  # A link is one that you made, whatever it points to.
  [[ -f "$1" && ! -L "$1" ]] && has_our_name "$1" || return 1
  sum="$(sed -n '1s/.* Checksum: \([0-9a-f]*\)$/\1/p' "$1")"
  if [[ -n "$sum" ]]; then [[ "$(tail -n +2 "$1" | checksum)" == "$sum" ]]; return; fi
  [[ -n "${2:-}" ]] && { cmp -s "$1" "$2" || tail -n +2 "$1" | cmp -s - "$2"; }
}
# A file of yours with that name says nothing about our settings.
MODULE_TEXT=""
! has_our_name "$MODULE" || MODULE_TEXT="$(grep -v '^[[:space:]]*#' "$MODULE" | tr -s ' \n' ' ')"
module_has() { if grep -Eq "$1" <<<"$MODULE_TEXT"; then echo 1; fi; }
module_value() { sed -nE "s/.*$1.*/\\1/p" <<<"$MODULE_TEXT"; }
# Files from before 2026-12-25 list each setting, and import only what is turned on.
OLD_MODULE=0
[[ -z "$MODULE_TEXT" || -n "$(module_has 'systemSetup = ')" ]] || OLD_MODULE=1

MODULE_USER="$(module_value ' user = "([^"]+)"; timeZone')"
[[ -n "$MODULE_USER" ]] || MODULE_USER="$(module_value 'users\.users\."([^"]+)"\.(shell|linger)')"
USER_NAME_GIVEN="${USER_NAME:-}"
USER_NAME="${USER_NAME:-${MODULE_USER:-${SUDO_USER:-$USER}}}"
[[ -n "$USER_NAME_GIVEN" || "$USER_NAME" != root ]] \
  || fail "started as root, so your user is not known. Nothing was changed. Run: sudo USER_NAME=youruser bash $REPO_ROOT/ops/system-setup.sh"
# Written into Nix text.
[[ "$USER_NAME" =~ ^[A-Za-z0-9_][A-Za-z0-9_.-]*$ ]] || fail "invalid USER_NAME '$USER_NAME'"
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

# ask_nix: what the system that nixos-rebuild builds says about itself, with the
# files as they are now. Sets LOADED (it has our module), WSL, DOCKER_DESKTOP and
# YOURS (settings where your value is active, separated by commas).
ask_nix() {
  local answer="c: let flag = b: if b then \"1\" else \"0\"; in
    \"loaded=\${flag (c ? myConfig.systemSetup.yours)} wsl=\${flag (c.wsl.enable or false)} desktop=\${flag (c.wsl.docker-desktop.enable or false)} yours=\${builtins.concatStringsSep \",\" (c.myConfig.systemSetup.yours or [ ])}\""
  local out where=()
  if [[ -n "$FLAKE_ARG" ]]; then
    out="$(nix eval --extra-experimental-features 'nix-command flakes' --no-write-lock-file \
      --json "$NIXOS_DIR#nixosConfigurations.nixos" --apply "s: ($answer) s.config")" || return 1
  else
    # As nixos-rebuild finds it; a test names its own file.
    [[ -z "${SYSTEM_SETUP_NIXOS_DIR:-}" ]] || where=(-I "nixos-config=$SYS")
    out="$(nix-instantiate --eval --strict --json "${where[@]+"${where[@]}"}" \
      -E "($answer) (import <nixpkgs/nixos> { }).config")" || return 1
  fi
  [[ "$out" =~ ^\"loaded=([01])\ wsl=([01])\ desktop=([01])\ yours=([^\"]*)\"$ ]] || return 1
  LOADED="${BASH_REMATCH[1]}" WSL="${BASH_REMATCH[2]}" DOCKER_DESKTOP="${BASH_REMATCH[3]}" YOURS="${BASH_REMATCH[4]}"
}
LOADED=0 WSL=0 DOCKER_DESKTOP=0 YOURS=""

# Settings the caller gives are recorded in $MODULE as `# Your choices: NAME=value ...`.
# choose NAME DEFAULT [IN_MODULE]: the value given now, or the recorded one, or
# what an older $MODULE without a record shows, or the default. So a setting that
# is not given stays as it is, and "turned off" differs from "not given".
CHOICES=""
NOT_CHOSEN=""
recorded_choices() { [[ -z "$MODULE_TEXT" ]] || sed -n 's/^# Your choices: //p' "$MODULE" | head -n 1; }
choose() {
  local name="$1" default="$2" value="${!1:-}" pair
  if [[ -z "$value" ]]; then
    for pair in $(recorded_choices); do [[ "$pair" != "$name="* ]] || value="${pair#*=}"; done
  fi
  [[ -n "$value" ]] || NOT_CHOSEN+=" $name "
  # The default needs no record, except where it depends on a host profile that is a guess.
  if [[ -n "$value" ]] && { [[ "$value" != "$default" ]] \
    || [[ "$PROFILE_UNCONFIRMED" == 1 && "$name" =~ ^ENABLE_(TAILSCALE|DESKTOP_STABILITY)$ ]]; }; then
    CHOICES+="${CHOICES:+ }$name=$value"
  fi
  printf -v "$name" '%s' "${value:-${3:-$default}}"
  [[ "$name" == SYSTEM_TIMEZONE || "${!name}" == [01] ]] || fail "invalid $name '${!name}' (0 or 1)"
}

# stays_off NAME PATTERN WHAT: off in the module of an earlier run, and on by default. It
# stays off, and that is recorded. An old module does not say if you chose it.
STAYS_OFF=()
stays_off() {
  [[ -n "$MODULE_TEXT" && "${!1}" == 1 && "$NOT_CHOSEN" == *" $1 "* && -z "$(module_has "$2")" ]] || return 0
  printf -v "$1" 0
  CHOICES+="${CHOICES:+ }$1=0"
  STAYS_OFF+=("$3 stays off, as it is now. To turn it on: sudo $1=1 sys-setup --apply")
}

choose SYSTEM_TIMEZONE Europe/London "$(module_value 'timeZone[^;"]*"([^"]*)"')"
# The zone is written into Nix text, so it must look like Area/City (or UTC):
# letters, digits, _ + - in slash-separated parts, no empty part.
[[ "$SYSTEM_TIMEZONE" =~ ^[A-Za-z0-9_+-]+(/[A-Za-z0-9_+-]+)*$ ]] \
  || fail "invalid SYSTEM_TIMEZONE '$SYSTEM_TIMEZONE' (expected Area/City, for example Europe/London or America/Los_Angeles)"

# Trust was given to one person; another USER_NAME does not inherit it.
[[ -n "${TRUST_USER:-}" || -z "$MODULE_USER" || "$MODULE_USER" == "$USER_NAME" ]] || TRUST_USER=0
choose TRUST_USER 0 "$(if (( OLD_MODULE )); then module_has "trusted-users = \\[[^]]*\"$USER_NAME\""; else module_has 'trusted = true'; fi)"

# The settings of this script, see the top. A NixOS flake in /etc/nixos evaluates in PURE
# mode, which forbids importing an absolute path outside the flake dir (the repo
# lives under $HOME). So each module is COPIED into /etc/nixos and imported by
# RELATIVE path (./). All are copied and imported on every host; options turn the
# parts on and off. Only the NixOS-WSL one needs options that other hosts lack.
MODULES_SRC="$REPO_ROOT/nix/modules/nixos"
# NAME in /etc/nixos:file in the repository
MODULES=(app-configs-system.nix:system-setup.nix app-configs-docker.nix:docker.nix app-configs-stability.nix:desktop-stability.nix)
(( IS_WSL == 0 )) || MODULES+=(app-configs-wsl.nix:wsl.nix)
for f in $REPLACE; do
  known=" ${MODULE##*/} ${MODULES[*]%%:*} "
  [[ "$known" == *" $f "* ]] || fail "--replace=$f: sys-setup writes no such file here; it knows:$known"
done

# Docker daemon (nix/modules/nixos/docker.nix).
# On by default here so `sys-setup --apply` provisions docker.service; disable
# for a host that must not run the daemon with: sudo ENABLE_DOCKER=0 sys-setup --apply
# Off by default on NixOS-WSL (ENABLE_DOCKER=1 opts in).
choose ENABLE_DOCKER "$(( IS_WSL == 1 ? 0 : 1 ))" "$(if (( OLD_MODULE )); then module_has 'app-configs-docker\.nix'; else module_has 'docker = \{ enable = true'; fi)"
stays_off ENABLE_DOCKER "$(if (( OLD_MODULE )); then echo 'app-configs-docker\.nix'; else echo 'docker = \{ enable = true'; fi)" Docker
# NixOS-WSL only: DOCKER_GROUP=1 adds the target user to the docker group
# (default: myConfig.docker.user = null, no group management), DOCKER_ROOTLESS=1
# runs the daemon rootless. Both are ignored on every other host.
choose DOCKER_GROUP 0 "$(module_has 'myConfig\.docker\.user = "|docker = \{ enable = [a-z]+; user = "')"
choose DOCKER_ROOTLESS 0 "$(module_has 'rootless = true')"

# Desktop stability baseline (nix/modules/nixos/desktop-stability.nix): fwupd
# discovery and smartd, all lib.mkDefault so any value in configuration.nix wins;
# zram swap only with DESKTOP_STABILITY_ZRAM=1. Copied and imported like the
# Docker module. On by default only on linux-desktop (never on WSL unless
# ENABLE_DESKTOP_STABILITY=1); ENABLE_DESKTOP_STABILITY=0 removes it.
choose ENABLE_DESKTOP_STABILITY "$([[ "$HOST_PROFILE" == linux-desktop && "$PROFILE_UNCONFIRMED" == 0 ]] && echo 1 || echo 0)"
stays_off ENABLE_DESKTOP_STABILITY "$(if (( OLD_MODULE )); then echo 'app-configs-stability\.nix'; else echo 'desktopStability = \{ enable = true'; fi)" "The desktop stability part"
choose DESKTOP_STABILITY_ZRAM 0 "$(module_has 'zram\.enable = true')"

# Tailscale provides the private transport for loopback-only developer tools.
# The daemon is enabled here; joining a tailnet and configuring `tailscale
# serve` remain explicit, one-time user actions.
# Personal-only (ADR-0029): on by default only on a confirmed linux-desktop,
# never on a work host (linux-cli, WSL). ENABLE_TAILSCALE=1 opts in anywhere;
# =0 drops it from the managed module on the next run.
choose ENABLE_TAILSCALE "$([[ "$HOST_PROFILE" == linux-desktop && "$PROFILE_UNCONFIRMED" == 0 ]] && echo 1 || echo 0)"

stays_off ENABLE_TAILSCALE 'tailscale(\.enable)? = true' Tailscale

# Host profile not recorded (source `default`): leave Tailscale and desktop
# stability as the managed module has them, in report and apply alike. A host
# file under a custom XDG_CONFIG_HOME is not found under sudo and lands here too.
if (( PROFILE_UNCONFIRMED == 1 )); then
  log "host profile not recorded; Tailscale/desktop stability left as they are — record it with: sys-install --host <profile>"
  if [[ -z "$TS_EXPLICIT" && "$CHOICES" != *ENABLE_TAILSCALE=* ]]; then
    ENABLE_TAILSCALE=0
    [[ -z "$(module_has 'tailscale(\.enable)? = true')" ]] || ENABLE_TAILSCALE=1
  fi
  if [[ -z "$STAB_EXPLICIT" && "$CHOICES" != *ENABLE_DESKTOP_STABILITY=* ]]; then
    ENABLE_DESKTOP_STABILITY=0
    [[ -z "$(if (( OLD_MODULE )); then module_has 'app-configs-stability\.nix'; else module_has 'desktopStability = \{ enable = true'; fi)" ]] || ENABLE_DESKTOP_STABILITY=1
  fi
fi
if (( IS_WSL == 1 )); then
  ask_nix || fail "Nix could not evaluate $NIXOS_DIR (see the error above). Nothing was changed."
  (( WSL == 1 )) || fail "HOST_PROFILE=wsl, but this is not a NixOS-WSL system (wsl.enable is not true). Nothing was changed."
  # Docker next to Docker Desktop's WSL integration would run two daemons.
  # The directory is overridable only under bats (SYSTEM_SETUP_DOCKER_DESKTOP_DIR).
  docker_desktop_dir=/mnt/wsl/docker-desktop
  [[ -n "${BATS_TEST_TMPDIR:-}" && -n "${SYSTEM_SETUP_DOCKER_DESKTOP_DIR:-}" ]] \
    && docker_desktop_dir="$SYSTEM_SETUP_DOCKER_DESKTOP_DIR"
  if (( ENABLE_DOCKER == 1 )) && { [[ -e "$docker_desktop_dir" ]] || (( DOCKER_DESKTOP == 1 )); }; then
    fail "Docker Desktop's WSL integration is present (/mnt/wsl/docker-desktop or wsl.docker-desktop.enable); refusing ENABLE_DOCKER=1 so two Docker daemons do not clash. Use ENABLE_DOCKER=0."
  fi
fi

# The files as they should be.
NEW="$(mktemp -d)" || fail "could not make a temporary directory"
for m in "${MODULES[@]}"; do
  sum="$(checksum <"$MODULES_SRC/${m#*:}")" || fail "could not read $MODULES_SRC/${m#*:}"
  { echo "$OURS, from nix/modules/nixos/${m#*:}. The next run replaces it. Checksum: $sum"
    cat "$MODULES_SRC/${m#*:}"; } >"$NEW/${m%%:*}" || fail "could not copy $MODULES_SRC/${m#*:}"
done
yes_no() { if (( $1 )); then echo true; else echo false; fi; }
docker_user="\"$USER_NAME\""
(( IS_WSL == 0 )) || [[ "$DOCKER_GROUP" == 1 ]] || docker_user=null
text="$({
  echo "# Your own settings belong in configuration.nix, or in a file with another name."
  [[ -z "$CHOICES" ]] || {
    echo "# A later run keeps these. To change one, give it again."
    echo "# Your choices: $CHOICES"
  }
  echo "{ lib, ... }:"
  echo "{"
  echo "  imports = [ $(printf './%s ' "${MODULES[@]%%:*}")];"
  echo "  myConfig = lib.mapAttrsRecursive (_: lib.mkOverride 1100) {"
  echo "    systemSetup = {"
  echo "      user = \"$USER_NAME\";"
  echo "      timeZone = \"$SYSTEM_TIMEZONE\";"
  echo "      trusted = $(yes_no "$TRUST_USER");"
  echo "      tailscale = $(yes_no "$ENABLE_TAILSCALE");"
  # Keeps user services (update timers, codebase-memory) running after logout.
  echo "      linger = $(yes_no "$(( IS_WSL == 0 || ENABLE_TAILSCALE == 1 ))");"
  echo "      wsl = $(yes_no "$IS_WSL");"
  echo "    };"
  echo "    docker = {"
  echo "      enable = $(yes_no "$ENABLE_DOCKER");"
  echo "      user = $docker_user;"
  # Only on NixOS-WSL.
  echo "      rootless = $(yes_no "$(( IS_WSL == 1 && DOCKER_ROOTLESS == 1 ))");"
  echo "    };"
  echo "    desktopStability = {"
  echo "      enable = $(yes_no "$ENABLE_DESKTOP_STABILITY");"
  echo "      zram.enable = $(yes_no "$DESKTOP_STABILITY_ZRAM");"
  echo "    };"
  echo "  };"
  echo "}"
})"
{ echo "$OURS. The next run replaces it. Checksum: $(checksum <<<"$text")"
  echo "$text"; } >"$NEW/${MODULE##*/}" || fail "could not write to $NEW"
CHANGED=()
YOUR_FILES=()
for f in "$NEW"/*; do
  f="${f##*/}"
  [[ -L "$NIXOS_DIR/$f" ]] || ! cmp -s "$NEW/$f" "$NIXOS_DIR/$f" || continue
  CHANGED+=("$f")
  source=""
  for m in "${MODULES[@]}"; do [[ "${m%%:*}" != "$f" ]] || source="$MODULES_SRC/${m#*:}"; done
  [[ ! -e "$NIXOS_DIR/$f" && ! -L "$NIXOS_DIR/$f" ]] || is_ours "$NIXOS_DIR/$f" "$source" || YOUR_FILES+=("$f")
done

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
  # Your value stays, but say so: the plan above names ours.
  [[ -z "$YOURS" ]] || log "Your own value stays for: ${YOURS//,/, }"
  log "Validating with nixos-rebuild dry-build…"
  # shellcheck disable=SC2086
  nixos-rebuild dry-build $FLAKE_ARG || fail "nixos-rebuild dry-build failed (nothing was activated; files restored if this run changed any)"
  log "Running nixos-rebuild $REBUILD_VERB…"
  [[ "$REBUILD_VERB" == switch ]] && SWITCH_STARTED=1
  [[ "$REBUILD_VERB" == boot ]] && BOOT_STARTED=1
  local rc=0
  # After a power cut in the switch, the old files and the new system must be whole.
  files_to_disk "$NIXOS_DIR" ${BACKUP_DIR:+"$BACKUP_DIR"} || log "WARN the files are not yet on the disk; do not cut the power now"
  # Ignored, not only caught: Ctrl-C reaches nixos-rebuild too, and it inherits this.
  trap '' HUP INT TERM PIPE
  # For this command only: exported, it would also answer the check below.
  # shellcheck disable=SC2086
  NIX_CONFIG="${NIX_CONFIG:+$NIX_CONFIG$'\n'}fsync-store-paths = true" nixos-rebuild "$REBUILD_VERB" $FLAKE_ARG || rc=$?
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
  # What the new system asks of Nix. Your own value is no fault.
  [[ "$REBUILD_VERB" == switch ]] || return 0
  local f
  for f in fsync-store-paths fsync-metadata; do
    [[ ",$YOURS," == *",nix.settings.$f,"* || "$(nix config show --extra-experimental-features nix-command "$f" 2>/dev/null)" == true ]] \
      || log "WARN Nix does not use $f: a power cut can damage new programs"
  done
}

# finish: this run ended, so nothing is unfinished any more.
finish() {
  [[ -e "$UNFINISHED" ]] || return 0
  if [[ -n "$OLDEST_BACKUP" ]]; then log "Finished what an earlier run began. Your files as they were before it:"; name_originals; fi
  { files_to_disk "$NIXOS_DIR" && rm -f -- "$UNFINISHED"; } || log "WARN $UNFINISHED could not be removed; the next run will name those files again"
}

trust_note() {
  (( TRUST_USER == 0 )) || log "NOTE Nix trusts $USER_NAME, which is equal to root. Nothing here needs it; to stop: sudo TRUST_USER=0 sys-setup --apply"
}

# Files that are up to date do nothing when your system does not load them.
if (( ${#CHANGED[@]} == 0 )); then
  ask_nix || fail "Nix could not evaluate $NIXOS_DIR (see the error above)"
fi
if (( ${#CHANGED[@]} == 0 && LOADED == 1 )); then
  log "All recommended system settings already present."
  # Your value stays, but say so: the module names ours.
  trust_note
  [[ "$MODE" == apply || -z "$YOURS" ]] || log "Your own value stays for: ${YOURS//,/, }"
  if [[ "$MODE" == "apply" ]]; then
    require_apply_env
    log "Running nixos-rebuild to ensure system is current…"
    rebuild_system
    finish
  fi
  rm -rf -- "$NEW"
  log "Nothing to add. Done."
  exit 0
fi

if (( ${#CHANGED[@]} )); then
  log "Would write to $NIXOS_DIR: ${CHANGED[*]}"
  log "${MODULE##*/}, which your system imports:"
  sed 's/^/    /' "$NEW/${MODULE##*/}"
  log "The settings: fish as login shell, weekly clean-up of unused store files, and new programs survive a power cut"
  log "They are weaker than your own values. With --apply, Nix names those that stay yours"
else
  log "The files are up to date, but your system does not import ${MODULE##*/}."
fi

REFUSED=()
for f in "${YOUR_FILES[@]+"${YOUR_FILES[@]}"}"; do
  if has_our_name "$NIXOS_DIR/$f"; then
    log "WARN $NIXOS_DIR/$f was changed after sys-setup wrote it, or is too old to tell. Move your own lines to configuration.nix, then let sys-setup replace it: --apply --replace=$f"
  else log "WARN $NIXOS_DIR/$f was not written by sys-setup. Give your file another name, or let sys-setup replace it: --apply --replace=$f"; fi
  [[ "$REPLACE" == *" $f "* ]] || REFUSED+=("$f")
done
for f in "${STAYS_OFF[@]+"${STAYS_OFF[@]}"}"; do log "$f"; done
trust_note
if [[ "$MODE" != "apply" ]]; then
  log "Report only. Re-run with: sudo bash ops/system-setup.sh --apply"
  rm -rf -- "$NEW"
  exit 0
fi

require_apply_env
(( ${#REFUSED[@]} == 0 )) || fail "you did not allow it to replace: ${REFUSED[*]}. Nothing was changed"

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
  for p in "$SYS" "$MODULE" "${MODULES[@]/#/$NIXOS_DIR/}" "$NIXOS_DIR/flake.lock"; do
    p="${p%%:*}"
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
      # Compared, because the original is replaced next.
      if [[ "$st" == symlink ]]; then [[ "$(readlink "$BACKUP_DIR/files/$name")" == "$tgt" ]]; else cmp -s -- "$p" "$BACKUP_DIR/files/$name"; fi \
        || { rm -f "$manifest"; fail "the backup of $p is not the same as the file; nothing was changed"; }
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$p" "$st" "$mode" "$own" "$name" "$tgt" >> "$manifest"
  done
  # Before the first change: a power cut must not take the original and its copy.
  files_to_disk "$BACKUP_DIR" || fail "the backup in $BACKUP_DIR is not on the disk; nothing was changed"
  { put_file "$UNFINISHED" < <([[ ! -e "$UNFINISHED" ]] || cat "$UNFINISHED"; echo "$BACKUP_DIR") && files_to_disk "$UNFINISHED"; } \
    || fail "could not write $UNFINISHED; nothing was changed"
  log "Recorded the state of every touched file in $BACKUP_DIR"
}

STAMP="$(date -u +%Y%m%dT%H%M%SZ)"
# Two runs in the same second must not share a backup dir or .bak names.
while [[ -e "${NIXOS_DIR%/}.app-configs-backup-${STAMP}" || -e "${SYS}.bak-${STAMP}" ]]; do STAMP="${STAMP}x"; done
snapshot_state
cp -a "$SYS" "${SYS}.bak-${STAMP}" || fail "backup failed"
CREATED_FILES+=("${SYS}.bak-${STAMP}")
log "Backed up $SYS -> ${SYS}.bak-${STAMP}"
for f in "${CHANGED[@]+"${CHANGED[@]}"}"; do
  still_as_saved "$NIXOS_DIR/$f" || fail "$NIXOS_DIR/$f was changed while this ran; run it again"
  writes "$NEW/$f" "$NIXOS_DIR/$f"
  put_file "$NIXOS_DIR/$f" <"$NEW/$f" || fail "could not write $NIXOS_DIR/$f"
  if [[ " ${YOUR_FILES[*]-} " == *" $f "* ]]; then log "Replaced your $NIXOS_DIR/$f; the old one is $BACKUP_DIR/files/$f"
  else log "Wrote $NIXOS_DIR/$f"; fi
done
rm -rf -- "$NEW"; NEW=""

# An earlier run, or you, may have added the import, in configuration.nix or in
# flake.nix. Only Nix knows. If not, add it to the first `imports = [` of
# configuration.nix and ask again: a wrong place is then found here.
ask_nix || fail "Nix could not evaluate $NIXOS_DIR with the new files (see the error above)"
if (( LOADED == 0 )); then
  if [[ -L "$SYS" ]]; then
    linked="$(readlink -f "$SYS")"; entry="$MODULE"
    # A flake may read only its own folder, so the path starts at your file.
    [[ -z "$FLAKE_ARG" ]] || entry="./$(realpath --relative-to="${linked%/*}" "$MODULE")"
    fail "$SYS is a link, so it is not changed. Add this to the imports in $linked yourself, then run this again: (if builtins.pathExists $entry then $entry else { })"
  fi
  # Comment lines are left alone. A `;` before the list ends an `imports` that has none.
  # A new name, so that no file or link of yours is written to. cp -p first: the
  # new file keeps the mode and owner.
  wired="$(mktemp "$SYS.XXXXXX")" || fail "could not write $SYS"
  CREATED_FILES+=("$wired")
  cp -p "$SYS" "$wired" || fail "could not write $SYS"
  awk '
    !inblock && /^[[:space:]]*\/\*/ { inblock = 1 }
    inblock { if (index($0, "*/")) inblock = 0; print; next }
    done || /^[[:space:]]*#/ { print; next }
    {
      before = ""; rest = $0
      if (!open && match(rest, /imports[[:space:]]*=/)) {
        before = substr(rest, 1, RSTART + RLENGTH - 1); rest = substr(rest, RSTART + RLENGTH); open = 1
      }
      at = index(rest, "["); end = index(rest, ";")
      if (open && at && (!end || at < end || rest ~ /^[[:space:]]*with /)) {
        tail = substr(rest, at + 1); sub(/^[[:space:]]+/, "", tail)
        # The space keeps our path and the next entry apart in `[./a.nix]`.
        rest = substr(rest, 1, at) " ./app-configs-extra.nix" (tail == "" ? "" : " " tail); done = 1
      } else if (open && end) open = 0
      print before rest
    }
  ' "$SYS" > "$wired" || fail "could not write $SYS"
  still_as_saved "$SYS" || fail "$SYS was changed while this ran; run it again"
  writes "$wired" "$SYS"
  { file_to_disk "$wired" && mv "$wired" "$SYS"; } || fail "could not write $SYS"
  ask_nix || fail "Nix could not evaluate $NIXOS_DIR with ./${MODULE##*/} in the imports of configuration.nix (see the error above)"
  (( LOADED == 1 )) || fail "your system does not load ./${MODULE##*/}: add it yourself to the imports or modules list that builds this computer, then run this again"
  log "Added ./${MODULE##*/} to imports in $SYS"
fi

rebuild_system
finish

log "Done. Open a NEW terminal to land in fish."
log "Confirm: nixos-rebuild list-generations | head ; systemctl --failed"
