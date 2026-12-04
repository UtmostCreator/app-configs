import json

PASSPHRASE = "test-passphrase"
LOGIN = "test-login"
ONESHOT = "/sys/firmware/efi/efivars/LoaderEntryOneShot-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f"


def run_storage_rehearsal(
    installer, target, mapper, user, system, prepare, mount_existing, cryptsetup, install_script
):
    device = f"/dev/mapper/{mapper}"
    # The LUKS label derives from the mapper, as in the Disko layout.
    luks_label = mapper.removesuffix("root") + "luks"
    profile = "/nix/var/nix/profiles/system"
    measured = {"storage": "ext4", "mapper": mapper}

    def boot_target():
        target.start()
        target.wait_for_text("[Pp]assphrase", timeout=120)
        target.send_chars(PASSPHRASE + "\n")
        target.wait_for_unit("multi-user.target")

    def assert_layout(machine, prefix=""):
        fstype, source = machine.succeed(f"findmnt -n -o FSTYPE,SOURCE -M {prefix or '/'}").split()
        assert (fstype, source) == ("ext4", device), f"root is {fstype} on {source}"
        machine.succeed(f"test \"$(findmnt -n -o FSTYPE -M {prefix}/boot)\" = vfat")
        machine.succeed(f"{cryptsetup} isLuks --type luks2 /dev/disk/by-partlabel/{luks_label}")

    def installer_function(body):
        # The installer's own functions, with the state its earlier stages set.
        setup = (
            f"set -euo pipefail; export LC_ALL=C; source {install_script}; "
            f"system={system}; "
            "disk=/dev/vda; target=/dev/disk/by-id/virtio-root; selected_identity=$(disk_identity); "
        )
        return f"bash -c '{setup}{body}'"

    def storage_check():
        return target.execute(f"su - {user} -c 'app-configs-verify-first-boot --storage-only' 2>&1")

    def login_on_tty2():
        target.wait_until_tty_matches("1", "login:", timeout=60)
        target.send_key("ctrl-alt-f2")
        target.wait_until_tty_matches("2", "login:", timeout=60)
        target.send_chars(user + "\n")
        target.wait_until_tty_matches("2", "(?i)password:", timeout=30)
        target.send_chars(LOGIN + "\n")
        target.wait_until_succeeds(f"loginctl list-sessions --no-legend | grep '{user}.*tty2'", timeout=60)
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

    with subtest("install the system; the installer releases every mount and the mapper"):
        installer.succeed(f"nixos-install --no-channel-copy --no-root-passwd --system {system}", timeout=1800)
        installer.succeed(f"nixos-enter --root /mnt -c 'echo {user}:{LOGIN} | chpasswd'")
        installer.succeed("install -d -m 0755 /mnt/var/lib/app-configs")
        installer.succeed("echo virtio-root > /mnt/var/lib/app-configs/install-disk-id")
        installer.succeed("sync")
        measured["store_apparent_bytes"] = int(installer.succeed("du -sb /mnt/nix/store | cut -f1", timeout=900))
        installer.succeed(installer_function("verify_mounts"))
        installer.succeed(installer_function("target_mounted=true; release_target"))
        installer.fail("findmnt -rn -o TARGET | grep -E '^/mnt(/|$)'")
        installer.fail(f"test -e {device}")
        installer.shutdown()

    with subtest("cold boot the installed system through UEFI and LUKS"):
        target.state_dir = installer.state_dir
        boot_target()
        target.succeed("test -d /sys/firmware/efi && test -s /boot/EFI/BOOT/BOOTX64.EFI")
        assert_layout(target)
        target.succeed('test "$(findmnt -n -o FSTYPE -T /nix/store)" = ext4')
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
        assert "PASS  Root EXT4 recorded errors: 0" in output, output

    with subtest("boot another generation; the shipped maintenance command selects the rollback"):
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

    print(json.dumps({"measured": measured}, indent=2))
