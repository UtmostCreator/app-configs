#!/usr/bin/env bats
# bats file_tags=component:niri,risk:critical,niri-trial
# TODO(niri-trial): pending test and removal, see T-0032.

setup() {
    [[ $(uname -s) == Linux ]] || skip 'Niri recovery requires Linux'
    src="$BATS_TEST_DIRNAME/../../ops/niri"
    export HOME="$BATS_TEST_TMPDIR/home"
    mkdir -p "$HOME/bin"
    cd "$HOME"
    export PATH="$HOME/bin:$PATH" XDG_CONFIG_HOME="$HOME/.config"
}

@test "the installer and scanner reject an idle-looking disk if a partition is busy or unreadable" {
    mkdir -p block/fixture/holders block/fixture1/holders
    echo 10 > block/fixture/diskseq
    for script in install scan-kingston; do
        sed 's|/sys/class/block/|$HOME/block/|g' "$src/$script.sh" > "$script.sh"
    done
    cat >bin/lsblk <<'SH'
#!/usr/bin/env bash
case "$*" in
    '-dnrp -o NAME,TYPE') echo '/dev/fixture disk' ;;
    '-dno MODEL /dev/fixture') echo 'KINGSTON SEDC500M960G' ;;
    '-bdnro SIZE /dev/fixture') echo 960197124096 ;;
    '-dno SIZE,TRAN /dev/fixture') echo '894G usb' ;;
    '-dnro TRAN /dev/fixture') echo usb ;;
    '-bdnro MAJ:MIN,SIZE /dev/fixture') echo '8:0 960197124096' ;;
    '-nr -o KNAME,TYPE,PKNAME /dev/fixture') printf 'fixture disk\nfixture1 part fixture\n' ;;
    '-nr -o KNAME,TYPE /dev/fixture') printf 'fixture disk\nfixture1 part\n' ;;
    '-dnro MOUNTPOINTS /dev/fixture') ;;
    '-dnro MOUNTPOINTS /dev/fixture1')
        case "$DISK_STATE" in mounted) echo /mnt ;; unreadable) exit 1 ;; esac ;;
    *) exit 97 ;;
esac
SH
    cat >bin/sudo <<'SH'
#!/usr/bin/env bash
case "$*" in
    -v) if [[ $DISK_STATE == changed ]]; then echo 11 > block/fixture/diskseq; fi ;;
    'blockdev --getss /dev/fixture')
        if [[ $DISK_STATE == changed ]]; then echo unexpected >> calls; exit 97; fi
        if [[ $DISK_STATE == replaced ]]; then echo 12 > block/fixture/diskseq; fi
        echo 512 ;;
    'timeout --foreground 6h badblocks -b 512 -c 8192 -sv /dev/fixture')
        echo scan >> calls
        exit "${scan_status:-0}" ;;
    *) echo unexpected >> calls; exit 97 ;;
esac
SH
    chmod +x bin/lsblk bin/sudo
    # No real privilege, device or SMART tools are reachable.
    for tool in bash ls cat basename dirname xargs mktemp date tee; do
        ln -s "$(command -v "$tool")" "bin/$tool"
    done
    printf '#!/bin/sh\n[ "$1 $2 $3" = "20s sync -f" ]\n' >bin/timeout
    chmod +x bin/timeout
    for tool in blockdev badblocks; do ln -s sudo "bin/$tool"; done

    export DISK_STATE
    for DISK_STATE in idle mounted unreadable holder changed replaced; do
        if [[ $DISK_STATE == holder ]]; then touch block/fixture1/holders/dm-0; fi
        expected=1
        case "$DISK_STATE" in idle|changed|replaced) expected=0 ;; esac
        PATH="$HOME/bin" run bash -euc 'source ./install.sh; disk_idle /dev/fixture'
        [ "$status" -eq "$expected" ] || return 1
        PATH="$HOME/bin" run bash scan-kingston.sh <<<1
        if [[ $DISK_STATE == idle ]]; then
            [ "$status" -eq 0 ] || return 1
            [ "$(cat calls)" = scan ] || return 1
            rm calls
            PATH="$HOME/bin" scan_status=7 run bash scan-kingston.sh <<<1
            [ "$status" -eq 7 ] || return 1
            [ "$(cat calls)" = scan ] || return 1
            rm calls
        else
            [ "$status" -eq 2 ] || return 1
            if [[ $DISK_STATE == changed || $DISK_STATE == replaced ]]; then
                [[ "$output" == *'identity or usage changed'* ]] || return 1
            else
                [[ "$output" == *'mounted or has active holders'* ]] || return 1
            fi
            [ ! -e calls ] || return 1
        fi
        rm -f block/fixture1/holders/dm-0
    done
}

