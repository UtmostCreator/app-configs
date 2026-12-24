#!/usr/bin/env bash
# wsl-check.sh: WSL2-specific readiness checks, called by ops/readiness.sh on
# the wsl host profile. Read-only. Prints one "OK <msg>" or "TODO <msg>" line
# per check and always exits 0; readiness.sh does the counting.
#
# Test overrides: WSL_CHECK_PROC1_COMM, WSL_CHECK_REPO_ROOT,
# WSL_CHECK_WINDOWS_PREFIX.
set -uo pipefail

proc1_comm="${WSL_CHECK_PROC1_COMM:-/proc/1/comm}"
repo_root="${WSL_CHECK_REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)}"
win_prefix="${WSL_CHECK_WINDOWS_PREFIX:-/mnt/}"

case "$(bash "${BASH_SOURCE[0]%/*}/detect-host.sh" --wsl-version)" in
  2) echo "OK WSL2 kernel" ;;
  1) echo "TODO WSL1 detected (unsupported: no systemd or real kernel). From PowerShell: wsl --set-version <distro> 2" ;;
  *) echo "TODO not a WSL kernel; this check is for WSL2 hosts" ;;
esac

# systemd runs the Home Manager user timers (AI CLI and MCP updates). They need
# the user manager too, which can be down while systemd is PID 1 (T-0045).
if [[ "$(head -n1 "$proc1_comm" 2>/dev/null)" == systemd ]]; then
  user_state="not checked"
  if command -v systemctl >/dev/null 2>&1; then user_state="$(systemctl --user is-system-running 2>/dev/null)"; fi
  case "$user_state" in
    running) echo "OK systemd is PID 1 (user services and timers run)" ;;
    degraded) echo "OK systemd is PID 1, but a user service failed; see: systemctl --user --failed" ;;
    starting|initializing|maintenance|stopping|"not checked") echo "OK systemd is PID 1 (user services: $user_state)" ;;
    *) echo "TODO systemd user manager not running (state: ${user_state:-unknown}); timers and services cannot run. See: systemctl status user@$UID" ;;
  esac
else
  echo "TODO systemd is off: add '[boot] systemd=true' to /etc/wsl.conf, then run 'wsl --shutdown' from Windows (it stops every distro: save your work first)"
fi

# Git, Nix and package managers are many times slower across the 9P bridge.
if [[ "$repo_root" == "$win_prefix"* ]]; then
  echo "TODO repo is on a Windows drive ($repo_root); clone it under ~ for fast git and nix"
else
  echo "OK repo is on the Linux filesystem"
fi

# Windows Node installs put extensionless npm/npx shell scripts on the
# appended Windows PATH. If no Linux copy comes first, they run Windows Node.
for t in node npm npx pnpm yarn corepack; do
  p="$(command -v "$t" 2>/dev/null || true)"
  if [[ -n "$p" && "$p" == "$win_prefix"* ]]; then
    echo "TODO $t resolves to the Windows copy ($p); run sys-update so the Nix one comes first, or uninstall Windows Node"
  fi
done

# Docker: the CLI is from Nix; the one daemon is Docker Engine in NixOS, off by
# default (ADR-0003). Time-bound: a stale socket can hang `docker info`.
if command -v docker >/dev/null 2>&1; then
  docker_rc=0
  docker_error="$(LC_ALL=C timeout 5 docker info 2>&1 >/dev/null)" || docker_rc=$?
  if [[ "$docker_rc" == 0 ]]; then
    echo "OK Docker daemon reachable"
  elif [[ "$docker_rc" == 124 ]]; then
    echo "TODO Docker daemon did not answer within 5 seconds; see: systemctl status docker"
  elif [[ "$docker_error" == *"permission denied"* ]]; then
    echo "TODO Docker daemon refuses your user; on NixOS run: sudo ENABLE_DOCKER=1 DOCKER_GROUP=1 sys-setup --apply (this group has the same power as root)"
  else
    echo "TODO no Docker daemon; it is optional. To add it on NixOS: sudo ENABLE_DOCKER=1 sys-setup --apply"
  fi
fi

# clipcopy (tmux copy mode) uses clip.exe, which needs Windows interop.
if command -v clip.exe >/dev/null 2>&1; then
  echo "OK clip.exe reachable (clipboard copy works)"
else
  echo "TODO clip.exe not on PATH: enable [interop] in /etc/wsl.conf (appendWindowsPath=true) for clipboard copy"
fi
exit 0
