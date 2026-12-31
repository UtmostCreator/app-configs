#!/usr/bin/env bats
# bats file_tags=component:niri,risk:critical,niri-trial
# TODO(niri-trial): pending test and removal, see T-0032.
# Exercise the staged update against a temporary profile and modeled boot
# entries. No command may touch systemd-boot, EFI variables or a real profile.
# `run` switches errexit off, so a step that fails would not stop the function
# as it does in the real command. This runs it with the script's own options.
strict() { (set -euo pipefail; "$@"); }

# The marker of the computer that runs the tests must not decide them (seen on
# a Btrfs Niri laptop on 2026-12-30). Call it again after sourcing the script.
# running_profile changes the answer.
isolate_storage() {
    eval "closure_$(declare -f storage_output)"
    # Not running_output: main has a local variable of that name.
    storage_output() {
        if [[ -z $1 ]]; then echo linux-niri; else closure_storage_output "$1"; fi
    }
}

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
    isolate_storage
    # A function wins over the program, also after the script is sourced again.
    # It records the call and runs the command, so the mocks below still apply.
    systemd-inhibit() {
        [[ "$1" == --what=sleep:idle:handle-lid-switch ]] || return 2
        shift 3
        printf '%s\n' "$1" >> "$BATS_TEST_TMPDIR/kept-awake"
        "$@"
    }
    # The update log of a run belongs in the test folder, not in HOME.
    export SYS_UPDATE_STATE_DIR="$BATS_TEST_TMPDIR/state"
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
        # "preferred" wins over "default" and decides what starts next. The
        # history holds it; the entry to fall back to is kept apart.
        case "$1 $2 $3" in
            "bootctl --esp-path=/boot set-default") printf '%s\n' "$4" >"$fixture/fallback" ;;
            "bootctl --esp-path=/boot set-preferred")
                printf '%s\n' "$4" >>"$history"
                printf '%s\n' "$4" >"$default"
                ;;
            *) return 2 ;;
        esac
    }
}

@test "an integrated update builds the pinned revision and retains its GPU variant across generation IDs" {
    [[ "$(variant_of "$old" "$old-nv")" == nvidia-open ]]
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Staged generation 2 (nvidia-open)"* ]]
    [ "$(cat "$history")" = $'nixos-old.conf\nstaged\nnixos-new-nv.conf' ]
    # A failed start falls back to the system that ran during the update.
    [ "$(cat "$fixture/fallback")" = nixos-old.conf ]
    # Sleep and the lid are held off for the build and for the boot-file write.
    [ "$(cat "$BATS_TEST_TMPDIR/kept-awake")" = $'nix\nnixos-rebuild' ]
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
    [[ "$output" == *"Nothing was changed."*"set-preferred @current"*"sys-update --apply"* ]]
    [ ! -s "$history" ]
    echo nixos-old.conf >"$default"
    failed_lookup=1
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Staging incomplete"* ]]
    [ "$(cat "$default")" = nixos-old.conf ]
    [ "$(cat "$history")" = $'nixos-old.conf\nstaged' ]
}

@test "sys-update --apply: a new installation has the plain variant as default -> the running variant is pinned and staged" {
    entries() {
        jq -nc --arg old "$old-nv/init" --arg new "$candidate-nv/init" --arg default "$(cat "$default")" --arg version "${plain_version:-1}" --arg other "${other_init:-$old/init}" '
          [{id:"nixos-plain.conf", options:("init="+$other), version:$version},
           {id:"nixos-old.conf", options:("init="+$old), version:"1", isSelected:true},
           {id:"nixos-new-nv.conf", options:("init="+$new), version:"2"}]
          | map(.isDefault = (.id == $default))'
    }
    echo nixos-plain.conf >"$default"
    # The plain variant of another generation is a choice of the owner.
    plain_version=7
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *"Selected and default boot entries differ"* ]]
    [ ! -s "$history" ]
    plain_version=1
    # So is another variant of this generation.
    other_init="$old-other/init"
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [ ! -s "$history" ]
    other_init=""
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 0 ]
    [ "$(cat "$history")" = $'nixos-old.conf\nstaged\nnixos-new-nv.conf' ]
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

