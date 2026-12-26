#!/usr/bin/env bats
# bats file_tags=component:niri,risk:critical,niri-trial
# TODO(niri-trial): pending test and removal, see T-0032.
# Exercise the staged update against a temporary profile and modeled boot
# entries. No command may touch systemd-boot, EFI variables or a real profile.
# `run` switches errexit off, so a step that fails would not stop the function
# as it does in the real command. This runs it with the script's own options.
strict() { (set -euo pipefail; "$@"); }

setup() {
    project="$(cd "$BATS_TEST_DIRNAME/../.." && pwd)"
    script="$project/nix/hosts/linux-niri/maintenance.sh"
    source "$script"
    fixture="$BATS_TEST_TMPDIR/profiles"
    mkdir -p "$fixture"
    old="$fixture/base-old"
    candidate="$fixture/base-new"
    profile="$fixture/system"
    history="$fixture/history"
    default="$fixture/default"
    printf 'nixos-old.conf\n' >"$default"
    touch "$history"
    for path in "$old" "$candidate"; do
        mkdir -p "$path/specialisation" "$path-nv"
        touch "$path/init" "$path-nv/init"
        chmod +x "$path/init" "$path-nv/init"
        ln -s "$path-nv" "$path/specialisation/nvidia-open"
    done
    ln -s "$old" "$profile-1-link"
    ln -s system-1-link "$profile"
    boot_free_mib() { echo "${boot_free-900}"; }
    clean_revision() { echo 1111111111111111111111111111111111111111; }
    app-configs-verify-first-boot() {
        [[ "$1" == --storage-only && ${unhealthy:-0} == 0 ]]
    }
    nix() {
        [[ "$*" == *"--no-update-lock-file"* && "$*" == *"--no-write-lock-file"* &&
            "$*" == *"rev=111111"* ]] || return 2
        echo "$candidate"
    }
    nixos-rebuild() {
        [[ "$(cat "$default")" == nixos-old.conf && "$1" == boot && "$*" == *"--sudo"* &&
            "$*" == *"--no-update-lock-file"* && "$*" == *"--no-write-lock-file"* ]] || return 2
        echo staged >> "$history"
        ln -s "$candidate" "$profile-2-link"
        ln -sfn system-2-link "$profile"
    }
    entries() {
        jq -nc --arg old "$old-nv/init" --arg new "$candidate-nv/init" --arg base "$candidate/init" \
          --arg default "$(cat "$default")" --arg failure "${failed_lookup:-0}" '
          [{id:"nixos-old.conf", options:("init="+$old), version:"1", isSelected:true},
           {id:"nixos-new-base.conf", options:("init="+$base), version:"2"}] +
          (if $failure == "1" then [] else
           [{id:"nixos-new-nv.conf", options:("init="+$new), version:"2"}] end)
          | map(.isDefault = (.id == $default))'
    }
    sudo() {
        [[ "$1 $2 $3" == "bootctl --esp-path=/boot set-default" ]] || return 2
        printf '%s\n' "$4" >>"$history"
        printf '%s\n' "$4" >"$default"
    }
}

@test "an integrated update builds the pinned revision and retains its GPU variant across generation IDs" {
    [[ "$(variant_of "$old" "$old-nv")" == nvidia-open ]]
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Staged generation 2 (nvidia-open)"* ]]
    [ "$(cat "$history")" = $'nixos-old.conf\nstaged\nnixos-new-nv.conf' ]
}

@test "missing the desired GPU variant refuses staging before any EFI mutation" {
    unlink "$candidate/specialisation/nvidia-open"
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Candidate lacks the booted specialisation"* ]]
    [ ! -s "$history" ]
}

@test "staging refuses an unverified old default and a post-stage lookup failure keeps the old default" {
    echo other.conf >"$default"
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Selected and default boot entries differ"* ]]
    [ ! -s "$history" ]
    echo nixos-old.conf >"$default"
    failed_lookup=1
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Staging incomplete"* ]]
    [ "$(cat "$default")" = nixos-old.conf ]
    [ "$(cat "$history")" = $'nixos-old.conf\nstaged' ]
}

