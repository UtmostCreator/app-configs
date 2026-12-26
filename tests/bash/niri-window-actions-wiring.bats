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
# Key bindings (owner decision, 2026-12-04): nix/hosts/linux-niri/config.kdl
# mirrors the GNOME keys for the applications the Niri host installs, and
# Alt+E runs the repo's recent-projects helper. App ids and commands are the
# ones measured in the graphical guest (T-0031).
#
# Run:  bash ops/run-bats.sh tests/bash/niri-window-actions-wiring.bats
# Text-only, no nix:  bats --filter '^[^e]' tests/bash/niri-window-actions-wiring.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    MODULE="$REPO_ROOT/nix/modules/home/niri-window-actions.nix"
    KDL="$REPO_ROOT/nix/hosts/linux-niri/config.kdl"
}

@test "the module itself binds no keys and starts no service" {
    run grep -cE 'dconf|keybinding|systemd\.user' "$MODULE"
    [ "$output" = 0 ]
}

# One active bind line of the KDL for a key, without its overlay title.
bind_of() {
    grep -E "^[[:space:]]*$1 " "$KDL" | sed -E 's/ hotkey-overlay-title="[^"]*"//; s/^[[:space:]]+//'
}

@test "the app keys mirror GNOME: key, app id, and the command niri starts" {
    [ "$(bind_of 'Alt\+Shift\+T')" = 'Alt+Shift+T { spawn "vicinae-toggle-app" "com.mitchellh.ghostty" "--" "ghostty"; }' ]
    [ "$(bind_of 'F1')" = 'F1 { spawn "vicinae-toggle-app" "brave-browser" "--" "brave"; }' ]
    [ "$(bind_of 'Alt\+Shift\+E')" = 'Alt+Shift+E { spawn "vicinae-toggle-app" "code" "--" "code"; }' ]
    [ "$(bind_of 'Alt\+1')" = 'Alt+1 { spawn "vicinae-toggle-app" "org.keepassxc.KeePassXC" "--" "keepassxc"; }' ]
}

# Without a command the helper starts nothing on niri, so a toggle bind
# without one would be a dead key for an application that is not running.
@test "every toggle bind passes -- and a command" {
    run grep -c 'vicinae-toggle-app' "$KDL"
    [ "$output" = 4 ]
    run grep -cE 'spawn "vicinae-toggle-app" "[^"]+" ("[^"]+" )?"--" "[^"]+"' "$KDL"
    [ "$output" = 4 ]
}

@test "Alt+E runs the repo's recent-projects helper, and no key is bound to the extension deeplink" {
    [ "$(bind_of 'Alt\+E')" = 'Alt+E { spawn "vscode-recent-projects"; }' ]
    run grep -c 'open-recents' "$KDL"
    [ "$output" = 0 ]
}

# GNOME binds <Alt><Shift>f to `vicinae-resize 75 100` (gnome-keybindings.nix);
# window-actions-wiring.bats checks that side.
@test "Alt+Shift+F mirrors GNOME's resize key, and Mod+F still maximizes the column" {
    [ "$(bind_of 'Alt\+Shift\+F')" = 'Alt+Shift+F { spawn "vicinae-resize" "75" "100"; }' ]
    [ "$(bind_of 'Mod\+F')" = 'Mod+F { maximize-column; }' ]
}

@test "Mod+T still opens a new Ghostty window and Alt+Space still toggles Vicinae" {
    [ "$(bind_of 'Mod\+T')" = 'Mod+T { spawn "ghostty"; }' ]
    [ "$(bind_of 'Alt\+Space')" = 'Alt+Space { spawn "vicinae" "toggle"; }' ]
}

# niri's own window management (the defaults of the pinned niri). Without
# these, monitors, column moves, sizes, floating and numbered workspaces are
# mouse-only or unreachable.
@test "niri's window-management actions are bound" {
    for action in \
        focus-monitor-left focus-monitor-right focus-monitor-up focus-monitor-down \
        move-column-to-monitor-left move-column-to-monitor-right \
        move-column-to-monitor-up move-column-to-monitor-down \
        move-column-left move-column-right move-window-up move-window-down \
        move-column-to-first move-column-to-last \
        consume-or-expel-window-left consume-or-expel-window-right \
        consume-window-into-column expel-window-from-column \
        toggle-column-tabbed-display \
        switch-preset-column-width switch-preset-window-height reset-window-height \
        set-column-width set-window-height expand-column-to-available-width \
        center-column toggle-window-floating switch-focus-between-floating-and-tiling \
        fullscreen-window maximize-window-to-edges maximize-column \
        move-column-to-workspace-up move-column-to-workspace-down; do
        echo "action: $action"
        grep -vE '^[[:space:]]*//' "$KDL" | grep -qE "\{ $action[ ;]"
    done
    for n in 1 2 3 4 5 6 7 8 9; do
        [ "$(bind_of "Mod\\+$n")" = "Mod+$n { focus-workspace $n; }" ]
        [ "$(bind_of "Mod\\+Ctrl\\+$n")" = "Mod+Ctrl+$n { move-column-to-workspace $n; }" ]
    done
}

# On this host Mod+Shift+Page_Up/Down move the column; niri's default moves
# the whole workspace with those keys.
@test "Mod+Shift+Page_Up/Down keep moving the column to another workspace" {
    [ "$(bind_of 'Mod\+Shift\+Page_Up')" = 'Mod+Shift+Page_Up { move-column-to-workspace-up; }' ]
    [ "$(bind_of 'Mod\+Shift\+Page_Down')" = 'Mod+Shift+Page_Down { move-column-to-workspace-down; }' ]
}

@test "Mod+Escape restores shortcuts that an application inhibits" {
    [ "$(bind_of 'Mod\+Escape')" = 'Mod+Escape allow-inhibiting=false { toggle-keyboard-shortcuts-inhibit; }' ]
}

@test "every media and brightness key works while the screen is locked" {
    run grep -cE '^[[:space:]]*XF86(Audio|MonBrightness)' "$KDL"
    [ "$output" -ge 10 ]
    if grep -E '^[[:space:]]*XF86(Audio|MonBrightness)' "$KDL" | grep -vF 'allow-when-locked=true'; then
        return 1
    fi
}

# Letter bindings work under the Russian layout in the guest (T-0031 probe).
@test "the KDL has no Cyrillic twins" {
    run grep -c 'Cyrillic' "$KDL"
    [ "$output" = 0 ]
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
    [ "$(wc -l <<< "$started")" -eq 4 ]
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
