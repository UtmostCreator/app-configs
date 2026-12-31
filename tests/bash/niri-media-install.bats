#!/usr/bin/env bats
# bats file_tags=component:niri,risk:critical,niri-trial
# TODO(niri-trial): pending test and removal, see T-0032.
# Disk identities and mount topology here are synthetic. An unexpected
# privileged operation is a test failure even if the installer handles it.
bats_require_minimum_version 1.5.0

setup() {
    installer_script="$BATS_TEST_DIRNAME/../../ops/niri/install.sh"
    export FORBIDDEN="$BATS_TEST_TMPDIR/unexpected-operation"
    mkdir "$BATS_TEST_TMPDIR/bin"
    cat > "$BATS_TEST_TMPDIR/bin/forbidden" <<'SH'
#!/usr/bin/env bash
printf '%s\n' "${0##*/}" >> "$FORBIDDEN"
exit 99
SH
    chmod 755 "$BATS_TEST_TMPDIR/bin/forbidden"
    for tool in sudo wipefs mkfs cryptsetup mount umount nixos-install nixos-enter poweroff; do
        ln -s forbidden "$BATS_TEST_TMPDIR/bin/$tool"
    done
    export PATH="$BATS_TEST_TMPDIR/bin:$PATH"
}

teardown() {
    [ ! -e "$FORBIDDEN" ]
}

# `run` switches errexit off, while main runs these functions with it on.
strict() { (set -euo pipefail; "$@"); }

load_installer() {
    source "$installer_script"
    scratch="$BATS_TEST_TMPDIR"
    log="$scratch/install.log"
    phase=fixture
    : > "$log"
}

disk_fixture() {
    installer=/dev/example-live
    disk=/dev/example-target
    target=/dev/disk/by-id/usb-example-complete-id
    selected_identity='8:9 12345 disk usb 0 serial-example'
    media_disk() { echo "${observed_media:-$installer}"; }
    disk_identity() { echo "${observed_identity:-$selected_identity}"; }
    readlink() {
        [[ "$1" == -e && "$2" == "$target" ]] || return 1
        echo "${observed_disk:-$disk}"
    }
    lsblk() {
        [[ "$*" == *NAME,TYPE* ]] || return 1
        printf '%s disk\n' "$installer" "$disk"
        if [[ -n ${extra_disk:-} ]]; then printf '%s disk\n' "$extra_disk"; fi
    }
    swapon() { printf '%s' "${fixture_swap:-}"; }
}

@test "isolated media and target pass; a protected disk or changed identity blocks the installer" {
    load_installer
    disk_fixture
    run strict guard_isolation
    [ "$status" -eq 0 ]
    extra_disk=/dev/example-existing-system
    run strict guard_isolation
    [ "$status" -ne 0 ]
    unset extra_disk
    fixture_swap=/dev/zram0
    run strict guard_isolation
    [ "$status" -eq 0 ]
    fixture_swap=/dev/example-target1
    run strict guard_isolation
    [ "$status" -ne 0 ]
    unset fixture_swap
    observed_identity='8:9 12345 disk usb 0 another-serial'
    run strict guard_isolation
    [ "$status" -ne 0 ]
    unset observed_identity
    # The disk name now leads to another disk, or the live medium changed.
    observed_disk=/dev/example-other
    run strict guard_isolation
    [ "$status" -ne 0 ]
    unset observed_disk
    observed_media=/dev/example-other
    run strict guard_isolation
    [ "$status" -ne 0 ]
    unset observed_media
    run strict guard_isolation
    [ "$status" -eq 0 ]
}

mount_fixture() {
    disk=/dev/example-target
    selected_identity='example target'
    disk_identity() { echo "$selected_identity"; }
    readlink() {
        [[ "$1" == -e ]] || return 1
        case "$2" in
            /dev/mapper/linux-niri-root) echo /dev/example-crypt ;;
            /dev/disk/by-partlabel/linux-niri-esp) echo /dev/example-esp ;;
            /dev/example-crypt|/dev/example-esp) echo "$2" ;;
            *) return 1 ;;
        esac
    }
    lsblk() { printf '%s disk\n' "${mounted_disk:-$disk}"; }
    findmnt() {
        case "$*" in
            *FSTYPE*'/mnt/boot') echo vfat ;;
            *FSTYPE*'/mnt') echo "${root_type:-ext4}" ;;
            *SOURCE*'/mnt/boot') echo /dev/example-esp ;;
            *SOURCE*'/mnt') echo /dev/example-crypt ;;
            *OPTIONS*'/mnt/boot') echo rw,relatime ;;
            *OPTIONS*'/mnt') echo "$root_options" ;;
            *) return 1 ;;
        esac
    }
}