@test "base and rollback variants resolve by exact generation and init, and reject ambiguity" {
    [ -z "$(variant_of "$old" "$old")" ]
    [ "$(variant_system "$profile-1-link" nvidia-open)" = "$old-nv" ]
    run strict variant_of "$old" "$candidate"
    [ "$status" -ne 0 ]
    run strict entry_id /store/foo 3 <<< '[{"id":"nixos-a.conf","version":"30","options":"init=/store/foo/init"},{"id":"nixos-b.conf","version":"3","options":"init=/store/foobar/init"}]'
    [ "$status" -ne 0 ]
    run strict entry_id /store/foo 3 <<< '[{"id":"nixos-a.conf","version":"3","options":"init=/store/foo/init"},{"id":"nixos-b.conf","version":"3","options":"init=/store/foo/init"}]'
    [ "$status" -ne 0 ]
}

@test "a dirty checkout is refused before staging" {
    repo="$BATS_TEST_TMPDIR/checkout"
    git init -q "$repo"
    git -C "$repo" -c user.email=test@example.invalid -c user.name=Test commit -qm init --allow-empty
    touch "$repo/unreviewed"
    unset -f clean_revision
    source "$script"
    run strict clean_revision "$repo"
    [ "$status" -ne 0 ]
    [[ "$output" == *"Review and commit"* ]]
}

@test "a failed storage gate stops the update before building or changing the boot entry" {
    unhealthy=1
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -ne 0 ]
    [[ "$output" == *"Storage verification failed"* ]]
    [ ! -s "$history" ]
}

@test "retry after incomplete entry selection resumes the exact staged build without replacing its generation" {
    failed_lookup=1
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -ne 0 ]
    failed_lookup=0
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 0 ]
    [ "$(cat "$history")" = $'nixos-old.conf\nstaged\nnixos-new-nv.conf' ]
}

@test "a different pending generation blocks staging another update" {
    mkdir "$fixture/unrelated"
    ln -s "$fixture/unrelated" "$profile-2-link"
    ln -sfn system-2-link "$profile"
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *"A different system is already staged"* ]]
    [ ! -s "$history" ]
}

# Storage profiles (ADR-0051): the running system's marker selects the flake
# output, and a candidate of the other profile is refused before any change.
running_profile() {
    # Keep the shipped function once; a second call must not wrap the wrapper.
    declare -F closure_storage_output >/dev/null || eval "closure_$(declare -f storage_output)"
    running_output=$1
    storage_output() {
        if [[ -z $1 ]]; then
            [[ $running_output != invalid ]] || return 1
            echo "$running_output"
        else
            closure_storage_output "$1"
        fi
    }
    nix() {
        printf '%s\n' "$*" >> "$fixture/nix-calls"
        echo "$candidate"
    }
    nixos-rebuild() {
        printf '%s\n' "$*" >> "$fixture/rebuild-calls"
        echo staged >> "$history"
        ln -s "$candidate" "$profile-2-link"
        ln -sfn system-2-link "$profile"
    }
}

@test "a Btrfs system builds and stages only the Btrfs flake output" {
    running_profile linux-niri-btrfs
    mkdir -p "$candidate/etc/app-configs"
    echo btrfs > "$candidate/etc/app-configs/storage-profile"
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 0 ]
    grep -Fq '#nixosConfigurations.linux-niri-btrfs.config.system.build.toplevel' "$fixture/nix-calls"
    grep -Eq '#linux-niri-btrfs$' "$fixture/rebuild-calls"
}

@test "an ext4 system keeps building the ext4 flake output" {
    running_profile linux-niri
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 0 ]
    grep -Fq '#nixosConfigurations.linux-niri.config.system.build.toplevel' "$fixture/nix-calls"
    grep -Eq '#linux-niri$' "$fixture/rebuild-calls"
}

@test "a candidate of the other storage profile is refused before any privileged change" {
    running_profile linux-niri-btrfs
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -ne 0 ]
    [[ "$output" == *'another storage profile'* ]]
    [ ! -s "$history" ]
    running_profile linux-niri
    mkdir -p "$candidate/etc/app-configs"
    echo btrfs > "$candidate/etc/app-configs/storage-profile"
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -ne 0 ]
    [[ "$output" == *'another storage profile'* ]]
    [ ! -s "$history" ]
}

@test "an unknown storage marker stops the update before building" {
    running_profile invalid
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -ne 0 ]
    [ ! -e "$fixture/nix-calls" ]
    [ ! -s "$history" ]
    [[ "$(storage_output "$candidate")" == linux-niri ]]
    mkdir -p "$candidate/etc/app-configs"
    echo zfs > "$candidate/etc/app-configs/storage-profile"
    run strict closure_storage_output "$candidate"
    [ "$status" -ne 0 ]
}

