#!/usr/bin/env bats
# bats file_tags=component:repo
# ops/validate-config.sh: architecture invariants, run by the pre-commit hook.
# Each test builds a tiny repo (good tree) and breaks exactly one thing.
# VALIDATE_CONFIG_SCRIPT overrides the script under test (used to prove a
# fixture fails on an older version).

load ../lib/own-rm

setup() {
    REPO_ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    SCRIPT="${VALIDATE_CONFIG_SCRIPT:-$REPO_ROOT/ops/validate-config.sh}"
    R="$BATS_TEST_TMPDIR/repo"
    mkdir -p "$R/ops" "$R/home/.chezmoidata" "$R/nix/modules/home"
    cp "$SCRIPT" "$R/ops/validate-config.sh"
    git -C "$R" init -q
    printf 'home\n' >"$R/.chezmoiroot"
    printf 'name: x\n' >"$R/home/personal.yaml.example"
    printf '{ pkgs, ... }:\n{\n  home.packages = with pkgs; [ jq ];\n}\n' >"$R/nix/modules/home/ok.nix"
    STUBS="$BATS_TEST_TMPDIR/bin"; mkdir -p "$STUBS"
    unset VALIDATE_EVAL_PROFILES
}

validate() { git -C "$R" add -A; run bash "$R/ops/validate-config.sh"; }
# add a path the real .gitignore would hide
track() { mkdir -p "$(dirname "$R/$1")"; printf 'x: 1\n' >"$R/$1"; git -C "$R" add -f "$1"; }

@test "good tree passes" {
    validate
    [ "$status" -eq 0 ]
    [[ "$output" == *"all invariants pass"* ]]
}

@test "rule 1: .chezmoiroot with other content fails, also 'ho me' and a missing file" {
    local body
    for body in other 'ho me'; do
        printf '%s\n' "$body" >"$R/.chezmoiroot"
        validate
        [ "$status" -ne 0 ] || { echo "not rejected: $body"; return 1; }
        [[ "$output" == *".chezmoiroot must contain exactly 'home'"* ]] || { echo "unreported: $body"; return 1; }
    done
    rm "$R/.chezmoiroot"
    validate
    [ "$status" -ne 0 ]
    [[ "$output" == *".chezmoiroot missing"* ]]
}

@test "rule 2: home/.chezmoiscripts and home/.chezmoiops fail, each named" {
    local d
    for d in .chezmoiscripts .chezmoiops; do
        mkdir "$R/home/$d"; : >"$R/home/$d/run_once_x.sh"
        validate
        [ "$status" -ne 0 ] || { echo "not rejected: $d"; return 1; }
        [[ "$output" == *"home/$d/ exists"* ]] || { echo "unreported: $d: $output"; return 1; }
        rm -rf "$R/home/$d"
    done
}

@test "rule 4: an unignored personal.yaml in the working tree fails" {
    printf 'a: 1\n' >"$R/home/.chezmoidata/personal.yaml"
    validate
    [ "$status" -ne 0 ]
    [[ "$output" == *"NOT gitignored"* ]]
}

@test "rule 4: a gitignored personal.yaml is fine" {
    printf 'a: 1\n' >"$R/home/.chezmoidata/personal.yaml"
    printf 'home/.chezmoidata/personal.yaml\n' >"$R/.gitignore"
    validate
    [ "$status" -eq 0 ]
}

@test "rule 5: tracked secret paths fail" {
    local p
    for p in home/personal.yaml home/.chezmoidata/personal.yaml home/.chezmoidata/personal.local.yaml \
             projects.yaml home/projects.yaml .env .env.local config/.env.production; do
        track "$p"
        run bash "$R/ops/validate-config.sh"
        [ "$status" -ne 0 ] || { echo "not rejected: $p"; return 1; }
        [[ "$output" == *"tracked secret path"*"$p"* ]] || { echo "unreported: $p: $output"; return 1; }
        git -C "$R" rm -q -f --cached "$p"; rm -f "$R/$p"
    done
}

@test "rule 5: a tracked secret path is caught even when the working-tree file is gone" {
    track home/personal.yaml
    rm "$R/home/personal.yaml"
    run bash "$R/ops/validate-config.sh"   # the index still lists it
    [ "$status" -ne 0 ]
    [[ "$output" == *"tracked secret path"* ]]
}

@test "rule 5: examples and .env.example are allowed" {
    track .env.example
    track home/projects.yaml.example
    validate
    [ "$status" -eq 0 ]
}

@test "rule 10: an untracked nix file fails" {
    git -C "$R" add -A
    printf '{ }\n' >"$R/nix/modules/home/new.nix"
    run bash "$R/ops/validate-config.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"untracked *.nix"* ]]
}

@test "git failing is a validation failure, not a silent pass" {
    printf '#!/bin/sh\nexit 3\n' >"$STUBS/git"; chmod +x "$STUBS/git"
    PATH="$STUBS:$PATH" run bash "$R/ops/validate-config.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"git"* ]]
}

@test "git ls-files failing mid-run is reported" {
    printf '#!/bin/sh\ncase "$1" in ls-files) exit 3;; esac\nexec %s "$@"\n' "$(command -v git)" >"$STUBS/git"
    chmod +x "$STUBS/git"
    git -C "$R" add -A
    PATH="$STUBS:$PATH" run bash "$R/ops/validate-config.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"git ls-files failed"* ]]
}

# --- Home Manager policy (rules 6-8), on comment/string-stripped Nix -------

