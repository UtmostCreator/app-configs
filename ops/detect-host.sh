#!/usr/bin/env bash
# Detect host profile: macos | linux-desktop | linux-cli | wsl (= WSL2)
#
# Prints the profile on stdout and exits 0. On any failure (unsupported OS,
# unreadable kernel info, WSL1, ambiguous WSL kernel, bad input) prints a
# diagnostic on stderr, prints nothing on stdout and exits non-zero.
#
# Precedence: HOST_PROFILE > macOS/WSL2 detection (always; the host file is
# never read there) > the host file (plain Linux only) > HOST_PROFILE_DEFAULT
# (linux-desktop or linux-cli) > linux-desktop.
#
# The host file remembers linux-desktop versus linux-cli per machine. Its path
# is ${XDG_CONFIG_HOME:-$HOME/.config}/app-configs/host (an XDG_CONFIG_HOME on
# a Windows drive, /mnt/<letter>, is ignored like ops/lib/selection.sh does), or
# APP_CONFIGS_HOST_FILE as given. It holds one line, exactly linux-desktop or
# linux-cli (trailing whitespace and the newline are trimmed); anything else on
# plain Linux is an error (exit 1, nothing on stdout). Only ops/install.sh
# writes it. This script owns the path and reads it; it sources no library
# because tests copy it alone into fixtures.
#
# Usage:
#   bash ops/detect-host.sh
#   bash ops/detect-host.sh --wsl-version     # prints 2, 1 or none
#   bash ops/detect-host.sh --host-file       # prints the resolved host file path
#   bash ops/detect-host.sh --source          # prints env, detected, file or default
#   bash ops/detect-host.sh --hm-attr         # prints the Home Manager output (see below)
#   HOST_PROFILE_DEFAULT=linux-cli bash ops/detect-host.sh
#   HOST_PROFILE=wsl bash ops/detect-host.sh
#
# --hm-attr prints the Home Manager flake output for this host: the profile,
# except `wsl`, whose output is `wsl-nixos`. WSL2 runs NixOS-WSL only
# (ADR-0097): on a WSL host that is not NixOS it fails. NixOS is
# DETECT_HOST_NIXOS_MARKER (default /etc/NIXOS) existing, or ID=nixos in
# DETECT_HOST_OS_RELEASE (default /etc/os-release). HOST_PROFILE still applies.
#
# Test overrides: DETECT_HOST_PROC_VERSION (default /proc/version) and
# DETECT_HOST_OSRELEASE (default /proc/sys/kernel/osrelease),
# DETECT_HOST_WSL_INTEROP (default /proc/sys/fs/binfmt_misc/WSLInterop),
# DETECT_HOST_NIXOS_MARKER and DETECT_HOST_OS_RELEASE (--hm-attr only) and
# DETECT_HOST_WSL_RUN (default /run/WSL), APP_CONFIGS_HOST_FILE (the host file).
# Under Bats the default file must have a scratch path prefix. This check
# does not resolve symlinks. APP_CONFIGS_HOST_FILE bypasses the check.

set -euo pipefail

proc_version="${DETECT_HOST_PROC_VERSION:-/proc/version}"
osrelease="${DETECT_HOST_OSRELEASE:-/proc/sys/kernel/osrelease}"
wsl_interop="${DETECT_HOST_WSL_INTEROP:-/proc/sys/fs/binfmt_misc/WSLInterop}"
wsl_run="${DETECT_HOST_WSL_RUN:-/run/WSL}"

die() {
  echo "detect-host: $*" >&2
  exit 1
}