# After three failed starts systemd-boot runs the earlier system again, while
# the failed one is still the profile. tries: what is left of its entry.
fallback_fixture() {
    failed="$fixture/base-failed"
    mkdir -p "$failed/specialisation" "$failed-nv"
    touch "$failed/init" "$failed-nv/init"
    chmod +x "$failed/init" "$failed-nv/init"
    ln -s "$failed-nv" "$failed/specialisation/nvidia-open"
    ln -s "$failed" "$profile-2-link"
    ln -sfn system-2-link "$profile"
    nixos-rebuild() {
        echo staged >>"$history"
        ln -s "$candidate" "$profile-3-link"
        ln -sfn system-3-link "$profile"
    }
    # bootctl puts the counter in the path. EFI choices use the stable id.
    entries() {
        jq -nc --arg old "$old-nv/init" --arg failed "$failed-nv/init" --arg new "$candidate-nv/init" \
          --arg default "$(cat "$default")" --argjson tries "$tries" '
          [{id:"nixos-old.conf", path:"/boot/loader/entries/nixos-old.conf",
            options:("init="+$old), version:"1", isSelected:true, triesLeft:null},
           {id:"nixos-failed.conf", path:"/boot/loader/entries/nixos-failed+\($tries)-\(3-$tries).conf",
            options:("init="+$failed), version:"2", triesLeft:$tries},
           {id:"nixos-new-nv.conf", path:"/boot/loader/entries/nixos-new-nv+3.conf",
            options:("init="+$new), version:"3", triesLeft:3}]
          | map(.isDefault = (.id == $default))'
    }
}

@test "sys-update: the staged system failed to start -> a corrected build replaces it, an untried one is kept" {
    tries=2
    fallback_fixture
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *"A different system is already staged"* ]]
    [ ! -s "$history" ]
    tries=0
    # bootctl goes on naming the skipped entry as the default.
    echo nixos-failed.conf >"$default"
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 0 ]
    [[ "$output" == *"Generation 2 failed to start. This build replaces it."* ]]
    [ "$(cat "$history")" = $'nixos-old.conf\nstaged\nnixos-new-nv.conf' ]
}

@test "sys-update: the same build again after three failed starts -> refused, the working system stays selected" {
    tries=0
    fallback_fixture
    candidate="$failed"
    echo nixos-failed.conf >"$default"
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *"already failed to start three times"* ]]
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

@test "sys-update --apply: the build fails -> FAIL, and the system and the boot entries stay" {
    nix() { echo 'error: builder failed' >&2; return 1; }
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *'error: builder failed'*'FAIL  '*'Nothing was changed.'* ]] || { echo "$output"; return 1; }
    [ ! -s "$history" ]
    [ "$(readlink "$profile")" = system-1-link ]
    [ "$(cat "$default")" = nixos-old.conf ]
}

# The build is long, so nobody may be there when sudo asks (seen on 2026-12-30).
@test "sys-update --apply: sudo gets no password -> FAIL says whether something changed and how to go on" {
    eval "model_$(declare -f entries)"
    entries() {
        [[ ! -e "$fixture/no-password" ]] || { echo 'sudo: timed out reading password' >&2; return 1; }
        model_entries
    }
    touch "$fixture/no-password"
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *'timed out'*'FAIL  '*'Nothing was changed.'*'sys-update --apply'* ]] || { echo "$output"; return 1; }
    [ ! -s "$history" ]
    [ "$(readlink "$profile")" = system-1-link ]
    # After the new system is staged it must not say that nothing changed.
    rm "$fixture/no-password"
    eval "model_$(declare -f nixos-rebuild)"
    nixos-rebuild() { model_nixos-rebuild "$@"; touch "$fixture/no-password"; }
    run strict stage_update "$fixture" "$old" nvidia-open "$old-nv" 1 "$profile"
    [ "$status" -eq 1 ]
    [[ "$output" == *'FAIL  Staging incomplete'* && "$output" != *'Nothing was changed'* ]] || { echo "$output"; return 1; }
    [ "$(cat "$default")" = nixos-old.conf ]
}

