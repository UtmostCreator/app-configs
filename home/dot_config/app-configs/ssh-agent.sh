# shellcheck shell=bash
# ssh-agent auto-loader for bash and zsh (Linux + macOS).
#
# Behavior:
# - macOS uses the launchd agent. Try Keychain integration for missing
#   keys, falling back to plain ssh-add. Prompts depend on Keychain access
#   and saved passphrases. The Linux key lifetime does not apply.
# - Linux: if `keychain` is installed, use it (passphrase asked about once
#   per APP_CONFIGS_SSH_KEY_LIFETIME hours, default 8, reused across every
#   shell). Otherwise fall back to a single
#   long-lived ssh-agent whose socket path is cached in
#   ~/.ssh/agent.env so all shells share it.
#
# Configuration:
#   Override the keys to load by exporting APP_CONFIGS_SSH_KEYS before
#   sourcing, e.g. in ~/.zshrc *before* this file:
#     export APP_CONFIGS_SSH_KEYS="<github-key> <work-key>"
#   Paths are resolved against $HOME/.ssh/.
#
#   Keys are forgotten by the agent after APP_CONFIGS_SSH_KEY_LIFETIME hours
#   (default 8). Export it the same way. Optional "once per boot" mode:
#     export APP_CONFIGS_SSH_KEY_LIFETIME=boot
#   (0 or empty mean the same) disables the timeout. Keys stay loaded until
#   the agent exits (reboot, or the last logout if sessions are not lingering).
#   Other invalid values use the default. Not used on macOS. Keys already in
#   a running agent keep their old lifetime until it restarts.
#
# Source this file from ~/.bashrc or ~/.zshrc:
#   [ -f "$HOME/.config/app-configs/ssh-agent.sh" ] && . "$HOME/.config/app-configs/ssh-agent.sh"

# Only run for interactive shells. Non-interactive (scripts, scp targets,
# rsync helpers) must never prompt for a passphrase.
case $- in
    *i*) ;;
    *) return 0 ;;
esac

# Niri uses GCR. A shell can start before its socket is ready.
if [ -f /etc/app-configs/linux-niri ]; then
    if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -z "${SSH_CONNECTION:-}" ]; then
        export SSH_AUTH_SOCK="$XDG_RUNTIME_DIR/gcr/ssh"
    fi
    return 0
fi

# Resolve keys to load. Default to a single conventional key name; users
# override via APP_CONFIGS_SSH_KEYS.
: "${APP_CONFIGS_SSH_KEYS:=id_ed25519}"

_app_configs_ssh_uname="$(uname -s 2>/dev/null || echo unknown)"