# nixmod <path under nix/modules/home> <body>: write a module with the body
# inside the usual { pkgs, lib, ... }: { } wrapper.
nixmod() {
    mkdir -p "$(dirname "$R/nix/modules/home/$1")"
    printf '{ pkgs, lib, config, ... }:\n{\n%s\n}\n' "$2" >"$R/nix/modules/home/$1"
}

@test "rule 6: forbidden programs.<x>.enable spellings all fail" {
    local body
    local -a bodies=(
        'programs.git.enable = true;'
        'programs.git = { enable = true; };'
        'programs = { git.enable = true; };'
        'programs = { git = { enable = true; }; };'
        'programs.git.enable = lib.mkDefault true;'
        'programs.git = lib.mkIf pkgs.stdenv.isLinux { enable = true; };'
        'programs.git.enable = lib.mkIf pkgs.stdenv.isLinux true;'
        'config = lib.mkIf true { programs.git.enable = true; };'
        'config = lib.mkMerge [ { programs.git.enable = true; } ];'
        'programs.git.enable =
           true;'
    )
    for body in "${bodies[@]}"; do
        nixmod ok.nix "$body"
        validate
        [ "$status" -ne 0 ] || { echo "not rejected: $body"; return 1; }
        [[ "$output" == *"forbidden programs.<x>.enable"*"programs.git.enable"* ]] || { echo "unreported: $body: $output"; return 1; }
    done
}

@test "rule 6: allowlisted modules, disabled modules and sub-options pass" {
    nixmod ok.nix 'programs.home-manager.enable = true;
  programs.vicinae = { enable = true; systemd.enable = true; };
  programs.openclaw.enable = true;
  services.syncthing = { enable = true; };
  programs.git.enable = false;
  programs.fish.enable = lib.mkForce false;
  systemd.user.services.foo.enable = true;
  options.programs.bar.enable = lib.mkEnableOption "bar";'
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "rule 6: commented-out and in-string programs lines are ignored" {
    nixmod ok.nix "# programs.git.enable = true;
  /* programs.git.enable = true; */
  x = \"programs.git.enable = true;\";
  y = ''
    programs.git.enable = true;
  '';"
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "rule 6: services.<x>.enable fails in Home Manager modules but not in NixOS modules" {
    nixmod ok.nix 'services.foo.enable = true;'
    validate
    [ "$status" -ne 0 ]
    [[ "$output" == *"forbidden services.<x>.enable"* ]]
    nixmod ok.nix 'services.syncthing.enable = true;'
    mkdir -p "$R/nix/modules/nixos"
    printf '{ ... }:\n{\n  services.keyd.enable = true;\n}\n' >"$R/nix/modules/nixos/keyd.nix"
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "rule 6: fish and nix-ld are allowed in the module of sys-setup only" {
    mkdir -p "$R/nix/modules/nixos"
    printf '{ ... }:\n{\n  programs.fish.enable = true;\n  programs.nix-ld.enable = true;\n}\n' >"$R/nix/modules/nixos/system-setup.nix"
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    mv "$R/nix/modules/nixos/system-setup.nix" "$R/nix/modules/nixos/other.nix"
    validate
    [ "$status" -ne 0 ]
    [[ "$output" == *"programs.fish.enable"* && "$output" == *"programs.nix-ld.enable"* ]]
    printf '{ ... }:\n{\n  programs.git.enable = true;\n}\n' >"$R/nix/modules/nixos/system-setup.nix"
    rm "$R/nix/modules/nixos/other.nix"
    validate
    [ "$status" -ne 0 ]
}

@test "rule 6: programs.<x>.enable in a NixOS module still fails" {
    mkdir -p "$R/nix/modules/nixos"
    printf '{ ... }:\n{\n  programs.niri.enable = true;\n}\n' >"$R/nix/modules/nixos/niri.nix"
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    printf '{ ... }:\n{\n  programs.git.enable = true;\n}\n' >"$R/nix/modules/nixos/git.nix"
    validate
    [ "$status" -ne 0 ]
    [[ "$output" == *"forbidden programs.<x>.enable"* ]]
}

@test "rules 7/8: bootstrap tools and direnv in a multi-line home.packages list fail" {
    local tool
    for tool in mise chezmoi home-manager lefthook direnv pkgs.mise; do
        nixmod ok.nix "home.packages = with pkgs; [
    jq
    $tool
    ripgrep
  ];"
        validate
        [ "$status" -ne 0 ] || { echo "not rejected: $tool"; return 1; }
        [[ "$output" == *"${tool#pkgs.}"*"home.packages"* ]] || { echo "unreported: $tool: $output"; return 1; }
        [[ "$output" != *"[OK]   bootstrap"* ]] || { echo "also passed: $tool"; return 1; }
    done
}

@test "rules 7/8: tools in other list shapes fail" {
    local body
    local -a bodies=(
        'home.packages = (with pkgs; [ jq ]) ++ [ pkgs.mise ];'
        'home.packages = lib.optionals true [ pkgs.chezmoi ];'
        'home.packages = let extra = [ pkgs.jq ]; in extra ++ [ pkgs.lefthook ];'
        'home = { packages = with pkgs; [
    direnv ]; };'
        'home.packages = [
    pkgs.chezmoi # dotfiles
  ];'
        'x = with pkgs; [
    mise
  ];'
    )
    for body in "${bodies[@]}"; do
        nixmod ok.nix "$body"
        validate
        [ "$status" -ne 0 ] || { echo "not rejected: $body"; return 1; }
        [[ "$output" == *"bootstrap tool '"* || "$output" == *"direnv was DROPPED"* ]] || { echo "unreported: $body: $output"; return 1; }
    done
}