@test "verified target mounts reject both read-only ext4 and emergency_ro alongside rw" {
    load_installer
    mount_fixture
    root_options=rw,relatime
    run strict verify_mounts
    [ "$status" -eq 0 ]
    for options in ro,relatime rw,ro,relatime rw,relatime,emergency_ro; do
        root_options=$options
        run strict verify_mounts
        [ "$status" -ne 0 ]
    done
    root_options=rw,relatime
    # Another file system, or a mount that lies on another disk.
    root_type=xfs
    run strict verify_mounts
    [ "$status" -ne 0 ]
    unset root_type
    mounted_disk=/dev/example-other
    run strict verify_mounts
    [ "$status" -ne 0 ]
}

@test "installer rejects incomplete explicit installation request before probing a disk" {
    # Reading the disks counts as a forbidden call here too.
    for tool in lsblk findmnt swapon; do
        ln -s forbidden "$BATS_TEST_TMPDIR/bin/$tool"
    done
    for args in '' '--target /dev/disk/by-id/usb-example' '--scan'; do
        # shellcheck disable=SC2086
        run bash "$installer_script" --install $args
        [ "$status" -eq 2 ]
        [[ "$output" == Usage:* ]]
        [ ! -e "$FORBIDDEN" ]
    done
}

@test "logged command failure retains its exit status" {
    load_installer
    command_failure() { echo 'fixture diagnostic'; return 23; }
    run strict run_logged 'Fixture copy' command_failure
    [ "$status" -eq 23 ]
    grep -Fq 'fixture diagnostic' "$log"
    grep -Fq 'command_exit=23 logger_exit=0' "$log"
}

@test "a logger failure prevents reporting a successful stage" {
    load_installer
    tee() { cat >/dev/null; return 17; }
    run strict run_logged 'Fixture copy' true
    [ "$status" -eq 17 ]
    grep -Fq 'command_exit=0 logger_exit=17' "$log"
    command_failure() { return 23; }
    run strict run_logged 'Fixture copy' command_failure
    [ "$status" -eq 23 ]
    grep -Fq 'command_exit=23 logger_exit=17' "$log"
}

@test "installer: a target that is not an idle external USB disk with an identity -> refused with the reason" {
    # The same code, with the folder of persistent disk names in the test folder.
    links="$BATS_TEST_TMPDIR/by-id"
    mkdir "$links"
    ln -s /dev/example-target "$links/usb-example"
    ln -s /dev/example-target "$links/usb-example-part1"
    sed "s|/dev/disk/by-id/|$links/|g" "$installer_script" > "$BATS_TEST_TMPDIR/install.sh"
    installer_script="$BATS_TEST_TMPDIR/install.sh"
    load_installer
    installer=/dev/example-live preparation=unstarted copy_state=unstarted target_mounted=false
    readlink() { [[ "$1" == -e && -L "$2" ]] && echo "${resolved:-/dev/example-target}"; }
    disk_identity() { echo 'fixture identity'; }
    lsblk() {
        case "$2" in
            TYPE) echo "${type:-disk}" ;; TRAN) echo "${bus:-usb}" ;; RO) echo "${read_only:-0}" ;;
            WWN) echo "${wwn_value-0x5000000000000001}" ;; SERIAL) echo "${serial_value-SERIAL123}" ;;
            *) return 1 ;;
        esac
    }
    refused() {
        run strict select_disk
        [ "$status" -eq 1 ]
        [[ "$output" == *"FAIL  $1"* ]]
    }
    target="$links/usb-example"
    run strict select_disk
    [ "$status" -eq 0 ]
    bus=nvme refused 'only a writable external USB disk is supported'
    bus=sata refused 'only a writable external USB disk is supported'
    type=part refused 'only a writable external USB disk is supported'
    read_only=1 refused 'only a writable external USB disk is supported'
    wwn_value='' serial_value='' refused 'target lacks a stable WWN or serial'
    resolved=/dev/example-live refused 'the live installer cannot be selected'
    target="$links/usb-example-part1"
    refused 'target must be a persistent whole-disk by-id link'
    target=/dev/example-target
    refused 'target must be a persistent whole-disk by-id link'
    target="$links/usb-absent"
    refused 'target must be a persistent whole-disk by-id link'
}

