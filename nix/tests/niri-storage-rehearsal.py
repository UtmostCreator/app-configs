# TODO(niri-trial): pending test and removal, see T-0032.
from datetime import timedelta
import json
import re
import shlex
import time

PASSPHRASE = "test-passphrase"
LOGIN = "test-login"
SUBVOLUMES = {
    "/": "@",
    "/home": "@home",
    "/nix": "@nix",
    "/var": "@var",
    "/.snapshots": "@snapshots",
}
ONESHOT = "/sys/firmware/efi/efivars/LoaderEntryOneShot-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f"


def run_storage_rehearsal(
    installer, target, storage, mapper, user, system, update_flake, candidate,
    prepare, mount_existing, cryptsetup, install_script, benchmark=False, bench_bash="",
):
    btrfs = storage == "btrfs"
    device = f"/dev/mapper/{mapper}"
    # Both names derive from the mapper, as in the two Disko layouts.
    luks_label = mapper.removesuffix("root") + "luks"
    profile = "/nix/var/nix/profiles/system"
    measured = {"storage": storage, "mapper": mapper}

    def boot_target():
        target.start()
        target.wait_for_text("[Pp]assphrase", timeout=120)
        target.send_chars(PASSPHRASE + "\n")
        target.wait_for_unit("multi-user.target")

    def assert_layout(machine, prefix=""):
        if btrfs:
            for mountpoint, subvolume in SUBVOLUMES.items():
                where = (prefix + mountpoint).rstrip("/") or "/"
                fstype, source, options = machine.succeed(f"findmnt -n -o FSTYPE,SOURCE,OPTIONS -M {where}").split()
                assert fstype == "btrfs", f"{where} is {fstype}"
                assert source == f"{device}[/{subvolume}]", f"{where} comes from {source}"
                for wanted in ("rw", "noatime", "compress=zstd:3", f"subvol=/{subvolume}"):
                    assert wanted in options.split(","), f"{where} lacks {wanted}: {options}"
        else:
            fstype, source = machine.succeed(f"findmnt -n -o FSTYPE,SOURCE -M {prefix or '/'}").split()
            assert (fstype, source) == ("ext4", device), f"root is {fstype} on {source}"
        machine.succeed(f"test \"$(findmnt -n -o FSTYPE -M {prefix}/boot)\" = vfat")
        machine.succeed(f"{cryptsetup} isLuks --type luks2 /dev/disk/by-partlabel/{luks_label}")

    def installer_function(body):
        # The installer's own functions, with the state its earlier stages set.
        setup = (
            f"set -euo pipefail; export LC_ALL=C; source {install_script}; "
            f"system={system}; select_storage; test \"$storage\" = {storage}; "
            "disk=/dev/vda; target=/dev/disk/by-id/virtio-root; selected_identity=$(disk_identity); "
        )
        return f"bash -c '{setup}{body}'"

    def usage(machine, where):
        # {"Data": ("single", used bytes), "Metadata": ("DUP", used bytes), ...}
        rows = re.findall(r"^(\w+), (\w+): total=\d+, used=(\d+)$", machine.succeed(f"btrfs filesystem df -b {where}"), re.M)
        return {name: (kind, int(used)) for name, kind, used in rows}

    def storage_check():
        return target.execute(f"su - {user} -c 'app-configs-verify-first-boot --storage-only' 2>&1")

    def login_on_tty2(greeter_running=False):
        if greeter_running:
            target.succeed("systemctl start getty@tty2.service")
            # The greeter takes the first console when it starts. Switch only
            # after that, or the user name is typed into the greeter.
            target.wait_until_succeeds("pidof tuigreet", timeout=120)
        else:
            target.wait_until_tty_matches("1", "login:", timeout=60)
        target.send_key("ctrl-alt-f2")
        target.wait_until_succeeds("test $(cat /sys/class/tty/tty0/active) = tty2", timeout=30)
        target.wait_until_tty_matches("2", "login:", timeout=60)
        target.send_chars(user + "\n")
        target.wait_until_tty_matches("2", "(?i)password:", timeout=30)
        target.send_chars(LOGIN + "\n")
        target.wait_until_succeeds(f"loginctl list-sessions --no-legend | grep '{user}.*tty2'", timeout=60)
        target.succeed("rm -f /tmp/sudo-ready")
        target.send_chars("sudo -p 'Recovery sudo: ' -v && touch /tmp/sudo-ready\n")
        target.wait_until_tty_matches("2", r"(?m)^Recovery sudo: *$", timeout=30)
        target.send_chars(LOGIN + "\n")
        target.wait_until_succeeds("test -e /tmp/sudo-ready", timeout=30)

    def set_boot_generation(machine, command):
        machine.succeed(command)
        machine.succeed(f"{profile}/bin/switch-to-configuration boot")

    with subtest("format a blank disk with Disko; the installer verifies its mounts"):
        installer.start()
        installer.wait_for_unit("multi-user.target")
        installer.succeed("test $(readlink -f /dev/disk/by-id/virtio-root) = /dev/vda")
        installer.fail("blkid /dev/vda")
        installer.succeed(f"echo -n {PASSPHRASE} > /run/test-passphrase")
        installer.succeed(prepare)
        assert_layout(installer, "/mnt")
        installer.succeed(installer_function("verify_mounts"))
        if btrfs:
            measured["findmnt_home"] = {
                "plain_source": installer.succeed("findmnt -nro SOURCE -M /mnt/home").strip(),
                "nofsroot": installer.succeed("findmnt -nro FSTYPE,OPTIONS,FSROOT,SOURCE --nofsroot -M /mnt/home").strip(),
            }
            # A read-only subvolume, then the wrong subvolume at /home: both refused.
            installer.succeed("mount -o remount,bind,ro /mnt/home")
            installer.fail(installer_function("verify_mounts"))
            installer.succeed("mount -o remount,bind,rw /mnt/home")
            installer.succeed(installer_function("verify_mounts"))
            installer.succeed(f"umount /mnt/home && mount -o subvol=@snapshots,compress=zstd:3,noatime {device} /mnt/home")
            installer.fail(installer_function("verify_mounts"))
            installer.succeed(f"umount /mnt/home && mount -o subvol=@home,compress=zstd:3,noatime {device} /mnt/home")
            installer.succeed(installer_function("verify_mounts"))

    with subtest("install the system; the installer releases every mount and the mapper"):
        installer.succeed(f"nixos-install --no-channel-copy --no-root-passwd --system {system}", timeout=1800)
        installer.succeed(f"nixos-enter --root /mnt -c 'echo {user}:{LOGIN} | chpasswd'")
        if btrfs and not benchmark:
            # Copy only the fixture built with this driver. The two local
            # guest stores do not have a signing key or a network cache.
            installer.succeed(
                "nix --extra-experimental-features nix-command copy --offline --no-check-sigs "
                f"--to 'local?root=/mnt' {candidate}",
                timeout=900,
            )
            installer.succeed(f"install -D -m 0444 {update_flake} /mnt/var/tmp/rehearsal-flake.nix")
        installer.succeed("install -d -m 0755 /mnt/var/lib/app-configs")
        installer.succeed("echo virtio-root > /mnt/var/lib/app-configs/install-disk-id")
        installer.succeed("sync")
        if btrfs:
            installer.succeed("btrfs filesystem sync /mnt")
            profiles = usage(installer, "/mnt")
            assert profiles["Data"][0] == "single", profiles
            assert profiles["Metadata"][0] == "DUP", profiles
            measured["profiles"] = {name: kind for name, (kind, _) in profiles.items()}
            measured["data_allocated_bytes"] = profiles["Data"][1]
            measured["metadata_allocated_bytes"] = profiles["Metadata"][1]
        measured["store_apparent_bytes"] = int(installer.succeed("du -sb /mnt/nix/store | cut -f1", timeout=900))
        installer.succeed(installer_function("verify_mounts"))
        if btrfs:
            # A mount the profile does not know keeps the mapper open.
            installer.succeed(f"mkdir /mnt/extra && mount -o subvol=@snapshots {device} /mnt/extra")
            installer.fail(installer_function("target_mounted=true; release_target"))
            installer.succeed(f"test -e {device}")
            installer.succeed(f"{mount_existing}")
            installer.succeed("umount /mnt/extra && rmdir /mnt/extra")
        installer.succeed(installer_function("target_mounted=true; release_target"))
        installer.fail("findmnt -rn -o TARGET | grep -E '^/mnt(/|$)'")
        installer.fail(f"test -e {device}")
        installer.shutdown()

    with subtest("cold boot the installed system through UEFI and LUKS"):
        target.state_dir = installer.state_dir
        boot_target()
        target.succeed("test -d /sys/firmware/efi && test -s /boot/EFI/BOOT/BOOTX64.EFI")
        assert_layout(target)
        target.succeed(f"test \"$(findmnt -n -o FSTYPE -T /nix/store)\" = {storage}")
        good = target.succeed("readlink -f /run/booted-system").strip()
        assert good == system
        good_generation = target.succeed(f"basename $(readlink {profile})").strip().removeprefix("system-").removesuffix("-link")
        assert good_generation.isdigit()
        target.wait_for_unit("greetd.service")
        target.wait_for_unit(f"home-manager-{user}.service")
        target.succeed(f"test -s /home/{user}/.config/niri/config.kdl")
        target.succeed("swapon --show=NAME --noheadings | grep -q zram")
        target.succeed("systemd-analyze cat-config systemd/sleep.conf | grep -Eqx 'AllowHibernation=(no|false)'")
        measured["kernel"] = target.succeed("uname -r").strip()
        measured["root_options"] = target.succeed("findmnt -n -o OPTIONS -M /").strip()
        measured["luks_allows_discards"] = "allow_discards" in target.succeed(f"dmsetup table {device}")
        measured["failed_units"] = target.succeed("systemctl list-units --state=failed --no-legend --plain | awk '{print $1}'").split()

    with subtest("the shipped storage verifier accepts the installed profile"):
        status, output = storage_check()
        measured["storage_check"] = output.splitlines()
        assert status == 0, output
        assert "RESULT  Required checks passed" in output, output
        assert "PASS  Boot disk matches the recorded persistent identity" in output, output
        if btrfs:
            for mountpoint in SUBVOLUMES:
                assert f"PASS  {mountpoint} is a read-write Btrfs subvolume on the installed LUKS mapper" in output, output
            assert "PASS  Btrfs device error counters: 0" in output, output
            measured["btrfs_devices"] = target.succeed("ls /sys/fs/btrfs/$(findmnt -n -o UUID -M /)/devices /sys/fs/btrfs/$(findmnt -n -o UUID -M /)/devinfo").split()
        else:
            assert "PASS  Root EXT4 recorded errors: 0" in output, output

    if benchmark:
        with subtest("measure five repeated offline storage workloads"):
            target.succeed("test -z \"$(ip -4 route show default; ip -6 route show default)\"")
            target.wait_for_unit("docker.service")
            if btrfs:
                target.succeed("systemctl stop snapper-timeline.timer snapper-cleanup.timer btrfs-scrub@-.timer")
            status, output = target.execute(
                "systemd-run --quiet --wait --unit=niri-storage-benchmark "
                "--property=Type=exec --property=RuntimeMaxSec=18min "
                "--property=StandardOutput=file:/run/niri-storage-benchmark.json "
                "--property=StandardError=journal+console "
                "--setenv=PATH=$PATH --setenv=HOME=/root --setenv=LC_ALL=C "
                f"--setenv=BENCHMARK_STORAGE={storage} "
                f"--setenv=BENCHMARK_USER={user} --setenv=BENCHMARK_BASH={bench_bash} "
                "/run/current-system/sw/bin/python3 /etc/app-configs/storage-benchmark.py",
                timeout=timedelta(minutes=19),
            )
            assert status == 0, (output, target.succeed("journalctl -u niri-storage-benchmark --no-pager -n 40"))
            result = target.succeed("cat /run/niri-storage-benchmark.json")
            print("NIRI_STORAGE_BENCHMARK_BEGIN")
            print(json.dumps(json.loads(result), indent=2))
            print("NIRI_STORAGE_BENCHMARK_END")
        return

    with subtest("boot another generation; the shipped maintenance command selects the rollback"):
        if btrfs:
            other = candidate
            assert other != good
            target.succeed(
                f"su - {user} -c 'mkdir -p ~/Projects/app-configs/nix && "
                "cd ~/Projects/app-configs && git init -q && "
                "cp /var/tmp/rehearsal-flake.nix nix/flake.nix && git add nix/flake.nix && "
                "git -c user.name=Rehearsal -c user.email=rehearsal@example.invalid commit -qm staged'"
            )
            revision = target.succeed(f"su - {user} -c 'git -C ~/Projects/app-configs rev-parse HEAD'").strip()
            login_on_tty2(greeter_running=True)
            target.send_chars("sys-update --apply > /tmp/update-report 2>&1; echo $? > /tmp/update-status\n")
            target.wait_until_succeeds("test -s /tmp/update-status", timeout=300)
            report = target.succeed("cat /tmp/update-report")
            assert target.succeed("cat /tmp/update-status").strip() == "0", report
            assert re.search(rf"PASS  Staged generation \d+ \(base\), commit {revision}", report), report
            target.succeed(f"test $(readlink -f {profile}) = {other}")
            target.succeed(f"test $(readlink -f /run/booted-system) = {good}")
            target.send_chars("exit\n")
        else:
            other = target.succeed("readlink -f /run/current-system/specialisation/no-greeter").strip()
            assert other != good
            set_boot_generation(target, f"nix-env -p {profile} --set {other}")
        target.shutdown()
        boot_target()
        target.succeed(f"test $(readlink -f /run/booted-system) = {other}")
        target.fail("systemctl is-active greetd.service")
        with subtest("guest GC keeps the known-good closure and boot entry"):
            root = "/nix/var/nix/gcroots/rehearsal-known-good"
            target.succeed(f"nix-store --add-root {root} --realise {good}")
            target.succeed(f"test $(readlink -f {root}) = {good}")
            target.succeed(
                f"nix-store --gc --print-roots | grep -F -- '{root}' | grep -F -- '{good}'"
            )
            marker = target.succeed(
                "printf '%s\\n' protected-generation-rehearsal > /var/tmp/recovery-gc-probe; "
                "nix-store --add /var/tmp/recovery-gc-probe"
            ).strip()
            target.succeed(f"nix-store --delete {marker}")
            target.fail(f"test -e {marker}")
            target.fail(f"nix-store --delete {good}")
            target.succeed(f"test $(readlink -f {profile}-{good_generation}-link) = {good}")
            target.succeed(f"grep -Fl 'init={good}/init ' /boot/loader/entries/*.conf")
        login_on_tty2()
        target.send_chars(f"sys-update rollback {good_generation} > /tmp/rollback-report 2>&1; echo $? > /tmp/rollback-status\n")
        target.wait_until_succeeds("test -s /tmp/rollback-status", timeout=60)
        report = target.succeed("cat /tmp/rollback-report")
        assert target.succeed("cat /tmp/rollback-status").strip() == "0", report
        assert f"PASS  Generation {good_generation} (base) selected for the next boot only." in report, report
        entry = target.succeed(f"grep -Fl 'init={good}/init ' /boot/loader/entries/*.conf").strip()
        assert len(entry.splitlines()) == 1
        raw = bytes.fromhex(target.succeed(f"od -An -v -t x1 {ONESHOT}"))
        # The file name can hold the tries that are left; the name of the entry does not.
        name = re.sub(r"\+\d+(-\d+)?\.conf$", ".conf", entry.rsplit("/", 1)[-1])
        assert raw[4:].decode("utf-16-le").rstrip("\0") == name, (raw[4:].decode("utf-16-le"), name)
        target.send_chars("exit\n")
        target.shutdown()
        boot_target()
        # The one-shot entry applies to this boot only; the profile is unchanged.
        target.succeed(f"test $(readlink -f /run/booted-system) = {good}")
        target.succeed(f"test $(readlink -f {profile}) = {other}")
        target.wait_for_unit("greetd.service")
        if btrfs:
            # Restore loader.conf ownership after sys-update pinned the EFI default.
            target.succeed("bootctl --esp-path=/boot set-default '' && bootctl --esp-path=/boot set-preferred ''")
        set_boot_generation(target, f"nix-env -p {profile} --switch-generation {good_generation}")

    with subtest("restore the first generation from the installer, mounting only"):
        set_boot_generation(target, f"nix-env -p {profile} --set {other}")
        target.shutdown()
        installer.start()
        installer.wait_for_unit("multi-user.target")
        installer.succeed(f"echo -n {PASSPHRASE} > /run/test-passphrase")
        installer.succeed(mount_existing)
        assert_layout(installer, "/mnt")
        installer.succeed(installer_function("verify_mounts"))
        installer.succeed(
            f"nixos-enter --root /mnt -c 'nix-env -p {profile} --switch-generation {good_generation} && "
            f"{profile}/bin/switch-to-configuration boot'"
        )
        installer.succeed(installer_function("target_mounted=true; release_target"))
        installer.fail(f"test -e {device}")
        installer.shutdown()
        boot_target()
        target.succeed(f"test $(readlink -f /run/booted-system) = {good}")
        target.wait_for_unit("greetd.service")

    if btrfs:
        btrfs_subtests(target, user, device, measured, storage_check, boot_target)

    print(json.dumps({"measured": measured}, indent=2))


