#!/usr/bin/env bash
# shellcheck shell=bash
# The one way this repo switches Home Manager. Sourced by update-all.sh,
# install.sh and mise.toml, so they cannot drift apart again (only update-all.sh used to check for profile conflicts,
# and callers treated a file in the way differently).
#
#   hm_check_conflicts FLAKE_DIR PROFILE   0 clean, 1 conflicts, 2 cannot check
#   hm_collect_yours GENERATION            sets HM_YOURS: files of yours in its way (yours.sh)
#   hm_with_files GENERATION COMMAND...    moves the ones you named to <file>.hm-bak, runs
#                                          the command, and puts them back when it fails
#   hm_switch_raw FLAKE_DIR PROFILE GENERATION   the switch itself, by hm_with_files
#   hm_ready FLAKE_DIR PROFILE             can hm_switch start? changes nothing
#   hm_switch FLAKE_DIR PROFILE            the same check, then switch
#   hm_attr PROFILE                        the flake output for a host profile
#   hm_switch_describe FLAKE_DIR PROFILE   the command line, for dry-run output
#
# PROFILE is the host profile; hm_switch and hm_switch_describe map it to the
# flake output with hm_attr (wsl on NixOS is wsl-nixos). hm_check_conflicts and
# hm_switch_raw take the attribute as given.
#
# FLAKE_DIR is the directory holding flake.nix (a "path:" prefix is fine).
#
# After a failed check, HM_CHECK_MSG holds the reason (a header line, then one
# line per colliding package with its file count) and HM_CHECK_FIX the command
# that resolves it. HM_CONFLICTS holds "<element>\t<file>" lines.
#
# The one exemption: a profile element named exactly "home-manager". Home Manager
# ships bin/home-manager itself (programs.home-manager.enable in
# nix/lib/mkhome.nix, for every profile), and the install docs and older ops/install.sh runs put it
# into the nix profile as a bootstrap tool, so it always collides on the first
# switch. hm_switch removes that element (after resolving the binary it still
# needs) and any other collision still stops, fail closed. install.sh no longer
# installs it; with no home-manager on PATH the switch runs the repository's
# locked Home Manager package.

# shellcheck source=ops/lib/yours.sh
source "${BASH_SOURCE[0]%/*}/yours.sh"
# With one of these Home Manager moves or overwrites files without asking.
unset HOME_MANAGER_BACKUP_EXT HOME_MANAGER_BACKUP_COMMAND HOME_MANAGER_BACKUP_OVERWRITE
# shellcheck source=ops/lib/profile-conflicts.sh
source "${BASH_SOURCE[0]%/*}/profile-conflicts.sh"
# shellcheck source=ops/lib/selection.sh
source "${BASH_SOURCE[0]%/*}/selection.sh"
# shellcheck source=ops/lib/wait-feedback.sh
source "${BASH_SOURCE[0]%/*}/wait-feedback.sh"

HM_CHECK_MSG=""
HM_CHECK_FIX=""
HM_CONFLICTS=()
HM_BACKUP_EXT="hm-bak"
HM_BIN=""   # set by hm_switch only, never taken from the caller's environment