@test "fresh-install target must have neither partitions nor a whole-disk signature" {
    load_installer
    disk_fixture
    topology=disk
    lsblk() {
        [[ "$*" == "-nr -o TYPE $disk" ]] || return 1
        printf '%s\n' "$topology"
    }
    sudo() {
        if [[ "$*" != "-n wipefs --noheadings --output TYPE -- $target" ]]; then
            echo "unexpected command" >> "$FORBIDDEN"
            return 99
        fi
        printf '%s' "${signature:-}"
        return "${probe_status:-0}"
    }
    run strict blank_target
    [ "$status" -eq 0 ]
    signature=crypto_LUKS
    run strict blank_target
    [ "$status" -ne 0 ]
    unset signature
    topology=$'disk\npart'
    run strict blank_target
    [ "$status" -ne 0 ]
    topology=disk
    probe_status=5
    run strict blank_target
    [ "$status" -ne 0 ]
}

@test "partial identity, an empty response and EOF cancel before erase confirmation" {
    load_installer
    disk_fixture
    guard_fresh_target() { return 0; }
    lsblk() { echo fixture; }
    fail() { exit "$1"; }
    revision=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
    for response in ERASE-570AD ''; do
        run strict confirm_erase <<< "$response"
        [ "$status" -eq 2 ]
    done
    run strict confirm_erase < /dev/null
    [ "$status" -eq 2 ]
    run strict confirm_erase <<< "$target"
    [ "$status" -eq 0 ]
}

@test "default invocation stops after the disk scan" {
    load_installer
    preflight() { installer=/dev/example-live; }
    mktemp() { command mktemp -d "$BATS_TEST_TMPDIR/live.XXXXXXXX"; }
    inventory() { echo 'fixture inventory displayed'; }
    select_disk() { echo selection >> "$FORBIDDEN"; exit 99; }
    run strict main
    [ "$status" -eq 0 ]
    [[ "$output" == *'fixture inventory displayed'* ]]
}

@test "an unwritable stage log fails even when the installer command succeeds" {
    load_installer
    log="$BATS_TEST_TMPDIR/nonexistent/install.log"
    run strict run_logged 'Fixture copy' true
    [ "$status" -ne 0 ]
    [[ "$output" == *"$log"* ]]
}

@test "interrupted disk preparation reports uncertain writes and does not retry" {
    load_installer
    prepare=/fixture/disko-format-mount
    preparation=unstarted
    copy_state=unstarted
    target_mounted=false
    guard_fresh_target() { return 0; }
    sudo() {
        [[ "$*" == *'timeout --foreground '* && "${!#}" == "$prepare" ]] || return 99
        echo attempted >> "$scratch/attempts"
        return 130
    }
    run strict prepare_disk
    [ "$status" -eq 130 ]
    [ "$(wc -l < "$scratch/attempts")" -eq 1 ]
    [[ "$output" == *'changes unknown'* ]]
    [[ "$output" == *'First boot: unverified'* ]]
}

@test "a failed exit-record write cannot hide the command's own failure" {
    load_installer
    log="$scratch/no-such-directory/install.log"
    command_failure() { return 23; }
    run strict run_logged 'Fixture copy' command_failure
    [ "$status" -eq 23 ]
    [[ "$output" == *'command_exit=23'* ]]
}