_app_configs_ssh_lifetime_hours() {
    # Echo the key lifetime in whole hours, or nothing for "no limit".
    # Unset -> 8. Empty, 0 or "boot" -> no limit. Other values must be
    # non-negative integers of at most six digits, read as decimal.
    local v
    if [ "${APP_CONFIGS_SSH_KEY_LIFETIME+set}" != set ]; then
        echo 8
        return 0
    fi
    v="$APP_CONFIGS_SSH_KEY_LIFETIME"
    case "$v" in
        ''|boot) return 0 ;;
        *[!0-9]*) echo 8; return 0 ;;
    esac
    [ "${#v}" -le 6 ] || { echo 8; return 0; }
    v=$((10#$v))
    [ "$v" -eq 0 ] || echo "$v"
}

_app_configs_ssh_key_names() {
    # One configured key per line. zsh does not word-split an unquoted
    # expansion (bash does), so split explicitly on blanks in both shells.
    printf '%s\n' "$APP_CONFIGS_SSH_KEYS" | tr -s ' \t' '\n\n' | grep -v '^$' || true
}

_app_configs_ssh_key_paths() {
    # Echo absolute paths of configured keys that exist on disk.
    local k
    while IFS= read -r k; do
        case "$k" in
            /*) [ -f "$k" ] && printf '%s\n' "$k" ;;
            *)  [ -f "$HOME/.ssh/$k" ] && printf '%s\n' "$HOME/.ssh/$k" ;;
        esac
    done < <(_app_configs_ssh_key_names)
}

_app_configs_ssh_macos() {
    # macOS flow: agent is already running under launchd. Add keys to it
    # preferring Keychain integration when available.
    local fp loaded key_file
    loaded="$(ssh-add -l 2>/dev/null || true)"
    while IFS= read -r key_file; do
        [ -z "$key_file" ] && continue
        fp="$(ssh-keygen -lf "$key_file" 2>/dev/null | awk '{print $2}')"
        if [ -n "$fp" ] && printf '%s' "$loaded" | grep -q "$fp"; then
            continue
        fi
        # --apple-use-keychain is the modern flag; -K is the legacy alias.
        if ssh-add --apple-use-keychain "$key_file" >/dev/null 2>&1; then
            :
        else
            ssh-add -K "$key_file" >/dev/null 2>&1 || ssh-add "$key_file"
        fi
    done < <(_app_configs_ssh_key_paths)
}

_app_configs_ssh_linux_keychain() {
    # keychain caches the agent across shells; passphrase asked about once per
    # key lifetime (default 8 h).
    # Pass key basenames (no path) — keychain resolves them under ~/.ssh.
    # Build argv in the positional parameters: one entry per key in bash and
    # zsh, with no reliance on unquoted word splitting (zsh does not split).
    local k hours
    hours="$(_app_configs_ssh_lifetime_hours)"
    set --
    while IFS= read -r k; do
        case "$k" in
            /*) [ -f "$k" ] && set -- "$@" "$k" ;;
            *)  [ -f "$HOME/.ssh/$k" ] && set -- "$@" "$k" ;;
        esac
    done < <(_app_configs_ssh_key_names)
    # No --agents: keychain 3 deprecates it (warning on every shell). Without
    # it, ssh key names mean ssh-only in both keychain 2.8+ (default) and 3.x.
    # --timeout is in minutes (keychain 2.8+ and 3.x) and goes before the keys.
    if [ -n "$hours" ]; then
        set -- --timeout "$((hours * 60))" "$@"
    fi
    # keychain has no syntax flag: it picks the --eval dialect from $SHELL, so
    # a stale SHELL=fish would emit fish syntax that eval cannot run. Name the
    # Bourne dialect (bash, zsh and ksh all accept it) for this call only.
    eval "$(SHELL=/bin/sh keychain --eval --quiet "$@")"
}

_app_configs_ssh_linux_plain() {
    # Fallback: single shared ssh-agent whose env is persisted to a file.
    local env_file="$HOME/.ssh/agent.env"
    # Reuse a running agent if its socket is alive.
    if [ -r "$env_file" ]; then
        # shellcheck disable=SC1090
        . "$env_file" >/dev/null
    fi
    # Capture the status directly: inside `if ! ssh-add -l; then`, $? is the
    # negated 0, so a dead agent was never detected. 2 = agent unreachable;
    # 1 = reachable but no identities, which the key loading below handles.
    local agent_status=0
    ssh-add -l >/dev/null 2>&1 || agent_status=$?
    if [ "$agent_status" -eq 2 ]; then
        # Agent unreachable. Start a fresh one and persist its env.
        (umask 077; ssh-agent -s >"$env_file")
        # A pre-existing file keeps its old mode through `>`.
        chmod 600 "$env_file"
        # shellcheck disable=SC1090
        . "$env_file" >/dev/null
    fi
    # Load any configured keys that aren't loaded yet.
    local loaded fp key_file hours
    hours="$(_app_configs_ssh_lifetime_hours)"
    loaded="$(ssh-add -l 2>/dev/null || true)"
    while IFS= read -r key_file; do
        [ -z "$key_file" ] && continue
        fp="$(ssh-keygen -lf "$key_file" 2>/dev/null | awk '{print $2}')"
        if [ -n "$fp" ] && printf '%s' "$loaded" | grep -q "$fp"; then
            continue
        fi
        # ssh-add -t is in seconds.
        if [ -n "$hours" ]; then
            ssh-add -t "$((hours * 3600))" "$key_file"
        else
            ssh-add "$key_file"
        fi
    done < <(_app_configs_ssh_key_paths)
}

case "$_app_configs_ssh_uname" in
    Darwin)
        _app_configs_ssh_macos
        ;;
    Linux|FreeBSD|OpenBSD|NetBSD)
        if command -v keychain >/dev/null 2>&1; then
            _app_configs_ssh_linux_keychain
        else
            _app_configs_ssh_linux_plain
        fi
        ;;
    *)
        # Unknown OS: best-effort plain agent.
        _app_configs_ssh_linux_plain
        ;;
esac

unset _app_configs_ssh_uname
unset -f _app_configs_ssh_lifetime_hours _app_configs_ssh_key_names _app_configs_ssh_key_paths _app_configs_ssh_macos \
    _app_configs_ssh_linux_keychain _app_configs_ssh_linux_plain 2>/dev/null || true