# The flake output for a host profile: the ONE fail-closed resolver every build,
# check and switch site uses (update-all, install, hm_switch, the selection
# facts, audit; the fish `hms` function asks detect-host.sh --hm-attr directly).
# ops/detect-host.sh owns the mapping (--hm-attr; HOST_PROFILE=<profile> pins the
# profile, and wsl on NixOS is wsl-nixos). Prints the attribute and returns 0.
# If detect-host cannot answer, for ANY profile, it prints a message on stderr and
# returns 1: there is no fallback to the plain profile name. Callers that change
# something stop; read-only callers report "unknown".
hm_attr() {
  local profile="$1" attr
  if attr="$(HOST_PROFILE="$profile" bash "${BASH_SOURCE[0]%/*}/../detect-host.sh" --hm-attr 2>/dev/null)" && [[ -n "$attr" ]]; then
    printf '%s\n' "$attr"
    return 0
  fi
  printf >&2 '%s\n' "cannot choose the Home Manager output for host profile '$profile': ops/detect-host.sh --hm-attr failed or gave no answer"
  return 1
}

# The flake reference for FLAKE_DIR. Nix does not accept a raw space, ?, # or %
# after "path:"; a plain directory is passed as it is.
_hm_flake_ref() {
  case "$1" in
    path:*) printf 'path:%s' "$(selection_url_path "${1#path:}")" ;;
    *) printf '%s' "$1" ;;
  esac
}

hm_switch_describe() {
  selection_args || return 1
  local attr ref
  ref="$(_hm_flake_ref "$1")"
  # Display only: with no answer it names no attribute (#<unknown>) and fails;
  # hm_switch itself stops before any build or switch.
  attr="$(hm_attr "$2")" || {
    printf 'home-manager switch --flake %s#<unknown>%s\n' "$ref" "$(selection_args_text)"
    return 1
  }
  printf 'home-manager switch --flake %s#%s%s\n' "$ref" "$attr" "$(selection_args_text)"
}

# A missing manifest (or no way to run jq) is an error here, not "no conflicts": the plain
# profile_hm_conflicts treats missing input as empty, which would let a broken
# check pass as a clean one. The one legitimate empty case is a host without
# any nix profile, which cannot hold hand-installed packages.
hm_check_conflicts() {
  local flake_dir="$1" profile="$2"
  local manifest="${HM_PROFILE_MANIFEST:-$HOME/.nix-profile/manifest.json}"
  HM_CHECK_MSG=""; HM_CHECK_FIX=""; HM_CONFLICTS=(); HM_GENERATION=""

  if [[ ! -e "$manifest" && ! -e "$(dirname "$manifest")" ]]; then
    return 0
  fi
  # Keep jq out of the profile so the first Home Manager switch can own it.
  if ! command -v jq >/dev/null 2>&1; then
    if ! command -v nix >/dev/null 2>&1; then
      HM_CHECK_MSG="cannot check nix-profile conflicts: neither jq nor nix is on PATH"
      HM_CHECK_FIX="put nix on PATH (source /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.sh)"
      return 2
    fi
    local jq_out jq_flake
    jq_flake="path:$(selection_url_path "${flake_dir#path:}")"
    # ^bin: a plain nixpkgs#jq prints two paths, the program and its manual page.
    if ! jq_out="$(nix build --no-link --print-out-paths --no-update-lock-file --no-write-lock-file \
      --inputs-from "$jq_flake" 'nixpkgs#jq^bin')" || [[ ! -x "$jq_out/bin/jq" ]]; then
      HM_CHECK_MSG="cannot check nix-profile conflicts: could not build jq from the flake lock"
      return 2
    fi
    local PATH="$jq_out/bin:$PATH"
  fi
  # manifest.nix: a profile made by nix-env, as Home Manager itself does when
  # there is no manifest.json. profile_hm_conflicts reads it too.
  if [[ ! -f "$manifest" && ! -f "$(dirname "$manifest")/manifest.nix" ]]; then
    HM_CHECK_MSG="cannot check nix-profile conflicts: $manifest is missing"
    HM_CHECK_FIX="nix profile list"
    return 2
  fi

  # An invalid local selection fails this build, before anything is activated.
  local out ref
  ref="$(_hm_flake_ref "$flake_dir")"
  if ! selection_args; then
    HM_CHECK_MSG="the saved choice of groups cannot be read"
    HM_CHECK_FIX="repair or remove $SELECTION_DIR/selection.toml, then re-run"
    return 2
  fi
  out="$(nix build --no-link --print-out-paths "$ref#homeConfigurations.$profile.activationPackage" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"} 2>/dev/null | tail -n1)"
  if [[ -z "$out" || ! -d "$out/home-path" ]]; then
    HM_CHECK_MSG="cannot check nix-profile conflicts: could not build the $profile activation package"
    HM_CHECK_FIX="nix build --no-link $ref#homeConfigurations.$profile.activationPackage$(selection_args_text)"
    return 2
  fi

  # shellcheck disable=SC2034 # read by hm_ready and hm_switch
  HM_GENERATION="$out"

  if ! hm_collect_conflicts "$manifest" "$out/home-path"; then
    HM_CHECK_MSG="cannot check nix-profile conflicts: invalid or unreadable $manifest"
    HM_CHECK_FIX="nix profile list"
    return 2
  fi
  if ((${#HM_CONFLICTS[@]})); then
    local pkgs="${HM_CONFLICT_PKGS[*]}"
    # One line per package: "  <package>: <n> file(s), first <file>".
    HM_CHECK_MSG="hand-installed nix-profile package(s) collide with Home Manager:"$'\n'"$(printf '%s\n' "${HM_CONFLICTS[@]}" \
      | awk -F'\t' '{ n[$1]++; if (!($1 in first)) { first[$1] = $2; order[++k] = $1 } } END { for (i = 1; i <= k; i++) printf "  %s: %d file(s), first %s\n", order[i], n[order[i]], first[order[i]] }')"
    HM_CHECK_FIX="nix profile remove $pkgs   (Home Manager now provides it), then re-run"
    return 1
  fi
  return 0
}

# hm_build_generation FLAKE_DIR ATTR: sets HM_GENERATION, the built version, without the check above.
hm_build_generation() {
  selection_args || return 1
  HM_GENERATION="$(nix build --no-link --print-out-paths "$(_hm_flake_ref "$1")#homeConfigurations.$2.activationPackage" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"} 2>/dev/null | tail -n1)"
  [[ -n "$HM_GENERATION" ]]
}

# hm_collect_yours GENERATION: sets HM_YOURS, what stands where a file of this version
# must come and is not from Home Manager, and HM_IN_WAY, the same with the files that
# chezmoi wrote and nobody edited (they moved to Home Manager in the repository).
# Returns 1 when the version has no list of its files: then nothing is known.
hm_collect_yours() {
  local dir="$1/home-files" file target here link sum
  HM_YOURS=(); HM_IN_WAY=()
  [[ -d "$dir" ]] || return 1
  # With the slash: home-files is a link to a folder. A list that stops halfway is no list.
  find "$dir/" >/dev/null 2>&1 || return 1
  while IFS= read -r -d '' file; do
    target="${file#"$dir"}"
    while [[ "$target" == /* ]]; do target="${target#/}"; done
    here="$HOME/$target"
    [[ -e "$here" || -L "$here" ]] || continue
    link="$(readlink "$here" 2>/dev/null)" || link=""
    [[ "$link" != */*-home-manager-files/* ]] || continue
    [[ -L "$here" ]] || ! cmp -s -- "$file" "$here" || continue
    # The activation merges what is in these two before it links them (default-apps.nix).
    case "$target" in .config/mimeapps.list | .local/share/applications/mimeapps.list) [[ -L "$here" ]] || continue ;; esac
    HM_IN_WAY+=("$target")
    if [[ -f "$here" && ! -L "$here" ]] && dotfile_ours "$target" && command -v chezmoi >/dev/null 2>&1; then
      sum="$(chezmoi state get --bucket=entryState --key="$here" </dev/null 2>/dev/null | sed -n 's/.*"contentsSHA256": *"\([0-9a-f]*\)".*/\1/p')"
      if [[ -n "$sum" ]] && { sha256sum "$here" 2>/dev/null || shasum -a 256 "$here"; } | grep -q "^$sum "; then continue; fi
    fi
    HM_YOURS+=("$target")
  done < <(find "$dir/" \( -type f -o -type l \) -print0)
}

# hm_stop_at_yours GENERATION [COMMAND]: fails when a file of yours is in the way that you did
# not name, and lists them, with the command that allows them.
hm_stop_at_yours() {
  hm_collect_yours "$1" || { printf >&2 'cannot read which files %s holds; nothing was switched\n' "$1"; return 1; }
  yours_blocked ${HM_YOURS[@]+"${HM_YOURS[@]}"}
  ((${#YOURS_BLOCKED[@]})) || return 0
  printf >&2 'these files of yours are in the way of Home Manager; nothing was switched:\n'
  # shellcheck disable=SC2088 # for a person to read
  if [[ -n "${2:-}" ]]; then yours_say "$2" "${YOURS_BLOCKED[@]}" >&2; else printf >&2 '  ~/%s\n' "${YOURS_BLOCKED[@]}"; fi
  return 1
}

# hm_with_files GENERATION COMMAND...: Home Manager stops at a file in its way, so a file
# that appears after this check stays too.
hm_with_files() {
  local generation="$1" one to rc=0 i; shift
  local from=() moved=()
  hm_stop_at_yours "$generation" || return 1
  for one in ${HM_IN_WAY[@]+"${HM_IN_WAY[@]}"}; do
    to="$HOME/$one.$HM_BACKUP_EXT"; i=1
    while [[ -e "$to" || -L "$to" ]]; do i=$((i + 1)); to="$HOME/$one.$HM_BACKUP_EXT.$i"; done
    if ! mv -- "$HOME/$one" "$to"; then rc=1; break; fi
    from+=("$HOME/$one"); moved+=("$to")
    printf >&2 'moved your %s to %s\n' "$HOME/$one" "$to"
  done
  ((rc)) || "$@" || rc=$?
  if ((rc)); then
    # Back in place, unless the new version is already there.
    for ((i = 0; i < ${#moved[@]}; i++)); do
      [[ -e "${from[i]}" || -L "${from[i]}" ]] || mv -- "${moved[i]}" "${from[i]}" || printf >&2 'could not put back %s; it is %s\n' "${from[i]}" "${moved[i]}"
    done
  fi
  return "$rc"
}

hm_switch_raw() {
  local flake_dir="$1" profile="$2" hm package_ref ref
  ref="$(_hm_flake_ref "$flake_dir")"
  selection_args || return 1
  # HM_BIN: a binary hm_switch resolved before removing the profile element that
  # provided it. A fresh machine runs the locked Home Manager package.
  if [[ -n "$HM_BIN" ]]; then
    hm=("$HM_BIN")
  elif command -v home-manager >/dev/null 2>&1; then
    hm=(home-manager)
  else
    package_ref="path:$(selection_url_path "${flake_dir#path:}")#home-manager"
    hm=(nix run --no-update-lock-file --no-write-lock-file "$package_ref" --)
  fi
  hm_with_files "$3" "${hm[@]}" switch --flake "$ref#$profile" ${SELECTION_ARGS[@]+"${SELECTION_ARGS[@]}"}
}

# True when every colliding element is the bootstrap "home-manager" (see the
# header). HM_CONFLICTS must be non-empty.
_hm_only_bootstrap_conflicts() {
  local c
  for c in "${HM_CONFLICTS[@]}"; do
    [[ "${c%%$'\t'*}" == home-manager ]] || return 1
  done
  return 0
}

hm_ready() {
  local status=0 attr
  attr="$(hm_attr "$2")" || return 1
  # The check builds the whole activation package: minutes on a first run.
  wait_run "checking nix-profile conflicts (builds the Home Manager configuration)" \
    "1-10 minutes on a first install, seconds when cached" hm_check_conflicts "$1" "$attr" || status=$?
  if ((status)) && ! { ((status == 1)) && _hm_only_bootstrap_conflicts; }; then
    printf >&2 '%s\n  Fix: %s\n' "$HM_CHECK_MSG" "$HM_CHECK_FIX"
    return 1
  fi
  if { [[ -z "$HM_GENERATION" ]] && ! hm_build_generation "$1" "$attr"; } || ! hm_collect_yours "$HM_GENERATION"; then
    printf >&2 'cannot tell which files of yours are in the way: the new version cannot be read\n'
    return 1
  fi
}

hm_switch() {
  local attr
  hm_ready "$1" "$2" || return 1
  attr="$(hm_attr "$2")" || return 1
  if ((${#HM_CONFLICTS[@]})); then
    # Only the bootstrap home-manager collides: Home Manager provides it from now
    # on. Keep the binary (its store path stays valid) for this switch, then drop
    # the element so the switch can install home-manager-path.
    local hm_path
    hm_path="$(command -v home-manager 2>/dev/null || true)"
    if [[ -n "$hm_path" ]] && hm_path="$(readlink -f "$hm_path")" && [[ -x "$hm_path" ]]; then
      HM_BIN="$hm_path"
    fi
    printf >&2 '%s\n' "[hm-switch] the profile's home-manager collides with the one Home Manager now provides; removing it first (nix profile remove home-manager)"
    nix profile remove home-manager || {
      printf >&2 '%s\n  Fix: nix profile remove home-manager, then re-run\n' "could not remove the bootstrap home-manager from the nix profile"
      return 1
    }
  fi
  wait_run "Home Manager switch (builds and activates; its progress is shown below)" \
    "2-15 minutes on a first install, under a minute when nothing changed" hm_switch_raw "$1" "$attr" "$HM_GENERATION"
}
