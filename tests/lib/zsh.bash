# shellcheck shell=bash
# find_zsh, for setup_file: exports BATS_ZSH, the zsh on PATH or else the one of
# the flake. Without either it stays unset, and the zsh tests skip with a message.
find_zsh() {
    BATS_ZSH="$(command -v zsh || true)"
    if [ -z "$BATS_ZSH" ]; then
        local p
        p="$(nix build --no-link --print-out-paths \
            "$BATS_TEST_DIRNAME/../../nix#homeConfigurations.wsl-nixos.pkgs.zsh.out" 2>/dev/null | head -n1)"
        if [ -n "$p" ]; then BATS_ZSH="$p/bin/zsh"; fi
    fi
    export BATS_ZSH
}