@test "after verified mounts the copy reaches both logs and target logger failures remain visible" {
    load_installer
    persisted_log="$scratch/target-install.log"
    verify_mounts() { return "${mount_status:-0}"; }
    sudo() {
        [[ "$*" == "-n tee -a -- $persisted_log" ]] || {
            echo 'unexpected privileged operation' >> "$FORBIDDEN"
            return 99
        }
        cat >> "$persisted_log"
        return "${target_log_status:-0}"
    }
    command_copy() {
        echo invoked >> "$scratch/copy-attempts"
        echo 'copy fixture output'
    }
    run strict run_logged system-copy command_copy
    [ "$status" -eq 0 ]
    grep -Fxq 'copy fixture output' "$persisted_log"
    grep -Fxq 'copy fixture output' "$log"
    target_log_status=29
    run strict run_logged system-copy command_copy
    [ "$status" -eq 29 ]
    grep -Fq 'command_exit=0 logger_exit=0 target_logger_exit=29' "$log"

    mount_status=1
    run strict run_logged system-copy command_copy
    [ "$status" -ne 0 ]
    [ "$(wc -l < "$scratch/copy-attempts")" -eq 2 ]
}

@test "a complete install request still requires an interactive normal-user console" {
    run bash "$installer_script" --install --target /dev/disk/by-id/usb-example \
        --revision aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa \
        --system /nix/store/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa-nixos-system-linux-niri-fixture </dev/null
    [ "$status" -eq 2 ]
    [[ "$output" == *interactive* ]]
}

# Btrfs profile (ADR-0051). The installed closure names its own profile.
btrfs_fixture() {
    system="$BATS_TEST_TMPDIR/system"
    mkdir -p "$system/etc/app-configs"
    echo btrfs > "$system/etc/app-configs/storage-profile"
    select_storage
    disk=/dev/example-target
    selected_identity='example target'
    disk_identity() { echo "$selected_identity"; }
    readlink() {
        [[ "$1" == -e ]] || return 1
        case "$2" in
            /dev/mapper/linux-niri-btrfs-root) echo /dev/example-crypt ;;
            /dev/disk/by-partlabel/linux-niri-btrfs-esp) echo /dev/example-esp ;;
            /dev/example-crypt|/dev/example-esp|/dev/example-other) echo "$2" ;;
            *) return 1 ;;
        esac
    }
    lsblk() { printf '%s disk\n' "$disk"; }
    declare -gA fx_root=([/mnt]=/@ [/mnt/home]=/@home [/mnt/nix]=/@nix [/mnt/var]=/@var [/mnt/.snapshots]=/@snapshots)
    declare -gA fx_options=() fx_source=()
    findmnt() {
        local mount=${*: -1}
        if [[ $mount == /mnt/boot ]]; then
            case "$*" in
                *FSTYPE*) echo vfat ;; *OPTIONS*) echo rw,relatime ;; *SOURCE*) echo /dev/example-esp ;; *) return 1 ;;
            esac
            return
        fi
        [[ -n ${fx_root[$mount]:-} ]] || return 1
        case "$*" in
            *FSTYPE*) echo btrfs ;;
            *OPTIONS*) echo "${fx_options[$mount]:-rw,noatime,compress=zstd:3}" ;;
            *FSROOT*) echo "${fx_root[$mount]}" ;;
            *SOURCE*--nofsroot*) echo "${fx_source[$mount]:-/dev/example-crypt}" ;;
            *SOURCE*) echo "${fx_source[$mount]:-/dev/example-crypt}[${fx_root[$mount]}]" ;;
            *) return 1 ;;
        esac
    }
}

@test "the installed closure selects the storage profile; an unknown marker stops the installer" {
    load_installer
    system="$BATS_TEST_TMPDIR/system"
    mkdir -p "$system/etc/app-configs"
    select_storage
    [ "$storage:$flake_output:$mapper:$esp_label:$luks_label" = ext4:linux-niri:linux-niri-root:linux-niri-esp:linux-niri-luks ]
    echo btrfs > "$system/etc/app-configs/storage-profile"
    select_storage
    [ "$storage:$flake_output:$mapper:$esp_label:$luks_label" = \
        btrfs:linux-niri-btrfs:linux-niri-btrfs-root:linux-niri-btrfs-esp:linux-niri-btrfs-luks ]
    for marker in zfs ext4 ''; do
        echo "$marker" > "$system/etc/app-configs/storage-profile"
        run strict select_storage
        [ "$status" -ne 0 ]
    done
}

