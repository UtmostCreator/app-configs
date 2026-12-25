#!/usr/bin/env bash
ISOLATION_GUARDED_COMMANDS=(brew mas softwareupdate darwin-rebuild nixos-rebuild launchctl)

isolation_guard_make() {
    local dir="$1"
    shift
    local names=("$@") name
    mkdir -p "$dir"
    if ((${#names[@]} == 0)); then
        for name in "${ISOLATION_GUARDED_COMMANDS[@]}"; do
            command -v "$name" >/dev/null 2>&1 && names+=("$name")
        done
    fi
    for name in ${names[@]+"${names[@]}"}; do
        printf '#!/bin/sh\nprintf "[test-guard] blocked real %s %%s: stub it in the test\\n" "$*" >&2\nexit 97\n' "$name" >"$dir/$name"
        chmod +x "$dir/$name"
    done
}

isolation_sandbox_profile() {
    local real_home="$1" scratch="$2" extra_deny_exec="${3:-}" extra_line=""
    [[ -z "$extra_deny_exec" ]] || extra_line="
  (literal \"$extra_deny_exec\")"
    cat <<PROFILE
(version 1)
(allow default)
(deny file-write*
  (subpath "$real_home")
  (subpath "/opt/homebrew")
  (subpath "/usr/local")
  (subpath "/Library")
  (subpath "/Applications")
  (subpath "/private/etc"))
(allow file-write*
  (subpath "$scratch")
  (regex #"^/dev/"))
(deny process-exec
  (subpath "/opt/homebrew/Library/Homebrew")
  (literal "/bin/launchctl")
  (literal "/usr/sbin/softwareupdate")
  (literal "/usr/bin/sudo")$extra_line)
PROFILE
}

# Every test runs in a box: a broken script, or a broken test, then cannot change
# this computer. On macOS it is sandbox-exec (above). On Linux it is bubblewrap:
# everything is read-only except the scratch folder; your home, services, other
# programs and the network are not there. Nix works in the box on a store of its own in the scratch
# folder, which copies what it needs from the real one.
#
# The mark lies in /run, where only root or the box itself can put it.
ISOLATION_BOX_MARK="${ISOLATION_BOX_MARK:-/run/app-configs-test-box}"

isolation_boxed() {
    if [[ "${OSTYPE:-}" == darwin* ]]; then [[ "${APP_CONFIGS_TEST_SANDBOXED:-0}" == 1 ]]
    else [[ -e "$ISOLATION_BOX_MARK" ]]; fi
}

# isolation_box SCRATCH REPO REAL_HOME: sets ISOLATION_BOX, the start of a command line.
isolation_box() {
    local scratch="$1" repo="$2" real_home="$3" dir git_dir
    : >"$scratch/box-mark"
    ISOLATION_BOX=(bwrap --die-with-parent --unshare-pid --unshare-net --unshare-ipc
        --ro-bind / / --dev /dev --proc /proc --tmpfs /run --tmpfs /tmp --tmpfs /var/tmp --tmpfs "$real_home")
    [[ ! -e /run/current-system ]] || ISOLATION_BOX+=(--ro-bind /run/current-system /run/current-system)
    if [[ -d /etc/nix && -d /nix/var/nix ]]; then
        cat >"$scratch/nix.conf" <<CONF
experimental-features = nix-command flakes read-only-local-store
store = local?root=$scratch/nix-store
substituters = local?read-only=true&trusted=true
substitute = true
sandbox = false
build-users-group =
CONF
        ISOLATION_BOX+=(--tmpfs /nix/var/nix/daemon-socket --tmpfs /etc/nix --ro-bind "$scratch/nix.conf" /etc/nix/nix.conf
            # Without a network Nix turns "substitute" off, unless a user setting asks for it.
            --setenv NIX_USER_CONF_FILES /etc/nix/nix.conf)
    fi
    # Programs that live in your home, such as ~/.nix-profile/bin.
    while IFS= read -r -d : dir; do
        [[ "$dir" != "$real_home"/* || ! -d "$dir" ]] || ISOLATION_BOX+=(--ro-bind "$dir" "$dir")
    done <<<"$PATH:"
    # A linked worktree keeps its Git data in the main repository.
    git_dir="$(cd "$repo" && cd "$(git rev-parse --git-common-dir 2>/dev/null || echo .)" && pwd -P)"
    ISOLATION_BOX+=(--ro-bind "$git_dir" "$git_dir" --ro-bind "$repo" "$repo" --bind "$scratch" "$scratch"
        --ro-bind "$scratch/box-mark" "$ISOLATION_BOX_MARK")
    # Last: a write to your home or /run fails, instead of vanishing with the box.
    ISOLATION_BOX+=(--remount-ro "$real_home" --remount-ro /run --chdir "$repo")
}

isolation_fingerprint() {
    local prefix="${ISOLATION_BREW_PREFIX:-/opt/homebrew}" repo="${1:-.}"
    local tool
    for tool in find shasum cut sort; do
        command -v "$tool" >/dev/null 2>&1 || { echo "fingerprint unavailable: $tool is missing"; return 0; }
    done
    if [[ -d "$prefix/Cellar" ]]; then
        printf 'brew-head %s\n' "$(git -C "$prefix" rev-parse HEAD 2>/dev/null || echo none)"
        printf 'cellar %s\n' "$(find "$prefix/Cellar" -mindepth 1 -maxdepth 1 | LC_ALL=C sort | shasum | cut -d' ' -f1)"
        printf 'cellar-versions %s\n' "$(find "$prefix/Cellar" -mindepth 2 -maxdepth 2 | LC_ALL=C sort | shasum | cut -d' ' -f1)"
        printf 'bin %s\n' "$(find "$prefix/bin" -mindepth 1 -maxdepth 1 | LC_ALL=C sort | shasum | cut -d' ' -f1)"
    fi
    if [[ -d "$HOME/Library/LaunchAgents" ]]; then
        printf 'launchagents %s\n' "$(find "$HOME/Library/LaunchAgents" -mindepth 1 -maxdepth 1 | LC_ALL=C sort | shasum | cut -d' ' -f1)"
    fi
    printf 'repo-head %s\n' "$(git -C "$repo" rev-parse HEAD 2>/dev/null || echo none)"
    printf 'repo-status %s\n' "$(git -C "$repo" status --porcelain 2>/dev/null | shasum | cut -d' ' -f1)"
}
