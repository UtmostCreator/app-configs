import json
import re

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
    prepare, mount_existing, cryptsetup, install_script,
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
        else:
            target.wait_until_tty_matches("1", "login:", timeout=60)
        target.send_key("ctrl-alt-f2")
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
        if btrfs:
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
        login_on_tty2()
        target.send_chars(f"sys-update rollback {good_generation} > /tmp/rollback-report 2>&1; echo $? > /tmp/rollback-status\n")
        target.wait_until_succeeds("test -s /tmp/rollback-status", timeout=60)
        report = target.succeed("cat /tmp/rollback-report")
        assert target.succeed("cat /tmp/rollback-status").strip() == "0", report
        assert f"PASS  Generation {good_generation} (base) selected for the next boot only." in report, report
        entry = target.succeed(f"grep -Fl 'init={good}/init ' /boot/loader/entries/*.conf").strip()
        assert len(entry.splitlines()) == 1
        raw = bytes.fromhex(target.succeed(f"od -An -v -t x1 {ONESHOT}"))
        assert raw[4:].decode("utf-16-le").rstrip("\0") == entry.rsplit("/", 1)[-1]
        target.send_chars("exit\n")
        target.shutdown()
        boot_target()
        # The one-shot entry applies to this boot only; the profile is unchanged.
        target.succeed(f"test $(readlink -f /run/booted-system) = {good}")
        target.succeed(f"test $(readlink -f {profile}) = {other}")
        target.wait_for_unit("greetd.service")
        if btrfs:
            # Restore loader.conf ownership after sys-update pinned the EFI default.
            target.succeed("bootctl --esp-path=/boot set-default ''")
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
        btrfs_subtests(target, user, device, measured, storage_check)

    print(json.dumps({"measured": measured}, indent=2))


def btrfs_subtests(target, user, device, measured, storage_check):
    def error_stats(as_user=False):
        read = "cat /sys/fs/btrfs/$(findmnt -n -o UUID -M /)/devinfo/1/error_stats"
        text = target.succeed(f"su - {user} -c '{read}'" if as_user else read)
        return {key: int(value) for key, value in (line.split() for line in text.splitlines())}

    with subtest("restore a deleted project file from a read-only snapshot"):
        project = f"/home/{user}/Projects/rehearsal"
        kept = f"/.snapshots/home-rehearsal/{user}/Projects/rehearsal/notes.bin"
        target.succeed(f"su - {user} -c 'mkdir -p {project} && head -c 1048576 /dev/urandom > {project}/notes.bin'")
        digest = target.succeed(f"sha256sum < {project}/notes.bin").split()[0]
        target.succeed("btrfs subvolume snapshot -r /home /.snapshots/home-rehearsal")
        target.succeed(f"rm {project}/notes.bin")
        target.fail("touch /.snapshots/home-rehearsal/probe")
        target.succeed(f"su - {user} -c 'cp --reflink=auto {kept} {project}/notes.bin'")
        assert target.succeed(f"sha256sum < {project}/notes.bin").split()[0] == digest
        target.succeed(f"test $(stat -c %U {project}/notes.bin) = {user}")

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

    with subtest("scrub is clean and the storage verifier still passes"):
        target.succeed("btrfs scrub start -B /", timeout=900)
        assert "no errors found" in target.succeed("btrfs scrub status /")
        counters = error_stats(as_user=True)
        assert set(counters) >= {"write_errs", "read_errs", "flush_errs", "corruption_errs", "generation_errs"}, counters
        assert not any(counters.values()), counters
        status, output = storage_check()
        assert status == 0, output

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
        status, _ = target.execute("btrfs scrub start -B /", timeout=900)
        assert status != 0, "scrub reported success over a corrupted block"
        report = target.succeed("btrfs scrub status /")
        measured["scrub_after_corruption"] = re.sub(r"\s+", " ", report[report.index("Error summary") :]).strip()
        assert "no errors found" not in report
        status, output = storage_check()
        measured["storage_check_after_corruption"] = [line for line in output.splitlines() if "Btrfs device" in line or line.startswith("RESULT")]
        assert status == 1, output
        assert "FAIL  Btrfs device error counters are non-zero: corruption_errs" in output, output
