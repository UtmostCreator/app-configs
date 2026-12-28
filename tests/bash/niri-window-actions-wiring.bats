#!/usr/bin/env bats
# bats file_tags=component:niri,niri-trial
# TODO(niri-trial): pending test and removal, see T-0032.
# Wiring of the window-action helpers on the Niri host (T-0031).
#
# Sources: nix/modules/home/niri-window-actions.nix (the packaging)
#          nix/hosts/linux-niri/home.nix (imports it)
#
# The packaging is checked by the last test ("evaluated: ..."): it evaluates
# the Home Manager config of the Niri host and runs the installed helper. It
# needs nix and skips when nix is missing. The GNOME packaging is checked the
# same way in window-actions-wiring.bats. The other tests read the KDL: `niri
# validate` accepts a config in which a key is missing or does something else.
#
# Run:  bash ops/run-bats.sh tests/bash/niri-window-actions-wiring.bats
# Text-only, no nix:  bats --filter '^[^e]' tests/bash/niri-window-actions-wiring.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    KDL="$REPO_ROOT/nix/hosts/linux-niri/config.kdl"
}

# One active bind line of the KDL for a key, without its overlay title.
bind_of() {
    grep -E "^[[:space:]]*$1 " "$KDL" | sed -E 's/ hotkey-overlay-title="[^"]*"//; s/^[[:space:]]+//'
}

# Without a command the helper starts nothing on niri, so a toggle bind
# without one would be a dead key for an application that is not running.
@test "every toggle bind passes -- and a command" {
    local all
    all="$(grep -c 'vicinae-toggle-app' "$KDL")"
    [ "$all" -gt 0 ]
    run grep -cE 'spawn "vicinae-toggle-app" "[^"]+" ("[^"]+" )?"--" "[^"]+"' "$KDL"
    [ "$output" = "$all" ]
}

@test "Alt+E runs the repo's recent-projects helper, and no key is bound to the extension deeplink" {
    [ "$(bind_of 'Alt\+E')" = 'Alt+E { spawn "vscode-recent-projects"; }' ]
    run grep -c 'open-recents' "$KDL"
    [ "$output" = 0 ]
}

@test "Mod+Escape restores shortcuts that an application inhibits" {
    [ "$(bind_of 'Mod\+Escape')" = 'Mod+Escape allow-inhibiting=false { toggle-keyboard-shortcuts-inhibit; }' ]
}

# --- Evaluated config (needs nix) ---------------------------------------------

@test "evaluated: the Niri host installs the helpers with the niri backend inlined" {
    command -v nix >/dev/null || skip "nix not installed"
    command -v jq >/dev/null || skip "jq not installed"
    # The Niri host's Home Manager config is part of its NixOS system.
    evaluated="$(nix eval --json "path:$REPO_ROOT/nix#nixosConfigurations.linux-niri.config" --apply 'c:
      let
        home = builtins.head (builtins.attrValues c.home-manager.users);
        named = name: builtins.filter (p: (p.name or "") == name) home.home.packages;
      in {
        toggle = map (p: p.text) (named "vicinae-toggle-app");
        recent = map (p: p.text) (named "vscode-recent-projects");
        resize = map (p: p.text) (named "vicinae-resize");
        tracker = builtins.length (named "vicinae-focus-tracker");
        programs = map (p: p.meta.mainProgram or (p.pname or "")) home.home.packages;
        trackerService = home.systemd.user.services ? vicinae-focus-tracker;
      }')"
    [ "$(jq '.tracker' <<< "$evaluated")" -eq 0 ]
    [ "$(jq '.trackerService' <<< "$evaluated")" = false ]
    scripts="$REPO_ROOT/nix/modules/home/scripts"
    for helper in toggle:vicinae-toggle-app recent:vscode-recent-projects resize:vicinae-resize; do
        echo "helper: ${helper#*:}"
        [ "$(jq ".${helper%%:*} | length" <<< "$evaluated")" -eq 1 ]
        text="$(jq -r ".${helper%%:*}[0]" <<< "$evaluated")"
        # The installed helper is one file: tools, the niri backend, then the body.
        [[ "$text" = *"export WINDOW_BACKEND=niri"* ]]
        [[ "$text" = *wb_niri_list* ]]
        [[ "$text" != *wb_gnome_list* ]]
        [[ "$text" = *"$(cat "$scripts/${helper#*:}.sh")" ]]
        grep -qE '^export PATH=/nix/store/[^:]*-niri-[^:]*/bin' <<< "$text"
        printf '%s\n' "$text" >"$BATS_TEST_TMPDIR/${helper#*:}"
    done
    grep -qE '^export PATH=.*-jq-' "$BATS_TEST_TMPDIR/vicinae-toggle-app"
    grep -qE '^export PATH=.*-jq-' "$BATS_TEST_TMPDIR/vicinae-resize"

    # Every application that a toggle key starts is installed on this host.
    started="$(sed -nE 's/^[^/]*"vicinae-toggle-app".* "--" "([^"]+)".*/\1/p' "$KDL")"
    [ -n "$started" ]
    while read -r program; do
        echo "started by a key: $program"
        jq -e --arg p "$program" '.programs | index($p)' <<< "$evaluated"
    done <<< "$started"

    # Run it: with the backend after the library it would look for a file that
    # is not installed. No window is open, so niri is asked to start the app.
    printf '#!/usr/bin/env bash\necho "$*" >>"%s/calls"\n[ "$2" = action ] || echo "[]"\n' \
        "$BATS_TEST_TMPDIR" >"$BATS_TEST_TMPDIR/niri"
    chmod +x "$BATS_TEST_TMPDIR/niri"
    run env WB_NIRI="$BATS_TEST_TMPDIR/niri" bash "$BATS_TEST_TMPDIR/vicinae-toggle-app" example.App -- true
    echo "$output"
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ "$(tail -n1 "$BATS_TEST_TMPDIR/calls")" = 'msg action spawn -- true' ]
}
