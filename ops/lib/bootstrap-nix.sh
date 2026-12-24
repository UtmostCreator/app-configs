#!/usr/bin/env bash
# Release asset digests from github.com/DeterminateSystems/nix-installer/releases/tag/v3.25.0
BOOTSTRAP_NIX_VERSION=3.25.0

bootstrap_install_nix() (
    local platform digest scratch actual
    case "$(uname -s):$(uname -m)" in
        Linux:x86_64)
            platform=x86_64-linux
            digest=3feff37da1ddc2b08c814706b7e595aca661639a42b96643c7011a08fb3c376c ;;
        Darwin:arm64)
            platform=aarch64-darwin
            digest=275c0a23ecad306d7a27628c6668b9470d6db1d22220180d1b39cbfb0d8231ab ;;
        *) echo 'bootstrap: no pinned Nix installer for this platform' >&2; return 1 ;;
    esac
    scratch="$(mktemp -d)" || return
    trap 'rm -rf "$scratch"' EXIT
    curl --proto '=https' --proto-redir '=https' --tlsv1.2 -fsSL \
        -o "$scratch/nix-installer" \
        "https://github.com/DeterminateSystems/nix-installer/releases/download/v$BOOTSTRAP_NIX_VERSION/nix-installer-$platform" || return
    if command -v sha256sum >/dev/null 2>&1; then
        actual="$(sha256sum "$scratch/nix-installer")" || return
    else
        actual="$(shasum -a 256 "$scratch/nix-installer")" || return
    fi
    [[ "${actual%% *}" == "$digest" ]] || {
        echo "bootstrap: installer SHA-256 mismatch for $platform" >&2
        return 1
    }
    chmod 0700 "$scratch/nix-installer" || return
    [[ "$("$scratch/nix-installer" --version)" == "nix-installer $BOOTSTRAP_NIX_VERSION" ]] || {
        echo 'bootstrap: installer version mismatch' >&2
        return 1
    }
    unset NIX_INSTALLER_NIX_PACKAGE_URL NIX_PACKAGE_URL
    "$scratch/nix-installer" install --no-confirm
)

bootstrap_verify_nix() {
    local client daemon upstream
    client="$(nix --version)" || return
    upstream="${client#"nix (Determinate Nix $BOOTSTRAP_NIX_VERSION) "}"
    if [[ "$upstream" == "$client" || ! "$upstream" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        echo "bootstrap: expected Determinate Nix $BOOTSTRAP_NIX_VERSION, got $client" >&2
        return 1
    fi
    # Without --json, Nix prints this on stderr.
    daemon="$(nix --extra-experimental-features nix-command store info --store daemon 2>&1)" || {
        printf '%s\n' "$daemon" >&2
        return 1
    }
    if ! grep -Fxq "Version: $upstream" <<<"$daemon"; then
        echo 'bootstrap: Nix daemon version does not match the installed client' >&2
        return 1
    fi
    printf 'bootstrap: verified %s and daemon version %s\n' "$client" "$upstream"
}