@test "sys-update rollback: the boot choice cannot be written -> FAIL, never a silent stop" {
    rollback_fixture
    source "$fixture/maintenance.sh"
    sudo() { return 1; }
    rollback_refused 'FAIL  '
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

# The user setup as niri-setup leaves it: every probe answers "done".
user_setup_fixture() {
    dispatch_fixture
    local repo="$fixture/home/Projects/app-configs" tool
    mkdir -p "$fixture/booted-system/sw/bin"
    printf '#!/usr/bin/env bash\necho revision\n' > "$fixture/booted-system/sw/bin/nixos-version"
    printf '#!/usr/bin/env bash\necho "RESULT  system"\nexit "${VERIFY_RC:-0}"\n' > "$fixture/bin/app-configs-verify-first-boot"
    printf '#!/usr/bin/env bash\nexit "${HOOKS_RC:-0}"\n' > "$repo/ops/install-git-hooks.sh"
    printf '#!/usr/bin/env bash\necho private-probe-output\nexit "${QMD_RC:-0}"\n' > "$repo/ops/install-qmd.sh"
    cp "$project/ops/vscode-extensions.sh" "$repo/ops/"
    mkdir "$repo/ops/lib"
    cp "$project"/ops/lib/{chezmoi-source,yours}.sh "$repo/ops/lib/"
    printf '#!/usr/bin/env bash\ncase "$*" in *verify) exit "${VERIFY_DOTFILES_RC:-0}" ;; *status*) echo " M private-file"; exit "${STATUS_RC:-0}" ;; *) exit 1 ;; esac\n' > "$fixture/bin/chezmoi"
    printf '#!/usr/bin/env bash\necho private-probe-output\ncase "$2" in status) exit "${GH_RC:-0}" ;; token) exit "${GH_TOKEN_RC:-1}" ;; *) exit 2 ;; esac\n' > "$fixture/bin/gh"
    printf '#!/usr/bin/env bash\necho "${EXTENSIONS-}"\nexit "${CODE_RC:-0}"\n' > "$fixture/bin/code"
    chmod +x "$fixture"/bin/* "$fixture/booted-system/sw/bin/nixos-version"
    EXTENSIONS="$(sed -n '/^extensions=(/,/^)/p' "$project/ops/vscode-extensions.sh" | sed '1d;$d;s/^ *//')"
    export EXTENSIONS HOST_PROFILE=linux-cli NIRI_SOCKET=/fixture
}

@test "sys-readiness: the user setup is reported as done, open or not checked, required apart from optional" {
    user_setup_fixture
    maintain readiness
    [ "$status" -eq 0 ]
    [ "$output" = $'RESULT  system\nPASS  User setup, done: dotfiles, Git hooks, QMD, VS Code extensions, GitHub login' ]

    QMD_RC=1 HOOKS_RC=1 VERIFY_DOTFILES_RC=1 maintain readiness
    [ "$status" -eq 0 ]
    [[ "$output" == *"WARN  User setup, required and still open: dotfiles, Git hooks, QMD. Run: niri-setup"* ]]
    [[ "$output" == *"done: VS Code extensions, GitHub login"* && "$output" != *optional* ]]

    GH_RC=1 EXTENSIONS='' maintain readiness
    [ "$status" -eq 0 ]
    [[ "$output" == *"PASS  User setup, done: dotfiles, Git hooks, QMD"* ]]
    [[ "$output" == *"INFO  User setup, optional and still open: VS Code extensions, GitHub login. Run: niri-setup"* ]]
    [[ "$output" != *private* ]]
}

@test "sys-readiness: a user setup step that could not be checked is never reported as done or open" {
    user_setup_fixture
    # chezmoi fails, a check is missing, code fails, and gh has a login but no network.
    rm "$fixture/home/Projects/app-configs/ops/install-qmd.sh"
    VERIFY_DOTFILES_RC=1 STATUS_RC=1 CODE_RC=1 GH_RC=1 GH_TOKEN_RC=0 maintain readiness
    [ "$status" -eq 0 ]
    [[ "$output" == *"UNKNOWN  User setup, not checked: dotfiles, QMD, VS Code extensions, GitHub login"* ]]
    [[ "$output" == *"done: Git hooks"$'\n'* && "$output" != *"still open"* && "$output" != *private* ]]

    unset NIRI_SOCKET
    rm -r "$fixture/home/Projects/app-configs/ops"
    maintain readiness
    [[ "$output" == *"UNKNOWN  User setup, not checked: dotfiles, Git hooks, QMD, VS Code extensions"* ]]
    [[ "$output" == *"INFO  The desktop was not checked: run sys-readiness inside Niri"* ]]
}

@test "sys-readiness: a failed system check keeps its exit status, whatever the user setup says" {
    user_setup_fixture
    VERIFY_RC=1 maintain readiness
    [ "$status" -eq 1 ]
    [[ "$output" == *"PASS  User setup, done: "* ]]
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
    isolate_storage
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
        case "$1 $2 $3" in
            "bootctl --esp-path=/boot set-default") ;;
            "bootctl --esp-path=/boot set-preferred") printf '%s\n' "$4" >"$default" ;;
            *) return 2 ;;
        esac
    }
    run strict main update --apply
    [ "$status" -eq 0 ]
    [[ "$output" == *"Staged generation 4 (nvidia-open)"*"sys-update rollback 3"* ]]
    # sys-update-log reads this folder: the run leaves one private log with its result.
    logs=("$SYS_UPDATE_STATE_DIR/runs/"*.log)
    [ "${#logs[@]}" -eq 1 ]
    [ "$(stat -c %a "${logs[0]}")" = 600 ]
    grep -q 'Staged generation 4' "${logs[0]}"
    [ "$(cat "$default")" = nixos-new-nv.conf ]
}

@test "sys-update rollback: the log folder cannot be written -> a warning, and the rollback still works" {
    rollback_fixture
    source "$fixture/maintenance.sh"
    isolate_storage
    touch "$BATS_TEST_TMPDIR/a-file"
    export SYS_UPDATE_STATE_DIR="$BATS_TEST_TMPDIR/a-file/state"
    run strict main update rollback 2
    [ "$status" -eq 0 ] || { echo "$output"; return 1; }
    [[ "$output" == *"WARN  This run has no log: "*"selected for the next boot only"* ]]
}

