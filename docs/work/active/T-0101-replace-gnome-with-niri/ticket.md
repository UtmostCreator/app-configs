---
documentation:
  schema_version: 1
  id: T-0101
  kind: ticket
  status: in_progress
  summary: "Move useful GNOME features to Niri incrementally and prove recovery before final cutover"
  relations:
    related: [T-0029, T-0032, T-0066, T-0080, T-0081, T-0082, T-0090, T-0097, T-0099]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0101: How do we replace the GNOME system by Niri without losing anything?

Status: in_progress. Move useful features to Niri and remove redundant GNOME dependencies as each replacement is verified. Backup, rollback and daily use still gate the final cutover.

The owner, 2026-12-29: "next plan to backup and install later nixos niri gnome would be deleted".

**Owner update, 2026-12-31.** Retire GNOME code incrementally as useful features move to Niri. Keep the working GNOME profile available until step 8. The instruction does not identify or authorise erasing a disk.

### First migration checks

- **Folders.** Niri installs Thunar independently of the two-pane group. The [shared defaults](../../../../nix/modules/home/default-apps.nix) no longer use the GNOME Vicinae extension to choose a file manager. New Niri profiles get Thunar. Existing preferences survive activation. Check Super+E, open and save dialogs and USB eject on the laptop.
- **Hidden files.** Both Linux desktops now request hidden files in GTK 3 and 4 dialogs. The installed schemas define both boolean keys. The Nautilus preference stays in the GNOME host. The separate `gnome-files.nix` module is gone. [Firefox dialog checks](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#thunar-and-gtk-dialogs) covered the GTK portal in a guest. Repeat after activation on the laptop.
- **Taskbar.** [Dux on Niri](../T-0032-niri-trial-session/ticket.md#closing-windows-from-the-dock) grouped projects across workspaces and let us close one window in a guest. Verify the same controls on the laptop before retiring the GNOME profile.
- **Window switching.** [Niri uses its own focus order](../T-0031-compositor-neutral-window-actions/ticket.md#window-switching-on-december-31). Its shortcuts no longer write GNOME's saved window IDs. The GNOME fallback still uses them.
- **Installed packages.** The [audit](../T-0086-one-installer-per-command/ticket.md) checks Niri's installed packages directly. It no longer needs a GNOME build on Niri.
- **Services.** [Generation 6](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#desktop-dependencies) runs the portal backends and Secret Service without the GNOME desktop. The [guest checks](../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) covered GTK open and save and keyring retrieval after reboot. Verify screen sharing and credentials on the laptop before changing providers. Printing stays off under [ADR-0100](../../../architecture/decisions/0100-printing-and-scanning.md).

This page holds the order. The details stay in the tickets it links to.

## What the plan changes

| Before | Now |
| --- | --- |
| The settings in `/etc/nixos` of the GNOME computer move into this repository ([T-0029](../T-0029-nixos-system-ownership/ticket.md), [ADR-0092](../../../architecture/decisions/0092-nixos-system-configuration-owner.md)) | Not for GNOME: that would be work on a system that goes away. The Niri system is already described here completely |
| The 14 days count on Niri | Start only when setup is complete and the owner names the day |
| GNOME-specific assumptions in shared code | Remove them once Niri covers the useful behavior. Keep the existing login and recovery path working |

## Gaps identified on December 29

Read in the code on 2026-12-29:

1. **Niri does not update the pinned versions.** On that system `sys-update` is [maintenance.sh](../../../../nix/hosts/linux-niri/maintenance.sh). It builds the versions that `nix/flake.lock` names, and never runs `nix flake update`. Only [ops/update-all.sh](../../../../ops/update-all.sh) does, and it refuses to run on Niri. When GNOME is gone and no other computer runs it, Niri gets **no more security updates**.
   **Built on 2026-12-30, not run on the laptop:** `sys-update --upgrade` fetches the newer versions, builds the system with them and commits `nix/flake.lock` alone. It puts the lock file back when the fetch or the build fails. `sys-update --apply` then installs it.
2. **Niri shows no list of package changes** before it installs them. Nix has the command already: `nix store diff-closures`.
   **Built on 2026-12-30, not run on the laptop:** `--upgrade` and `--apply` print that list after the build and before anything is staged. Each run that changes something also writes a private log, which `sys-update-log` shows.
3. **Niri is not a complete replacement yet.** It was made as a small trial. Docker, Tailscale, the key remapping (`keyd`) and the NVIDIA driver are off there, and so are processor microcode updates, firmware updates and the disk health watch. About 80 programs of the `linux-desktop` profile are missing, among them most developer tools. [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) has the list.

## Order

A step starts only when the one before it is done. Earlier VM passes and the previous laptop installation apply to their recorded revisions.

**Guest evidence, 2026-12-29.** Both `niri-install-test` (ext4 installation and recovery)
and `niri-btrfs-install-test` (Btrfs live installation) passed on x86_64 Linux
at `dc973e68a680ae8ec1f7bea34052a88b24906195`. Reproduce with
`nix build --no-link --no-update-lock-file "git+file:.?rev=$(git rev-parse dc973e68)&dir=nix#niri-btrfs-install-test"`
or substitute the ext4 attribute. The Btrfs base ISO SHA-256 was
`5d32c476752f1790616e683c62714f10faff4ffffc4e40cacce2fad86360ba26`.
The offline kit needs a new checksum after adding the Git bundle. Independent
recovery, hardware acceptance and a clean release run remain open.

**P0 before freezing the kit.** Resolve the storage choice with [T-0066](../T-0066-btrfs-niri-storage/ticket.md) and [ADR-0051](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md). The current `linux-niri` default is ext4. Recovery of an existing ext4 machine can use it. A fresh install has a separate Btrfs acceptance requirement. Do not substitute an ext4 test for Btrfs evidence.

**Keep recovery disks, installer USB and destination separate.** Building the image leaves the USB unchanged. Writing it erases the selected USB. Confirm its identity and contents first, and keep both backup disks separate. The USB boots the installer. Installation erases a separately identified destination and requires its own approval.

| Step | Do | Done when | Who |
| --- | --- | --- | --- |
| 1. Backup | Repair what can report a false success in the Kopia scripts ([T-0090](../T-0090-sys-backup/ticket.md)). Then back up **every** folder that is needed, also settings, keys and the list of what is left out ([T-0080](../T-0080-backup-and-restore-proof/ticket.md)) | A fresh approved backup and [two independent copies](../../../guides/backup-list.md#8-prepare-for-recovery), each checked and restored from. Compare the restored data **with the old disk disconnected** and open the repository on another computer with the paper password | Owner and agent |
| 2. Keep the old way back | Put the files of `/etc/nixos` into the backup, never into Git: they can hold passwords. Save the header of the disk encryption (S08 in T-0080). Note the last GNOME version that works | All three can be recovered. If added since step 1, repeat the backup, verification and restore on both copies | Owner |
| 3. Prepare | Follow [the build guide](../../../platforms/nixos/niri-install.md#2-select-and-build-the-deployment) on a clean local commit. Match the hardware, lock digest, system, offline Git bundle, image and installation test to that revision and layout. Repeat steps 3 and 3a if 3b changes the candidate | [T-0032 milestone 2](../T-0032-niri-trial-session/ticket.md) records the exact candidate, passing tests and ISO SHA-256 | Agent |
| 3a. USB only | After approval to overwrite that USB, verify the transferred image against the recorded digest. Boot for inspection only | Screen, keyboard, network and expected destination identity confirmed. Stop before installation | Owner |
| 3b. Make Niri complete | Go through the list in [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md#compared-with-the-gnome-profile-2026-12-29): each part is needed, or not. Turn on microcode, firmware updates and the disk health watch first | Every row has an answer, and what is needed builds in the exact commit of step 3 | Owner, then agent |
| 3c. GNOME baseline | Before changing the destination, record pass, fail or untested on GNOME for network and remote login, screens and sound, lock and resume, sync, projects and the required apps in [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md). Keep private details off Git | A dated baseline for this computer distinguishes existing failures from regressions | Owner and agent |
| 4. Install | On a disk that does **not** hold GNOME, if there is one. Disconnect every other disk: the installer refuses to run beside them, which also protects GNOME ([ADR-0038](../../../architecture/decisions/0038-disko-nixos-anywhere-fresh-hosts.md)). Follow the [guide](../../../platforms/nixos/niri-install.md) | It starts from its own disk, and login, network, sound, screens, lock and suspend work | Owner |
| 5. Prove the way back | Update, restart, roll back, update again. Repair once from the USB stick. Then restore your data and repeat the GNOME baseline on Niri | Record the paired results in T-0032. Investigate each new failure before retiring the fallback | Owner and agent |
| 6. Close the update gap | Use the Niri updater chosen in answer 2. `sys-update --upgrade` (the owner made this the first priority on 2026-12-30) | A newer `flake.lock` reached Niri, was started and was rolled back | Agent |
| 7. Use it | On Niri, starting on the day the owner names once setup is complete. Complete 14 days of normal use, with the five results of the [finish line](../T-0097-real-computer-acceptance/ticket.md#finish-line). GNOME stays untouched | The owner says that Niri works for daily use | Owner |
| 8. Delete GNOME | Preserve the last verified GNOME revision before removing the remaining desktop target. Tagging and disk erasure each require separate authorisation | The [conditions for removing GNOME](../../../plans/niri-migration.md#gates-before-gnome-is-removed) are met, and all checks pass | Owner, then agent |

**Stop** when a restored file differs, when the disk cannot be named with certainty, when a check fails on the exact commit, or when a rollback does not start. If GNOME is intact, return to it. Otherwise use the proven recovery media. Record what happened.

**If there is only one disk,** step 4 erases GNOME. Then steps 1 and 2 are the only way back, and the old system cannot simply be started again. Do not begin before the second copy was restored on a different disk.

## What can go in step 8

Estimates from December 29, with the two remaining GNOME module sizes updated on December 31.

| Part | Lines | Condition |
| --- | ---: | --- |
| `nix/modules/home/gnome-extensions.nix`, `gnome-keybindings.nix` | 394 | No remaining GNOME desktop |
| `window-backend-gnome.sh` and `vicinae-focus-tracker.sh` | 104 | The window keys work on Niri ([T-0031](../T-0031-compositor-neutral-window-actions/ticket.md)) |
| `linux-desktop-pilot`, its virtual machine and its test | 294 | T-0029 is closed |
| 45 places in the Bash tests with the tag `gnome` | not counted | `bash ops/run-bats.sh --filter-tags gnome` lists them |
| The GNOME parts of `gui.nix` and `linux-desktop/home.nix` | not counted | Question 4 |

**Stays:** `ops/system-setup.sh` (757 lines) and its tests (1,797), because the WSL installation uses them. They go only when WSL is described in this repository ([ADR-0092](../../../architecture/decisions/0092-nixos-system-configuration-owner.md)). `ops/update-all.sh` stays for WSL, macOS and other Linux. The GNOME keyring and the GNOME screen-sharing portal stay too: Niri uses them ([ADR-0047](../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md)).

## Questions for the owner

These are the original recommendations. The dated answers below take precedence.

| # | Question | Recommended | Why |
| --- | --- | --- | --- |
| 1 | Which computer and which disk gets Niri? | A disk that does not hold GNOME | Then GNOME can still be started until step 8 |
| 2 | Do the 14 days count on Niri? | Answered in [T-0105, answer 21](../../archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30). Yes, from step 7 | They would otherwise test a system that is deleted afterwards |
| 3 | Who updates `flake.lock` when GNOME is gone? | First choice: WSL or another computer that runs `ops/update-all.sh` and is really used. If there is none, give the Niri `sys-update` this step | The first needs no new code. It breaks the day nobody uses that computer |
| 4 | Is a desktop on another Linux than NixOS still wanted? | No, keep only the command line there | `linux-desktop` is built around GNOME, and nobody has run it on another Linux |
| 5 | Which of the missing parts do you need on Niri? | Those that a project of yours uses | Installing everything again would also bring back what nobody uses |
| 6 | Does anyone else use this repository, or do you choose other programs on a work computer? | If not, remove the program selection menu after Niri is accepted | [Idea 3](../../../research/ideas-from-public-configs.md#should-the-idea-of-this-repository-change): the largest saving for one user |
| 7 | Is there a Mac that will really use this setup? | If not, only check that the Mac setup builds | Other work on it cannot be tried on a real computer |

## Answers, 2026-12-29

The owner: "i use all of Niri: Docker, Tailscale, printing, Android Studio, Obsidian, Telegram, Syncthing" and "i will use macos the setup i had (work profile most of the time) nvidia both laptops".

| About | Answer | What follows |
| --- | --- | --- |
| Question 5 | Six of the seven remain in scope after the December 31 printing decision | Check Docker, Tailscale, Android Studio, Obsidian, Telegram and Syncthing in step 3b |
| Question 7 | Yes. The Mac will be used with the setup it had, mostly with the work profile | The Mac setup stays and must work, not only build. Nothing was run on a Mac yet |
| Graphics, part of question 1 | Both laptops have an NVIDIA card | The driver is needed and is tested before GNOME goes |

**Updated 2026-12-31.** The owner settled questions 2, 3, 4 and the menu choice in 6 ([answers 2, 8, 12 and 21](../../archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). Count daily use on Niri, update pins there, keep other Linux systems CLI-only and retain explicit personal and work profiles when the menu goes. The first installation is recorded below. The remaining destination decision concerns the GNOME computer and its disk.

## Installed on one laptop, 2026-12-30

The owner installed `linux-niri-btrfs` at `6f478e4c` on the internal SSD of one laptop, beside a Windows disk, and it boots with the NVIDIA entry. This skipped steps 1 and 2 of the order above: no backup proof is recorded here. The installation used a script written on the live USB, which is lost. The [short route](../../../platforms/nixos/niri-install-media.md#the-short-route-three-commands) replaces it with `ops/niri/write-usb.sh`, `niri-install` and `niri-setup` (also `mise run setup`); none of the three has run end to end. Generation 6 booted with the step 3b additions ([T-0082](../T-0082-niri-laptop-missing-tools/ticket.md#compared-with-the-gnome-profile-2026-12-29)). Daily use remains open.

## Not included

A second desktop beside Niri, implementing the storage changes owned by [T-0066](../T-0066-btrfs-niri-storage/ticket.md), encrypted secrets in Nix, and new features for either desktop.

## Next step

**Owner:** confirm the inventory and independent recovery in step 1. Decide separately whether and when the GNOME computer follows.