@test "rules 7/8: tool names in comments, strings and longer names are fine" {
    nixmod ok.nix 'home.packages = with pkgs; [
    jq # mise is installed by bootstrap
    mise-completions
    nix-direnv
  ];
  x = "mise";
  # never include direnv, chezmoi, home-manager or lefthook here'
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "a scan that fails is a validation failure" {
    printf '#!/bin/sh\nexit 4\n' >"$STUBS/awk"; chmod +x "$STUBS/awk"
    git -C "$R" add -A
    PATH="$STUBS:$PATH" run bash "$R/ops/validate-config.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"scan failed"* ]]
}

# --- xdg.configFile allowlist and path collisions (rules 11-12) ------------

@test "rule 11: allowlisted xdg.configFile keys pass in every spelling" {
    nixmod ok.nix 'xdg.configFile."flameshot/flameshot.ini".text = "x";
  xdg.configFile."wireplumber/wireplumber.conf.d/51-kanto-ora4.conf" = lib.mkIf true { text = "x"; };
  xdg.configFile = { "gremlins/gremlins/.gremlins.yaml".text = "x"; };
  xdg = { configFile."mimeapps.list".text = "x"; };
  xdg.configFile."systemd/user/foo.service".force = true;
  xdg.configFile."systemd/user/${n}.timer".force = true;'
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "rule 11: other xdg.configFile keys fail in every spelling" {
    local body
    local -a bodies=(
        'xdg.configFile."fish/config.fish".text = "x";'
        'xdg.configFile."fish/config.fish" = { text = "x"; };'
        'xdg.configFile = { "fish/config.fish".text = "x"; };'
        'xdg = { configFile."fish/config.fish".text = "x"; };'
        'xdg.configFile = lib.mkIf true { "fish/config.fish".text = "x"; };'
        'xdg.configFile."${n}/x.conf".text = "x";'
        'xdg.configFile."flameshot/flameshot.ini.bak".text = "x";'
        'xdg.configFile."systemd/other/x".text = "x";'
    )
    for body in "${bodies[@]}"; do
        nixmod ok.nix "$body"
        validate
        [ "$status" -ne 0 ] || { echo "not rejected: $body"; return 1; }
        [[ "$output" == *"is not allowlisted"* ]] || { echo "unreported: $body: $output"; return 1; }
    done
}

@test "rule 11: xdg.configFile = <expr> is a note in text mode, not a failure" {
    nixmod ok.nix 'xdg.configFile = takeOver;'
    validate
    [ "$status" -eq 0 ]
    [[ "$output" == *"[NOTE]"*"--eval"* ]]
}

# collision fixtures: an allowlisted HM target that is also a chezmoi source
collide() {
    nixmod ok.nix 'xdg.configFile."flameshot/flameshot.ini".text = "x";'
    mkdir -p "$R/home/dot_config/flameshot"
    printf '[General]\n' >"$R/home/dot_config/flameshot/$1"
}

@test "rule 12: an allowlisted target that is also a chezmoi source fails" {
    local src
    for src in flameshot.ini private_flameshot.ini flameshot.ini.tmpl executable_flameshot.ini.tmpl; do
        rm -rf "$R/home/dot_config"
        collide "$src"
        validate
        [ "$status" -ne 0 ] || { echo "not rejected: $src"; return 1; }
        [[ "$output" == *"collides with chezmoi source home/dot_config/flameshot/$src"* ]] || { echo "unreported: $src: $output"; return 1; }
    done
}

@test "rule 12: a dot_ directory and a top-level file collide too" {
    nixmod ok.nix 'xdg.configFile."mimeapps.list".text = "x";
  xdg.configFile."gremlins/gremlins/.gremlins.yaml".text = "x";'
    mkdir -p "$R/home/dot_config/gremlins/gremlins"
    printf 'a: 1\n' >"$R/home/dot_config/mimeapps.list"
    printf 'a: 1\n' >"$R/home/dot_config/gremlins/gremlins/dot_gremlins.yaml"
    validate
    [ "$status" -ne 0 ]
    [[ "$output" == *"\"mimeapps.list\""*"collides"* ]]
    [[ "$output" == *"\"gremlins/gremlins/.gremlins.yaml\""*"collides"* ]]
}

@test "rule 12: chezmoi runs without the Windows folders that WSL adds to PATH" {
    nixmod ok.nix 'xdg.configFile."mimeapps.list".text = "x";'
    mkdir -p "$R/home/dot_config"
    printf 'a: 1\n' >"$R/home/dot_config/mimeapps.list"
    printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$PATH" >>"%s"\n' "$BATS_TEST_TMPDIR/paths" >"$STUBS/chezmoi"
    chmod +x "$STUBS/chezmoi"
    PATH="$STUBS:$PATH:/mnt/c/Windows:/mnt/data/bin" validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    grep -q ':/mnt/data/bin$' "$BATS_TEST_TMPDIR/paths"
    run grep -c '/mnt/c' "$BATS_TEST_TMPDIR/paths"
    [ "$output" = 0 ]
}

# bats test_tags=niri-trial
@test "rules 11/12: the dedicated Niri home owns KDL only if chezmoi ignores it on that host" {
    mkdir -p "$R/nix/hosts/linux-niri" "$R/home/dot_config/niri"
    touch "$R/home/dot_config/niri/config.kdl"
    printf '{ ... }: { xdg.configFile."niri/config.kdl".text = "sample"; }\n' >"$R/nix/hosts/linux-niri/home.nix"
    validate
    [ "$status" -ne 0 ]
    [[ "$output" == *"collides with chezmoi"* ]]
    printf '{{ if eq .hostProfile "linux-niri" }}\n.config/niri\n.config/niri/**\n{{ end }}\n' >"$R/home/.chezmoiignore"
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    printf '{ ... }: { xdg.configFile."swaylock/config".text = "sample"; }\n' >"$R/nix/hosts/linux-niri/home.nix"
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    for file in niri/config.kdl swaylock/config; do
        printf '{ ... }: { xdg.configFile."%s".text = "sample"; }\n' "$file" >"$R/nix/modules/home/bad.nix"
        validate
        [ "$status" -ne 0 ] || { echo "$file allowed for every computer"; return 1; }
        [[ "$output" == *"\"$file\""*"is not allowlisted"* ]] || { echo "$output"; return 1; }
    done
}

# --- --eval: the policy on the evaluated config (rule 13) ------------------

GOOD_EVAL='{"packages":["jq","home-manager"],"programs":["home-manager","man","vicinae"],"services":["syncthing","vicinae"],"xdg":["flameshot/flameshot.ini","systemd/user/x.service","nix/nix.conf","dconf/.keep"],"files":[".local/share/x",".config/flameshot/flameshot.ini",".config/systemd/user/x.service",".config/nix/nix.conf",".config/dconf/.keep"]}'

# eval_with <json>: stub nix to print the JSON for every profile; calls are logged
eval_with() {
    printf '%s\n' "$1" >"$BATS_TEST_TMPDIR/eval.json"
    printf '#!/bin/sh\necho "$1 $2 $3" >>"%s/nix.log"\ncat "%s/eval.json"\n' "$BATS_TEST_TMPDIR" "$BATS_TEST_TMPDIR" >"$STUBS/nix"
    chmod +x "$STUBS/nix"
    git -C "$R" add -A
    PATH="$STUBS:$PATH" run bash "$R/ops/validate-config.sh" --eval
}

@test "--eval: a policy-conforming evaluated config passes, one eval per profile" {
    eval_with "$GOOD_EVAL"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"evaluated Home Manager config follows the policy"* ]]
    [ "$(grep -c -- " --no-write-lock-file " "$BATS_TEST_TMPDIR/nix.log")" -eq 5 ]
    [ "$(wc -l <"$BATS_TEST_TMPDIR/nix.log")" -eq 5 ]  # Four standalone profiles and the integrated Niri home
}

