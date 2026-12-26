# TODO(niri-trial): pending test and removal, see T-0032.
import select
import shlex
import subprocess
from datetime import timedelta


def install_from_btrfs_iso(installer, target, qemu_img, expected_system, user):
    passphrase = "test-passphrase"
    login = "test-login"
    booted = "/run/booted-system"
    mapping = "linux-niri-btrfs-root"
    mapper = f"/dev/mapper/{mapping}"
    luks = "/dev/disk/by-partlabel/linux-niri-btrfs-luks"
    fixtures = installer.state_dir

    def command_bridge(machine):
        # Boot the production closures. The test starts its console bridge in
        # the running guest after a normal console login.
        script = (
            "set -eu; systemctl stop serial-getty@hvc0.service; "
            "exec </dev/hvc0 >/dev/hvc0; stty -F /dev/hvc0 raw -echo; "
            "echo Spawning backdoor root shell...; PS1= exec bash --norc /dev/hvc0"
        )
        machine.send_chars(
            "sudo -n systemd-run --collect --unit=niri-test-console "
            "--setenv=PATH=/run/wrappers/bin:/run/current-system/sw/bin "
            f"bash -c {shlex.quote(script)}\n"
        )
        assert machine.shell is not None
        ready, _, _ = select.select([machine.shell], [], [], 45)
        assert ready, "the guest console bridge did not start"
        machine.shell.settimeout(45)
        try:
            machine.connect()
        finally:
            machine.shell.settimeout(None)

    def layout_check(machine):
        for path, name in (
            ("/", "@"),
            ("/home", "@home"),
            ("/var", "@var"),
            ("/nix", "@nix"),
            ("/.snapshots", "@snapshots"),
        ):
            fs_type, source, root = machine.succeed(
                f"findmnt --nofsroot -rn -o FSTYPE,SOURCE,FSROOT -M {path}"
            ).split()
            assert (fs_type, root) == ("btrfs", f"/{name}")
            machine.succeed(f"test {source} -ef {mapper}")
        machine.succeed(f"cryptsetup isLuks --type luks2 {luks}")
        device = machine.succeed(f"cryptsetup status {mapping} | awk '$1 == \"device:\" {{print $2}}'").strip()
        assert device
        machine.succeed(f"test {device} -ef {luks}")
        machine.succeed(
            "test $(findmnt -rn -o FSTYPE -M /boot) = vfat && "
            "test $(readlink -e $(findmnt -rn -o SOURCE -M /boot)) = "
            "$(readlink -e /dev/disk/by-partlabel/linux-niri-btrfs-esp) && "
            "test -s /boot/EFI/BOOT/BOOTX64.EFI"
        )

    with subtest("boot the Btrfs installer ISO over UEFI"):
        subprocess.run([qemu_img, "create", "-f", "qcow2", fixtures / "linux-niri.qcow2", "48G"], check=True)
        installer.start()
        installer.wait_for_text(r"nixos@nixos", timeout=180)
        command_bridge(installer)
        installer.wait_for_unit("multi-user.target")
        installer.succeed("test -d /sys/firmware/efi && test $(findmnt -rn -o FSTYPE -M /iso) = iso9660")
        installer.succeed(f"grep -Fx {expected_system} /etc/app-configs/linux-niri-toplevel")
        installer.succeed("test -z \"$(ip -4 route show default; ip -6 route show default)\"")
        by_id = "find /dev/disk/by-id -maxdepth 1 ! -name '*-part[0-9]*' -name"
        (disk,) = installer.succeed(f"{by_id} 'usb-*niri-test-target*'").splitlines()
        (media,) = installer.succeed(f"{by_id} 'usb-*niri-test-media*'").splitlines()
        installer.succeed(f"test -b {disk} && test -b {media}")
        installer.fail(f"blkid {disk}")
        revision = installer.succeed("cat /iso/APP-CONFIGS-REVISION").strip()
        installer.succeed("runuser -u nixos -- git clone -q -b main /iso/app-configs.bundle /tmp/niri-live-checkout")
        installer.succeed("test -r /tmp/niri-live-checkout/ops/niri/install.sh")

    def install_cmd(device):
        return shlex.join([
            "bash", "/tmp/niri-live-checkout/ops/niri/install.sh", "--install", "--target", device,
            "--revision", revision, "--system", expected_system,
        ])

    def refused(device, reason):
        # Allocate a PTY as the live user, the same console guard used by
        # the interactive install. These refusals must complete without input.
        rc, report = installer.execute(
            f"runuser -u nixos -- script -qec {shlex.quote(install_cmd(device))} /dev/null </dev/null",
            timeout=30,
        )
        assert rc == 1 and reason in report, f"exit {rc}, expected {reason}: {report}"

    with subtest("refuse the live media, signatures, mounts and ambiguous target sets"):
        refused(media, "the live installer cannot be selected")
        installer.succeed(f"mkfs.ext4 -F {disk}")
        refused(disk, "expected only the installer and an idle blank USB target")
        installer.succeed(f"mount {disk} /mnt")
        refused(disk, "expected only the installer and an idle blank USB target")
        installer.succeed(f"umount /mnt && wipefs -a {disk}")
        subprocess.run([qemu_img, "create", "-f", "qcow2", fixtures / "spare.qcow2", "1G"], check=True)
        installer.send_monitor_command("drive_add 0 if=none,id=spare,file=spare.qcow2,format=qcow2")
        installer.send_monitor_command("device_add usb-storage,drive=spare,id=spare-usb,bus=niri-usb.0,serial=niri-test-spare")
        installer.wait_until_succeeds("test -b /dev/disk/by-id/usb-*niri-test-spare*", timeout=30)
        refused(disk, "expected only the installer and an idle blank USB target")
        installer.send_monitor_command("device_del spare-usb")
        installer.wait_until_fails("test -b /dev/disk/by-id/usb-*niri-test-spare*", timeout=30)
        installer.fail(f"blkid {disk}")

    installer.succeed(
        f"printf '%s\\n' {shlex.quote(install_cmd(disk))} > /tmp/niri-test-install"
    )

    with subtest("cancel when the confirmed identity differs from the selected disk"):
        installer.send_chars("bash /tmp/niri-test-install\n")
        installer.wait_until_tty_matches("1", "retype the entire displayed", timeout=timedelta(seconds=60))
        installer.send_chars(media + "\n")
        installer.wait_until_tty_matches("1", "operator cancelled or target did not match", timeout=timedelta(seconds=30))
        installer.fail(f"blkid {disk}")

    with subtest("install the bundled Btrfs system offline and release the disk"):
        installer.send_chars("bash /tmp/niri-test-install\n")
        installer.wait_until_tty_matches("1", "retype the entire displayed", timeout=timedelta(seconds=60))
        installer.send_chars(disk + "\n")
        installer.wait_until_tty_matches("1", "Enter password for", timeout=timedelta(seconds=90))
        installer.send_chars(passphrase + "\n")
        installer.wait_until_tty_matches("1", "again to be safe", timeout=timedelta(seconds=90))
        installer.send_chars(passphrase + "\n")
        installer.wait_until_tty_matches("1", "[Nn]ew password:|command failed at line", timeout=timedelta(seconds=900))
        install_log = installer.succeed("ls -t /tmp/niri-install.*/install.log | head -1").strip()
        installer.fail(f"grep -F 'command failed at line' {shlex.quote(install_log)}")
        installer.send_chars(login + "\n")
        installer.wait_until_tty_matches("1", "[Rr]etype new password:", timeout=timedelta(seconds=60))
        installer.send_chars(login + "\n")
        installer.wait_until_tty_matches("1", "mapping closed", timeout=timedelta(seconds=300))
        installer.succeed(f"grep -F 'System copy completed.' {shlex.quote(install_log)}")
        installer.fail(f"grep -Ei 'building .*\\.drv|derivations? will be built' {shlex.quote(install_log)}")
        installer.fail("findmnt -rn -o TARGET | grep -E '^/mnt(/|$)'")
        installer.fail(f"test -e {mapper}")
        installer.fail("test -L /dev/disk/by-id/app-configs-install-target")
        installer.succeed(f"cryptsetup isLuks --type luks2 {luks}")
        installer.shutdown()

    with subtest("cold boot the reviewed closure and authenticate through tuigreet"):
        target.state_dir = fixtures
        target.start()
        target.wait_for_text("[Pp]assphrase", timeout=180)
        target.send_chars(passphrase + "\n")
        target.wait_for_text(r"(?i)user(name)?", timeout=180)
        target.send_key("ctrl-alt-f2")
        target.wait_for_text(r"(?i)login:", timeout=60)
        target.send_chars(user + "\n")
        # OCR can misread letters in the console font at this resolution.
        target.wait_for_text(r"(?i)pass\w{2,6}:", timeout=45)
        target.send_chars(login + "\n")
        target.wait_for_text(rf"{user}@", timeout=30)
        target.send_chars("sudo -v\n")
        target.wait_for_text(r"(?i)pass\w{2,6}\s+for", timeout=45)
        target.send_chars(login + "\n")
        command_bridge(target)
        target.wait_for_unit("greetd.service")
        target.succeed(f"test $(readlink -f {booted}) = {expected_system}")
        target.succeed(f"test $(cat /var/lib/app-configs/install-revision) = {revision}")
        layout_check(target)
        report = f"/home/{user}/Documents/app-configs-setup/Latest"
        target.wait_until_succeeds(f"test -s {report}/Summary.txt", timeout=timedelta(seconds=300))
        receipt_status, _ = target.execute(f"grep -Fx 'RESULT  Automatic steps passed' {report}/Summary.txt")
        assert receipt_status == 0, target.succeed(
            f"grep -E '(FAIL|UNKNOWN)  ' {report}/Details.log || true"
        )
        target.succeed(f"grep -Fx 'SKIP  Offline; no default route' {report}/Details.log")
        checkout = f"/home/{user}/Projects/app-configs"
        target.succeed(
            f"runuser -u {user} -- git -C {checkout} rev-parse HEAD | "
            "cmp - /var/lib/app-configs/install-revision"
        )
        target.send_chars("exit\n")
        target.send_key("ctrl-alt-f1")
        exercise_first_login(target, user, login)

    with subtest("inspect the installed Btrfs disk read-only from the same live ISO"):
        evidence = "/var/tmp/niri-offline-recovery-check"
        target.succeed(f"printf 'Btrfs offline recovery\\n' > {evidence} && sync -f /var")
        checksum = target.succeed(f"sha256sum < {evidence}").split()[0]
        target.shutdown()
        installer.start()
        installer.wait_for_text(r"nixos@nixos", timeout=timedelta(seconds=180))
        command_bridge(installer)
        installer.succeed(
            f"printf '%s' {shlex.quote(passphrase)} | cryptsetup open --readonly --key-file - {luks} niri-inspect"
        )
        rescue = "/run/niri-inspect"
        rescue_mapper = "/dev/mapper/niri-inspect"
        installer.succeed(f"test $(blockdev --getro {rescue_mapper}) = 1")
        subvolumes = ("@", "@home", "@nix", "@var", "@snapshots")
        for subvolume in subvolumes:
            destination = f"{rescue}/{subvolume}"
            installer.succeed(
                f"mkdir -p {destination} && mount -t btrfs -o ro,rescue=nologreplay,subvol={subvolume} "
                f"{rescue_mapper} {destination} 2>&1"
            )
            assert installer.succeed(f"findmnt -rn -o FSROOT -M {destination}").strip() == f"/{subvolume}"
            installer.succeed(f"findmnt -rn -M {destination} -O ro | grep -q .")
        esp = f"{rescue}/esp"
        installer.succeed(
            f"mkdir -p {esp} && mount -t vfat -o ro /dev/disk/by-partlabel/linux-niri-btrfs-esp {esp}"
        )
        installer.succeed(f"findmnt -rn -M {esp} -O ro | grep -q . && test -s {esp}/EFI/BOOT/BOOTX64.EFI")
        assert installer.succeed(f"sha256sum < {rescue}/@var{evidence.removeprefix('/var')}").split()[0] == checksum
        installer.succeed(f"grep -Fx {revision} {rescue}/@var/lib/app-configs/install-revision")
        installer.fail(f"touch {rescue}/@var/tmp/writes-must-fail")
        for subvolume in ("esp", *reversed(subvolumes)):
            installer.succeed(f"umount {rescue}/{subvolume}")
        installer.succeed("cryptsetup close niri-inspect")
        installer.fail(f"test -e {rescue_mapper}")

    with subtest("the ISO's mount-only program restores the known-good boot entry"):
        alias = "/dev/disk/by-id/app-configs-install-target"
        installer.succeed(f"ln -sT -- {disk} {alias}")
        try:
            installer.succeed(
                f"printf '%s\\n' {shlex.quote(passphrase)} | /etc/app-configs/linux-niri-mount",
                timeout=180,
            )
            profile = "/nix/var/nix/profiles/system"
            installer.succeed(f"test $(cat /mnt/var/lib/app-configs/install-revision) = {revision}")
            find_entry = f"grep -lF 'init={expected_system}/init' /mnt/boot/loader/entries/*.conf"
            (entry,) = installer.succeed(find_entry).splitlines()
            entry = shlex.quote(entry)
            # Simulate the lost boot entry only on this disposable target.
            installer.succeed(f"rm -- {entry} && test ! -e {entry}")
            installer.succeed(
                f"nixos-enter --root /mnt -c 'test $(readlink -f {profile}) = {expected_system} && "
                f"nix-env -p {profile} --switch-generation 1 && {profile}/bin/switch-to-configuration boot'",
                timeout=180,
            )
            # The bootloader can regenerate the same entry under a new filename.
            restored_entries = installer.succeed(find_entry).splitlines()
            assert len(restored_entries) == 1, restored_entries
            installer.succeed(f"umount -R /mnt && cryptsetup close {mapping}")
            installer.fail(f"test -e {mapper}")
        finally:
            installer.succeed(f"rm -f -- {alias}")
        installer.shutdown()
        target.start()
        target.wait_for_text("[Pp]assphrase", timeout=timedelta(seconds=180))
        target.send_chars(passphrase + "\n")
        target.wait_for_text(r"(?i)user(name)?", timeout=timedelta(seconds=180))