mode=profile
if [[ $# -eq 1 && ( "$1" == -h || "$1" == --help ) ]]; then
  echo "Usage: bash ops/detect-host.sh [--wsl-version | --host-file | --source | --hm-attr | -h | --help]"
  echo "Prints macos | linux-desktop | linux-cli | wsl. See the header for overrides."
  exit 0
elif [[ $# -eq 1 && "$1" == --wsl-version ]]; then
  mode=wslver
elif [[ $# -eq 1 && "$1" == --host-file ]]; then
  mode=hostfile
elif [[ $# -eq 1 && "$1" == --source ]]; then
  mode=source
elif [[ $# -eq 1 && "$1" == --hm-attr ]]; then
  mode=hmattr
elif [[ $# -gt 0 ]]; then
  echo "detect-host: unknown argument: $*" >&2
  echo "usage: detect-host.sh [--wsl-version | --host-file | --source | --hm-attr]" >&2
  exit 2
fi

# Kernel release strings to classify: the osrelease file and the release
# token of /proc/version ("Linux version <release> ..."). Only these tokens
# are inspected, never the whole /proc/version line (builder names, compiler
# strings), so unrelated "microsoft"/"wsl" text cannot cause a false match.
kernel_releases() {
  local found=0 line
  if [[ -r "$osrelease" ]] && line="$(head -n1 "$osrelease")" && [[ -n "$line" ]]; then
    echo "$line"
    found=1
  fi
  if [[ -r "$proc_version" ]] && line="$(sed -nE '1s/^Linux version ([^ ]+).*/\1/p' "$proc_version")" && [[ -n "$line" ]]; then
    echo "$line"
    found=1
  fi
  ((found)) || die "cannot read kernel release from $osrelease or $proc_version"
}

# Print 2 (WSL2), 1 (WSL1) or none. The repo supports WSL2 only: WSL1 has no
# real Linux kernel or systemd, so Nix and the Home Manager user timers do
# not work there. Rules, in order:
#   - "microsoft-standard" or "wsl2" in a release: WSL2.
#   - such a marker together with a plain "microsoft" release: ambiguous.
#   - a "microsoft" release with kernel major < 5 (WSL1's fake 4.4.0-*-Microsoft
#     kernel): WSL1. A "microsoft" release on 5.x or newer is ambiguous.
#   - no marker (custom kernel), but the kernel is 5.x or newer and a WSL
#     filesystem marker exists (WSLInterop or /run/WSL): WSL2, also without
#     WSL_DISTRO_NAME, which sudo and systemd timers drop.
#   - otherwise WSL_DISTRO_NAME set: ambiguous, because it is inheritable.
#   - nothing WSL-like: none.
# Ambiguity always fails with guidance to set HOST_PROFILE.
detect_wsl_version() {
  local rel releases v2=0 v1=0 v1major=0 major
  releases="$(kernel_releases)" || exit 1
  while IFS= read -r rel; do
    shopt -s nocasematch
    if [[ "$rel" == *microsoft-standard* || "$rel" == *wsl2* ]]; then
      v2=1
    elif [[ "$rel" == *microsoft* ]]; then
      v1=1
      v1major="${rel%%.*}"
    fi
    shopt -u nocasematch
  done <<<"$releases"
  rel="$(head -n1 <<<"$releases")"
  major="${rel%%.*}"
  if ((v1 && v2)); then
    die "ambiguous WSL kernel: markers disagree (${releases//$'\n'/ }); set HOST_PROFILE explicitly (e.g. HOST_PROFILE=wsl)"
  elif ((v2)); then
    echo 2
  elif ((v1)); then
    if [[ "$v1major" =~ ^[0-9]+$ ]] && ((v1major < 5)); then
      echo 1
    else
      die "ambiguous kernel release '$rel': Microsoft marker without microsoft-standard on a 5.x+ kernel; set HOST_PROFILE explicitly (e.g. HOST_PROFILE=wsl)"
    fi
  elif [[ "$major" =~ ^[0-9]+$ ]] && ((major >= 5)) &&
    [[ -e "$wsl_interop" || -e "$wsl_run" ]]; then
    echo 2
  elif [[ -n "${WSL_DISTRO_NAME:-}" ]]; then
    die "ambiguous: WSL_DISTRO_NAME=$WSL_DISTRO_NAME but release '$rel' has no WSL marker and no WSL filesystem marker confirms WSL2; set HOST_PROFILE explicitly (e.g. HOST_PROFILE=wsl)"
  else
    echo none
  fi
}

# No uname here: wsl-check.sh runs this with a minimal PATH. $OSTYPE is a
# bash builtin variable.
wsl_version() {
  case "$OSTYPE" in
    darwin*) echo none ;;
    linux*) detect_wsl_version ;;
    *) die "unsupported OS: $OSTYPE" ;;
  esac
}

if [[ "$mode" == wslver ]]; then
  wsl_version
  exit 0
fi

# The host file path. A Windows-drive XDG_CONFIG_HOME (WSL2) is ignored, the
# same rule as ops/lib/selection.sh; a parity test keeps the two directories
# equal (tests/bash/detect-host.bats).
host_file_path() {
  local base
  if [[ -n "${APP_CONFIGS_HOST_FILE:-}" ]]; then
    printf '%s\n' "$APP_CONFIGS_HOST_FILE"
    return 0
  fi
  case "${XDG_CONFIG_HOME:-}" in
    /mnt/[a-zA-Z] | /mnt/[a-zA-Z]/*) base="${HOME:-}/.config" ;;
    *) base="${XDG_CONFIG_HOME:-${HOME:-}/.config}" ;;
  esac
  printf '%s\n' "$base/app-configs/host"
}

if [[ "$mode" == hostfile ]]; then
  host_file_path
  exit 0
fi

# Check the default path lexically and reject parent traversal.
host_file_readable_here() {
  local f="$1"
  [[ -n "${APP_CONFIGS_HOST_FILE:-}" || -z "${BATS_TEST_TMPDIR:-}" ]] && return 0
  [[ "$f" != */../* && "$f" != */.. ]] && [[ "$f" == "$BATS_TEST_TMPDIR" || "$f" == "$BATS_TEST_TMPDIR"/* ]]
}

# Sets HOST_FILE_VALUE from the host file when it exists and counts here;
# leaves it empty when there is no file. An invalid file is fatal.
HOST_FILE_VALUE=""
read_host_file() {
  local f content
  f="$(host_file_path)"
  host_file_readable_here "$f" || return 0
  [[ -e "$f" || -L "$f" ]] || return 0
  if [[ -f "$f" && -r "$f" ]] && content="$(cat "$f" 2>/dev/null)"; then
    # Strict: exactly one line. Only trailing whitespace (blanks, tabs, CRs,
    # and the blank lines $(cat) already dropped) is trimmed; a leading blank
    # line, tab or space, or a second line, is invalid.
    content="${content%"${content##*[![:space:]]}"}"
    case "$content" in
      linux-desktop | linux-cli)
        HOST_FILE_VALUE="$content"
        return 0
        ;;
    esac
  fi
  die "invalid host file $f: it must hold exactly one line, linux-desktop or linux-cli (fix or delete it, run sys-install --host <p>, or set HOST_PROFILE)"
}

PROFILE=""
SOURCE=""
if [[ -n "${HOST_PROFILE:-}" ]]; then
  case "$HOST_PROFILE" in
    macos|linux-desktop|linux-cli|wsl)
      PROFILE="$HOST_PROFILE"
      SOURCE="env"
      ;;
    *) die "unsupported HOST_PROFILE: $HOST_PROFILE (use macos, linux-desktop, linux-cli or wsl)" ;;
  esac
else
  case "$(uname -s)" in
    Darwin)
      PROFILE=macos
      SOURCE="detected"
      ;;
    Linux)
      wsl="$(detect_wsl_version)" || exit 1
      case "$wsl" in
        2)
          PROFILE=wsl
          SOURCE="detected"
          ;;
        1) die "WSL1 is not supported (no systemd, no real Linux kernel for Nix); convert with: wsl --set-version <distro> 2" ;;
        *)
          read_host_file
          if [[ -n "$HOST_FILE_VALUE" ]]; then
            PROFILE="$HOST_FILE_VALUE"
            SOURCE="file"
          else
            default="${HOST_PROFILE_DEFAULT:-linux-desktop}"
            case "$default" in
              linux-desktop|linux-cli) PROFILE="$default" ;;
              *) die "unsupported HOST_PROFILE_DEFAULT: $default (use linux-desktop or linux-cli)" ;;
            esac
            SOURCE="default"
          fi
          ;;
      esac
      ;;
    *)
      die "unsupported OS: $(uname -s)"
      ;;
  esac
fi

is_nixos() {
  [[ -f "${DETECT_HOST_NIXOS_MARKER:-/etc/NIXOS}" ]] ||
    grep -qi '^ID=nixos' "${DETECT_HOST_OS_RELEASE:-/etc/os-release}" 2>/dev/null
}

if [[ "$mode" == source ]]; then
  echo "$SOURCE"
elif [[ "$mode" == hmattr ]]; then
  if [[ "$PROFILE" == wsl ]]; then
    # A host that is not WSL may still preview the profile.
    if ! is_nixos; then
      version="$(wsl_version)" || exit 1
      [[ "$version" == none ]] || die "WSL2 runs NixOS-WSL only; this distro is not NixOS. Set up NixOS-WSL (docs/platforms/wsl/setup.md)."
    fi
    echo wsl-nixos
  else
    echo "$PROFILE"
  fi
else
  echo "$PROFILE"
fi
