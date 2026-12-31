---
documentation:
  schema_version: 1
  id: DOC-0034
  kind: guide
  status: active
  summary: "Install and recover linux-niri"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Install and recover linux-niri

**Fresh installation and recovery.** The Kingston installation has booted on the destination laptop. For that working installation, use the [existing-system upgrade instructions](niri-first-boot-handoff.md#adopt-this-profile-on-an-existing-niri-installation). Keep the working NixOS/GNOME PC available throughout. The milestone is a blank target disk, a fresh home, and an authenticated first Niri login with a working terminal, launcher and network. Record build, VM and laptop results separately in [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md).

## Choose a session or a clean install

**On the existing Niri laptop, keep Niri as the daily session.** This profile
already uses greetd, tuigreet and Veila (swaylock before 2026-12-30), with GNOME Shell and GDM excluded.
The GNOME-named screencast portal and GNOME Keyring serve separate roles. Keep
them until their replacements pass the portal and login tests.
[GNOME dependency boundary](../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md)

**On a GNOME machine where you need to try both desktops, keep one greeter.**
The build-only `linux-desktop-pilot` profile already declares GDM, GNOME as
the default, and Niri as an additional session. Its storage settings are
placeholders. Use it in a VM, or as a reference when preparing a candidate
against the target machine's own hardware and storage configuration. Before
any physical trial, preserve and boot-test a known-good GNOME generation and
keep a recovery TTY available. [Desktop decision](../../architecture/decisions/0012-desktop-compositor-gnome-niri-hyprland.md)

Save your work, log out of GNOME, select your account at GDM, choose
**Niri** in the gear menu and sign in. To switch back, log out and select
**GNOME** there. The session locker protects the running session and unlock
returns to it. If you need to keep GNOME logged in during an experiment, test
GDM's **Switch User** with a separate disposable account. Logging out first
keeps the same account's systemd user services, portals and session
environment from being shared by two active desktops. Validate both
sessions' lock/unlock, suspend/resume, display hotplug and login before
relying on that machine for daily work.
[GDM session-selection procedure](https://ubuntu.com/project/docs/maintainers/test-plans/desktop-team/GDM/#test-case-1)

**For a clean installation, select the verified Niri installer USB from the
firmware's one-time UEFI boot menu.** The installer is a separate boot choice
from the installed OS and its recovery generations. Keep the normal boot
entry first. Boot the USB for preflight or rescue and explicitly start
installation only after verifying the intended blank target. Disconnect
unrelated writable disks for the first install on a machine. Use the
existing-system upgrade workflow for an already installed Niri disk.
[Installer media guide](niri-install-media.md) · [NixOS USB boot instructions](https://nixos.org/manual/nixos/stable/#sec-booting-from-usb)

If the GNOME machine later moves to Niri permanently, remove GNOME Shell and
GDM in a separately reviewed Niri generation after the physical checks and a
rollback rehearsal. Retain the known-good GNOME generation until the new
configuration proves reliable.

For an external Kingston alongside Windows, start with the [step-by-step walkthrough](kingston-install-walkthrough.md).

Media preparation has a separate [flash drive and Kingston guide](niri-install-media.md).

## 1. Get Claude working before touching a disk

On the working PC, open a terminal in the reviewed checkout. Run `claude --version` and then `claude`. Complete the interactive sign-in if requested. Ask it to identify the host output, explain the target-disk checks below and find the recovery instructions. A version string proves the binary starts. An answer in that session proves account access. Keep this terminal available while the laptop boots its installer. [Claude Code quickstart](https://code.claude.com/docs/en/quickstart)

The project installer ISO includes Claude Code, Codex CLI, Git and Disko in its live environment. It also carries the built target in its read-only Nix store. After booting it, run `claude --version` and `codex --version` from the live `nixos` account. This account can elevate without a password. Keep Claude in its ordinary shell and run privileged installation commands yourself. On a support PC missing the CLI, use the project package without changing the workstation profile. From the repository root on x86-64 Linux, including a networked installer with the accepted checkout, use:

```bash
nix --extra-experimental-features 'nix-command flakes' run --no-update-lock-file ./nix#install-claude -- --version
nix --extra-experimental-features 'nix-command flakes' run --no-update-lock-file ./nix#install-claude
```

Use an ordinary account. Prefer signing in on the PC so the live USB holds no account credentials. Keep passwords, keys and backup recovery material out of chat, command arguments, Git and evidence. The operator controls disk selection, writes, passwords and reboots. Keep an offline copy of this page for loss of network or assistant access.

## 2. Select and build the deployment

Use a clean checkout at the accepted commit, whose hardware module has been checked against the destination. Reuse the portable module if it covers the storage and boot requirements. For networked installation on a fresh live system, set `CONFIG_SOURCE` to the repository URL or an offline Git bundle containing that commit and `INSTALL_REV` to the full SHA from the working PC. As the ordinary installer user:

```bash
git clone "${CONFIG_SOURCE:?select the repository or offline bundle}" app-configs
cd app-configs
git switch --detach "${INSTALL_REV:?specify the reviewed commit}"
git rev-parse HEAD
git status --porcelain
```

Compare the printed SHA to the deployment record and require an empty status. On the laptop's live USB, `nixos-generate-config --show-hardware-config --no-filesystems` supplies discovery data. Review the storage-controller, firmware, graphics, CPU and initrd requirements against `nix/hosts/linux-niri/hardware.nix`. Keep Disko as the owner of LUKS and mounts. The generic module is only a starting point. For the attached-SSD route collect this information on the laptop before preparing its disk on the PC.

On the working Linux PC, `bash ops/install.sh --host linux-niri --dry-run` previews preparation and `bash ops/install.sh --host linux-niri` builds the system with one Nix job and two build cores. This selector finishes after the build. Formatting, installation and activation have separate steps.

Run the following builds and VM checks **one at a time on the working PC**, from the root of that checkout. Overlapping Nix evaluations, two guests and ISO compression exhausted this workstation’s RAM and swap during preparation. Finish each command before starting the next, including jobs in other terminals. Before each heavy step check `free -h` and `cat /proc/pressure/memory`. Defer the step if the desktop is under memory pressure. Keep the resulting host store path in the deployment record and label it `ACCEPTED_SYSTEM`. Rebuild the image after changing the destination hardware module:

```bash
git rev-parse HEAD
git status --porcelain
sha256sum nix/flake.lock
nix flake check --max-jobs 1 --cores 2 --no-update-lock-file ./nix
nix build --max-jobs 1 --cores 2 --no-update-lock-file --no-link --print-out-paths \
  ./nix#nixosConfigurations.linux-niri.config.system.build.toplevel
nix build --max-jobs 1 --cores 2 --no-update-lock-file --no-link ./nix#disko ./nix#install-claude
installer=$(nix build --max-jobs 1 --cores 2 --no-update-lock-file --no-link --print-out-paths ./nix#niri-installer-iso)
sha256sum "$installer"/iso/*.iso
nix build --max-jobs 1 --cores 2 --no-update-lock-file --no-link -L ./nix#niri-session-vm-test
nix build --max-jobs 1 --cores 2 --no-update-lock-file --no-link -L ./nix#niri-workload-isolation-vm-test
nix build --max-jobs 1 --cores 2 --no-update-lock-file --no-link -L ./nix#niri-install-test
```

The session and workload-isolation tests boot one shared guest, `nix/tests/niri-vm-node.nix`, with a fixed configuration revision. A commit that leaves that guest unchanged reuses both results from the store; the install test keeps the real revision and is rebuilt. To retry an edited test script without a rebuild, build the test's `.driver` output once and run its `bin/nixos-test-driver --test-script <file>` in a memory-bounded scope with a short `TMPDIR`. `QEMU_OPTS="-smp 4"` shortens such a driver run by about a quarter; the packaged tests keep one virtual CPU because 1 run in 25 with four timed out.

Niri has no display output in those two guests, so no window takes keyboard focus there. A third test boots the same system with a virtual GL GPU for the checks that need focus: typing into a terminal, window focus order and unlocking with the password. It renders through a GPU of the machine that runs it, which the Nix build sandbox does not offer, so build its driver and run that, about 30 s:

```bash
nix build --max-jobs 1 --cores 2 --no-update-lock-file -o result-niri-graphical ./nix#niri-graphical-vm-driver
run=$(mktemp -d /tmp/ng.XXXXXX)
(cd "$run" && systemd-run --user --scope -p MemoryMax=5G -p MemorySwapMax=1G -- \
  env TMPDIR="$run" XDG_RUNTIME_DIR="$run" timeout 300 "$OLDPWD"/result-niri-graphical/bin/nixos-test-driver)
```

It stops at once when the machine has no usable DRM render node, and at its first subtest when Niri still has no output. The install test stays the release gate for installation and recovery; it is not needed for each change to the session.

The storage rehearsal installs the ext4 layout on a blank encrypted virtual disk and runs the installer's mount and release functions, the shipped storage verifier and `sys-update rollback` against it, about four minutes and 4.1 GiB. It leaves out the NVIDIA boot entry, so it runs where the install test cannot fetch the NVIDIA installer; it does not replace that test's first-login and network checks. `linux-niri` is ext4 and the default. Btrfs is selected for new installations; its experimental output `linux-niri-btrfs` has a rehearsal of its own, `niri-btrfs-rehearsal-test`, run the same way. In that guest `sys-update --apply` staged the prebuilt candidate from a clean pinned Git revision, and the guest rebooted into it before returning to the earlier closure by one-shot rollback. The Btrfs live ISO uses the separate rehearsal below ([ADR-0051](../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md#decision-2026-12-05), [T-0066](../../work/active/T-0066-btrfs-niri-storage/ticket.md)):

```bash
nix build --max-jobs 1 --cores 2 --no-update-lock-file -o result-niri-ext4 ./nix#niri-ext4-rehearsal-test.driver
run=$(mktemp -d /tmp/ne.XXXXXX)
(cd "$run" && systemd-run --user --scope -p MemoryMax=6G -p MemorySwapMax=1G -- \
  env TMPDIR="$run" XDG_RUNTIME_DIR="$run" timeout 1500 "$OLDPWD"/result-niri-ext4/bin/nixos-test-driver)
```

Record the repository SHA, lockfile digest, hardware revision, host output and resulting system store path. Retain the project ISO store path and SHA-256 and verify that digest on the transferred image. Build status, session VM results, UEFI disk rehearsal and hardware acceptance each have their own entry. The deployed system and Home Manager state versions are compatibility choices. Keep them fixed during routine dependency updates.

## Btrfs live installer rehearsal

`linux-niri-btrfs` is the experimental Btrfs profile. `linux-niri` and `niri-installer-iso` remain the ext4 defaults. Use the existing ext4 kit to recover a deployed ext4 system. The Btrfs trial installs only to a blank, explicitly approved target. Keep the Kingston installation separate.

From the selected checkout on the build machine, build the image and driver sequentially with enough memory for the installer:

```bash
nix build --max-jobs 2 --cores 4 --no-update-lock-file --no-link --print-out-paths \
  ./nix#niri-btrfs-installer-iso
driver=$(nix build --max-jobs 2 --cores 4 --no-update-lock-file --no-link --print-out-paths \
  ./nix#niri-btrfs-install-test.driver)
run=$(mktemp -d /tmp/nb.XXXXXX)
systemd-run --user --scope -q -p MemoryMax=6G -p MemorySwapMax=2G \
  env TMPDIR="$run" XDG_RUNTIME_DIR="$run" timeout 1800 "$driver/bin/nixos-test-driver"
```

The driver attaches the Btrfs image with a synthetic deployment bundle as read-only UEFI USB media. Its target is a separate blank USB-backed virtual disk. To prepare a real kit later, use the [bundle and revision marker procedure](kingston-install-walkthrough.md) with the Btrfs image and the exact Btrfs system closure from the reviewed checkout. Record both original and prepared image digests. The test bundle is for the VM.

On that prepared live medium, clone the bundled revision as the ordinary installer user, run `bash ops/niri/install.sh --scan`, and confirm the target identity from `lsblk`. For the disposable trial, invoke the installer with the verified target and the values from the build record:

```bash
bash ops/niri/install.sh --install --target "${DISK:?verified blank guest disk}" \
  --revision "${ACCEPTED_REVISION:?reviewed commit}" \
  --system "${ACCEPTED_SYSTEM:?reviewed Btrfs system path}"
```

The ISO supplies the Disko formatting script and target closure in its read-only Nix store. The installer verifies the requested revision and system, requires the full device identity at confirmation and binds its temporary Disko alias only after the final blank-disk check. It verifies the installed mapper, ESP and five mounted subvolumes before releasing the target. Boot the disk alone, unlock LUKS, authenticate through tuigreet and check `sys-readiness --json --storage-only` from Niri. Record the selected revision, closure, all mounts and any failures. NixOS boot generations are the system rollback route. Local home snapshots and independent Kopia restore have separate acceptance checks.

### Btrfs storage monitoring

Use `sys-readiness --json --storage-only` as the ordinary user. It reports device error counters, device use, allocated and unallocated bytes, metadata headroom and the last scrub result. The experimental thresholds are 80% for a warning and 90% for a critical report. Check capacity and metadata headroom together. Readings without verified evidence appear as unknown.

The existing NixOS service runs a read-only scrub on the monthly calendar. `systemctl list-timers 'btrfs-scrub@*'` shows the schedule. `journalctl -u btrfs-scrub@-.service` shows the service result. On a failed or incomplete scrub or any nonzero error counter, examine the kernel journal and verify the independent backup. The pilot leaves LUKS discard handling on its existing settings. [ADR-0051](../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md)

### Recover one file from a local home snapshot

Snapper creates read-only snapshots of `/home`. Its timeline retains seven daily and four weekly slots. One snapshot can fill both slots. Snapshots are kept on the encrypted system disk. Use independent Kopia storage to recover from disk loss or to restore the vault and application data.

List home snapshots and select a number from before the unwanted change. Stage a copy next to the original file so you can compare without overwriting it.

```bash
sudo snapper -c home list
read -r -p 'Snapshot number: ' snapshot
[[ $snapshot =~ ^[0-9]+$ ]] || exit 1
source="/home/.snapshots/$snapshot/snapshot/$USER/Projects/path/to/file"
restored="$HOME/Projects/path/to/file.restored"
if sudo cp -aT --update=none-fail --reflink=auto -- "$source" "$restored"; then
  sudo sha256sum -- "$source" "$restored"
  sudo stat -c '%n %u:%g %a %y' -- "$source" "$restored"
fi
```

Check the matching hashes, ownership, mode and modification time before replacing the live path. Use the database's supported backup and restore procedure for database files. Use systemd-boot to return to an earlier system generation.

## 3. Test the VM, then the older laptop

Boot the selected x86-64 installer ISO with UEFI firmware, Secure Boot disabled, a writable virtual EFI variable store and a single empty virtio disk with the serial `niri-rehearsal`. The automated disk rehearsal allocates 48 GiB of virtual disk space and 4 GiB of guest memory. Exclude host disks and home-directory mounts. Verify `uname -m` and `test -d /sys/firmware/efi`. For a networked installation also verify connectivity. For the prepared offline route disconnect the network before booting. Record elapsed time and resource usage for this rehearsal using the [performance checks](../../work/active/T-0032-niri-trial-session/ticket.md#performance-at-each-milestone). Use the CLI available on the ISO to connect, for example `nmtui` on a NetworkManager image. Finish the remaining steps **inside the guest** before repeating the tested procedure on the laptop. The `niri-session-vm-test` output checks the authenticated graphical session. The `niri-install-test` output uses a test installer guest to populate a fresh encrypted disk; a separate UEFI guest boots that disk with its own Nix store. Repeat the runbook from the actual installer ISO to verify its networking, tools and rescue procedure.

The **older laptop is the first physical trial**. Boot the project USB there while the internal disk is still untouched. In the live shell check `uname -m` for `x86_64`, `cat /sys/firmware/efi/fw_platform_size` for `64`, `lsblk` for the internal disk and installer as distinct devices, and `ip link` for network adapters. Check usable video output and keyboard input and establish a network connection. Record the model, RAM, storage controller and graphics driver in the hardware review. If the laptop only offers legacy BIOS or 32-bit UEFI, this image’s x86-64 EFI loader cannot cover it. Record the result before proceeding to disk installation. Repeat hardware discovery and acceptance on any later laptop with different hardware.

| Route after rehearsal | Required evidence before writing |
| --- | --- |
| USB on the destination laptop | Confirm the internal target and its dedicated ESP plan. Identify the installer stick separately. Preserve or disconnect other disks. |
| Kingston SSD attached to the working PC | Confirm the target by its resolved whole-disk by-id path, model, serial and size locally. Protect every underlying disk of the running root, Nix store, boot, ESP and live media. Stop on any ambiguity, mount, active swap, LVM/RAID/crypt holder, name collision or missing disk guard. Leave the source system running throughout. |

Read-only identification on the installing machine:

```bash
lsblk -p -o NAME,PKNAME,TYPE,SIZE,MODEL,SERIAL,FSTYPE,PARTLABEL,MOUNTPOINTS
findmnt --real
swapon --show
ls -l /dev/disk/by-id/
```

Trace device-mapper, RAID and multi-device roots to all backing disks. Check kernel holders for the target and its children, including inactive-looking members claimed by another device. Require a whole disk under `/dev/disk/by-id/`; re-resolve it and repeat the checks immediately before any write. Compare partition labels across every attached disk. A USB bridge may change the by-id name after moving the SSD. Boot and rescue use the destination's actual partition identities. Save any needed data to independent media and verify a restore first.

**Attached-SSD formatting stays blocked ([ADR-0038](../../architecture/decisions/0038-disko-nixos-anywhere-fresh-hosts.md#open-decisions) asks whether to keep this route) until the later installer implements and tests these refusals.** A visual check alone is insufficient on the daily PC. Use only the target ESP; the portable host sets `boot.loader.efi.canTouchEfiVariables = false`. Omit the Disko option for writing firmware entries. Never activate the target on the source PC.

## 4. Install, enrol the account, cold boot

Inside the **disposable guest** use the pinned Disko CLI to prepare the disk, then install the exact system closure you built. Keep the target mounted for password enrolment.

These commands use the project ISO’s prebuilt system. A live RAM overlay can be smaller than the target closure.

Choose one preparation route below. Both use the same disk, mount and system checks and the same installation step. On the live ISO open a dedicated Bash shell and keep it through enrolment. Supply `ACCEPTED_SYSTEM` from the workstation build record. The example disk ID is exclusively for the disposable guest.

```bash
set -euo pipefail
DISK=/dev/disk/by-id/virtio-niri-rehearsal
test -b "$DISK"
test "$(lsblk -dnro TYPE "$DISK")" = disk
test ! -e /dev/mapper/linux-niri-root
test ! -e /dev/disk/by-partlabel/linux-niri-luks
test ! -e /dev/disk/by-partlabel/linux-niri-esp
test ! -L /mnt
mounted=$(findmnt -rn -o TARGET)
if grep -Eq '^/mnt(/|$)' <<<"$mounted"; then echo 'Install mount tree is in use'; exit 1; fi
if [[ -d /mnt && -n "$(ls -A /mnt)" ]]; then echo 'Install mount directory is occupied'; exit 1; fi
read -r system < /etc/app-configs/linux-niri-toplevel
test "$system" = "${ACCEPTED_SYSTEM:?copy the exact toplevel path from the build record}"
test -x "$system/bin/switch-to-configuration"
```

**Networked preparation.** In the accepted clean checkout inside the guest, generate the script for the selected device and read the account name.

```bash
rev=$(git rev-parse HEAD)
flake="git+file://$PWD?dir=nix&rev=$rev"
target_user=$(nix eval --raw -f nix/vars/default.nix username)
preview=$(nix run --max-jobs 1 --cores 2 --no-update-lock-file "$flake#disko" -- --dry-run --mode format,mount \
  --flake "$flake#linux-niri" --argstr targetDisk "${DISK:?select the verified guest disk}")
prepare=${preview##*$'\n'}
[[ "$prepare" == /nix/store/*-disko-format-mount/bin/disko-format-mount && -x "$prepare" ]]
```

**Prepared offline installation.** The live image carries the system closure and Disko tools. The offline rehearsal supplied the generated formatting script on a second read-only virtual CD labelled `NIRIFIX`. The live guest needed neither a checkout nor a flake evaluation. Prepare this kit **on the working PC** from the accepted checkout. For the archived development candidate, reconstruct its recorded Git tree before using the relative flake. The dry run generates a script in the store without touching a disk.

```bash
set -euo pipefail
DISK=/dev/disk/by-id/virtio-niri-rehearsal
kit=$(mktemp -d)
preview=$(nix run --max-jobs 1 --cores 2 --no-update-lock-file ./nix#disko -- \
  --dry-run --mode format,mount --flake ./nix#linux-niri --argstr targetDisk "$DISK")
prepare=${preview##*$'\n'}
[[ "$prepare" == /nix/store/*-disko-format-mount/bin/disko-format-mount && -x "$prepare" ]]
prep_root=${prepare%/bin/*}
nix-store --export "$prep_root" > "$kit/preparation.nar"
printf '%s\n' "${ACCEPTED_SYSTEM:?supply the recorded system path}" > "$kit/expected-target"
sha256sum "$kit/preparation.nar"
printf 'disk=%s\nprep_root=%s\nuser=%s\n' "$DISK" "$prep_root" "$(nix eval --raw -f nix/vars/default.nix username)"
```

Record the printed digest, disk, script root and user independently. To reproduce the virtual CD, use the pinned xorriso on the working PC and attach the resulting image to the guest as a second read-only CD, alongside the project ISO.

```bash
kit_iso="$kit.iso"
xorriso_root=$(nix build --inputs-from ./nix --no-update-lock-file --no-link --print-out-paths \
  --max-jobs 1 --cores 2 'nixpkgs#libisoburn^out')
"$xorriso_root/bin/xorriso" -as mkisofs -V NIRIFIX -R -o "$kit_iso" "$kit"
```

The test exported only the script store output. Its transitive references were already present on this exact live ISO. For the recorded virtio disk the export was 10,232 bytes, SHA-256 `7316c27b0b46a68d3199b76d2c4d32331b4a5dc2c9c72dd8f06d2e01c151f029`. Generate and rehearse a new export for a different disk identity.

**Back on the offline live ISO**, in the shell that completed the common checks, use the values from the trusted build record for `PREP_SHA256`, `PREP_ROOT`, `PREP_DISK` and `TARGET_USER`.

```bash
sudo mkdir -p /run/rehearsal
sudo mount -o ro /dev/disk/by-label/NIRIFIX /run/rehearsal
test "$DISK" = "${PREP_DISK:?supply the recorded by-id path}"
test "$(cat /run/rehearsal/expected-target)" = "$system"
printf '%s  %s\n' "${PREP_SHA256:?supply the recorded archive digest}" /run/rehearsal/preparation.nar | sha256sum -c -
imported=$(sudo nix-store --import < /run/rehearsal/preparation.nar)
test "$imported" = "${PREP_ROOT:?supply the recorded script root}"
prepare="$imported/bin/disko-format-mount"
test -x "$prepare"
nix-store -qR "$imported" | xargs -r nix-store --check-validity
target_user=${TARGET_USER:?supply the recorded account name}
```

**Install from either route.** Inspect that script and the store scripts it calls. Recheck the resolved target against the guest disk identity immediately before writing. Run the next block first on the blank virtual disk. For the later physical trial, use the verified single-target procedure in the [media guide](niri-install-media.md#install-directly-onto-the-kingston-then-move-it). Formatting writes GPT, a 1 GiB FAT32 ESP and LUKS2 with ext4. Enter the encryption passphrase at the prompt. The installed host uses zram and disables hibernation.

```bash
less "$prepare"
sudo "${prepare:?inspect the guest preparation script first}"
test "$(findmnt -n -M /mnt -o FSTYPE)" = ext4
test "$(findmnt -n -M /mnt/boot -o FSTYPE)" = vfat
test "$(readlink -f "$(findmnt -n -M /mnt -o SOURCE)")" = "$(readlink -f /dev/mapper/linux-niri-root)"
test "$(readlink -f "$(findmnt -n -M /mnt/boot -o SOURCE)")" = "$(readlink -f /dev/disk/by-partlabel/linux-niri-esp)"
lsblk -sp -o NAME,TYPE,FSTYPE /dev/mapper/linux-niri-root /dev/disk/by-partlabel/linux-niri-esp
```

Confirm the mounted devices trace to the virtual disk. Install the built system, then set the normal user's password before reboot. Verify the fallback loader on the target ESP. Record the system path and actual commands from the successful rehearsal before promoting the procedure to the laptop.

```bash
[[ "$target_user" =~ ^[a-z_][a-z0-9_-]*$ ]]
sudo nixos-install --no-root-passwd --no-channel-copy --root /mnt --system "${system:?build the target first}"
sudo nixos-enter --root /mnt -c "passwd $target_user"
findmnt /mnt/boot
sudo test -f /mnt/boot/EFI/BOOT/BOOTX64.EFI
```

Unmount the verified target ESP and root, then close its mapper. For the workstation route, move the powered-down SSD to the laptop. Remove the installer, select the target in destination firmware and cold boot. Check the LUKS prompt, tuigreet, wrong-password rejection, normal login, a second TTY and password-backed sudo. Compare `readlink -f /run/current-system` with the installation record. Persist the matching installation bundle and receipt before shutdown as described in the [first-boot handoff](niri-first-boot-handoff.md). The installed user can then recover the reviewed checkout offline.

From the first Niri session, open Ghostty with **Super+T**, Vicinae with **Alt+Space**, clipboard history with **Alt+V** and VS Code recents with **Alt+E**. Close Vicinae's welcome window first: while it is open the Alt+E picker does not appear. The application keys are the GNOME ones: **Alt+Shift+T** Ghostty, **F1** Brave, **Alt+Shift+E** VS Code and **Alt+1** KeePassXC; each focuses the application's last window or starts it, and pressed again goes back to the previous window. **Alt+Shift+F** sizes the focused window to 75% of the screen's width at full height and centres it, as on GNOME. Run `niri validate`, `nmtui`, `claude --version` and `codex --version`, save a screenshot under `~/Pictures/Screenshots` and log out with **Super+Shift+E**. Confirm the greeter requires authentication again. Home Manager activates with the host. Read the automatic summary in `~/Documents/app-configs-setup/Latest/Summary.txt`. For later changes use the integrated `sys-update` command. For older deployments without that command follow [Adopt this profile](niri-first-boot-handoff.md#adopt-this-profile-on-an-existing-niri-installation).

## 5. Prove recovery before selecting a shell

1. On the installed guest, boot the known-good generation once and record its generation and store path. Protect its system profile generation, boot entry and closure throughout the trial. Keep automatic generation pruning disabled and retain the systemd-boot entry. On the target, record `readlink -f /run/booted-system` and protect the closure with `sudo nix-store --add-root /nix/var/nix/gcroots/linux-niri-known-good --realise "$(readlink -f /run/booted-system)"`. Create that root only after boot-testing this generation. A GC root preserves the store path; keeping the system profile generation also preserves its boot entry.
2. Make a reviewed, reversible change to the target (for example a visible generation label), build from the clean checkout with the same lock and stage with `sys-update --apply` **on the destination only**. Confirm the default entry points to the candidate and preserves the working graphics variant. Check that two different system paths exist. Boot both via systemd-boot and record which path actually ran.
3. In the disposable guest, deliberately break graphical startup in a candidate generation. Use a TTY, or separately enrolled key-only SSH, to recover the working generation. Verify login and logout again. Record what failed and which recovery path worked.
4. Rehearse USB rescue with the network disconnected. After verifying disk identities, mount the existing root and ESP, inspect generations, restore a known-good default and cold boot without the USB. A rebuild only changes declared system and home configuration. Restore mutable files separately.

### Recover a stopped bar or file chooser from a text console

Use this when Niri is still running and Dux or the GTK file chooser
has stopped. The [offline guest trial](../../work/active/T-0032-niri-trial-session/ticket.md#text-console-recovery-on-december-31)
used tty1 for Niri and tty2 for the console. Confirm the sessions on your machine.

1. Press Ctrl+Alt+F2 and sign in as the desktop user. Run `loginctl list-sessions`.
   Find your graphical session. Check its ID with
   `loginctl show-session ID -p Name -p Type -p TTY`. Substitute the actual
   session number for `ID` throughout. Stop if you cannot identify your Wayland session.
2. Run `systemctl --user is-active niri.service`. If Niri is inactive, this
   procedure cannot bring back its windows.
3. Check `systemctl --user status dms.service xdg-desktop-portal-gtk.service`.
   For stopped services, run
   `systemctl --user start dms.service xdg-desktop-portal-gtk.service`.
   Check the status again. Leave the locker and keyring running.
4. Before leaving the console, run `loginctl lock-session ID` for the
   verified graphical session. Type `exit` to sign out of the console.
   Return to the graphical terminal identified in step 1. Use Ctrl+Alt+F1
   only for tty1. Verify that the lock screen appears before leaving the
   machine. Unlock with your password, check the bar and open a file dialog.

### Read-only inspection after an EXT4 incident

Use this only for a recurrence or a new integrity concern. The November repair already has a post-repair check. Boot the live installer, isolate the Kingston from other data disks and match its full by-ID link, model and capacity to the independent record. Inspect `lsblk -o NAME,TYPE,FSTYPE,SIZE,MOUNTPOINTS`. Stop if the encrypted partition is mounted or already has a mapping. In a fresh Bash shell:

```bash
set -euo pipefail
test -r /etc/app-configs/linux-niri-toplevel
read -rp 'Verified Kingston whole-disk by-ID path: ' DISK
[[ "$DISK" =~ ^/dev/disk/by-id/[A-Za-z0-9_.:+-]+$ && ! "$DISK" =~ -part[0-9]+$ ]]
test "$(lsblk -dnro TYPE "$DISK")" = disk
part="$DISK-part2"
test "$(readlink -e "$part")" = "$(readlink -e /dev/disk/by-partlabel/linux-niri-luks)"
test "$(lsblk -dnro PKNAME "$part")" = "$(lsblk -dnro KNAME "$DISK")"
node=$(lsblk -dnro KNAME "$part")
holders=$(ls -A "/sys/class/block/$node/holders")
test -z "$holders"
test ! -e /dev/mapper/niri-inspect
sudo cryptsetup open --readonly "$part" niri-inspect
mapper=/dev/mapper/niri-inspect
test "$(lsblk -dnro RO "$mapper")" = 1
test "$(lsblk -dnro FSTYPE "$mapper")" = ext4
mounted=$(lsblk -dnro MOUNTPOINTS "$mapper")
test -z "$mounted"
rc=0
sudo e2fsck -fn "$mapper" || rc=$?
printf 'Read-only EXT4 check exit %s\n' "$rc"
sudo cryptsetup close niri-inspect
```

A nonzero exit needs interpretation before any write or repair. If an identity or mount check stops the procedure after opening the mapper, inspect its users and close it only when idle. To retrieve logs without replaying the EXT4 journal, use a separate read-only mapping and `ro,noload` on an empty inspection mount point. Skipping replay can expose an inconsistent view. Unmount it before closing the mapping. [EXT4 mount documentation](https://www.kernel.org/doc/html/latest/admin-guide/ext4.html)

### Inspect an installed Btrfs disk from the live USB

Boot the reviewed Btrfs USB. Confirm the ESP and LUKS partition labels and trace both partitions to the approved whole disk. Keep the installed system powered off and use its normal interactive LUKS passphrase prompt. Run this read-only inspection in a dedicated Bash shell. It requires an unused mapper name and mount directory.

```bash
set -euo pipefail
test ! -e /dev/mapper/niri-inspect
test ! -e /run/niri-inspect
test ! -L /run/niri-inspect
lsblk -p -o NAME,PKNAME,TYPE,SIZE,MODEL,SERIAL,FSTYPE,PARTLABEL,MOUNTPOINTS
sudo cryptsetup isLuks --type luks2 /dev/disk/by-partlabel/linux-niri-btrfs-luks
sudo cryptsetup open --readonly /dev/disk/by-partlabel/linux-niri-btrfs-luks niri-inspect
sudo install -d -m 0700 /run/niri-inspect
for subvol in @ @home @var @nix @snapshots; do
  sudo install -d -m 0700 "/run/niri-inspect/$subvol"
  sudo mount -t btrfs -o "ro,rescue=nologreplay,subvol=$subvol" \
    /dev/mapper/niri-inspect "/run/niri-inspect/$subvol"
done
sudo install -d -m 0700 /run/niri-inspect/esp
sudo mount -t vfat -o ro /dev/disk/by-partlabel/linux-niri-btrfs-esp /run/niri-inspect/esp
findmnt -rn -o TARGET,SOURCE,FSTYPE,OPTIONS | grep -F '/run/niri-inspect/'
sudo cat /run/niri-inspect/@var/lib/app-configs/install-revision
```

Check the selected revision, all six read-only mounts, the boot entry under `esp/loader/entries` and required files under `@home`. If mounting fails, stop and record the kernel journal. If you copy files, use independent storage and verify the copy's hashes and permissions. Use a known-good systemd-boot generation for system rollback. Keep on-disk repair outside the inspection procedure. Clean up only the mapper and directories this attempt opened.

```bash
set -euo pipefail
for subvol in esp @snapshots @nix @var @home @; do
  path="/run/niri-inspect/$subvol"
  if findmnt -rn -M "$path" >/dev/null; then
    sudo umount "$path"
  fi
  if test -d "$path"; then sudo rmdir "$path"; fi
done
sudo cryptsetup close niri-inspect
if test -d /run/niri-inspect; then sudo rmdir /run/niri-inspect; fi
```

If a mount remains busy or the mapper cannot close, find the process or shell using it before shutting down.

### Restore a known-good generation on a healthy filesystem

For ext4, offline rescue uses the live ISO’s existing cryptsetup, mount and nixos-enter commands. Use an **empty, unmounted** `/mnt` on the live system. Confirm both partition symlinks belong to the selected disk. Require a free mapper name and no mounts at or below `/mnt` before starting this sequence. If either is occupied, identify the existing mappings and mounts before resuming. Run in a dedicated Bash shell:

```bash
set -euo pipefail
test ! -e /dev/mapper/linux-niri-root
mounted=$(findmnt -rn -o TARGET)
if grep -Eq '^/mnt(/|$)' <<<"$mounted"; then echo 'Rescue mount tree is in use'; exit 1; fi
test ! -L /mnt
sudo mkdir -p /mnt
test -z "$(ls -A /mnt)"
sudo cryptsetup open /dev/disk/by-partlabel/linux-niri-luks linux-niri-root
sudo mount /dev/mapper/linux-niri-root /mnt
sudo mount -o umask=0077 /dev/disk/by-partlabel/linux-niri-esp /mnt/boot
findmnt /mnt
findmnt /mnt/boot
sudo nixos-enter --root /mnt -c 'nix-env -p /nix/var/nix/profiles/system --list-generations'
```

In `sudo nixos-enter --root /mnt`, set `generation` to the boot-tested number you recorded. Restore the boot default with:

```bash
nix-env -p /nix/var/nix/profiles/system --switch-generation "${generation:?select the recorded generation}"
/nix/var/nix/profiles/system/bin/switch-to-configuration boot
```

Exit the chroot. Unmount `/mnt/boot`, then `/mnt`, and close `linux-niri-root` before removing the disk. Rescue never formats.

### Rehearse a Btrfs generation recovery from live media

Use the Btrfs ISO and the preceding read-only inspection to confirm the disk is healthy. Rehearse the write-capable recovery in a disposable VM. Start a dedicated Bash shell with an empty, unmounted `/mnt`. Use the whole-disk by-id path you verified during inspection.

```bash
set -euo pipefail
read -rp 'Verified Btrfs whole-disk by-id path: ' disk
[[ $disk == /dev/disk/by-id/* ]]
resolved=$(readlink -e -- "$disk")
test "$(lsblk -dnro TYPE "$resolved")" = disk
for label in linux-niri-btrfs-luks linux-niri-btrfs-esp; do
  partition=$(readlink -e "/dev/disk/by-partlabel/$label")
  test "/dev/$(lsblk -dnro PKNAME "$partition")" -ef "$resolved"
done
test ! -e /dev/mapper/linux-niri-btrfs-root
mounted=$(findmnt -rn -o TARGET)
if grep -Eq '^/mnt(/|$)' <<<"$mounted"; then echo 'Rescue mount tree is in use'; exit 1; fi
test ! -L /mnt
sudo mkdir -p /mnt
test -z "$(ls -A /mnt)"
alias_path=/dev/disk/by-id/app-configs-install-target
sudo ln -sT -- "$disk" "$alias_path"
trap 'sudo rm -f -- "$alias_path"' EXIT
sudo /etc/app-configs/linux-niri-mount
sudo nixos-enter --root /mnt -c 'nix-env -p /nix/var/nix/profiles/system --list-generations'
```

In `sudo nixos-enter --root /mnt`, run the same generation-selection and `boot` commands as above, using the recorded Btrfs generation. Exit the chroot, then run `sudo umount -R /mnt` and `sudo cryptsetup close linux-niri-btrfs-root`. Check that both succeeded before exiting the rescue shell and rebooting.

## 6. Accept the laptop and recover the data

Run `bash ops/niri/acceptance.sh --online` from the destination's Niri session after first login. Save the output locally with the deployment revision and boot entry. Repeat it after a firmware, graphics, system generation, or desktop-shell change. The command collects evidence without staging, locking, suspending, or writing to disks.

| Scope | Evidence to keep |
| --- | --- |
| Per reviewed release | Pin the system and app choices in the same flake. Build the system and ISO from the exact commit and lock, record the image checksum and both graphics variants, and run the session and encrypted recovery VMs. Exercise shell start and stop and the selected launcher workflows when their implementation changes. Once a shell and optional apps pass, include the chosen components in the integrated host and rebuild the install kit from that revision. |
| Per physical laptop and target disk | Review UEFI, storage, firmware and GPU compatibility. Select the disk locally and enrol LUKS and login credentials. Verify a disk-only cold boot, one authenticated TTY and sudo login, access to the USB recovery environment, lock on resume, intended external outputs, and essential devices. A laptop with different hardware needs its own evidence. |
| Per affected workflow | Test screen sharing and dummy-window exclusion when the browser, call app, portal or compositor changes. Retest USB, Bluetooth and A/V when the actual devices change. Enrol each required account locally. Restore a representative project and vault to independent storage before moving real data. |
| Incident follow-up | Journal verification and a targeted SMART test belong to a drive or filesystem incident. Keep the Kingston follow-up attached to that disk. |

The full rollback and write-capable USB recovery procedure belongs to the disposable VM for each release that changes it. On each laptop, confirm the USB can unlock and inspect the correct disk read-only. Exercise physical generation fallback when using staged updates or when a change affects boot or recovery. Keep the boot-tested entry and its closure throughout.

- Check laptop outputs, Wi-Fi, speakers, microphone, brightness, lid and suspend/resume. Lock, reject a wrong password, hotplug an external display while locked and unlock. Check that no unlocked frame appears on resume.
- In the actual browser/call application, share a window and a monitor to another client. Open/save through the GTK chooser. Retrieve a dummy credential after a cold login. Use dummy vault data to verify sensitive-window capture behaviour.
- Dux starts with the session ([ADR-0013](../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md)). Stop it (`systemctl --user stop dms`) and verify windows, locking and polkit still work. Select the right project with several Code windows open. [Shell trial criteria](../../work/active/T-0032-niri-trial-session/ticket.md)
- Before migrating personal data, restore a project, KeePassXC database, required application state and recovery material from Kopia to an independent destination. Open the restored copies and verify content and access locally. Enable account-bound services individually after enrolment.
- Keep the configuration commit, lock, ISO and checksum, Disko tools, system closure and this recovery procedure offline. Archive flake sources with `nix flake archive` and copy the built system and installer closures with `nix copy`; verify the cache can supply both on independent media. Fresh LUKS metadata, host keys and account state are machine-specific. [Flake sources](https://nix.dev/manual/nix/stable/command-ref/new-cli/nix3-flake-archive.html) · [Built closures](https://nix.dev/manual/nix/stable/command-ref/new-cli/nix3-copy.html)


### Btrfs spare-disk acceptance

Keep the working GNOME installation and the Kingston ext4 installation available. Separately verify the Kingston backup by restoring representative files to independent storage. The owner identifies and approves the blank spare by its whole-disk by-id path, resolved node, model, serial and capacity. The guided live installer expects the installer USB and a single idle blank USB target during the write phase.

Use a clean reviewed revision containing the P0 guest results. Record the full Git revision, lock digest, Btrfs closure, base and prepared ISO digests, EFI mode, and public device model and capacity. Keep serials and recovery material locally. Use the prepared Btrfs ISO and bundle from the same revision. Boot without the network first and compare the live closure marker and bundle revision against the record. Take the Kingston and any unrelated disks offline before the approved write phase.

After installation, verify a disk-only cold boot, LUKS prompt, ESP and subvolume identities, authenticated tuigreet and TTY, and the ordinary user's first-login report. Run:

```bash
sys-update
sys-readiness --json --storage-only
for target in / /home /nix /var /.snapshots /boot; do
  findmnt -M "$target" -o TARGET,SOURCE,FSTYPE,OPTIONS
done
niri msg outputs
```

Record the base and NVIDIA boots, the retained generation and the outcome of a one-shot recovery. Check the live USB's read-only inspection and separate Kopia restore. Exercise the destination laptop's lock-before-suspend, resume, monitor hotplug, network, audio and representative development session under T-0032. Review snapshot retention, scrub results, capacity and device counters during the proposed fourteen days of ordinary use.

Review the missed workload and write-latency limits before adopting the trial profile for daily use. Keep ext4 as the default until the owner accepts the physical Btrfs results and confirms that the deployment inventory contains zero Niri systems that depend on ext4. Keep the ext4 host and its recovery kit for every installation that still uses ext4. Preserve the ext4 recovery instructions and artifacts after its last deployment is retired. [Paired VM benchmark](../../work/active/T-0066-btrfs-niri-storage/evidence/2026-12-05-paired-vm-benchmark.md#paired-encrypted-vm-results-2026-12-05)

### Offline recovery kit

Use independent storage with room for both the ISO and closures. From the clean checkout, reuse the reviewed `flake`, `system` and `installer` values above. Set `cache` to a file-backed Nix cache on that storage. Archive sources and copy the actual build outputs separately:

```bash
nix flake archive --no-update-lock-file --to "${cache:?select the offline cache}" "$flake"
nix copy --to "$cache" "$system" "$installer" "$flake#disko" "$flake#install-claude"
```

On the machine that generated the verified target preview, copy its store output with `nix copy --to "$cache" "${prepare%/bin/*}"`. Repeat for each target-specific script in the kit. Retain a Git clone or bundle containing the selected commit, the ISO itself, its checksum and the runbook. Record how to access and verify the cache independently of the laptop. Before relying on it, boot the installer without network, import the recorded paths and confirm the exact host and storage tools are available. The running Claude service requires connectivity; the rescue instructions and tools must work offline.

For Kopia, work from a separate account or recovery environment. Test copies were made and restored in December 2026 ([T-0080](../../work/active/T-0080-backup-and-restore-proof/ticket.md#first-real-backup)); a lasting backup does not exist yet, and creating a repository for it needs the owner's approval ([ADR-0086](../../architecture/decisions/0086-backup-scope-verification-and-recovery.md)).

First compare the disk's ID and mount point with your private notes. Opening the wrong folder can leave a file in it. Then connect read-only and without a cache, because the usual connection can report success from its cache when the disk is damaged:

```bash
unset KOPIA_CACHE_DIRECTORY
check="${XDG_RUNTIME_DIR:?}/kopia-check.config"
kopia repository connect filesystem --readonly --config-file="$check" \
  --path="${repository:?folder of the backup repository}" \
  --content-cache-size-mb=0 --metadata-cache-size-mb=0
kopia --config-file="$check" repository status
```

Stop if the repository ID differs from your notes. Otherwise select a snapshot by its recorded ID, check it fully, and restore it to a **new, empty** folder on independent storage:

```bash
kopia --config-file="$check" snapshot list --all --json   # "id" is the snapshot, "rootEntry.obj" the object to restore
kopia --config-file="$check" snapshot verify --verify-files-percent=100 "${snapshot:?choose the recorded snapshot ID}"
kopia --config-file="$check" snapshot restore --no-overwrite-files \
  "${snapshot_object:?choose the recorded snapshot object}" "${restore_dir:?choose a new restore destination}"
```

Stop if the check reports an error, and do not repair or delete anything.

Compare representative project and application files locally, open the restored KeePassXC database, and exercise the recovery instructions without the original machine. Retain the snapshot identifier and outcome with the deployment record. Keep backup passwords, recovery identities and vault contents out of the record.