@test "Btrfs target mounts are verified one by one for device, subvolume and write access" {
    load_installer
    btrfs_fixture
    run strict verify_mounts
    [ "$status" -eq 0 ]
    fx_root[/mnt/home]=/@
    run strict verify_mounts
    [ "$status" -ne 0 ]
    fx_root[/mnt/home]=/@home
    fx_source[/mnt/var]=/dev/example-other
    run strict verify_mounts
    [ "$status" -ne 0 ]
    unset 'fx_source[/mnt/var]'
    fx_options[/mnt/nix]=ro,noatime
    run strict verify_mounts
    [ "$status" -ne 0 ]
    unset 'fx_options[/mnt/nix]'
    unset 'fx_root[/mnt/.snapshots]'
    run strict verify_mounts
    [ "$status" -ne 0 ]
}

release_fixture() {
    calls="$BATS_TEST_TMPDIR/release-calls"
    : > "$calls"
    sudo() {
        shift
        printf '%s\n' "$*" >> "$calls"
        [[ "$*" != "${failing_call:-none}" ]]
    }
    findmnt() { printf '%s\n' / /nix/store ${leftover:-}; }
    mapper_open() { [[ ${mapper_left:-0} == 1 ]]; }
    target_mounted=true
}

@test "the target is released deepest mount first, then proven unmounted and closed" {
    load_installer
    release_fixture
    release_target
    [ "$target_mounted" = false ]
    [ "$(cat "$calls")" = $'sync -f /mnt/boot\nsync -f /mnt\numount /mnt/boot\numount /mnt\ncryptsetup close linux-niri-root' ]
    btrfs_fixture
    release_fixture
    release_target
    [ "$(grep -v '^sync' "$calls")" = \
        $'umount /mnt/var\numount /mnt/nix\numount /mnt/home\numount /mnt/boot\numount /mnt/.snapshots\numount /mnt\ncryptsetup close linux-niri-btrfs-root' ]
    [ "$(grep -c '^sync -f ' "$calls")" -eq 6 ]
    # A busy mount stops the release before the mapper is closed.
    release_fixture
    failing_call='umount /mnt/home'
    run strict release_target
    [ "$status" -ne 0 ]
    run grep -q cryptsetup "$calls"
    [ "$status" -eq 1 ]
    unset failing_call
    # A mount the profile does not know keeps the mapper open as well.
    release_fixture
    leftover=/mnt/unexpected
    run strict release_target
    [ "$status" -ne 0 ]
    run grep -q cryptsetup "$calls"
    [ "$status" -eq 1 ]
    unset leftover
    release_fixture
    mapper_left=1
    run strict release_target
    [ "$status" -ne 0 ]
}

@test "the ext4 deployment preview keeps targeting the locked ext4 output" {
    load_installer
    revision=1111111111111111111111111111111111111111
    target=/dev/disk/by-id/usb-example-complete-id
    # The checked script stands in the test folder, not in the Nix store.
    preparation="$scratch/fixture-disko-format-mount/bin/disko-format-mount"
    mkdir -p "$scratch/checkout/ops/niri" "${preparation%/*}"
    printf '%s\n' '#!/usr/bin/env bash' "  device=$target" > "$preparation"
    chmod +x "$preparation"
    sed "s|/nix/store/\\*|$scratch/*|" "$installer_script" > "$scratch/install.sh"
    source "$scratch/install.sh"
    touch "$scratch/checkout/ops/niri/verify-first-boot.sh"
    git() { case "$*" in *rev-parse*) echo "$revision" ;; esac; }
    timeout() { shift; "$@"; }
    nix() {
        printf '%s\n' "$*" >> "$BATS_TEST_TMPDIR/nix-calls"
        case "$1" in eval) printf example ;; run) echo "$preparation" ;; esac
    }
    run strict validate_deployment
    [ "$status" -eq 0 ]
    grep -Fq -- "--flake git+file://$scratch/checkout?dir=nix&rev=$revision#linux-niri --argstr targetDisk $target" \
        "$BATS_TEST_TMPDIR/nix-calls"
    # A format script for another disk never becomes the one that runs.
    printf '%s\n' '#!/usr/bin/env bash' '  device=/dev/disk/by-id/usb-another-disk' > "$preparation"
    run strict validate_deployment
    [ "$status" -ne 0 ]
}

