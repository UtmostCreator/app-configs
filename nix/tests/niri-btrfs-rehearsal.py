import json
import re

PASSPHRASE = "test-passphrase"
MAPPER = "/dev/mapper/linux-niri-root"
SUBVOLUMES = {
    "/": "@",
    "/home": "@home",
    "/nix": "@nix",
    "/var": "@var",
    "/.snapshots": "@snapshots",
}


def run_btrfs_rehearsal(installer, target, user, system, prepare, mount_existing, cryptsetup):
    profile = "/nix/var/nix/profiles/system"
    measured = {}

    def boot_target():
        target.start()
        target.wait_for_text("[Pp]assphrase", timeout=120)
        target.send_chars(PASSPHRASE + "\n")
        target.wait_for_unit("multi-user.target")

    def assert_layout(machine, prefix=""):
        for mountpoint, subvolume in SUBVOLUMES.items():
            where = (prefix + mountpoint).rstrip("/") or "/"
            fstype, source, options = machine.succeed(f"findmnt -n -o FSTYPE,SOURCE,OPTIONS -M {where}").split()
            assert fstype == "btrfs", f"{where} is {fstype}"
            assert source == f"{MAPPER}[/{subvolume}]", f"{where} comes from {source}"
            for wanted in ("rw", "noatime", "compress=zstd:3", f"subvol=/{subvolume}"):
                assert wanted in options.split(","), f"{where} lacks {wanted}: {options}"
        machine.succeed(f"test \"$(findmnt -n -o FSTYPE -M {prefix}/boot)\" = vfat")
        machine.succeed(f"{cryptsetup} isLuks --type luks2 /dev/disk/by-partlabel/linux-niri-luks")

    def usage(machine, where):
        # {"Data": ("single", used bytes), "Metadata": ("DUP", used bytes), ...}
        rows = re.findall(r"^(\w+), (\w+): total=\d+, used=(\d+)$", machine.succeed(f"btrfs filesystem df -b {where}"), re.M)
        return {name: (kind, int(used)) for name, kind, used in rows}

    def error_stats(as_user=False):
        read = "cat /sys/fs/btrfs/$(findmnt -n -o UUID -M /)/devinfo/1/error_stats"
        text = target.succeed(f"su - {user} -c '{read}'" if as_user else read)
        return {key: int(value) for key, value in (line.split() for line in text.splitlines())}

    def set_boot_generation(machine, command):
        machine.succeed(command)
        machine.succeed(f"{profile}/bin/switch-to-configuration boot")

    with subtest("format a blank disk with Disko and install the system"):
        installer.start()
        installer.wait_for_unit("multi-user.target")
        installer.succeed("test $(readlink -f /dev/disk/by-id/virtio-root) = /dev/vda")
        installer.fail("blkid /dev/vda")
        installer.succeed(f"echo -n {PASSPHRASE} > /run/test-passphrase")
        installer.succeed(prepare)
        assert_layout(installer, "/mnt")
        installer.succeed(f"nixos-install --no-channel-copy --no-root-passwd --system {system}", timeout=1800)
        installer.succeed(f"nixos-enter --root /mnt -c 'echo {user}:test-login | chpasswd'")
        installer.succeed("sync && btrfs filesystem sync /mnt")
        profiles = usage(installer, "/mnt")
        assert profiles["Data"][0] == "single", profiles
        assert profiles["Metadata"][0] == "DUP", profiles
        measured["profiles"] = {name: kind for name, (kind, _) in profiles.items()}
        measured["data_allocated_bytes"] = profiles["Data"][1]
        measured["metadata_allocated_bytes"] = profiles["Metadata"][1]
        measured["store_apparent_bytes"] = int(installer.succeed("du -sb /mnt/nix/store | cut -f1", timeout=900))
        measured["closure_nar_bytes"] = int(
            installer.succeed(f"nix-store -qR {system} | xargs nix-store -q --size | awk '{{s += $1}} END {{print s}}'")
        )
        installer.succeed(f"umount -R /mnt && cryptsetup close {MAPPER.rsplit('/', 1)[1]}")
        installer.shutdown()

    with subtest("cold boot the installed system through UEFI and LUKS"):
        target.state_dir = installer.state_dir
        boot_target()
        target.succeed("test -d /sys/firmware/efi && test -s /boot/EFI/BOOT/BOOTX64.EFI")
        assert_layout(target)
        target.succeed("test \"$(findmnt -n -o FSTYPE -T /nix/store)\" = btrfs")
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
        measured["btrfs_progs"] = target.succeed("btrfs --version | head -n1").strip()
        measured["root_options"] = target.succeed("findmnt -n -o OPTIONS -M /").strip()
        measured["luks_allows_discards"] = "allow_discards" in target.succeed(f"dmsetup table {MAPPER}")
        # The host enables the weekly fstrim timer (NixOS default) and its LUKS
        # mapping does not pass discards. Record what a trim does here.
        status, output = target.execute("fstrim -v / 2>&1")
        measured["fstrim_root"] = f"exit {status}: {output.strip()}"
        measured["fstrim_timer"] = target.execute("systemctl is-enabled fstrim.timer")[1].strip()
        measured["failed_units"] = target.succeed("systemctl list-units --state=failed --no-legend --plain | awk '{print $1}'").split()

    with subtest("the shipped ext4 storage check refuses the Btrfs root"):
        status, output = target.execute(f"su - {user} -c 'app-configs-verify-first-boot --storage-only' 2>&1")
        assert status != 0, output
        assert "Expected an EXT4 root" in output, output

    with subtest("boot another generation, then return to the first"):
        other = target.succeed("readlink -f /run/current-system/specialisation/no-greeter").strip()
        assert other != good
        set_boot_generation(target, f"nix-env -p {profile} --set {other}")
        target.shutdown()
        boot_target()
        target.succeed(f"test $(readlink -f /run/booted-system) = {other}")
        target.fail("systemctl is-active greetd.service")
        set_boot_generation(target, f"nix-env -p {profile} --switch-generation {good_generation}")
        target.shutdown()
        boot_target()
        target.succeed(f"test $(readlink -f /run/booted-system) = {good}")
        target.wait_for_unit("greetd.service")

    with subtest("restore the first generation from the installer, mounting only"):
        set_boot_generation(target, f"nix-env -p {profile} --set {other}")
        target.shutdown()
        installer.start()
        installer.wait_for_unit("multi-user.target")
        installer.succeed(f"echo -n {PASSPHRASE} > /run/test-passphrase")
        installer.succeed(mount_existing)
        assert_layout(installer, "/mnt")
        installer.succeed(
            f"nixos-enter --root /mnt -c 'nix-env -p {profile} --switch-generation {good_generation} && "
            f"{profile}/bin/switch-to-configuration boot'"
        )
        installer.succeed(f"umount -R /mnt && cryptsetup close {MAPPER.rsplit('/', 1)[1]}")
        installer.shutdown()
        boot_target()
        target.succeed(f"test $(readlink -f /run/booted-system) = {good}")
        target.wait_for_unit("greetd.service")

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

    with subtest("scrub is clean and an ordinary user can read the error counters"):
        target.succeed("btrfs scrub start -B /", timeout=900)
        assert "no errors found" in target.succeed("btrfs scrub status /")
        counters = error_stats(as_user=True)
        assert set(counters) >= {"write_errs", "read_errs", "flush_errs", "corruption_errs", "generation_errs"}, counters
        assert not any(counters.values()), counters

    with subtest("a corrupted data block is detected and not returned"):
        victim = "/var/tmp/rehearsal-victim.bin"
        target.succeed(f"head -c 4194304 /dev/urandom > {victim} && sync && btrfs filesystem sync /var")
        # filefrag reports the extent in the filesystem's own address space.
        extent = re.search(r"^\s*0:\s+0\.\.\s*\d+:\s+(\d+)\.\.", target.succeed(f"filefrag -b4096 -v {victim}"), re.M)
        assert extent, "no extent found for the victim file"
        mapping = target.succeed(f"btrfs-map-logical -l {int(extent.group(1)) * 4096} {MAPPER}")
        device_offset = re.search(r"physical (\d+) device", mapping)
        assert device_offset, mapping
        physical = int(device_offset.group(1))
        assert physical % 4096 == 0, mapping
        target.succeed(
            f"dd if=/dev/urandom of={MAPPER} bs=4096 seek={physical // 4096} count=1 conv=notrunc oflag=direct status=none"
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
        # The verifier's question, answerable without root: is any counter non-zero?
        target.succeed(f"su - {user} -c 'grep -q \"^corruption_errs [1-9]\" /sys/fs/btrfs/*/devinfo/1/error_stats'")

    print(json.dumps({"measured": measured}, indent=2))