# ── sys-update --upgrade: newer pinned versions, committed only when they build ──

upgrade_fixture() {
    repo="$fixture/repo"
    git init -q -b main "$repo"
    mkdir "$repo/nix"
    echo old > "$repo/nix/flake.lock"
    git -C "$repo" add nix/flake.lock
    git -C "$repo" -c user.name=t -c user.email=t@example.test commit -q -m lock
    git -C "$repo" config user.name t
    git -C "$repo" config user.email t@example.test
    source "$script"
    isolate_storage
    nix() {
        case "$1 $2" in
            'flake update') [[ ${fetch:-ok} == ok ]] || return 1; echo "${new_lock:-new}" > "$repo/nix/flake.lock" ;;
            'build '*) [[ ${builds:-yes} == yes ]] || return 1; echo "$fixture/base-new" ;;
            'store diff-closures') echo 'hello: 1.0 -> 1.1' ;;
            *) return 2 ;;
        esac
    }
}

@test "sys-update --upgrade: newer versions that build are committed alone, and nothing is installed" {
    upgrade_fixture
    run strict upgrade_lock "$repo" "$old"
    [ "$status" -eq 0 ]
    [[ "$output" == *'hello: 1.0 -> 1.1'* ]]
    [[ "$output" == *'Nothing is installed yet.'*'sys-update --apply'* ]]
    [ "$(git -C "$repo" log --format=%s -1)" = 'chore(nix): update flake.lock' ]
    [ "$(git -C "$repo" show --stat --format= HEAD | grep -c 'nix/flake.lock')" -eq 1 ]
    [ -z "$(git -C "$repo" status --porcelain)" ]
    [ ! -s "$history" ]
}

@test "sys-update --upgrade: a failed fetch or build puts the lock file back and commits nothing" {
    upgrade_fixture
    for case in fetch=no builds=no; do
        local "${case?}"
        run strict upgrade_lock "$repo" "$old"
        [ "$status" -eq 1 ]
        [[ "$output" == *'The lock file was put back; nothing else was changed.'* ]]
        [ "$(cat "$repo/nix/flake.lock")" = old ]
        [ "$(git -C "$repo" rev-list --count HEAD)" -eq 1 ]
        [ -z "$(git -C "$repo" status --porcelain)" ]
        unset fetch builds
    done
}

@test "sys-update --upgrade: nothing newer, a dirty checkout or another branch changes nothing" {
    upgrade_fixture
    new_lock=old run strict upgrade_lock "$repo" "$old"
    [ "$status" -eq 0 ]
    [[ "$output" == *'already the newest. Nothing was changed.'* ]]
    echo edit > "$repo/note"
    run strict upgrade_lock "$repo" "$old"
    [ "$status" -eq 1 ]
    [[ "$output" == *'The checkout has changes. Nothing was changed.'* ]]
    [ "$(cat "$repo/nix/flake.lock")" = old ]
    rm "$repo/note"
    git -C "$repo" switch -q -c topic
    run strict upgrade_lock "$repo" "$old"
    [ "$status" -eq 1 ]
    [[ "$output" == *'Switch the checkout to main first.'* ]]
    [ "$(git -C "$repo" rev-list --count HEAD)" -eq 1 ]
}

@test "sys-update --upgrade: the checkout moves during the build, or the commit fails -> lock put back, no PASS" {
    upgrade_fixture
    package_changes() { git -C "$repo" commit -q --allow-empty -m other; }
    run strict upgrade_lock "$repo" "$old"
    [ "$status" -eq 1 ]
    [[ "$output" == *'The checkout changed during the build. The lock file was put back'* ]]
    [ "$(cat "$repo/nix/flake.lock")" = old ]
    package_changes() { :; }
    printf '#!/bin/sh\nexit 1\n' > "$repo/.git/hooks/pre-commit"
    chmod +x "$repo/.git/hooks/pre-commit"
    run strict upgrade_lock "$repo" "$old"
    [ "$status" -eq 1 ]
    [[ "$output" == *'The lock file could not be committed. It was put back'* ]]
    [[ "$output" != *PASS* ]]
    [ "$(cat "$repo/nix/flake.lock")" = old ]
    [ -z "$(git -C "$repo" status --porcelain)" ]
}

@test "sys-update --upgrade --dry-run: says what it would do and changes nothing" {
    dispatch_fixture
    maintain update --upgrade --dry-run
    [ "$status" -eq 0 ]
    [[ "$output" == *'Would fetch newer pinned versions'*'Dry run: nothing was changed.'* ]]
    [ ! -e "$fixture/acted" ]
}
