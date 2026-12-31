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
        target.succeed("systemctl start getty@tty2.service")
        if greeter_running:
            # The greeter takes the first console when it starts. Switch only
            # after that, or the user name is typed into the greeter.
            target.wait_until_succeeds("pidof tuigreet", timeout=120)
        elif not btrfs:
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

    def update(arguments="", expected_status=0):
        target.succeed("rm -f /tmp/update-status")
        target.send_chars(f"sys-update {arguments} > /tmp/update-report 2>&1; echo $? > /tmp/update-status\n")
        target.wait_until_succeeds("test -s /tmp/update-status", timeout=300)
        report = target.succeed("cat /tmp/update-report")
        assert target.succeed("cat /tmp/update-status").strip() == str(expected_status), report
        return report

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
            report = update("--apply")
            staged = re.search(rf"PASS  Staged generation (\d+) \(base\), commit {revision}", report)
            assert staged, report
            failed_generation = staged.group(1)
            target.succeed(f"test $(readlink -f {profile}) = {other}")
            target.succeed(f"test $(readlink -f /run/booted-system) = {good}")
            target.send_chars("exit\n")
        else:
            other = target.succeed("readlink -f /run/current-system/specialisation/no-greeter").strip()
            assert other != good
            set_boot_generation(target, f"nix-env -p {profile} --set {other}")
        # Btrfs stages a counted entry. The ext4 trial has no greeter at all.
        for _ in range(3 if btrfs else 1):
            target.shutdown()
            boot_target()
            target.succeed(f"test $(readlink -f /run/booted-system) = {other}")
            if btrfs:
                target.wait_until_succeeds("systemctl is-failed app-configs-login-ready.service", timeout=120)
            else:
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
        if btrfs:
            with subtest("fallback reports the failure and refuses the exhausted build"):
                target.shutdown()
                boot_target()
                target.succeed(f"test $(readlink -f /run/booted-system) = {good}")
                target.wait_for_unit("app-configs-boot-result.service")
                assert target.succeed("cat /run/app-configs-boot/failed-generation").strip() == failed_generation
                login_on_tty2(greeter_running=True)
                _, readiness = target.execute(f"su - {user} -c sys-readiness")
                assert f"Generation {failed_generation} did not reach the login screen three times" in readiness
                report = update()
                assert f"Booted system: {good}" in report, report
                assert f"System profile (generation {failed_generation}): {other}" in report, report
                report = update("--apply", expected_status=1)
                assert "already failed to start three times" in report, report
                target.succeed(f"test $(readlink -f {profile}) = {other}")
            with subtest("a one-time retry reaches the broken system before manual recovery"):
                report = update(f"rollback {failed_generation}")
                assert f"PASS  Generation {failed_generation} (base) selected for the next boot only." in report, report
                target.shutdown()
                boot_target()
                target.succeed(f"test $(readlink -f /run/booted-system) = {other}")
                # Each restart can take tty1 back while we type on tty2.
                target.wait_until_succeeds("systemctl is-failed greetd.service", timeout=120)
        login_on_tty2()
        report = update(f"rollback {good_generation}")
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
            with subtest("a committed revert can replace the failed system"):
                target.succeed(
                    f"su - {user} -c 'cd ~/Projects/app-configs && "
                    f"sed -i s@{other}@{good}@g nix/flake.nix && "
                    "git -c user.name=Rehearsal -c user.email=rehearsal@example.invalid commit -qam revert'"
                )
                login_on_tty2(greeter_running=True)
                report = update("--apply")
                assert f"Generation {failed_generation} failed to start" in report, report
                assert "PASS  Staged generation" in report, report
                target.succeed(f"test $(readlink -f {profile}) = {good}")
                target.send_chars("exit\n")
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
