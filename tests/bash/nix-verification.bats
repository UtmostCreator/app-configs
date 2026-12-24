#!/usr/bin/env bats
# bats file_tags=component:install,risk:critical

setup() {
    bats_require_minimum_version 1.5.0
    ROOT="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    STUB="$BATS_TEST_TMPDIR/bin"
    mkdir -p "$STUB"
    export PATH="$STUB:$PATH"
}

@test "bootstrap rejects a downloaded installer with a wrong digest before execution" {
    cat >"$STUB/uname" <<'STUB'
#!/usr/bin/env bash
case "$1" in -s) echo Linux ;; -m) echo x86_64 ;; esac
STUB
    cat >"$STUB/curl" <<'STUB'
#!/usr/bin/env bash
while [[ "$1" != -o ]]; do shift; done
printf '#!/usr/bin/env bash\necho DOWNLOAD-EXECUTED\n' >"$2"
STUB
    chmod +x "$STUB/uname" "$STUB/curl"
    run bash -c 'source "$1"; bootstrap_install_nix' bash "$ROOT/ops/lib/bootstrap-nix.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"SHA-256 mismatch"* ]]
    [[ "$output" != *"DOWNLOAD-EXECUTED"* ]]
}

@test "bootstrap requires the pinned Determinate client and matching daemon" {
    cat >"$STUB/nix" <<'STUB'
#!/usr/bin/env bash
if [[ "$1" == --version ]]; then
    printf '%s\n' "$CLIENT"
else
    # The real command prints this on stderr, not on stdout (Nix 2.34).
    [[ -n "$DAEMON" ]] || { echo 'error: cannot connect to the daemon' >&2; exit 1; }
    printf 'Store URL: daemon\nVersion: %s\n' "$DAEMON" >&2
fi
STUB
    chmod +x "$STUB/nix"
    export CLIENT='nix (Determinate Nix 3.25.0) 2.34.5' DAEMON=2.34.5
    run bash -c 'source "$1"; bootstrap_verify_nix' bash "$ROOT/ops/lib/bootstrap-nix.sh"
    [ "$status" -eq 0 ]
    export DAEMON=2.34.4
    run bash -c 'source "$1"; bootstrap_verify_nix' bash "$ROOT/ops/lib/bootstrap-nix.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"daemon version does not match"* ]]
    export DAEMON=
    run bash -c 'source "$1"; bootstrap_verify_nix' bash "$ROOT/ops/lib/bootstrap-nix.sh"
    [ "$status" -eq 1 ]
    [[ "$output" == *"error: cannot connect to the daemon"* ]]
    export CLIENT='nix (Nix) 2.34.5'
    run bash -c 'source "$1"; bootstrap_verify_nix' bash "$ROOT/ops/lib/bootstrap-nix.sh"
    [ "$status" -ne 0 ]
    [[ "$output" == *"expected Determinate Nix"* ]]
}

@test "release binds the build and JSON evidence to one clean source and rejects dirty input" {
    mkdir -p "$BATS_TEST_TMPDIR/repo/nix/selection"
    cd "$BATS_TEST_TMPDIR/repo"
    git init -q
    printf '{}\n' >nix/flake.lock
    : >nix/selection/selection.toml
    git add nix
    git -c user.email=fixture@example.invalid -c user.name=fixture commit -qm fixture
    revision="$(git rev-parse HEAD)"
    lock="$(sha256sum nix/flake.lock | cut -d ' ' -f1)"
    selection="$(git rev-parse HEAD:nix/selection)"
    cat >"$STUB/nix" <<'STUB'
#!/usr/bin/env bash
[[ "$*" == "build --no-update-lock-file --no-write-lock-file --option pure-eval true --no-link --json git+file:.?rev=$REVISION&dir=nix#homeConfigurations.linux-desktop.activationPackage" ]] || exit 2
printf '[{"drvPath":"/nix/store/fixture.drv","outputs":{"out":"/nix/store/fixture"}}]\n'
STUB
    cat >"$STUB/uname" <<'STUB'
#!/usr/bin/env bash
case "$1" in -s) echo Linux ;; -m) echo x86_64 ;; esac
STUB
    chmod +x "$STUB/nix" "$STUB/uname"
    export REVISION="$revision"
    run --separate-stderr bash "$ROOT/ops/ci-release.sh" linux-desktop
    [ "$status" -eq 0 ]
    jq -e --arg rev "$revision" --arg lock "$lock" --arg selection "$selection" '
      .revision == $rev and .lockSha256 == $lock and .selectionTree == $selection and
      .configurationOverrides == {} and .target == "linux-desktop" and
      .builds[0].outputs.out == "/nix/store/fixture" and .deployedClosure == null' <<<"$output"
    printf 'dirty\n' >nix/selection/selection.toml
    run bash "$ROOT/ops/ci-release.sh" linux-desktop
    [ "$status" -ne 0 ]
    [[ "$output" == *"requires a clean checkout"* ]]
}