@test "--eval: only Niri owns the personal bindings and Dux settings" {
    local json
    json=$(jq '.xdg += ["niri/personal-apps.kdl", "dms/settings.json", "dms/clsettings.json"]' <<<"$GOOD_EVAL")
    VALIDATE_EVAL_PROFILES=linux-niri eval_with "$json"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }

    VALIDATE_EVAL_PROFILES=linux-desktop eval_with "$json"
    [ "$status" -ne 0 ]
    for file in niri/personal-apps.kdl dms/settings.json dms/clsettings.json; do
        [[ "$output" == *"[linux-desktop] evaluated xdg.configFile.\"$file\" is not allowlisted"* ]]
    done

    VALIDATE_EVAL_PROFILES=linux-niri eval_with "$(jq '.xdg += ["dms/unrelated.json"]' <<<"$json")"
    [ "$status" -ne 0 ]
    [[ "$output" == *'"dms/unrelated.json" is not allowlisted'* ]]
}

@test "--eval: violations in the evaluated config fail" {
    local json
    local -a bad=(
        '{"packages":["jq","mise"],"programs":[],"services":[],"xdg":[],"files":[]}'
        '{"packages":["direnv"],"programs":[],"services":[],"xdg":[],"files":[]}'
        '{"packages":["home-manager"],"programs":[],"services":[],"xdg":[],"files":[]}'
        '{"packages":[],"programs":["git"],"services":[],"xdg":[],"files":[]}'
        '{"packages":[],"programs":[],"services":["foo"],"xdg":[],"files":[]}'
        '{"packages":[],"programs":[],"services":[],"xdg":["fish/config.fish"],"files":[]}'
    )
    for json in "${bad[@]}"; do
        eval_with "$json"
        [ "$status" -ne 0 ] || { echo "not rejected: $json"; return 1; }
        [[ "$output" == *"evaluated"* ]] || { echo "unreported: $json: $output"; return 1; }
    done
}

@test "--eval: removed options are ignored and broken enable values fail" {
    command -v nix >/dev/null || skip "nix not installed"
    local group setting
    for group in disabled programs services; do
        setting='programs.example.enable = false;'
        if [[ "$group" != disabled ]]; then
            setting="$group.example.enable = throw \"broken enable fixture\";"
        fi
        cat >"$R/nix/flake.nix" <<EOF
{
  outputs = { self }: let
    removed = { visible = false; type.name = "unspecified"; };
  in {
    homeConfigurations.linux-cli = {
      options.programs.obsolete = removed;
      options.services.old.enable = removed;
      config = {
        home = { packages = []; file = {}; };
        xdg.configFile = {};
        programs.obsolete = throw "removed program";
        services.old.enable = throw "removed service option";
        $setting
      };
    };
  };
}
EOF
        git -C "$R" add -A
        VALIDATE_EVAL_PROFILES=linux-cli run bash "$R/ops/validate-config.sh" --eval
        if [[ "$group" == disabled ]]; then
            [ "$status" -eq 0 ] || { echo "$output"; return 1; }
            [[ "$output" == *"evaluated Home Manager config follows the policy"* ]]
        else
            [ "$status" -ne 0 ] || { echo "$group: $output"; return 1; }
            [[ "$output" == *"nix eval failed"* && "$output" == *"broken enable fixture"* ]] || { echo "$output"; return 1; }
        fi
    done
}