rollback_fixture() {
    ln -s "$candidate" "$profile-2-link"
    ln -s "$old-nv" "$fixture/booted-system"
    mkdir -p "$fixture/etc/app-configs" "$fixture/runtime"
    touch "$fixture/etc/app-configs/linux-niri"
    export XDG_RUNTIME_DIR="$fixture/runtime"
    # Run the normal dispatch with the system paths redirected to the fixture.
    sed -e "s|/nix/var/nix/profiles/system|$profile|g" \
        -e "s|/run/booted-system|$fixture/booted-system|g" \
        -e "/local marker=/!s|/etc/app-configs/|$fixture/etc/app-configs/|g" \
        -e '/^entries() /d' \
        "$script" > "$fixture/maintenance.sh"
    sudo() {
        printf '%s %s\n' "$3" "$4" >> "$history"
        [[ "$1 $2 $3" == "bootctl --esp-path=/boot set-oneshot" ]]
    }
}

write_profile_marker() {
    mkdir -p "$1/etc/app-configs"
    printf '%s\n' "$2" > "$1/etc/app-configs/storage-profile"
}

rollback_refused() {
    run strict main update rollback 2
    [ "$status" -ne 0 ]
    [[ "$output" == *"$1"* ]]
    [ ! -s "$history" ]
    [ "$(cat "$default")" = nixos-old.conf ]
}

@test "rollback refuses ext4 to Btrfs before choosing an EFI entry" {
    rollback_fixture
    source "$fixture/maintenance.sh"
    write_profile_marker "$candidate" btrfs
    write_profile_marker "$candidate-nv" btrfs
    rollback_refused 'another storage profile'
}

@test "rollback refuses Btrfs to ext4 before choosing an EFI entry" {
    rollback_fixture
    source "$fixture/maintenance.sh"
    write_profile_marker "$old" btrfs
    write_profile_marker "$old-nv" btrfs
    rollback_refused 'another storage profile'
}

@test "rollback refuses an invalid storage marker on either side before choosing an EFI entry" {
    rollback_fixture
    source "$fixture/maintenance.sh"
    write_profile_marker "$old-nv" zfs
    rollback_refused 'Unknown storage profile'
    rm "$old-nv/etc/app-configs/storage-profile"
    write_profile_marker "$candidate-nv" zfs
    rollback_refused 'Unknown storage profile'
}

@test "same-profile rollback uses the booted GPU variant and changes only the one-shot entry" {
    rollback_fixture
    source "$fixture/maintenance.sh"
    run strict main update rollback 2
    [ "$status" -eq 0 ]
    [[ "$output" == *"Generation 2 (nvidia-open) selected"* ]]
    [ "$(cat "$history")" = 'set-oneshot nixos-new-nv.conf' ]
    [ "$(cat "$default")" = nixos-old.conf ]
}

@test "an update stops before building when /boot is nearly full or unreadable" {
    nix() { echo built >>"$history"; return 1; }
    for boot_free in 199 '' broken; do
        run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
        [ "$status" -ne 0 ]
        [[ "$output" == *"/boot"*"Nothing was changed"* ]]
        [ ! -s "$history" ]
    done
    # Exactly 200 is enough: the build is reached.
    boot_free=200
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$(cat "$history")" = built ]
    [[ "$output" != *"/boot"* ]]
}

@test "sys-update: the working boot entry cannot be pinned -> nothing is staged" {
    sudo() { return 1; }
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Could not preserve the working boot entry"* ]]
    [ ! -s "$history" ]
    [ "$(readlink "$profile")" = system-1-link ]
}

@test "sys-update rollback: the storage check fails -> no boot entry is chosen" {
    rollback_fixture
    source "$fixture/maintenance.sh"
    unhealthy=1
    rollback_refused 'Storage verification failed'
}