@test "Btrfs uses the ISO's executable Disko preparation script without building" {
    load_installer
    btrfs_fixture
    revision=1111111111111111111111111111111111111111
    local prep_dir="$scratch/fixture-disko-format-mount/bin"
    mkdir -p "$scratch/checkout/ops/niri" "$prep_dir"
    touch "$scratch/checkout/ops/niri/verify-first-boot.sh"
    printf '%s\n' '#!/usr/bin/env bash' '  device=/dev/disk/by-id/app-configs-install-target' > "$prep_dir/disko-format-mount"
    chmod +x "$prep_dir/disko-format-mount"
    ln -s "$prep_dir/disko-format-mount" "$scratch/preparation"
    sed -e "s|/etc/app-configs/linux-niri-prepare|$scratch/preparation|" \
        -e "s|/nix/store/\\*|$scratch/*|" "$installer_script" > "$scratch/install.sh"
    source "$scratch/install.sh"
    select_storage
    unset -f readlink
    git() { case "$*" in *rev-parse*) echo "$revision" ;; esac; }
    timeout() { shift; "$@"; }
    nix() {
        [[ "$1" == eval ]] || { echo "nix $*" >> "$FORBIDDEN"; return 99; }
        printf example
    }
    run strict validate_deployment
    [ "$status" -eq 0 ]
    # The bundle holds another commit than the reviewed one.
    git() { case "$*" in *rev-parse*) echo 2222222222222222222222222222222222222222 ;; esac; }
    run strict validate_deployment
    [ "$status" -eq 1 ]
    git() { case "$*" in *rev-parse*) echo "$revision" ;; esac; }
    # The prepared script formats another disk.
    sed -i 's|app-configs-install-target|usb-another-disk|' "$prep_dir/disko-format-mount"
    run strict validate_deployment
    [ "$status" -ne 0 ]
    sed -i 's|usb-another-disk|app-configs-install-target|' "$prep_dir/disko-format-mount"
    rm "$scratch/preparation"
    run strict validate_deployment
    [ "$status" -ne 0 ]
}

