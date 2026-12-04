#!/usr/bin/env bats
# Wiring of the window-action helpers on the Niri host (T-0031).
#
# Sources: nix/modules/home/niri-window-actions.nix (the packaging)
#          nix/hosts/linux-niri/home.nix (imports it)
#          nix/modules/home/gui.nix (GNOME packaging, must stay as it was)
#
# The first group reads the Nix sources as text and needs no nix. The last
# group ("evaluated: ...") evaluates the Home Manager config of the Niri host
# and needs nix; it skips when nix is missing. No key binding calls the
# helpers: which keys is an open owner decision.
#
# Run:  bats tests/bash/niri-window-actions-wiring.bats
# Text-only, no nix:  bats --filter '^[^e]' tests/bash/niri-window-actions-wiring.bats

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    MODULE="$REPO_ROOT/nix/modules/home/niri-window-actions.nix"
    HOST_HOME="$REPO_ROOT/nix/hosts/linux-niri/home.nix"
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

@test "the module binds no keys and starts no service" {
    run grep -cE 'dconf|keybinding|systemd\.user' "$MODULE"
    [ "$output" = 0 ]
    run grep -c 'vicinae-toggle-app\|vscode-recent-projects' "$REPO_ROOT/nix/hosts/linux-niri/config.kdl"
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