# The normal dispatch in a child bash, with the system paths redirected to the
# fixture. Every command that could change something records itself instead.
dispatch_fixture() {
    mkdir -p "$fixture/etc/app-configs" "$fixture/home/Projects/app-configs/ops"
    touch "$fixture/etc/app-configs/linux-niri"
    printf 'echo "cleanup.sh $*" >> "%s/acted"\n' "$fixture" \
        > "$fixture/home/Projects/app-configs/ops/cleanup.sh"
    sed -e "s|/nix/var/nix/profiles/system|$profile|g" \
        -e "s|/run/booted-system|$fixture/booted-system|g" \
        -e "/local marker=/!s|/etc/app-configs/|$fixture/etc/app-configs/|g" \
        "$script" > "$fixture/maintenance.sh"
    ln -s "$old-nv" "$fixture/booted-system"
    printf 'echo "install.sh $*" >> "%s/acted"\n' "$fixture" \
        > "$fixture/home/Projects/app-configs/ops/install.sh"
    git init -q "$fixture/home/Projects/app-configs"
    mkdir -p "$fixture/bin" "$fixture/runtime"
    local tool
    for tool in sudo nix nixos-rebuild flock app-configs-verify-first-boot; do
        printf '#!/usr/bin/env bash\necho "%s $*" >> "%s/acted"\n' "$tool" "$fixture" > "$fixture/bin/$tool"
        chmod +x "$fixture/bin/$tool"
    done
}

maintain() {
    run env HOME="$fixture/home" XDG_RUNTIME_DIR="$fixture/runtime" PATH="$fixture/bin:$PATH" \
        bash "$fixture/maintenance.sh" "$@"
}

@test "sys-cleanup --gc is refused with the reason and the next command, and runs nothing" {
    dispatch_fixture
    for args in '--gc' '--apply --gc' '--gc --apply' '--gc --yes'; do
        # shellcheck disable=SC2086
        maintain cleanup $args
        [ "$status" -eq 2 ]
        [ "$output" = $'FAIL  sys-cleanup  --gc could delete the only working system here\n      run: sys-cleanup' ]
        [ ! -e "$fixture/acted" ]
    done
}

@test "sys-update --dry-run wins over --apply in either order: no lock, build or EFI change" {
    dispatch_fixture
    for args in '--dry-run' '--apply --dry-run' '--dry-run --apply'; do
        # shellcheck disable=SC2086
        maintain update $args
        [ "$status" -eq 0 ]
        [[ "$output" == *"Booted system:"*"Dry run: nothing was changed."* ]]
        [ ! -e "$fixture/acted" ]
        [ ! -e "$fixture/runtime/app-configs-maintenance.lock" ]
    done
}

@test "sys-update rollback --dry-run names the generation and never selects it" {
    dispatch_fixture
    ln -s "$candidate" "$profile-2-link"
    for args in 'rollback 2 --dry-run' '--dry-run rollback 2' 'rollback --dry-run 2'; do
        # shellcheck disable=SC2086
        maintain update $args
        [ "$status" -eq 0 ]
        [[ "$output" == *"Would select generation 2 (nvidia-open) for the next boot."*"Dry run: nothing was changed."* ]]
        [ ! -e "$fixture/acted" ]
    done
    maintain update rollback 9 --dry-run
    [ "$status" -ne 0 ]
    [[ "$output" == *"Choose an existing numeric generation"* ]]
    [ ! -e "$fixture/acted" ]
}

@test "sys-cleanup --dry-run only reports, and --gc is still refused with it" {
    dispatch_fixture
    for args in '--dry-run' '--apply --dry-run' '--dry-run --apply'; do
        rm -f "$fixture/acted"
        # shellcheck disable=SC2086
        maintain cleanup $args
        [ "$status" -eq 0 ]
        [ "$(cat "$fixture/acted")" = 'cleanup.sh ' ]
    done
    rm "$fixture/acted"
    for args in '--gc --dry-run' '--dry-run --apply --gc'; do
        # shellcheck disable=SC2086
        maintain cleanup $args
        [ "$status" -eq 2 ]
        [ ! -e "$fixture/acted" ]
    done
}

@test "sys-install --dry-run still reaches the installer as a dry run, and the help names the flag" {
    dispatch_fixture
    maintain install --dry-run
    [ "$status" -eq 0 ]
    [ "$(cat "$fixture/acted")" = 'install.sh --host linux-niri --dry-run' ]
    maintain update --help
    [[ "$output" == *"sys-update"*"--dry-run"* ]]
}

@test "sys-update: another maintenance command holds the lock -> refused, nothing runs" {
    dispatch_fixture
    rm "$fixture/bin/flock"
    exec 7>"$fixture/runtime/app-configs-maintenance.lock"
    flock -n 7
    for args in '--apply' 'rollback 1'; do
        # shellcheck disable=SC2086
        maintain update $args
        [ "$status" -eq 1 ]
        [[ "$output" == *"Another Niri maintenance command is active"* ]]
        [ ! -e "$fixture/acted" ]
    done
}

