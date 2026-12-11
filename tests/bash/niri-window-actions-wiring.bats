#!/usr/bin/env bats
# Wiring of the window-action helpers on the Niri host (T-0031).
#
# Sources: nix/modules/home/niri-window-actions.nix (the packaging)
#          nix/hosts/linux-niri/home.nix (imports it)
#          nix/modules/home/gui.nix (GNOME packaging, must stay as it was)
#
# The first group reads the Nix sources as text and needs no nix. The last
# group ("evaluated: ...") evaluates the Home Manager config of the Niri host
# and needs nix; it skips when nix is missing.
#
# Key bindings (owner decision, 2026-12-04): nix/hosts/linux-niri/config.kdl
# mirrors the GNOME keys for the applications the Niri host installs, and
# Alt+E runs the repo's recent-projects helper. App ids and commands are the
# ones measured in the graphical guest (T-0031).
#
# Run:  bats tests/bash/niri-window-actions-wiring.bats
# Text-only, no nix:  bats --filter '^[^e]' tests/bash/niri-window-actions-wiring.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    MODULE="$REPO_ROOT/nix/modules/home/niri-window-actions.nix"
    HOST_HOME="$REPO_ROOT/nix/hosts/linux-niri/home.nix"
    KDL="$REPO_ROOT/nix/hosts/linux-niri/config.kdl"
    GUI="$REPO_ROOT/nix/modules/home/gui.nix"
}

@test "the Niri host imports the window-actions module" {
    run grep -c '\.\./\.\./modules/home/niri-window-actions\.nix' "$HOST_HOME"
    [ "$output" = 1 ]
}

# vicinae-resize joined on 2026-12-04: the niri backend gained a percent
# resize by window id. The focus tracker stays GNOME-only: niri keeps the
# focus order itself, so nothing has to poll for it.
@test "the module packages the toggle, recent-projects and resize helpers, and no focus tracker" {
    for helper in vicinae-toggle-app vscode-recent-projects vicinae-resize; do
        echo "helper: $helper"
        run grep -c "writeShellScriptBin \"$helper\"" "$MODULE"
        [ "$output" = 1 ]
    done
    run grep -cE 'writeShellScriptBin "vicinae-focus-tracker"|vicinae-focus-tracker\.sh' "$MODULE"
    [ "$output" = 0 ]
}

@test "the module reads the same helper bodies as gui.nix" {
    for body in vicinae-toggle-app.sh vscode-recent-projects.sh vicinae-resize.sh; do
        echo "body: $body"
        grep -qF "./scripts/$body" "$MODULE"
        grep -qF "./scripts/$body" "$GUI"
    done
}

@test "the module selects the niri backend and inlines niri, not GNOME" {
    grep -qF 'export WINDOW_BACKEND=niri' "$MODULE"
    grep -qF './scripts/window-backend-niri.sh' "$MODULE"
    grep -qF './scripts/window-backend.sh' "$MODULE"
    run grep -c 'window-backend-gnome' "$MODULE"
    [ "$output" = 0 ]
}

@test "the module inlines the niri backend before the library" {
    backend="$(grep -n 'readFile ./scripts/window-backend-niri.sh' "$MODULE" | cut -d: -f1)"
    library="$(grep -n 'readFile ./scripts/window-backend.sh' "$MODULE" | cut -d: -f1)"
    [ -n "$backend" ]
    [ -n "$library" ]
    [ "$backend" -lt "$library" ]
}

@test "the module puts niri and jq on the toggle helper's PATH" {
    grep -qF 'pkgs.niri' "$MODULE"
    grep -qF 'pkgs.jq' "$MODULE"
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

@test "every toggle bind starts an application the Niri host installs" {
    for command in ghostty brave keepassxc code; do
        echo "command: $command"
        grep -qF "\"--\" \"$command\"" "$KDL"
    done
    for package in ghostty brave keepassxc vscode; do
        echo "package: $package"
        grep -qxE "[[:space:]]+$package" "$HOST_HOME"
    done
}

@test "Alt+E runs the repo's recent-projects helper, and no key is bound to the extension deeplink" {
    [ "$(bind_of 'Alt\+E')" = 'Alt+E { spawn "vscode-recent-projects"; }' ]
    run grep -c 'open-recents' "$KDL"
    [ "$output" = 0 ]
}

# GNOME binds <Alt><Shift>f to `vicinae-resize 75 100` (gnome-keybindings.nix).
@test "Alt+Shift+F mirrors GNOME's resize key, and Mod+F still maximizes the column" {
    [ "$(bind_of 'Alt\+Shift\+F')" = 'Alt+Shift+F { spawn "vicinae-resize" "75" "100"; }' ]
    grep -qF "'@PROFILE@/bin/vicinae-resize 75 100'" "$BATS_TEST_DIRNAME/window-actions-wiring.bats"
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
    [ "$(bind_of 'Mod\+Shift\+Page_Up')" = 'Mod+Shift+Page_Up   { move-column-to-workspace-up; }' ]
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

@test "gui.nix keeps the GNOME backend and does not use the Niri backend" {
    grep -qF 'builtins.readFile ./scripts/window-backend-gnome.sh + builtins.readFile ./scripts/window-backend.sh' "$GUI"
    run grep -cE 'window-backend-niri|WINDOW_BACKEND|niri-window-actions' "$GUI"
    [ "$output" = 0 ]
}

@test "the GNOME host does not import the Niri module" {
    run grep -rl 'niri-window-actions' "$REPO_ROOT/nix/hosts/linux-desktop"
    [ "$status" -ne 0 ]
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
        recent = builtins.length (named "vscode-recent-projects");
        resize = map (p: p.text) (named "vicinae-resize");
        tracker = builtins.length (named "vicinae-focus-tracker");
        trackerService = home.systemd.user.services ? vicinae-focus-tracker;
      }')"
    [ "$(jq '.toggle | length' <<< "$evaluated")" -eq 1 ]
    [ "$(jq '.recent' <<< "$evaluated")" -eq 1 ]
    [ "$(jq '.resize | length' <<< "$evaluated")" -eq 1 ]
    [ "$(jq '.tracker' <<< "$evaluated")" -eq 0 ]
    [ "$(jq '.trackerService' <<< "$evaluated")" = false ]
    resize_text="$(jq -r '.resize[0]' <<< "$evaluated")"
    [[ "$resize_text" = *"export WINDOW_BACKEND=niri"* ]]
    [[ "$resize_text" = *wb_niri_resize_percent* ]]
    [[ "$resize_text" != *wb_gnome_list* ]]
    text="$(jq -r '.toggle[0]' <<< "$evaluated")"
    [[ "$text" = *"export WINDOW_BACKEND=niri"* ]]
    [[ "$text" = *wb_niri_list* ]]
    [[ "$text" != *wb_gnome_list* ]]
}
