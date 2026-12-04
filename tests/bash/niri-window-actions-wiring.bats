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

@test "the module packages the toggle helper and the recent-projects helper" {
    run grep -c 'writeShellScriptBin "vicinae-toggle-app"' "$MODULE"
    [ "$output" = 1 ]
    run grep -c 'writeShellScriptBin "vscode-recent-projects"' "$MODULE"
    [ "$output" = 1 ]
}

@test "the module reads the same helper bodies as gui.nix" {
    for body in vicinae-toggle-app.sh vscode-recent-projects.sh; do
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

@test "Mod+T still opens a new Ghostty window and Alt+Space still toggles Vicinae" {
    [ "$(bind_of 'Mod\+T')" = 'Mod+T { spawn "ghostty"; }' ]
    [ "$(bind_of 'Alt\+Space')" = 'Alt+Space { spawn "vicinae" "toggle"; }' ]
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

@test "evaluated: the Niri host installs both helpers with the niri backend inlined" {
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
      }')"
    [ "$(jq '.toggle | length' <<< "$evaluated")" -eq 1 ]
    [ "$(jq '.recent' <<< "$evaluated")" -eq 1 ]
    text="$(jq -r '.toggle[0]' <<< "$evaluated")"
    [[ "$text" = *"export WINDOW_BACKEND=niri"* ]]
    [[ "$text" = *wb_niri_list* ]]
    [[ "$text" != *wb_gnome_list* ]]
}