@test "--eval: a failing, garbled or incomplete nix eval is a failure and shows its stderr" {
    printf '#!/bin/sh\necho "error: attribute boom missing" >&2\nexit 1\n' >"$STUBS/nix"; chmod +x "$STUBS/nix"
    git -C "$R" add -A
    PATH="$STUBS:$PATH" run bash "$R/ops/validate-config.sh" --eval
    [ "$status" -ne 0 ]
    [[ "$output" == *"nix eval failed"* ]]
    [[ "$output" == *"attribute boom missing"* ]]
    local json
    for json in 'not json' '{"packages":[],"programs":[],"services":[],"xdg":[]}'; do
        eval_with "$json"
        [ "$status" -ne 0 ] || { echo "not rejected: $json"; return 1; }
        [[ "$output" == *"nix eval failed"* ]] || { echo "unreported: $json: $output"; return 1; }
    done
}

@test "the default run never calls nix" {
    printf '#!/bin/sh\necho called >>"%s/nix.log"\nexit 1\n' "$BATS_TEST_TMPDIR" >"$STUBS/nix"; chmod +x "$STUBS/nix"
    validate_with_stubs() { git -C "$R" add -A; PATH="$STUBS:$PATH" run bash "$R/ops/validate-config.sh"; }
    validate_with_stubs
    [ "$status" -eq 0 ]
    [ ! -e "$BATS_TEST_TMPDIR/nix.log" ]
}

@test "an unknown argument is a usage error" {
    run bash "$R/ops/validate-config.sh" --bogus
    [ "$status" -eq 2 ]
    [[ "$output" == *"usage:"* ]]
}

# --- fail-closed and quoting regressions (review follow-ups) ---------------

@test "a failing find means no [OK] for the nix rules" {
    printf '#!/bin/sh\nexit 1\n' >"$STUBS/find"; chmod +x "$STUBS/find"
    git -C "$R" add -A
    PATH="$STUBS:$PATH" run bash "$R/ops/validate-config.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"find failed"* ]]
    [[ "$output" != *"[OK]   only allowlisted"* ]]
    [[ "$output" != *"[OK]   bootstrap"* ]]
    [[ "$output" != *"[OK]   xdg"* ]]
    [[ "$output" != *"[OK]   no xdg.configFile target"* ]]
}

@test "git missing from PATH fails closed" {
    mkdir "$BATS_TEST_TMPDIR/empty"
    cd "$R"
    PATH="$BATS_TEST_TMPDIR/empty" run "$(command -v bash)" "$R/ops/validate-config.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"git not found"* ]]
}

@test "rule 6: quoted attribute names of allowlisted modules pass, others fail" {
    nixmod ok.nix 'programs."home-manager".enable = true;
  services."syncthing".enable = true;
  programs."vicinae" = { enable = true; };'
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    nixmod ok.nix 'programs."vicinae.x".enable = true;'
    validate
    [ "$status" -ne 0 ]
    [[ "$output" == *"forbidden programs.<x>.enable"* ]]
    nixmod ok.nix 'programs."git".enable = true;'
    validate
    [ "$status" -ne 0 ]
    [[ "$output" == *"forbidden programs.<x>.enable"* ]]
}

# --- T-0014 F7: home.file must not declare a chezmoi-owned path -------------

# chezsrc <path under home/>: a tracked chezmoi source file
chezsrc() { mkdir -p "$(dirname "$R/home/$1")"; printf 'x\n' >"$R/home/$1"; }

@test "rule 12: home.file on a chezmoi-owned path fails in every spelling" {
    local body
    local -a bodies=(
        'home.file.".zshrc".text = "x";'
        'home.file.".zshrc" = { text = "x"; };'
        'home.file = { ".zshrc".text = "x"; };'
        'home.file = { ".zshrc" = { source = ./x; }; };'
        'home = { file = { ".zshrc".source = ./x; }; };'
        'home.file = lib.mkMerge [ { ".zshrc".text = "x"; } ];'
        'home.file."./.zshrc".text = "x";'
        'home.file."zshrc-link".text = "x"; home.file."zshrc-link".target = ".zshrc";'
        'home.file."zshrc-link" = { target = ".zshrc"; text = "x"; };'
        'home.file.".zshrc".text = "x"; # trailing comment'
    )
    chezsrc dot_zshrc
    for body in "${bodies[@]}"; do
        nixmod ok.nix "$body"
        validate
        [ "$status" -ne 0 ] || { echo "not rejected: $body"; return 1; }
        [[ "$output" == *"home.file.\".zshrc\""*"collides with chezmoi source home/dot_zshrc"* ]] || { echo "unreported: $body: $output"; return 1; }
    done
}