@test "the installer enrols a revision receipt the installed user can read" {
    load_installer
    account=fixture-user
    revision=1111111111111111111111111111111111111111
    mkdir -p "$scratch/mnt/var/lib" "$scratch/iso"
    touch "$scratch/iso/app-configs.bundle"
    run_logged() { [[ $1 == seed-home ]]; }
    sudo() {
        [[ $1 == -n ]] || return 99
        shift
        local operation=$1 arg
        local -a mapped=()
        shift
        case "$operation" in
            timeout) [[ $* == *"passwd $account"* ]]; return ;;
            nixos-enter) printf '%s P\n' "$account"; return ;;
            install|tee|unlink) ;;
            *) return 99 ;;
        esac
        for arg; do
            case "$arg" in /mnt/*|/iso/*) arg=$scratch$arg ;; esac
            mapped+=("$arg")
        done
        command "$operation" "${mapped[@]}"
    }

    umask 077
    run strict configure_account
    [ "$status" -eq 0 ]
    receipt="$scratch/mnt/var/lib/app-configs/install-revision"
    [ "$(cat "$receipt")" = "$revision" ]
    [ "$(stat -c '%a' "$receipt")" = 644 ]
}

# ── --internal: an internal SSD, other disks connected, an existing system erased ──

@test "--internal: needs --install and a target; revision and system may be left out together" {
    for tool in lsblk findmnt swapon; do
        ln -s forbidden "$BATS_TEST_TMPDIR/bin/$tool"
    done
    for args in '--internal' '--scan --internal' '--install --internal' \
        '--install --internal --target /dev/disk/by-id/nvme-example --revision abc'; do
        # shellcheck disable=SC2086
        run bash "$installer_script" $args
        [ "$status" -eq 2 ]
        [[ "$output" == Usage:* ]]
        [ ! -e "$FORBIDDEN" ]
    done
}

@test "--internal: an NVMe or SATA disk is accepted and a USB disk refused; without it the reverse" {
    links="$BATS_TEST_TMPDIR/by-id"
    mkdir "$links"
    ln -s /dev/example-target "$links/nvme-example"
    sed "s|/dev/disk/by-id/|$links/|g" "$installer_script" > "$BATS_TEST_TMPDIR/install.sh"
    installer_script="$BATS_TEST_TMPDIR/install.sh"
    load_installer
    installer=/dev/example-live preparation=unstarted copy_state=unstarted target_mounted=false
    readlink() { [[ "$1" == -e && -L "$2" ]] && echo /dev/example-target; }
    disk_identity() { echo 'fixture identity'; }
    lsblk() {
        case "$2" in
            TYPE) echo disk ;; TRAN) echo "$bus" ;; RO) echo "${read_only:-0}" ;;
            WWN) echo 0x5000000000000001 ;; SERIAL) echo SERIAL123 ;;
            *) return 1 ;;
        esac
    }
    target="$links/nvme-example"
    internal=true
    for bus in nvme sata; do
        run strict select_disk
        [ "$status" -eq 0 ]
    done
    bus=usb run strict select_disk
    [ "$status" -eq 1 ]
    [[ "$output" == *'with --internal only a writable NVMe or SATA disk is supported'* ]]
    bus=nvme read_only=1 run strict select_disk
    [ "$status" -eq 1 ]
    internal=false
    bus=nvme run strict select_disk
    [ "$status" -eq 1 ]
    [[ "$output" == *'only a writable external USB disk is supported'* ]]
}

@test "--internal: other disks may stay connected, but the target and the live medium must both be there" {
    load_installer
    disk_fixture
    internal=true
    extra_disk=/dev/example-windows
    run strict guard_isolation
    [ "$status" -eq 0 ]
    # Swap on a disk and a changed identity still block it.
    fixture_swap=/dev/example-windows3
    run strict guard_isolation
    [ "$status" -ne 0 ]
    unset fixture_swap
    observed_identity='8:9 12345 disk nvme 0 another-serial'
    run strict guard_isolation
    [ "$status" -ne 0 ]
    unset observed_identity
    lsblk() { printf '%s disk\n' "$installer" /dev/example-windows; }
    run strict guard_isolation
    [ "$status" -ne 0 ]
}

@test "--internal: a Niri partition name on another disk blocks the erase" {
    labels="$BATS_TEST_TMPDIR/by-partlabel"
    mkdir "$labels"
    sed "s|/dev/disk/by-partlabel/|$labels/|g" "$installer_script" > "$BATS_TEST_TMPDIR/install.sh"
    installer_script="$BATS_TEST_TMPDIR/install.sh"
    load_installer
    disk=/dev/example-target esp_label=linux-niri-esp luks_label=linux-niri-luks
    lsblk() { [[ "$*" == "-dnro PKNAME "* ]] && echo "${parent:-example-target}"; }
    run strict own_labels
    [ "$status" -eq 0 ]
    : > "$labels/linux-niri-luks"
    run strict own_labels
    [ "$status" -eq 0 ]
    parent=example-windows run strict own_labels
    [ "$status" -ne 0 ]
}

@test "--internal: only the device name of the disk shown confirms the erase" {
    load_installer
    disk_fixture
    internal=true
    guard_fresh_target() { return 0; }
    lsblk() { echo fixture; }
    fail() { exit "$1"; }
    revision=aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa system=/nix/store/example
    for response in "$target" ERASE yes ''; do
        run strict confirm_erase <<< "$response"
        [ "$status" -eq 2 ]
    done
    run strict confirm_erase < /dev/null
    [ "$status" -eq 2 ]
    run strict confirm_erase <<< "$disk"
    [ "$status" -eq 0 ]
    [[ "$output" == *'is ERASED'* ]]
    [[ "$output" == *'stay connected and are not touched'* ]]
}

@test "--internal: the erase clears each partition, the disk and both partition tables, and stops at a failure" {
    # Exercise the real final guard with only synthetic mount and device paths.
    sed 's|/mnt|$BATS_TEST_TMPDIR/mnt|g; s|/dev/mapper/|$BATS_TEST_TMPDIR/mapper/|g' "$installer_script" > "$BATS_TEST_TMPDIR/install.sh"
    installer_script="$BATS_TEST_TMPDIR/install.sh"
    load_installer
    disk_fixture
    internal=true erase_pending=true preparation=unstarted copy_state=unstarted target_mounted=false
    guard_isolation() { [[ $isolated == true ]]; }
    own_labels() { return 0; }
    findmnt() { [[ $* == '-rn -o TARGET' ]]; }
    ls() { [[ $* == '-A /sys/class/block/'*'/holders' ]]; }
    lsblk() {
        case "$*" in
            '-dnro MOUNTPOINTS /dev/'*) return 0 ;;
            *"KNAME,TYPE,PKNAME $disk")
                case "$scan" in
                    failed) return 1 ;;
                    partial) printf 'example-target disk\nexample-target1 part example-target\n'; return 1 ;;
                    missing) return 0 ;;
                    wrong) echo 'other disk' ;;
                    foreign) printf 'example-target disk\nother1 part other\n' ;;
                    orphan) printf 'example-target disk\nexample-target1 part\n' ;;
                    blank) echo 'example-target disk' ;;
                    full)
                        # An unchecked second scan could see a different device.
                        if [[ -e $scratch/listed ]]; then echo 'other1 part'; return 1; fi
                        touch "$scratch/listed"
                        printf 'example-target disk\nexample-target1 part example-target\nexample-target2 part example-target\n' ;;
                esac ;;
            *) return 97 ;;
        esac
    }
    calls="$BATS_TEST_TMPDIR/calls"
    sudo() {
        shift
        printf '%s\n' "$*" >> "$calls"
        case "$1" in
            blockdev) [[ "$2" != --getsz ]] || echo 2000000 ;;
            wipefs) [[ "$*" != *"${broken:-none}"* ]] ;;
        esac
    }
    isolated=false
    run strict erase_target
    [ "$status" -eq 1 ]
    [[ "$output" == *"disk identity, mounts or isolation changed"* ]]
    [ ! -e "$calls" ]

    isolated=true
    for scan in failed partial missing wrong foreign orphan; do
        run strict erase_target
        [ "$status" -eq 1 ] || return 1
        [[ "$output" == *'Disk preparation: unstarted'* ]] || return 1
        [ ! -e "$calls" ] || return 1
    done
    scan=blank
    run strict erase_target
    [ "$status" -eq 0 ]
    [ "$(head -1 "$calls")" = "wipefs --all --quiet -- $disk" ]
    : > "$calls"

    scan=full
    run strict erase_target
    [ "$status" -eq 0 ]
    run cat "$calls"
    [ "${lines[0]}" = "wipefs --all --quiet -- /dev/example-target1" ]
    [ "${lines[1]}" = "wipefs --all --quiet -- /dev/example-target2" ]
    [ "${lines[2]}" = "wipefs --all --quiet -- $disk" ]
    [[ "${lines[4]}" == "dd if=/dev/zero of=$disk bs=512 count=8192 "* ]]
    [[ "${lines[5]}" == "dd if=/dev/zero of=$disk bs=512 seek=1991808 count=8192 "* ]]
    [ "${lines[6]}" = "blockdev --rereadpt $disk" ]
    # A partition that cannot be erased stops it before the disk is touched.
    : > "$calls"
    rm "$scratch/listed"
    broken=example-target1
    run strict erase_target
    [ "$status" -eq 1 ]
    [[ "$output" == *'a partition of the target could not be erased'* ]]
    [ "$(wc -l < "$calls")" -eq 1 ]
}

@test "niri-install (live USB): an unknown argument is refused before the stick is read" {
    run bash "$BATS_TEST_DIRNAME/../../nix/hosts/linux-niri/scripts/live-install.sh" --target /dev/sda
    [ "$status" -eq 2 ]
    [[ "$output" == *"unknown argument: --target (try --help)"* ]]
}