def btrfs_subtests(target, user, device, measured, storage_check, boot_target):
    def error_stats(as_user=False):
        read = "cat /sys/fs/btrfs/$(findmnt -n -o UUID -M /)/devinfo/1/error_stats"
        text = target.succeed(f"su - {user} -c '{read}'" if as_user else read)
        return {key: int(value) for key, value in (line.split() for line in text.splitlines())}

    def snapshot_ids():
        return set(target.succeed("find /home/.snapshots -maxdepth 1 -type d -name '[0-9]*' -printf '%f\\n'").split())

    with subtest("restore a deleted project file from an automatically managed home snapshot"):
        target.succeed('test "$(findmnt -n -o FSROOT -M /home/.snapshots)" = /@snapshots')
        target.succeed('test "$(stat -c %a:%U:%G /.snapshots)" = 700:root:root')
        target.fail(f"su - {user} -c 'test -x /home/.snapshots'")
        target.succeed('grep -Fx \'SNAPPER_CONFIGS="home"\' /etc/sysconfig/snapper')
        target.succeed("systemctl is-active snapper-timeline.timer && systemctl is-active snapper-cleanup.timer")
        calendar = target.succeed("systemctl show -P TimersCalendar snapper-timeline.timer")
        assert "OnCalendar=*-*-* 00:00:00" in calendar, calendar
        # Trigger the scheduled service directly so a calendar day need not elapse.
        # Stop the timers to keep the subsequent clock changes deterministic.
        target.succeed("systemctl stop snapper-timeline.timer snapper-cleanup.timer")
        project = f"/home/{user}/Projects/rehearsal"
        live = f"{project}/notes.bin"
        target.succeed(
            f"su - {user} -c 'mkdir -p {project} && head -c 1048576 /dev/urandom > {live} && "
            f"chmod 0640 {live} && touch -d 2020-01-02T03:04:05Z {live}'"
        )
        digest = target.succeed(f"sha256sum < {live}").split()[0]
        metadata = target.succeed(f"stat -c '%u:%g %a %y' {live}").strip()
        before = snapshot_ids()
        target.succeed("systemctl start --wait snapper-timeline.service")
        added = snapshot_ids() - before
        assert len(added) == 1, added
        snapshot = f"/home/.snapshots/{added.pop()}/snapshot"
        assert target.succeed(f"btrfs property get -ts {snapshot} ro").strip() == "ro=true"
        target.fail(f"touch {snapshot}/probe")
        target.succeed(f"rm {live}")
        started = time.monotonic()
        target.succeed(f"cp --archive --reflink=auto {snapshot}/{user}/Projects/rehearsal/notes.bin {live}", timeout=300)
        measured["home_file_restore_seconds"] = time.monotonic() - started
        assert measured["home_file_restore_seconds"] < 300
        assert target.succeed(f"sha256sum < {live}").split()[0] == digest
        assert target.succeed(f"stat -c '%u:%g %a %y' {live}").strip() == metadata

    with subtest("Snapper keeps the seven newest daily and four weekly home snapshots"):
        # Remove snapshots from the previous subtest. The following dates
        # exercise overlapping daily and weekly slots in a disposable guest.
        old = snapshot_ids()
        assert old
        target.succeed(f"snapper -c home delete {' '.join(sorted(old))}")
        ntp_running, _ = target.execute("systemctl is-active --quiet systemd-timesyncd.service")
        target.succeed("systemctl stop systemd-timesyncd.service btrfs-scrub@-.timer")
        target.fail("systemctl is-active --quiet systemd-timesyncd.service")
        original_time = target.succeed("date +%s").strip()
        days = [f"2024-03-{day:02d}" for day in (4, 11, 18, 25)]
        days += [f"2024-04-{day:02d}" for day in (1, 7, 8, 9, 10, 11, 12, 13, 14)]
        try:
            for day in days:
                target.succeed(
                    f"date -u -s '{day} 12:00:00' && "
                    f"printf '%s\\n' {day} > /home/snapper-rehearsal-day && "
                    # The simulated days pass within the unit's real-time burst window.
                    "systemctl reset-failed snapper-timeline.service && "
                    "systemctl start --wait snapper-timeline.service"
                )
            assert len(snapshot_ids()) == len(days)
            # Give every snapshot more than Snapper's default minimum age.
            target.succeed("date -u -s '2024-04-15 12:00:00'")
            target.succeed("systemctl start --wait snapper-cleanup.service")
            retained = target.succeed("cat /home/.snapshots/[0-9]*/snapshot/snapper-rehearsal-day").split()
            expected = {"2024-03-18", "2024-03-25", "2024-04-01"} | set(days[-7:])
            assert len(retained) == len(expected) and set(retained) == expected, retained
            assert len(snapshot_ids()) == len(expected)
            measured["home_snapshot_retention"] = sorted(retained)
        finally:
            target.succeed(f"date -s '@{original_time}'")
            target.succeed("systemctl start snapper-timeline.timer snapper-cleanup.timer btrfs-scrub@-.timer")
            if ntp_running == 0:
                target.succeed("systemctl start systemd-timesyncd.service")

    with subtest("home snapshots do not retain unreferenced Nix store paths"):
        target.succeed("printf '%s\\n' snapper-gc-test > /var/tmp/snapper-gc-test")
        path = target.succeed("nix-store --add /var/tmp/snapper-gc-test").strip()
        target.succeed(f"test -e {path}")
        target.succeed("nix-store --gc", timeout=180)
        target.fail(f"test -e {path}")

    with subtest("a snapshot stops at subvolume boundaries"):
        target.succeed("btrfs subvolume snapshot -r / /.snapshots/root-rehearsal")
        target.succeed("test -e /.snapshots/root-rehearsal/etc/NIXOS")
        # The other subvolumes are mounted over directories of the root
        # subvolume. Their content is not in a snapshot of the root.
        under_mountpoints = {}
        for inner, proof in (("home", f"{user}/Projects"), ("nix", "store"), ("var", "lib/nixos")):
            target.succeed(f"test -e /{inner}/{proof}")
            target.succeed(f"test -d /.snapshots/root-rehearsal/{inner}")
            target.fail(f"test -e /.snapshots/root-rehearsal/{inner}/{proof}")
            found = target.succeed(f"cd /.snapshots/root-rehearsal/{inner} && find . -mindepth 1 | head -n 20")
            under_mountpoints[inner] = found.split()
        measured["root_subvolume_under_mountpoints"] = under_mountpoints

    with subtest("the monthly read-only scrub publishes results to the ordinary user"):
        target.succeed("systemctl is-active btrfs-scrub@-.timer")
        target.succeed("systemctl cat btrfs-scrub@-.timer | grep -Fx 'OnCalendar=monthly'")
        target.succeed("test $(systemctl show -P Persistent btrfs-scrub@-.timer) = yes")
        target.succeed("systemctl cat btrfs-scrub@-.service | grep -F 'scrub start -B -r %f'")
        target.succeed("systemctl start --wait btrfs-scrub@-.service", timeout=900)
        assert "no errors found" in target.succeed("btrfs scrub status /")
        counters = error_stats(as_user=True)
        assert set(counters) >= {"write_errs", "read_errs", "flush_errs", "corruption_errs", "generation_errs"}, counters
        assert not any(counters.values()), counters
        status, output = storage_check()
        assert status == 0, output
        assert "PASS  Btrfs scheduled scrub finished without errors at" in output, output
        assert "Btrfs device occupation" in output, output
        assert "Btrfs metadata occupation" in output, output
        measured["healthy_storage"] = [
            line for line in output.splitlines() if any(
                name in line for name in ("occupation", "scheduled scrub", "Btrfs device error counters")
            )
        ]

    failure_containment(target, user, device, storage_check, boot_target)

    with subtest("a corrupted data block is detected, not returned, and fails the storage verifier"):
        victim = "/var/tmp/rehearsal-victim.bin"
        target.succeed(f"head -c 4194304 /dev/urandom > {victim} && sync && btrfs filesystem sync /var")
        # filefrag reports the extent in the filesystem's own address space.
        extent = re.search(r"^\s*0:\s+0\.\.\s*\d+:\s+(\d+)\.\.", target.succeed(f"filefrag -b4096 -v {victim}"), re.M)
        assert extent, "no extent found for the victim file"
        mapping = target.succeed(f"btrfs-map-logical -l {int(extent.group(1)) * 4096} {device}")
        device_offset = re.search(r"physical (\d+) device", mapping)
        assert device_offset, mapping
        physical = int(device_offset.group(1))
        assert physical % 4096 == 0, mapping
        target.succeed(
            f"dd if=/dev/urandom of={device} bs=4096 seek={physical // 4096} count=1 conv=notrunc oflag=direct status=none"
        )
        target.succeed("echo 3 > /proc/sys/vm/drop_caches")
        target.fail(f"cat {victim} > /dev/null")
        target.succeed("dmesg | grep -q 'csum failed'")
        assert error_stats()["corruption_errs"] >= 1
        # One device and the single data profile: there is no second copy to repair from.
        target.execute("systemctl start --wait btrfs-scrub@-.service", timeout=900)
        target.succeed("test $(systemctl show -P Result btrfs-scrub@-.service) = exit-code")
        report = target.succeed("btrfs scrub status /")
        measured["scrub_after_corruption"] = re.sub(r"\s+", " ", report[report.index("Error summary") :]).strip()
        assert "no errors found" not in report
        status, output = storage_check()
        measured["storage_check_after_corruption"] = [line for line in output.splitlines() if "Btrfs device" in line or line.startswith("RESULT")]
        assert status == 1, output
        assert "FAIL  Btrfs device error counters are non-zero: corruption_errs" in output, output
        assert re.search(r"FAIL  Btrfs scheduled scrub (failed|errors|interrupted) at", output), output
        assert "verify the independent backup" in output, output