@test "rule 12: home.file collides with every chezmoi source spelling and nested targets" {
    local src
    for src in dot_zshrc private_dot_zshrc dot_zshrc.tmpl executable_dot_zshrc.tmpl; do
        rm -rf "$R/home"/*zshrc*
        chezsrc "$src"
        nixmod ok.nix 'home.file.".zshrc".text = "x";'
        validate
        [ "$status" -ne 0 ] || { echo "not rejected: $src"; return 1; }
        [[ "$output" == *"collides with chezmoi source home/$src"* ]] || { echo "unreported: $src: $output"; return 1; }
    done
    rm -rf "$R/home"/*zshrc*
    chezsrc private_dot_config/fish/config.fish
    nixmod ok.nix 'home.file.".config/fish/config.fish".text = "x";'
    validate
    [ "$status" -ne 0 ]
    [[ "$output" == *"collides with chezmoi source home/private_dot_config/fish/config.fish"* ]]
}

@test "rule 12: a home.file directory that contains a chezmoi target collides" {
    chezsrc private_dot_ssh/config
    nixmod ok.nix 'home.file.".ssh".source = ./ssh;'
    validate
    [ "$status" -ne 0 ]
    [[ "$output" == *"home.file.\".ssh\""*"collides"* ]]
}

@test "rule 12: valid home.file declarations pass and are reported as checked" {
    chezsrc dot_zshrc
    chezsrc dot_zshrc.d/extra.zsh
    chezsrc run_once_setup.sh
    chezsrc dot_ignored
    chezsrc dot_config/flameshot/other.ini
    printf '{{- if ne .chezmoi.os "darwin" }}\n.ignored\n{{- end }}\n' >"$R/home/.chezmoiignore"
    nixmod ok.nix 'home.file.".zsh".text = "x";
  home.file.".ignored".text = "x";
  xdg.configFile."flameshot/flameshot.ini".text = "x";
  home.file.".zshrc2".text = "x";
  home.file.".local/share/foo".text = "x";
  # home.file.".zshrc".text = "commented out";
  programs.home-manager.enable = true;
  home.sessionVariables.NOTE = "home.file.\".zshrc\".text = x";'
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"[OK]   no literal home.file target is also a live chezmoi source"* ]]
}

@test "rule 12: a home.file in a NixOS module is not a Home Manager declaration" {
    chezsrc dot_zshrc
    mkdir -p "$R/nix/modules/nixos"
    printf '{ ... }:\n{\n  home.file.".zshrc".text = "x";\n}\n' >"$R/nix/modules/nixos/x.nix"
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "rule 12: dynamic home.file declarations are a NOTE, never an [OK]" {
    local body
    local -a bodies=(
        'home.file."${name}".text = "x";'
        'home.file."${config.home.homeDirectory}/x".text = "x";'
        'home.file = lib.mapAttrs (n: v: { text = v; }) { a = "1"; };'
        'home.file = files;'
        'home.file = { ".a".text = "1"; } // extra;'
        'home.file.".a".target = "${name}";'
        'home.file.".a" = { target = lib.mkForce ".zshrc"; text = "x"; };'
        'home.file.zsh = base;'
        'home.file.zsh = mkZsh ".zshrc";'
        'home.file = mkLinks { zsh = { text = "x"; }; };'
        'home.file = lib.attrsets.mapAttrs'"'"' (n: v: lib.nameValuePair ".zshrc" v) { a = { text = "x"; }; };'
        'home.file = pkgs.lib.genAttrs [ ".zshrc" ] (n: { text = "x"; });'
        'home.file.zsh = { inherit target; };'
        'home.file.zsh = { text = "x"; } // base;'
        'home.file = lib.mkMerge [ base { ".a".text = "x"; } ];'
        'home.file = lib.mkIf (builtins.elem 1 [ 1 ]) (mkLinks { a = 1; });'
        'home.file = lib.mkMerge [ { ".a".text = "x"; } (lib.mkIf true extra) ];'
        'home.file = (mkLinks [ ".zshrc" ]);'
        'home.file.zsh = lib.mkMerge [ { text = "x"; } (base) ];'
        'home.file = { inherit zshrc; };'
        'home.file = { inherit (s) ".zshrc"; };'
        'home.file.zsh = { inherit (s) target; };'
        'home.file = { ".a".text = "x"; }.x;'
        'home.file = rec { ".a".text = "x"; };'
        'home.file = if c then { ".a".text = "x"; } else { };'
        'home.file = lib.mkIf (c) (lib.mkMerge [ { ".a".text = "x"; } ]);'
        'home.file = lib.mkIf a b { ".a".text = "x"; };'
        'home.file = lib.mkMerge [ { ".a".text = "x"; } ] ++ more;'
        'home.file = { ".a" = foo { text = "x"; }; };'
        'home.file.zsh = { text = "x"; }.y;'
        'home.file.zsh = lib.mkIf c (lib.mkMerge [ { text = "x"; } ]);'
    )
    chezsrc dot_zshrc
    for body in "${bodies[@]}"; do
        nixmod ok.nix "$body"
        validate
        [ "$status" -eq 0 ] || { echo "rejected: $body: $output"; return 1; }
        [[ "$output" == *"[NOTE] "*"home.file"*"--eval"* ]] || { echo "no note: $body: $output"; return 1; }
        [[ "$output" != *"[OK]   no literal home.file target"* ]] || { echo "verified: $body"; return 1; }
    done
}

@test "rule 12: wrapped attrset literals stay decidable" {
    chezsrc dot_zshrc
    local body
    local -a bodies=(
        'home.file = lib.mkIf config.x.enable { ".zshrc".text = "x"; };'
        'home.file = lib.mkMerge [ { ".zshrc".text = "x"; } { ".b".text = "y"; } ];'
        'home.file = lib.mkIf (a && !b) { ".zshrc".text = "x"; };'
        'home.file = lib.mkOverride 90 { ".zshrc".text = "x"; };'
        'home = { packages = with pkgs; [ jq ]; file = { ".zshrc".text = "x"; }; };'
        'home.file = lib.optionalAttrs pkgs.stdenv.isLinux { ".zshrc".text = "x"; };'
        'home.file.".zshrc" = lib.mkForce { text = "x"; };'
        'home.file = lib.mkDefault { ".zshrc" = { text = "x"; }; };'
    )
    for body in "${bodies[@]}"; do
        nixmod ok.nix "$body"
        validate
        [ "$status" -ne 0 ] || { echo "not rejected: $body"; return 1; }
        [[ "$output" == *"collides with chezmoi source home/dot_zshrc"* ]] || { echo "unreported: $body: $output"; return 1; }
        [[ "$output" != *"[NOTE]"*"home"* ]] || { echo "needless note: $body: $output"; return 1; }
    done
}

@test "rule 12: home bound to anything but an attrset literal hides home.file, so it is a NOTE" {
    local body
    local -a bodies=(
        'home = base;'
        'home = lib.mkIf c base;'
        'config.home = base;'
        'home = { packages = [ ]; } // extra;'
        'home = lib.mkMerge [ base ];'
        'home = (mk { });'
    )
    chezsrc dot_zshrc
    for body in "${bodies[@]}"; do
        nixmod ok.nix "$body"
        validate
        [ "$status" -eq 0 ] || { echo "rejected: $body: $output"; return 1; }
        [[ "$output" == *"[NOTE] "*": home = "*"--eval"* ]] || { echo "no note: $body: $output"; return 1; }
        [[ "$output" != *"[OK]   no literal home.file target"* ]] || { echo "verified: $body"; return 1; }
    done
    nixmod ok.nix 'home = { stateVersion = "24.05"; packages = with pkgs; [ jq ]; };'
    validate
    [ "$status" -eq 0 ]
    [[ "$output" != *"[NOTE]"* ]]
    [[ "$output" == *"[OK]   no literal home.file target"* ]]
}

# --- T-0014 F5: host-gated .chezmoiignore, decided by rendering it ----------

# ignore_case <ignore file body>: flameshot collision plus that .chezmoiignore
ignore_case() { collide flameshot.ini; printf '%b' "$1" >"$R/home/.chezmoiignore"; validate; }

@test "rule 12: host-gated ignores that make Linux ownership unambiguous are accepted" {
    local body
    local -a ok=(
        '{{ if ne .chezmoi.os "darwin" }}\n.config/flameshot\n{{ end }}\n'
        '{{ if eq .chezmoi.os "linux" }}\n.config/flameshot/**\n{{ end }}\n'
        '{{ if not (eq .chezmoi.os "darwin") }}\n.config/flameshot\n{{ end }}\n'
        '{{ if eq .chezmoi.os "darwin" }}\n{{ else }}\n.config/flameshot\n{{ end }}\n'
        '{{ if and (ne .chezmoi.os "darwin") true }}\n.config/flameshot/flameshot.ini\n{{ end }}\n'
        '.config/flameshot/*.ini\n'
        '.config/flameshot/[f]lameshot.ini\n'
        '.config/flameshot/{flameshot,x}.ini\n'
        '.config/flameshot\n!.config/flameshot/flameshot.ini\n'
        '{{- $p := default "linux-desktop" .hostProfile -}}\n{{ if or (eq $p "wsl") (ne $p "wsl") }}\n.config/flameshot\n{{ end }}\n'
        '.config/*\n'
    )
    for body in "${ok[@]}"; do
        ignore_case "$body"
        [ "$status" -eq 0 ] || { echo "rejected: $body: $output"; return 1; }
    done
}

@test "rule 12: ignores that leave Linux ownership ambiguous or unset fail and name the hosts" {
    local body
    local -a bad=(
        '{{ if eq .chezmoi.os "darwin" }}\n.config/flameshot\n{{ end }}\n'
        '{{ if eq .hostProfile "wsl" }}\n.config/flameshot\n{{ end }}\n'
        '{{ if not .gui }}\n.config/flameshot\n{{ end }}\n'
        '{{ if and (ne .chezmoi.os "darwin") .gui }}\n.config/flameshot\n{{ end }}\n'
        '.config/flameshot\n!.config/flameshot\n'
        '.config/fl**.ini\n'
        '.config/flameshot/*\n!.config/flameshot/[f]lameshot.ini\n'
        '.config/flameshot/*\n!.config/flameshot/{flameshot,x}.ini\n'
        '.config/flameshot/other.ini\n'
        '# .config/flameshot\n'
    )
    for body in "${bad[@]}"; do
        ignore_case "$body"
        [ "$status" -ne 0 ] || { echo "not rejected: $body"; return 1; }
        [[ "$output" == *"collides with chezmoi source home/dot_config/flameshot/flameshot.ini; not ignored on: "* ]] || { echo "unreported: $body: $output"; return 1; }
    done
    ignore_case '{{ if eq .hostProfile "wsl" }}\n.config/flameshot\n{{ end }}\n'
    [[ "$output" == *"linux/linux-desktop/gui=true"* ]]
    [[ "$output" != *"linux/wsl/gui"* ]]
}

@test "rule 12: an ignore file that cannot be rendered fails closed" {
    ignore_case '{{ if }}\n.config/flameshot\n'
    [ "$status" -ne 0 ]
    [[ "$output" == *"chezmoi managed failed for home/.chezmoiignore"* ]]
    [[ "$output" != *"[OK]   no xdg.configFile target is also"* ]]
    [[ "$output" != *"[OK]   no literal home.file target"* ]]
    ignore_case '{{ if .personal.laptop }}\n.config/flameshot\n{{ end }}\n.config/flameshot\n'
    [ "$status" -ne 0 ]
    [[ "$output" == *"chezmoi managed failed for home/.chezmoiignore"* ]]
}

# nochezmoi_path: a PATH with the tools the validator needs, but no chezmoi (and no rg)
nochezmoi_path() {
    local t
    NOCHEZ="$BATS_TEST_TMPDIR/nochezmoi"
    mkdir -p "$NOCHEZ"
    for t in git awk tr find sort sed mktemp cat mv tail grep wc dirname; do ln -s "$(command -v $t)" "$NOCHEZ/$t"; done
    own_rm "$NOCHEZ"
}

@test "rule 12: a missing chezmoi cannot decide an ownership question, so it fails" {
    collide flameshot.ini
    printf '{{ if ne .chezmoi.os "darwin" }}\n.config/flameshot\n{{ end }}\n' >"$R/home/.chezmoiignore"
    git -C "$R" add -A
    nochezmoi_path
    PATH="$NOCHEZ" run "$(command -v bash)" "$R/ops/validate-config.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"chezmoi not found"* ]]
}

@test "rule 12: only basic tools, no chezmoi: a clean tree passes and a bootstrap tool is caught" {
    git -C "$R" add -A
    nochezmoi_path
    PATH="$NOCHEZ" run "$(command -v bash)" "$R/ops/validate-config.sh"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    nixmod ok.nix 'home.packages = with pkgs; [ mise ];'
    git -C "$R" add -A
    PATH="$NOCHEZ" run "$(command -v bash)" "$R/ops/validate-config.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"bootstrap tool 'mise'"* ]]
}

@test "rule 12: deciding ownership never reads the caller's chezmoi config, HOME or XDG dirs" {
    collide flameshot.ini
    printf '{{ if ne .chezmoi.os "darwin" }}\n.config/flameshot\n{{ end }}\n' >"$R/home/.chezmoiignore"
    local d
    for d in h/.config/chezmoi h/xdg/chezmoi h/.local/share/chezmoi; do
        mkdir -p "$BATS_TEST_TMPDIR/$d"
        printf 'this is [not valid toml\n' >"$BATS_TEST_TMPDIR/$d/chezmoi.toml"
    done
    printf 'sourceDir = "/nonexistent"\n' >"$BATS_TEST_TMPDIR/h/.chezmoi.toml"
    git -C "$R" add -A
    find "$BATS_TEST_TMPDIR/h" | LC_ALL=C sort >"$BATS_TEST_TMPDIR/before.txt"
    HOME="$BATS_TEST_TMPDIR/h" XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/h/.config" XDG_CONFIG_DIRS="$BATS_TEST_TMPDIR/h/xdg" \
        run bash "$R/ops/validate-config.sh"
    find "$BATS_TEST_TMPDIR/h" | LC_ALL=C sort >"$BATS_TEST_TMPDIR/after.txt"
    diff "$BATS_TEST_TMPDIR/before.txt" "$BATS_TEST_TMPDIR/after.txt" || return 1
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

# --- T-0014 F7/F5 in --eval: evaluated home.file targets, per-profile hosts --

@test "--eval: a let-bound home.file declaration is a NOTE in text mode and decided by --eval" {
    chezsrc dot_zshrc
    printf '{ lib, ... }:\nlet\n  files = { ".zshrc".text = "x"; };\nin\n{\n  home.file = files;\n}\n' >"$R/nix/modules/home/ok.nix"
    eval_with "$GOOD_EVAL"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"[NOTE] "*"home.file = files"* ]]
    eval_with '{"packages":[],"programs":[],"services":[],"xdg":[],"files":[".zshrc"]}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"collides with chezmoi source home/dot_zshrc"* ]]
}

@test "--eval: ownership is judged on each profile's own host (macos is darwin)" {
    chezsrc dot_zshrc
    printf '{{ if ne .chezmoi.os "darwin" }}\n.zshrc\n{{ end }}\n' >"$R/home/.chezmoiignore"
    eval_with '{"packages":[],"programs":[],"services":[],"xdg":[],"files":[".zshrc"]}'
    [ "$status" -ne 0 ]
    [[ "$output" == *"darwin/macos/gui="* ]]
    [[ "$output" != *"linux/"*"gui="* ]]
    VALIDATE_EVAL_PROFILES="linux-desktop wsl" eval_with '{"packages":[],"programs":[],"services":[],"xdg":[],"files":[".zshrc"]}'
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "--eval: one collision of an xdg.configFile target is reported once, not again via home.file" {
    mkdir -p "$R/home/dot_config/flameshot"
    printf '[General]\n' >"$R/home/dot_config/flameshot/flameshot.ini"
    VALIDATE_EVAL_PROFILES=wsl eval_with "$GOOD_EVAL"
    [ "$status" -ne 0 ]
    [ "$(grep -c 'collides with chezmoi source' <<<"$output")" -eq 1 ]
}

@test "quiet mode reports text coverage and preserves validation failures" {
    git -C "$R" add -A
    run bash "$R/ops/validate-config.sh" --quiet
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS configuration invariants"* ]]
    [[ "$output" == *"NOT RUN Nix evaluation"* ]]
    [[ "$output" != *"[OK]"* ]]
    printf 'wrong\n' > "$R/.chezmoiroot"
    run bash "$R/ops/validate-config.sh" --quiet
    [ "$status" -eq 1 ]
    [[ "$output" == *"[FAIL]"* ]]
    [[ "$output" != *"PASS configuration invariants"* ]]
}

@test "this repository passes its own rules" {
    run bash "$REPO_ROOT/ops/validate-config.sh"
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

@test "rule 12: a different chezmoi file in the same directory is not a collision" {
    collide other.ini
    validate
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}