@test "deployment evidence keeps staged, running and booted identities separate" {
    fixture="$BATS_TEST_TMPDIR/fixture"
    mkdir -p "$fixture/ops/niri" "$fixture/nix/selection"
    cp "$ROOT/ops/niri/deployment-state.sh" "$fixture/ops/niri/"
    printf '{}\n' >"$fixture/nix/flake.lock"
    touch "$fixture/nix/selection/selection.toml"
    git -C "$fixture" init -q
    git -C "$fixture" add .
    git -C "$fixture" -c user.email=fixture@example.invalid -c user.name=fixture commit -qm fixture
    export BUILT=/nix/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-nixos-system-fixture
    receipt="$BATS_TEST_TMPDIR/release.json"
    jq -n --arg rev "$(git -C "$fixture" rev-parse HEAD)" \
        --arg tree "$(git -C "$fixture" rev-parse 'HEAD^{tree}')" \
        --arg selection "$(git -C "$fixture" rev-parse HEAD:nix/selection)" \
        --arg lock "$(sha256sum "$fixture/nix/flake.lock" | cut -d ' ' -f1)" \
        --arg built "$BUILT" '
        {schema: 1, system: "x86_64-linux", configurationOverrides: {}, target: "linux-niri",
         storage: "ext4", revision: $rev, sourceTree: $tree, selectionTree: $selection, lockSha256: $lock,
         builds: [{attribute: "nixosConfigurations.linux-niri.config.system.build.toplevel",
                   result: "PASS", outputs: {out: $built}}]}' >"$receipt"
    cat >"$STUB/readlink" <<'STUB'
#!/usr/bin/env bash
case "$2" in
    /nix/var/nix/profiles/system) printf '%s\n' "$BUILT" ;;
    /run/current-system) printf '/nix/store/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb-runtime\n' ;;
    *) exit 1 ;;
esac
STUB
    chmod +x "$STUB/readlink"
    run bash "$fixture/ops/niri/deployment-state.sh" "$receipt"
    [ "$status" -eq 0 ]
    jq -e --arg built "$BUILT" '
        .checkoutMatchesRelease and .builtClosure == $built and
        .staged == {closure: $built, match: "base"} and .running.match == "different" and
        .booted == {closure: null, match: "unavailable"}' <<<"$output"
    touch "$fixture/untracked"
    run bash "$fixture/ops/niri/deployment-state.sh" "$receipt"
    [ "$status" -eq 0 ]
    jq -e '.checkoutMatchesRelease == false' <<<"$output"
    jq '.storage = "btrfs"' "$receipt" >"$receipt.bad"
    run bash "$fixture/ops/niri/deployment-state.sh" "$receipt.bad"
    [ "$status" -ne 0 ]
    cat "$receipt" "$receipt" >"$receipt.bad"
    run bash "$fixture/ops/niri/deployment-state.sh" "$receipt.bad"
    [ "$status" -ne 0 ]
}