@test "maintenance commands: a valid flag and an unknown one -> usage, nothing runs" {
    dispatch_fixture
    for args in 'update --apply --bogus' 'update rollback 1 --bogus' 'cleanup --apply --bogus' 'install --dry-run --bogus'; do
        # shellcheck disable=SC2086
        maintain $args
        [ "$status" -eq 2 ]
        [[ "$output" == *"sys-update --apply"* ]]
        [ ! -e "$fixture/acted" ]
    done
}

# nixos-rebuild moves the profile first and writes the boot entries second, so
# a failed second step leaves a staged generation that no entry can boot.
@test "sys-update --apply: the boot files could not be written -> the retry writes them and selects the update" {
    eval "model_$(declare -f entries)"
    entries() {
        local failed_lookup=1
        [[ ! -e "$fixture/written" ]] || failed_lookup=0
        model_entries
    }
    nixos-rebuild() {
        echo staged >> "$history"
        ln -sfn "$candidate" "$profile-2-link"
        ln -sfn system-2-link "$profile"
        [[ -e "$fixture/boot-writable" ]] || return 1
        touch "$fixture/written"
    }
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *"retry the same revision"* ]]
    [ "$(cat "$default")" = nixos-old.conf ]
    touch "$fixture/boot-writable"
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Staged generation 2 (nvidia-open)"* ]]
    [ "$(cat "$default")" = nixos-new-nv.conf ]
}

# The entry name is a hash that includes the change date of the store folder.
# `nix store optimise` (sys-cleanup --apply) moves that date, so the next
# rebuild replaces the entry of the working system by one with another name.
# bootctl still lists the old name, as reported by the loader, without options.
@test "sys-update: the rebuild renames the working entry, then staging fails -> the default is the renamed entry" {
    entries() {
        local renamed=0
        [[ ! -L "$profile-2-link" ]] || renamed=1
        jq -nc --arg old "$old-nv/init" --arg default "$(cat "$default")" --argjson renamed "$renamed" '
          (if $renamed == 1 then
             [{id:"nixos-renamed.conf", options:("init="+$old), version:"1"},
              {id:"nixos-old.conf", type:"loader", isReported:true, isSelected:true}]
           else [{id:"nixos-old.conf", options:("init="+$old), version:"1", isSelected:true}] end)
          | map(.isDefault = (.id == $default))'
    }
    nixos-rebuild() {
        ln -s "$candidate" "$profile-2-link"
        ln -sfn system-2-link "$profile"
        return "$rebuild_status"
    }
    for rebuild_status in 0 1; do
        rm -f "$profile-2-link"
        ln -sfn system-1-link "$profile"
        echo nixos-old.conf >"$default"
        run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
        [ "$status" -eq 1 ]
        [[ "$output" == *"Staging incomplete"* ]]
        [ "$(cat "$default")" = nixos-renamed.conf ]
    done
}

@test "sys-update --apply: the booted closure is also an older generation -> an unfinished update still resumes" {
    rollback_fixture
    source "$fixture/maintenance.sh"
    clean_revision() { echo 1111111111111111111111111111111111111111; }
    boot_free_mib() { echo 900; }
    # Generations 1 and 3 are the same system. 3 is booted and 4 is staged.
    ln -s "$old" "$profile-3-link"
    ln -s "$candidate" "$profile-4-link"
    ln -sfn system-4-link "$profile"
    entries() {
        jq -nc --arg old "$old-nv/init" --arg new "$candidate-nv/init" --arg default "$(cat "$default")" '
          [{id:"nixos-first.conf", options:("init="+$old), version:"1"},
           {id:"nixos-old.conf", options:("init="+$old), version:"3", isSelected:true},
           {id:"nixos-new-nv.conf", options:("init="+$new), version:"4"}]
          | map(.isDefault = (.id == $default))'
    }
    sudo() {
        [[ "$1 $2 $3" == "bootctl --esp-path=/boot set-default" ]] || return 2
        printf '%s\n' "$4" >"$default"
    }
    run strict main update --apply
    [ "$status" -eq 0 ]
    [[ "$output" == *"Staged generation 4 (nvidia-open)"*"sys-update rollback 3"* ]]
    [ "$(cat "$default")" = nixos-new-nv.conf ]
}