def failure_containment(target, user, device, storage_check, boot_target):
    sentinel = "/var/tmp/rehearsal-durable"
    interrupted = "/var/tmp/rehearsal-interrupted"
    fill = "/var/tmp/rehearsal-space-holder"

    with subtest("power loss during a write preserves the synced checkpoint and mounts"):
        target.succeed(f"printf 'durable checkpoint\\n' > {sentinel} && sync -f /var")
        expected = target.succeed(f"sha256sum < {sentinel}").split()[0]
        ready = "/run/niri-interrupted-write-ready"
        gate = "/run/niri-interrupted-write-continue"
        target.succeed(f"mkfifo {gate}")
        writer = (
            f"exec 3>{interrupted}; dd if=/dev/urandom bs=1M count=8 status=none >&3 && "
            f"touch {ready} && read -r < {gate} && "
            f"dd if=/dev/urandom bs=1M count=120 status=none >&3 && sync -f {interrupted}"
        )
        target.succeed(
            "systemd-run --quiet --unit=rehearsal-interrupted-write --property=RuntimeMaxSec=60 "
            "--setenv=PATH=/run/current-system/sw/bin "
            "bash -ec " + shlex.quote(writer)
        )
        target.wait_until_succeeds(
            f"test -e {ready} && test $(stat -c %s {interrupted}) = 8388608 && "
            "systemctl is-active rehearsal-interrupted-write.service",
            timeout=30,
        )
        target.crash()
        boot_target()
        assert target.succeed(f"sha256sum < {sentinel}").split()[0] == expected
        status, detail = storage_check()
        assert status == 0, detail
        target.succeed(f"rm -f {interrupted}")

    with subtest("space exhaustion refuses overcommit and leaves existing data recoverable"):
        # A little more than the installed system uses, whatever its size is.
        used = int(target.succeed("df -B1 --output=used / | tail -1"))
        target.succeed(f"btrfs filesystem resize {used // 1024**3 + 5}G /", timeout=120)
        try:
            available = int(target.succeed("df -B1 --output=avail /var | tail -1"))
            assert available > 1024**3, available
            remaining, offset = available, 0
            allocation_limit = 1024**3
            for _ in range(48):
                if remaining <= 1024**3:
                    break
                chunk = min(allocation_limit, remaining - 512 * 1024**2)
                code, detail = target.execute(
                    f"LC_ALL=C fallocate -o {offset} -l {chunk} {fill} 2>&1"
                )
                remaining = int(target.succeed("df -B1 --output=avail /var | tail -1"))
                if code == 0:
                    offset += chunk
                else:
                    # Btrfs can refuse a large reservation while df still
                    # counts space available for smaller data extents.
                    assert "No space left on device" in detail, detail
                    allocation_limit = chunk // 2
                    if allocation_limit < 1024**2:
                        break
            assert 0 <= remaining <= 1024**3, (available, remaining, offset)
            code, detail = target.execute(
                f"LC_ALL=C fallocate -l {available + 1024**3} {fill}.overflow 2>&1"
            )
            assert code != 0 and "No space left on device" in detail, detail
            assert target.succeed(f"sha256sum < {sentinel}").split()[0] == expected
        finally:
            target.succeed(f"rm -f {fill} {fill}.overflow && btrfs filesystem resize max /")
        status, detail = storage_check()
        assert status == 0, detail

    with subtest("unsafe mounts and missing health data refuse readiness and updates"):
        scratch = "/run/storage-rehearsal"
        target.succeed(f"install -d -m 0700 -o {user} {scratch} && touch /run/empty-error-stats")
        user_cmd = f"runuser -u {user} -- env HOME=/home/{user} XDG_RUNTIME_DIR={scratch}"
        checks = (
            f"if {user_cmd} sys-readiness --json --storage-only; then exit 91; else test $? = 1; fi; "
            f"if {user_cmd} sys-update --apply 2>&1; then exit 92; else test $? = 1; fi"
        )
        release_snapshot_mounts = (
            "if findmnt -rn -M /home/.snapshots >/dev/null; then umount /home/.snapshots; fi; "
            "umount /.snapshots; "
        )
        mutations = (
            (
                release_snapshot_mounts + "mount -t tmpfs tmpfs /.snapshots; ",
                "/.snapshots is not a Btrfs mount",
            ),
            (
                release_snapshot_mounts + f"if mount -o subvol=@absent {device} /.snapshots; then exit 90; fi; ",
                "Cannot identify the /.snapshots mount",
            ),
            ("mount -o remount,bind,ro /home; ", "/home is read-only"),
            (
                "stats=/sys/fs/btrfs/$(findmnt -nro UUID -M /)/devinfo/1/error_stats; "
                "mount --bind /run/empty-error-stats \"$stats\"; ",
                "Btrfs device error counters unavailable",
            ),
        )
        boot_state = (
            "readlink /nix/var/nix/profiles/system; bootctl --esp-path=/boot list --json=short | "
            "jq -c '[.[] | {id, isDefault, isSelected}]'"
        )
        initial_boot_state = target.succeed(boot_state)
        for mutation, expected in mutations:
            result = target.succeed(
                "unshare --mount --propagation private bash -ec " + shlex.quote(mutation + checks)
            )
            assert expected in result, result
            assert "Storage verification failed" in result, result
            assert target.succeed(boot_state) == initial_boot_state
        status, detail = storage_check()
        assert status == 0, detail