@test "a filesystem probe refuses unsafe mounts and detects failed flushes and corrupt reads" {
    mkdir target
    cat >bin/findmnt <<'SH'
#!/usr/bin/env bash
case "$*" in
    "-nro OPTIONS -T $HOME/target") echo "$options" ;;
    "-no TARGET -T $HOME/target") echo "$HOME/target" ;;
    *) exit 97 ;;
esac
SH
    cat >bin/timeout <<'SH'
#!/usr/bin/env bash
case "$*" in
    "30s sync -d -- $HOME/target/.disk-write-check."*) [[ $fault != flush ]] ;;
    "30s dd if=$HOME/target/.disk-write-check."*" iflag=direct bs=1M status=none")
        # The test box filesystem need not support direct I/O.
        if [[ $fault == corrupt ]]; then echo wrong; else cat "${3#if=}"; fi ;;
    *) exit 97 ;;
esac
SH
    chmod +x bin/findmnt bin/timeout
    for options in ro rw,emergency_ro unknown; do
        options="$options" run bash "$src/check-filesystem-write.sh" target
        [ "$status" -eq 1 ] || return 1
        [[ "$output" == FAIL* ]] || return 1
        [[ "$output" != *Testing* ]] || return 1
    done
    for fault in none flush corrupt; do
        options=rw fault="$fault" run bash "$src/check-filesystem-write.sh" target
        case "$fault" in
            none) [ "$status" -eq 0 ] && [[ "$output" == *PASS* ]] || return 1 ;;
            flush) [ "$status" -eq 1 ] && [[ "$output" == *'Could not flush'* ]] || return 1 ;;
            corrupt) [ "$status" -eq 1 ] && [[ "$output" == *'checksum differs'* ]] || return 1 ;;
        esac
        [ -z "$(ls -A target)" ] || return 1
    done
}

@test "acceptance distinguishes a skipped desktop, failed boot check and unavailable revision" {
    unset XDG_SESSION_TYPE NIRI_SOCKET
    mkdir -p ops/niri nix boot/sw/bin
    sed 's|/run/booted-system|$HOME/boot|g' "$src/acceptance.sh" >ops/niri/acceptance.sh
    echo '{}' >nix/flake.lock
    cat >bin/git <<'SH'
#!/usr/bin/env bash
[[ $* == "-C $HOME rev-parse HEAD" ]] || exit 97
echo "$revision"
SH
    chmod +x bin/git
    printf '#!/bin/sh\necho "$revision"\n' >boot/sw/bin/nixos-version
    chmod +x boot/sw/bin/nixos-version
    printf 'echo "checked $*"\nexit "$result"\n' >ops/niri/verify-first-boot.sh
    export revision=0000000000000000000000000000000000000001
    result=0 run bash ops/niri/acceptance.sh
    [ "$status" -eq 0 ]
    [[ "$output" == *"checked --current-profile $revision"*SKIP*'Automated checks passed'* ]]
    result=1 run bash ops/niri/acceptance.sh --online
    [ "$status" -eq 1 ]
    [[ "$output" == *"checked --online --current-profile $revision"*'Not passed'* ]]
    [[ "$output" != *'Automated checks passed'* ]]
    revision=unknown run bash ops/niri/acceptance.sh
    [ "$status" -eq 2 ]
    [[ "$output" == *'revision is unavailable'* ]]
    [[ "$output" != *checked* ]]
}
