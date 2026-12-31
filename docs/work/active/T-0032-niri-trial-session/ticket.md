---
documentation:
  schema_version: 1
  id: T-0032
  kind: ticket
  status: open
  summary: "Prove the Niri installation and trial session"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0032: Prove the Niri installation and trial session

Status: open (checked on 2026-12-30, was blocked). Left first: Laptop checks: restore, rollback, rescue USB, Dux after a restart, screen sharing, sound. Earlier note: waiting. P0 kit freeze waits for independent recovery, target choice and T-0066. Older VM evidence remains valid for its tested revision.

System and session built. VM installation and recovery passed. Physical Niri login was reported. Storage and laptop acceptance remain open.

**Since 2026-12-29** the owner plans Niri as the only desktop, after a backup. [T-0101](../T-0101-replace-gnome-with-niri/ticket.md) has the order; this ticket keeps the evidence.

## Everything that belongs to the trial

The owner wants to find these parts easily, to test them and then remove them (26 December 2026).

| What | How to list it |
| --- | --- |
| Files and blocks in shared files | `git grep -n 'TODO(niri-trial)'` |
| Bash tests | `bash ops/run-bats.sh --filter-tags niri-trial` |

`niri-config.bats` checks that each file with Niri in its name has the line.
The Kopia check and `install-claude` no longer take their programs from this host (2026-12-26).

**When a mark may go.** The line says "this came with the trial", not "delete this now". The outcome of the trial decides:

| Part | Niri stays | Niri goes |
| --- | --- | --- |
| **Temporary:** the installer and its image, `ops/niri/`, the `niri-storage-*` guests | Remove it | Remove it |
| **In daily use:** the host and its settings, disk layout, first login, window helpers, `maintenance.sh`, the rollback and recovery tests | Keep it and take the mark off | Remove it |

Remove the temporary parts only when all three are true: the physical laptop is accepted (steps 3 to 5 below), a rollback and a rescue worked on it, and nothing in daily use calls them. The tests of rollback and recovery are never temporary while the laptop runs Niri. The pilot host belongs to [T-0029](../T-0029-nixos-system-ownership/ticket.md), which decides about it.

## Failed partition scan on 2026-12-31

**Fixed in source. Older installation media remain unsafe.** In a disposable test of [the installer](../../../../ops/niri/install.sh), the final target guard succeeded. A failed partition query with no output reached a whole-disk erase request. A failed query with one partition reached a request for that partition. A recording stub stopped at the first request. No disk was accessed.

The final guard now reads one listing, checks the target, each partition's parent, mounts and holders, then passes the checked names to the erase loop. A failed query stops before the first write even when it printed names. Confirmation and partial-write reporting are unchanged.

The [media test](../../../../tests/bash/niri-media-install.bats) recorded a request to erase an unchecked partition on the old code. It now refuses empty, failed, partial and mismatched listings before preparation. In a disposable NixOS guest, the installer refused a mounted second partition. After unmounting it requested both partitions in order and then the disk. A recorder replaced privileged writes. This did not test a physical installation.

Use a kit containing the corrected installer. [Writing the installer USB](../T-0102-usb-write-summary/ticket.md) has a separate identity check.

## Installation progress and next steps

**24 November 2026 · 50% (5 of 10 evidenced delivery milestones) · high complexity.** Each row below counts once when its stated result has evidence. This measures delivery coverage. The remaining rows vary greatly in effort. The decision register has the [individual ADR scores](../../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision) and [ranked software list](../../../platforms/nixos/niri-desktop-register.md#software-installation-order). [First-boot handoff](../../../platforms/nixos/niri-first-boot-handoff.md)

| State or next priority | Milestone | Evidence or completion condition | Decisions |
| --- | --- | --- | --- |
| Complete | Build the locked host and ISO | Target and integrated home built; installer checksum verified. | [ADR-0006](../../../architecture/decisions/0006-ai-clis-claude-code-and-codex.md), [ADR-0012](../../../architecture/decisions/0012-desktop-compositor-gnome-niri-hyprland.md), [ADR-0047](../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) |
| Complete | Install and log in on a blank VM disk | UEFI/LUKS boot, installed CLI startup, TTY and Niri login exercised. | [ADR-0038](../../../architecture/decisions/0038-disko-nixos-anywhere-fresh-hosts.md), [ADR-0041](../../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md), [ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) |
| Complete | Recover a virtual installation | Rollback and offline rescue passed. Encrypted VM exercised authenticated TTY rollback and offline rescue. | [ADR-0038](../../../architecture/decisions/0038-disko-nixos-anywhere-fresh-hosts.md), [ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) |
| Complete | Rehearse the first-boot handoff | Offline VM user login restored the checkout and bootstrap tools, wrote private reports and preserved local edits on a second run. | [ADR-0009](../../../architecture/decisions/0009-two-machines-one-history.md), [ADR-0040](../../../architecture/decisions/0040-macos-home-layout-and-cleanup-policy.md), [ADR-0050](../../../architecture/decisions/0050-nixos-niri-home-layout.md) |
| Complete (operator evidence) | Discover the destination hardware | USB console, x86-64 EFI bootloader, keyboard input, identified storage, two Niri outputs and working Wi-Fi reported. | [ADR-0012](../../../architecture/decisions/0012-desktop-compositor-gnome-niri-hyprland.md), [ADR-0038](../../../architecture/decisions/0038-disko-nixos-anywhere-fresh-hosts.md) |
| 2 · P0 | Freeze the destination kit | Review hardware, select a clean revision and match lock, system, ISO and target-specific preparation bundle. | [ADR-0009](../../../architecture/decisions/0009-two-machines-one-history.md), [ADR-0038](../../../architecture/decisions/0038-disko-nixos-anywhere-fresh-hosts.md), [ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) |
| 3 · P0 | Install and cold-boot the Kingston | Physical boot and NVIDIA-backed Niri are operator-reported. Verify the running generation, enrolled user, both CLIs, checkout, folders and persisted log together on the installed disk. | [ADR-0006](../../../architecture/decisions/0006-ai-clis-claude-code-and-codex.md), [ADR-0038](../../../architecture/decisions/0038-disko-nixos-anywhere-fresh-hosts.md), [ADR-0041](../../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md), [ADR-0050](../../../architecture/decisions/0050-nixos-niri-home-layout.md) |
| 4 · P0 | Recover on the laptop | Retain a known-good generation. Demonstrate TTY rollback, offline rescue and a subsequent disk-only boot. | [ADR-0038](../../../architecture/decisions/0038-disko-nixos-anywhere-fresh-hosts.md), [ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) |
| 5 · P1 | Accept a normal work session | Test ordinary-user Wi-Fi/DNS, lock/resume, portals and capture privacy, actual launcher search, clipboard and exact Code project. Measure bare Niri, trial the shell and run one PHP/JS project. | [ADR-0012](../../../architecture/decisions/0012-desktop-compositor-gnome-niri-hyprland.md), [ADR-0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md), [ADR-0021](../../../architecture/decisions/0021-cross-platform-parity-and-profiles.md), [ADR-0022](../../../architecture/decisions/0022-browsers.md), [ADR-0025](../../../architecture/decisions/0025-terminal-environment.md), [ADR-0026](../../../architecture/decisions/0026-editors-and-ides.md), [ADR-0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md), [ADR-0028](../../../architecture/decisions/0028-files.md), [ADR-0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md), [ADR-0047](../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md), [ADR-0048](../../../architecture/decisions/0048-niri-launcher-vscode-project-workflows.md) |
| 6 · P0 before personal data | Accept existing-home migration | MIME fixtures cover restored regular files, conflicting associations and repeat activation. Verify the applications open correctly in the restored session. Restore representative project, state and vault from the intended Kopia repository to independent storage. | [ADR-0022](../../../architecture/decisions/0022-browsers.md), [ADR-0023](../../../architecture/decisions/0023-password-managers-and-secrets-cli.md), [ADR-0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md), [ADR-0040](../../../architecture/decisions/0040-macos-home-layout-and-cleanup-policy.md), [ADR-0050](../../../architecture/decisions/0050-nixos-niri-home-layout.md) |

The Kingston has booted on the destination laptop. The operator reports working Niri graphics and Wi-Fi. The exported rescue evidence records an offline filesystem repair and a successful read-only recheck. The operator verified base and NVIDIA boots, both display outputs, DRM modesetting, healthy mount flags and zero failed units, and set the working NVIDIA entry as default. The next gate is a first-login report from the reviewed automated profile, followed by recovery from a retained generation. Keep the existing installation in place. The daily-PC attached-disk route remains deferred. [24 November incident review](physical-install-2026-11-24.md) · [External Kingston walkthrough](../../../platforms/nixos/kingston-install-walkthrough.md)

25 November verification passed for the locked Linux flake, graphical-session VM, eight-stage installation/recovery VM and 2,123 shell tests. Five platform-dependent shell cases skipped. The [verification record](physical-install-2026-11-24.md#first-login-and-maintenance-regression-checks) distinguishes the tested update and rollback paths from the physical checks still due.

### Related ticket delivery

Each percentage covers the listed checkpoints for the named scope. Complexity reflects integration and recovery effort. T-0029's existing-PC work runs independently of the laptop.

| Ticket and scope | Priority | Complexity | Complete | Completed checkpoints | Next checks |
| --- | --- | --- | --- | --- | --- |
| [T-0029](../T-0029-nixos-system-ownership/ticket.md) System ownership | P0 laptop / independent PC work | High | 50% (2/4) | GNOME pilot built · Dedicated laptop output built | Review the destination module · Resolve the existing PC takeover separately |
| [T-0030](../../archive/2026/T-0030-validator-nixos-programs-and-niri/ticket.md) Configuration ownership (closed 2026-12-03) | P0 build | Medium | 100% (3/3) | Positive and negative fixture suites passed · Six evaluated user profiles passed · Disposable chezmoi render checked the KDL exclusion | Repeat these checks if the deployment revision changes the relevant modules. |
| [T-0031](../T-0031-compositor-neutral-window-actions/ticket.md) Window actions | P0 daily-use cutover | High | 75% (3/4) | Backend contract recorded · GNOME backend landed · Helpers and keys wired to the Niri backend on the Niri host, pressed in the graphical guest, the Alt+Shift+F resize included; no focus tracker needed on Niri | Verify focus and keyboard parity on hardware |
| [T-0033](../../archive/2026/T-0033-refresh-stale-migration-docs/ticket.md) Migration documentation | P2 maintenance | Medium | 100% (8/8) | The eight documentation checks, including the non-authoritative marking audit | Verify the Vicinae extension comment against the pinned build · Add fetched sources to the stale-table rows |
| [T-0064](../T-0064-niri-workload-isolation/ticket.md) Workload isolation | P1; P0 before prolonged AI or developer workloads | Medium | 86% (6/7) | Integrated limits and guest OOM containment. Application and task placement, regression suites and the stability guide include pending workload changes | Confirm a sustained laptop session after recovery and owner approval. The VS Code limit is a separate decision |
| [T-0042](../../archive/2026/T-0042-install-selection/ticket.md) Installer selection | P0 Niri selector | Medium | 100% (3/3) | Explicit locked build tested · Conflicting selection rejected · Installed-host legacy bootstrap guard tested | The original selection ticket retains its separate real-Mac checks and extension decisions. |
| [T-0066](../T-0066-btrfs-niri-storage/ticket.md) Btrfs storage (opened 2026-12-05, counted separately) | P0 before the kit freeze and any new installation | High | 67% (6/9 verified) | Btrfs installation, first login, update, recovery, snapshots, monitoring and failure containment passed in disposable guests. The ext4 regression and paired benchmark drivers passed | Workload and latency limits missed · Real-data restore · Physical deployment gates |

3 December guest checks, after T-0064 changed the Niri home and system modules on top of `9f315460` (lock SHA-256 `1ac949fc26a60449ed786240b17fe07d65676d5ddb2f1039b4440fe28a23735d`): the session VM passed both subtests and the new workload-isolation VM passed all seven. The install and recovery VM was not rerun: two builds stopped on binary-cache download timeouts before a guest started. Its last pass is the 25 November run on an earlier lock. These are guest results and add no delivery milestone. A destination kit frozen before this revision lacks the memory limits, so freeze milestone 2 from a revision that contains them or plan one more generation on the laptop.

Xwayland observation, 3 December, guest only: with four virtual CPUs, `xwayland-satellite` 0.8.3 logged a burst of about 300 `updated global output offset: 2147483647x2147483647` lines in 4 of 20 session-test runs. In one further run it logged 30,470 such lines in a minute and the first Ghostty window did not appear within the timeout, so 1 run in 25 failed. In 15 runs with one virtual CPU no burst occurred and all passed. The cause is not diagnosed and the laptop has several cores, so watch the first terminal launch and the journal of `xwayland-satellite` during hardware acceptance. The packaged guest tests keep one virtual CPU. Added later the same day: Niri has no display output in the test guest: `niri msg --json outputs` prints `{}`, because neither the emulated VGA nor the virtio GPU of the test QEMU gives it a usable renderer. No window ever has keyboard focus there, so anything that needs typing into a window cannot run in this guest. Compositor key bindings and `niri msg` actions do work. An output offset of 2147483647 fits a compositor with no output, so the burst may be specific to this guest. That is a lead, not a diagnosis. Followed up on 4 December in [Validation layers and the graphical guest](#validation-layers-and-the-graphical-guest-2026-12-04).

### Validation layers and the graphical guest (2026-12-04)

Owner direction, 3 December: the install and recovery guest is a release gate, not a step in every backend iteration, and the missing display output in the test guest is a P0 testing-infrastructure issue under this ticket. The layers are independent. A lower layer never stands in for a higher one, and none of them makes Niri ready for daily use before layer 5.

| Layer | Proves | How to run | When | Measured cost on the working PC |
| --- | --- | --- | --- | --- |
| 1. Shell contract tests | IPC parsing, focus order, error codes and argv, against fixtures | `bats tests/bash/window-backend*.bats` and the helper suites; `bash ops/run-bats.sh` for everything | Every change | Whole suite about 2 min at the default job count on 16 threads (109–133 s measured on 4 December); two jobs took 884–915 s before the runner stopped running the tests of one file in parallel below 12 jobs, and 288 s after |
| 2. Graphical guest (P0) | The real compositor with a display output: keyboard focus, typing, application launch, the application keys and the recent-projects picker by real key presses, focus order through the window backend, tab scopes, password unlock | `niri-graphical-vm-driver`, as a driver run | Changes to the session, the window helpers or the terminal limits | 30–33 s, 1.6 GiB with 7 subtests; 90–183 s with the 11 of 4 December, which start VS Code twice, measured while the PC had a load average of 33; the guest used 2.2 GiB. About 96 s with the 14 subtests of the evening of 4 December, 120 s with 15 after the resize key was added |
| 3. Session and workload-isolation guests (P0) | Greeter login, the declared session, cgroup ceilings, a bounded leaf OOM, session survival | `niri-session-vm-test` and `niri-workload-isolation-vm-test`, as sandboxed builds or driver runs | The same changes | 67 s for both sandboxed builds, one after the other |
| 4. Install and recovery guest | Disko, LUKS, UEFI boot, rollback and offline rescue | `niri-install-test` | Release gate: before a destination kit is frozen | 307 s as a driver run on 4 December, in a scope capped at 9 GiB; 973.93 s in the capped fixture recorded below |
| 5. Destination laptop | NVIDIA, suspend, external monitors and real devices | [Deferred physical acceptance](#deferred-physical-acceptance) | Cutover gate | Operator time |

**Cause of the missing output.** niri 26.04 refuses software EGL renderers in its DRM backend (`src/backend/tty.rs`, "software EGL renderers are skipped") and has no option to allow them. The QEMU that NixOS tests use by default, `qemu-for-vm-tests`, has no GL. The guest therefore had a DRM device and no renderer.

**Fix, VM configuration only.** `nix/tests/niri-graphical.nix` boots the system of layer 3 (`nix/tests/niri-vm-node.nix`, the same system derivation) with the pinned `qemu_kvm` and `-vga none -device virtio-vga-gl -display egl-headless`. No test framework was added, niri was not upgraded, and no host module changed. QEMU renders through a DRM render node of the machine that runs the test. The Nix build sandbox has none, so the flake exports only the driver, `niri-graphical-vm-driver`. For the same reason the session test itself was not switched to GL and `niri-login.py` got no output assertion: both must keep passing as sandboxed builds, where no output exists.

**Fail-fast checks.** Before the guest boots, the test stops if no DRM render node is usable; a sandboxed build of it ended in 6 s with that message. The first subtest then requires an output with a current mode within 10 s and names the cause otherwise; run against the guest without GL, the test stopped at that subtest with that message. Keyboard and focus subtests run only after both.

**Results, 4 December**, on the working PC, guest only, on the worktree branch at `ca86ea09` (lock SHA-256 `1ac949fc26a60449ed786240b17fe07d65676d5ddb2f1039b4440fe28a23735d`), driver `d2ldbmb1av1vbdcncv7dddcpyyd3pvca-nixos-test-driver-linux-niri-graphical`:

| Check | Status |
| --- | --- |
| Display output present (`Virtual-1`, 1280x800) | Passed |
| Ghostty started with `niri msg action spawn` takes keyboard focus and runs in `app.slice/app-niri-ghostty-<pid>.scope` | Passed |
| A command typed into the tab runs in `app-terminals.slice/app-ghostty-surface-transient-<pid>.scope`, which has a `memory.max` | Passed |
| A second tab (Ctrl+Shift+T) gets its own scope | Passed |
| Alt+1 with no KeePassXC process running starts it through the toggle helper in its own `app-niri-keepassxc-<pid>.scope` under the `app.slice` ceiling; pressed again it returns to the previous window, and once more to KeePassXC; a missing command makes the helper fail (added later on 4 December) | Passed |
| Alt+E opens the real Vicinae picker, and Enter on its first row focuses that project's VS Code window, not the VS Code window used last (added later on 4 December; the test first closes Vicinae's first-run welcome window, which otherwise keeps the picker from showing) | Passed |
| After three real focus changes the Niri window backend lists the windows most recently focused first, reports the focused one, and the toggle helper returns to the Ghostty window used last; a second press hides nothing | Passed |
| swaylock after `loginctl lock-sessions` accepts the typed password; niri, swayidle, the polkit agent and Vicinae stay active and focus returns | Passed |
| `xwayland-satellite` logs fewer than 100 output-offset updates | Passed (4 per boot) |
| Session guest, 2 subtests, and workload-isolation guest, 7 subtests | Passed on 3 December. Rerun as driver runs late on 4 December, after the window helpers and the key bindings changed the guest system: 2 of 2 and 7 of 7. The helper commits earlier that day were covered by the graphical guest only until this rerun. That evening the isolation guest gained a subtest for a runaway at the `app.slice` ceiling: 8 of 8 in 8 of 8 runs; session guest 2 of 2 on the same system |
| `niri-install-test` | Passed on 4 December at `fd9180a1`, 8 of 8 subtests, after the block below cleared; passed again at `45762933` (after the Btrfs removal), 8 of 8 in 271 s, and at `661e2a22` (with the resize helper), 8 of 8 in 327 s |
| Launch through the Vicinae window, VS Code integrated terminal, real Claude or Codex sessions, idle lock by timeout, suspend, zram or disk swap, several outputs | Untested |
| The graphical guest on a GPU other than this PC's (Mesa 26.1.1, radeonsi) | Untested |
| Everything in layer 5 | Untested |

No check failed. The graphical test passed 7 of 7 subtests in 12 of 12 runs with one virtual CPU and in 76 of 76 with four. All 76 and 2 of the 12 used this driver; the other 10 used the build before it, which differs only in the length of the output wait and one error path.

**Install test blocked.** The build needs `NVIDIA-Linux-x86_64-620.73.04.run`, 479 MiB, which the binary cache does not carry, and the link delivered 6–80 KB/s. The one retry the owner approved on 3 December also could not finish and no further retry was made. No guest started, so this says nothing about the installation. Rerun it on a faster link before freezing a destination kit.

**Install test passed, 4 December.** The link recovered (about 30 MB/s measured), the NVIDIA installer reached the store and the driver built. One driver run of `niri-install-test` at `fd9180a1`, alone on the PC in a scope capped at 9 GiB: 8 of 8 subtests in 307 s.

| Subtest | Time |
| --- | --- |
| Install the target on a blank disk and enrol the user | 142 s |
| Cold boot the installed closure through UEFI and LUKS, with the `nvidia-open` specialisation present | 22 s |
| Prepare the ordinary user's workspace on first login while offline | 35 s |
| Connect the isolated virtual Ethernet interface with NetworkManager | under 1 s |
| Log into the installed Niri session and use its launch shortcuts | 10 s |
| Boot a different generation with its greeter disabled | 23 s |
| Restore the working generation at an authenticated TTY | 35 s |
| Recover the previous generation from the offline installer | 39 s |

What the pass covers and what it does not:

- It covers the ext4 host on the current lock. The restore subtest runs the shipped `sys-update` in the guest: `sys-update --apply` stops with exit 1 on the edited checkout before it stages anything, and `sys-update rollback <generation>` sets the systemd-boot one-shot entry to the right loader entry. That is the boot-entry fix below, against a real loader on an installed system.
- It does not stage an update: no `sys-update --apply` ran to completion in any guest.
- It does not run `install.sh`. The test partitions with its own Disko call and installs with `nixos-install --system`; the installer script's mount and release functions are covered by the storage rehearsal below, and its full run only by the earlier ISO rehearsal recorded under [Verification record](#verification-record).
- It says nothing about the Btrfs profile, the Kingston or the laptop.
- Commits after `fd9180a1` that change the installed system need their own run before a destination kit is frozen from them. The window-helper and key-binding commits of 4 December were such commits; the run at `45762933` below includes them.

**Review before integration, 4 December.** The owner asked for the branch to land in `main` when possible and safe. An independent reviewer read the 33 commits `9f315460..11090b99` by functional scope (workload isolation, window helpers, Btrfs profile, the `ops/lib` ticker and boot-entry fixes, the Bats runner, documents) and returned pass with notes. Confirmed from the diff: ext4 is still the default and the Btrfs output is separate; the installer's disk-isolation guards are unchanged and the release step is stricter; maintenance refuses a candidate of the other storage profile before any privileged step; LUKS discard settings are unchanged; ADR-0051 is still proposed; no `nix/flake.lock`, `home/**` or secret is in the range. The reviewer ran 9 Bats files (196 tests, 0 failures) and reproduced the ticker fix (the caller's EXIT trap ran 37 times in 100 calls before it, once after). It ran no guest test. That review described the tree before the Btrfs profile was removed; the profile was absent from 4 to 5 December and was restored unchanged in `8c75d2d6` ([T-0066](../T-0066-btrfs-niri-storage/ticket.md)), so its statements about the Btrfs output and the storage-profile refusal hold again.

Checked for the landing, on the tip `11090b99`:

- Full Bats: 2,264 ok, 0 failed, 5 platform skips. `nix flake check ./nix`: pass.
- The reviewer's one finding was that the flake check, which `sys-update` runs on the GNOME PC, now evaluates more outputs at an unmeasured cost. Measured as the peak of the command's cgroup: 8,201,012 KiB on `9f315460` and 8,204,600 KiB on the tip. No added cost.
- What the GNOME PC's next `sys-update` changes: the `linux-desktop` Home Manager closure (1,844 paths) differs from `main`'s in the four window helpers only (`vicinae-toggle-app`, `vscode-recent-projects`, `vicinae-resize`, `vicinae-focus-tracker`). `sys-update` itself now stops its wait ticker with a signal the ticker cannot catch.
- `ops/update-all.sh` in report mode from the worktree, with a scratch state directory: exit 0, nothing changed.
- No timer or unit on the PC applies `main` without a person, and the post-merge hook only prints hints.

Not run: the install and recovery guest after `fd9180a1` (nothing it exercises changed since), `chezmoi diff` (the range has no `home/**`), aarch64-darwin, anything on hardware. Not part of the landing: push, any activation or `sys-update` run, the destination kit.

**Btrfs rehearsal, 4 December.** Separate from this ticket's ext4 installation path: the candidate Btrfs layout of [ADR-0051](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md#vm-rehearsal-2026-12-04) installed, cold-booted and recovered in a disposable guest. The Kingston and `layout.nix` are unchanged, and ext4 stays the layout this ticket installs. The owner decided on 4 December to retain ext4 as the only supported filesystem; the experimental Btrfs profile was removed afterwards and remains in git history at `c844096a` and `72bb8fd9` (last present at `74ddcf78`).

**Storage rehearsal and a maintenance fix, 4 December.** For a time on 4 December the Btrfs layout was an experimental second output, `linux-niri-btrfs`, with installer, verifier and `sys-update` branches on a storage-profile marker (`c844096a`). The owner then retained ext4 as the only supported filesystem and that profile was removed ([ADR-0051](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md#decision-2026-12-04)). What stays: `ops/niri/install.sh` is a link to `nix/hosts/linux-niri/scripts/install.sh`, as the verifier already was, so the guest test can run it, and the installer's stricter release step. The guest test runs the ext4 layout through the installer's mount and release functions, the shipped verifier and `sys-update rollback`; with the Btrfs profile it passed in 243 s (ext4) and 258 s (Btrfs) before the removal. It does not need the NVIDIA installer, so it covers part of what the blocked install test would: installation, cold boot, rollback and offline rescue, but not the first login, the network check or the NVIDIA entry.

**ext4 verified after the Btrfs removal, 4 December (evening).** One driver run of `niri-ext4-rehearsal-test`, built from the tree without the Btrfs profile, in a scope capped at 8 GiB: 6 of 6 subtests in 218 s (format and mount verification, install and release of every mount and the mapper, cold boot through UEFI and LUKS, the shipped storage verifier, `sys-update rollback`, restore from the installer by mounting only). It does not cover the live ISO or the interactive installer stages; the install test below does.

**Install test after the Btrfs removal, 4 December (evening).** One driver run of `niri-install-test` at `45762933`, alone on the PC in a scope capped at 9 GiB: 8 of 8 subtests in 271 s (install on a blank disk and enrol the user, cold boot through UEFI and LUKS, first login offline, NetworkManager on the virtual interface, the Niri session and its launch shortcuts, another generation with its greeter disabled, restore at an authenticated TTY, recovery from the offline installer). This is the first run that includes the installer's stricter release step, the window helpers, the key bindings and the Vicinae launch prefix. A later commit that changes the installed system needs its own run before a kit is frozen.

**Kit candidate, 4 December (late). Not a freeze.** The owner asked for the destination kit to be prepared against the revision that carries the verified isolation fixes. Built once, on the working PC, from the clean worktree at `661e2a224dc8981c430f9597064f6c8ea21a97a0` with the commands of the [installation runbook](../../../platforms/nixos/niri-install.md):

| Item | Value |
| --- | --- |
| Revision | `661e2a224dc8981c430f9597064f6c8ea21a97a0`, no uncommitted path before or after the builds |
| `nix/flake.lock` SHA-256 | `1ac949fc26a60449ed786240b17fe07d65676d5ddb2f1039b4440fe28a23735d` (unchanged since 3 December) |
| Target system | `/nix/store/ahwfih0aj4p5k5xdk3mb8p3yzyr7vih8-nixos-system-linux-niri-27.05.20261201.478c831` |
| Installer ISO | `/nix/store/8wf4914z615645dq97mxqj0qdl6d3p7g-nixos-minimal-27.05.20261201.478c831-x86_64-linux.iso`, 5,117,478,912 bytes |
| ISO SHA-256 | `19ca398a55069110f8f2e2505936d7a3e45d40abd1bf5b4154c2e9eafb4df9a5` |

Checked on the same tree: `nix flake check` passed; the full Bats suite, 2,266 ok, 0 failed, 5 skipped; `niri-install-test` 8 of 8 in 327 s; the ext4 storage rehearsal 6 of 6 in 264 s, rerun on this tree because the installed system gained the resize helper; the session guest 2 of 2, the workload-isolation guest 8 of 8 and the graphical guest 15 of 15 in 5 of 5 runs; `sys-update` in report mode exited 0 and changed nothing; the GNOME PC's Home Manager package built in the store. Read back from the build: the target system reports configuration revision `661e2a22…` with no dirty marker, and the ISO's derivation closure contains that system's derivation. The five guest drivers rebuilt from the committed tree have the same store paths as the ones that ran.

What this is not: the freeze milestone stays open. It needs the owner's hardware review and the target-specific preparation bundle, and on 4 December the ISO was not booted or inspected as an image (it was booted once in a VM on 5 December, see below); the install test installs the same system through its own installer environment, not from this file. The system carries its revision, so any later commit, a documentation one included, gives a different system path: freeze from `661e2a22` itself, or rebuild at the revision chosen and compare the lock digest. The image is held by a garbage-collection root in this session's cache directory on the working PC and was not written to any device.

**The ISO file booted in a VM, 5 December.** The store path in the table was attached, read-only, as the CD-ROM of a UEFI guest on the working PC (QEMU 11.1.2 with OVMF, 4 GiB, no network, a blank scratch disk, driven through the QEMU monitor). The boot menu offered the NixOS installer entry and the NVIDIA recovery entry. The live system reached its prompt; `cat /etc/app-configs/linux-niri-toplevel` printed the target system path of the table and that path exists in the image; `nixos-version` printed `27.05.20261201.478c831`; `systemctl is-system-running` printed `running`. Not done: writing the file to a USB stick, booting it on hardware, and running the installer from this image; nothing was installed in that guest.

**Kit preserved, 5 December; the freeze now waits for Btrfs.** The candidate is an ext4 kit and stays pinned to `661e2a22`. `main` at `1a52cb22` differs from that revision in five documents and the graphical test script only, so nothing was rebuilt. On the working PC the system and the ISO now have garbage-collector roots outside the cache directory, under `~/.local/state/app-configs-archive/niri-kit-661e2a22/`, beside a manifest, a Git bundle that contains the revision, and the screens of the VM boot; the ISO's SHA-256 was read again there and matches the table. Still missing, and the owner's: the target-specific preparation bundle and the offline cache on independent storage. Since the owner selected Btrfs on 5 December ([ADR-0051](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md#decision-2026-12-05)), a kit for new installations is frozen only after [T-0066](../T-0066-btrfs-niri-storage/ticket.md) delivers its installer; this ext4 kit remains the recovery medium for the existing installation.

That test found a defect that is independent of the filesystem. The pinned boot-loader builder writes the bare generation number as a boot entry's `version`; `maintenance.sh` expected `Generation <n> …`, so `sys-update --apply` and `sys-update rollback` could not resolve an entry on any system built from the current lock. Fixed, with the Bats fixtures moved to the real format. Not tested: the installed Kingston, whose own older script would stage a system whose entries the new builder writes. Before the next `sys-update --apply` there, compare `bootctl list` before and after, and expect the old script to stop with "Staging incomplete".

**Performance baseline** (working PC, guest of 4 GiB, each run in a 5 GiB memory-bounded scope, nothing else heavy running):

| Measurement | Value |
| --- | --- |
| Graphical driver run, one vCPU, 12 runs | 30–33 s wall, test script 30.3–32.5 s |
| Graphical driver run, four vCPUs, 76 runs | 26–35 s wall, mean 28.8 s |
| Peak resident memory of the largest process (QEMU) | 1.58–1.60 GiB with one vCPU (1,652,796–1,682,228 KiB), at most 1.68 GiB with four |
| Guest memory in use at the end of the script | 806–815 MiB |
| Boot to the first subtest | About 15 s |
| Driver rebuild after a test-script change | 3 to 5 small derivations, 6 s. The guest system is not rebuilt |
| Download | 33.1 MiB once, for `qemu_kvm` (10 store paths). Nothing else was fetched |
| Cache reuse | The guest system derivation is the one the session and isolation tests use, and the session driver's store path did not change |
| Session driver run, for comparison (3 December) | About 30 s, 1.66–1.74 GiB |

The drivers and `qemu_kvm` are held by garbage-collector roots outside the repository, so a collection does not force a new download.

**Xwayland with a working output.** Every run logged 4 `updated global output offset` lines per boot, 3 of them with the invalid value 2147483647, and no burst: 12 runs with one vCPU and 76 with four. Without an output, 5 of 25 four-vCPU runs showed a burst on 3 December. The burst was not reproduced with an output. The QEMU build and the test script also differ from the 3 December runs, so this supports the missing output as the cause and does not prove it. The three invalid lines remain, so the hardware check of the first terminal launch stays.

**Gates on 4 December**, on the tree of `ca86ea09` plus these notes: `RUN_BATS_JOBS=2 bash ops/run-bats.sh` ran 2,188 cases in 816 s with no failure and five platform or tool skips; `nix flake check --no-update-lock-file ./nix` passed for x86-64 Linux; `bash ops/validate-config.sh` and its `--eval` mode passed; `darwinConfigurations.macos` evaluated; `homeConfigurations.linux-desktop.activationPackage` kept the derivation `w521scdw…` it had before this test was added. The sandboxed session and workload-isolation results from 3 December have the store paths these tests evaluate to at this revision. Not run: `chezmoi diff` and `bash ops/update-all.sh` in report mode, which read the live home of the working PC.

**QEMU exit crash.** QEMU 11.1.2 segfaults in its EGL cleanup whenever it exits normally with this display (Mesa `si_destroy_context` under `egl_cleanup`), and systemd stored a core dump of up to 330 MB each time. The test now ends QEMU with SIGKILL through a pid file and sets the core limit to zero as a second guard. Runs after that change left no core dump, including a run made to fail on purpose.

Earlier VM result: `a464c0dxyllg2nbhbvsqamlynpic7i5k-vm-test-run-linux-niri-install-recovery`. Its installer digest matched that development record. The [physical incident report](physical-install-2026-11-24.md) covers subsequent laptop boots and outstanding acceptance.

Use the [installation runbook](../../../platforms/nixos/niri-install.md) and [ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md). The existing GNOME PC can run Claude and build the target while the laptop is offline. Its takeover under T-0029 is independent. T-0031 supplies the window-focus backend for daily acceptance. Shell research follows installation and recovery.

## Evidence by environment

| Gate | What counts | Result |
| --- | --- | --- |
| Preparation | Run the packaged Claude Code as the ordinary user on the project ISO or installed laptop | CLI startup verified on both. After enrolment, ask Claude to explain a read-only step from the runbook and record whether a response arrives, the environment and the CLI version. Authenticated use is pending. |
| A. Build | Actual locked `linux-niri` toplevel and integrated user; validate KDL, commands, forbidden closure paths and session configuration | See verification record below |
| B. Disposable VM | Session smoke test; blank UEFI disk with LUKS unlock, valid login on the installed system and working home. Repeat from the actual ISO on a standalone store | Passed on the actual project ISO and blank virtual SSD. Installed TTY login, graphical login and the matching system path were verified. |
| C. Recovery | Boot two different generations, recover a deliberately failed desktop and rescue from installation media | Two distinct generations, password-backed TTY rollback and offline installer rescue exercised in QEMU. |
| D. Destination laptop | Cold boot actual laptop, test its devices, lock, suspend and daily workflows | Physical boot, graphics and networking reported. Filesystem recovery recorded. Repeat first-boot verification and complete device, suspend and workflow checks. |

For each accepted run retain commit, lock digest, host, hardware revision, ISO/checksum, installed store path, expected and actual results. Record only sanitized results. VM-only fixture passwords and virtual hardware belong exclusively to the tests.

## Deferred physical acceptance

Keep using the test laptop with disposable data. Run the live baseline below before and after a generation or shell change. Repeat the physical checks that apply on the next laptop, even when the same repository revision passed on this one.

1. [ ] **Recovery before the next update.** Confirm the working boot entry and variant, authenticate on a TTY, and verify the offline USB can recover the existing installation and return to a disk-only boot. During the first update, retain the working entry and verify rollback from the second generation. Record both generation IDs, their variants, and the entry that actually booted. Stop update writes if EXT4 reports `ro`, `emergency_ro`, or recorded errors. [Recovery runbook](../../../platforms/nixos/niri-install.md#5-prove-recovery-before-selecting-a-shell)
2. [ ] **Lock, suspend, and displays.** On bare Niri, reject an incorrect lock password. Check idle lock and lid-triggered sleep, then resume to a still-locked session. Disconnect and reconnect the external monitor while locked. Verify that both outputs, keyboard, touchpad, and brightness controls work after unlock. After each resume read the kernel log for NVIDIA errors (`journalctl -k -b | grep -E 'NVRM|Xid'`) and stop on a GPU hang; an assessment the owner forwarded on 4 December mentions Xid 13 and flip timeouts, and the repository holds no log of either.
3. [ ] **Calls, files, and authentication.** In the intended browser and call client, use speakers, microphone, and camera. Have a receiver verify a window share and a monitor share, including exclusion of a dummy KeePassXC window. Open and save via the GTK chooser, complete a polkit prompt, retrieve a dummy keyring item after relogin, pair a Bluetooth device, and mount and eject removable media.
4. [ ] **Daily work and shell parity.** Search for and launch a known app in Vicinae, retrieve a test clipboard item, save and reopen a screenshot, and open the intended MIME and URI targets. Under both US and Russian layouts, focus the correct VS Code project with several windows open and run a representative project build and tests. After recovery, trial Dux followed by Noctalia if needed. Verify task switching, tray and notification behavior, and that applications, locking, and polkit still work when the trial shell stops. Use the shell gates below.
5. [ ] **Restore before migrating personal data.** From the intended Kopia repository, restore a representative project and vault onto independent storage and open both. Record the restore and access results before enrolling sync or moving personal data.

**Order of work from here (assessments the owner forwarded on 4 and 5 December; recommendations, not test results).** (1) Land the reviewed work; landing activates nothing on the GNOME PC, and its next `sys-update` there changes only the four window helpers ([T-0031](../T-0031-compositor-neutral-window-actions/ticket.md)). (2) Verify the backup restore, the storage counters and the deployment kit. (3) Boot and check the laptop with the list above. (4) Finish workload isolation in [T-0064](../T-0064-niri-workload-isolation/ticket.md). (5) Use Niri for real development. (6) Choose one desktop shell, Dux first. (7) Freeze. Stop on storage errors, GPU hangs, failed authentication or a graphical session that does not start and cannot be recovered. The same assessments drop a custom focus tracker, a minimise emulation and permanent support for two shells, and defer another monitoring daemon, further VM permutations and retiring GNOME. Owner decisions of 5 December: landing on `main` and the push were approved with ext4 kept; later the same day the owner selected Btrfs as the long-term filesystem ([ADR-0051](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md#decision-2026-12-05)). Btrfs acceptance through [T-0066](../T-0066-btrfs-niri-storage/ticket.md) is therefore part of Niri completion, and it comes before step 7.

### Desktop checks before adding tools

Use the installed generation and disposable data. These checks support the proposed additions in [ADR-0098](../../../architecture/decisions/0098-tools-taken-from-other-public-setups.md#proposed-desktop-additions-for-the-current-niri-setup).

- [ ] **Audio.** In a real test call, verify playback and capture. Mute, switch microphones, and ask the other participant to confirm silence until you explicitly unmute. Repeat with the devices you use and after suspend. Confirm which input the call actually uses if a virtual microphone is present.
- [ ] **Files.** The [virtual USB copy and removal](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#removable-storage-in-a-guest) passed. On the laptop, open a folder link in Double Commander, copy a disposable file to a USB drive and eject it. Check open and save in the GTK chooser separately. Record which step fails before comparing another file manager.
- [ ] **Session and windows.** Start a fresh Niri login and verify the Dux bar, dock, tray and notifications. With three VS Code windows across two workspaces, including two projects with the same folder name, check focus, close-one with unsaved changes, and close-all. Verify window sharing after monitor reconnect and confirm the laptop panel returns before relying on automatic display switching.

## Repeatable live baseline

Run as the ordinary installed user from inside Niri. The acceptance command wraps the first-boot verifier, captures deployment identities and probes the live session without changing it. The `--online` option checks DNS and HTTPS against the Nix cache. Omit it for an offline baseline. A nonzero exit indicates that a required probe failed or was unavailable. Service and hardware discovery evidence covers presence only. Keep the output in a private file when recording a physical session.

```bash
bash ops/niri/acceptance.sh --online
```

At 10:59 UTC on 25 November, the live run exited zero on `26f3bbd`. Both internal and external outputs were present. The audio and desktop service probes passed and notifications remained unowned. The first-login timer and disk identity receipt were absent on this older installation. Boot entry details and full journal verification require elevated access on this laptop. Building the committed candidate `4dd74c6` stopped at a missing `python3.14-cryptography-50.0.2` store path that the local database still lists. The public cache has the path and the daemon denied repair to the ordinary account. There was no boot or profile change.

### 25 November 2026 baseline

| Scope | Observed result |
| --- | --- |
| Live `26f3bbd`, generation 1, `nvidia-open` | Required readiness checks passed. Registered boot matches the active system. LUKS root and EFI mount share the same disk, EXT4 is read-write with zero recorded errors, and neither manager reports failed units. Owned work directories and private `Scratch` and `Archive` passed. Wi-Fi, DNS and Nix cache HTTPS passed. |
| Live session | Niri CLI and compositor report 26.04. The deployed KDL parses and matches the repo copy. US and Russian layouts are listed. Internal display ran at 1920×1080 at 144 Hz, with external outputs disconnected. PipeWire exposed a default sink, source and camera. NVIDIA backlight and Xwayland socket were present. |
| Desktop services | Vicinae, swayidle and Soteria were active. D-Bus exposed GTK and GNOME portals, GNOME Keyring and Vicinae's tray watcher. FileChooser, ScreenCast and Notification portal versions were readable. No `org.freedesktop.Notifications` owner was observed. |
| App presence and defaults | Brave handles HTTPS and PDFs. VS Code handles `vscode:` and folders. `mailto:` is unset. Claude Code 2.1.323 and Codex 0.169.0 responded to version probes. Ghostty, Vicinae, VS Code, Brave, KeePassXC and Kopia are present. PHP, Composer, pnpm and Python were absent from the installed user's PATH. |
| Live warnings | This older install lacks a recorded disk identity. `smartctl`, `nvme`, `lspci`, `lsusb` and `jq` were unavailable on the installed user's PATH. The automated first-login unit and timer were absent. A pre-existing local edit to `nix/hosts/linux-niri/home.nix` was present during the baseline. |
| Committed candidate `4dd74c6` | Offline Linux flake evaluation and the offline `niri-config` check build both exited zero. They used committed sources and the lock with SHA-256 `8c63826a77cae798e0cb662144d46710f1d4e24aa4372a74d9275f203c1b745d`. Darwin evaluation, the full system build and guest boots were outside this run. |
| Isolated fixtures | All 80 selected Bats cases passed, including 18 first-boot cases that require Bubblewrap. Coverage includes installer guards, shell seeding, offline first login, update staging, restored MIME, and the existing GNOME window backend. The full Bats suite was outside this run. |

To repeat the committed candidate evaluation without including local edits, run from the repository root and supply the full reviewed Git revision.

```bash
revision=$(git rev-parse HEAD)
timeout 120s nix flake check --offline --no-build --no-update-lock-file \
  "git+file://$PWD?dir=nix&rev=$revision"
timeout 60s nix build --offline --no-update-lock-file --no-link \
  "git+file://$PWD?dir=nix&rev=$revision#checks.x86_64-linux.niri-config"
```

To repeat the focused fixture run, put `bats`, `bwrap`, `chezmoi`, `jq` and `python3` on PATH. This laptop used cached Nix package binaries for those tools. Use the repository runner to isolate the home directory and session. Bubblewrap needs user mount namespaces for the first-boot fixtures. Check the summary for skips as well as failures.

```bash
selection=$(python3 -c '
import re, sys
from pathlib import Path
names = []
for file in sys.argv[1:]:
    names.extend(re.findall(r"^@test ([\x27\x22])(.*?)\1 \{", Path(file).read_text(), re.M))
print("^(" + "|".join(re.escape(name) for _, name in names) + ")$")
' tests/bash/{niri-first-boot,niri-first-login,niri-maintenance,niri-media-install,niri-seed-shell,mimeapps-migration,window-backend}.bats) &&
  RUN_BATS_JOBS=1 timeout 120s bash ops/run-bats.sh --filter "$selection"
```

## Dux, chosen on 2026-12-30

[ADR-0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md#owner-decision-2026-12-30) has the choice. `dux.nix` replaces the manual trial launcher.

| Seen on the laptop, 2026-12-30 | Result |
| --- | --- |
| Restart into generation 2 | Empty screen: Niri was healthy, but nothing started the trial |
| Application icons | None. The system had no Adwaita icon theme, and Dux looked no further. With the theme they appear |
| Applications opened from the trial dock | They would have used the temporary home of the trial. Nobody had opened one. Closed by the permanent service |
| Several windows of one application | One icon with a count |

Open: the gates below, after the restart into the generation that starts Dux.

## Shell trial gates (run on whichever shell is under trial: Dux first, Noctalia second)
These G1 to G11 are local to this ticket. The gaps in the [Niri desktop register](../../../platforms/nixos/niri-desktop-register.md) are written with two digits (G01 to G43) and are a different list.
Depends on the pre-migration backup gate in the acceptance list above. Source: `docs/research/niri-shell-dux-vs-noctalia.md` (user-supplied audit, upstream issue states unverified). These apply during the shell comparison trial (in scope per plan decision 4, user confirmed 2026-11-15), not to creating the niri session itself. The existing "External monitor, suspend/resume, lock" and "Flameshot" items above are extended by these, not replaced. Use the repo's KDL binds only, with exactly one owner each for notifications, clipboard, lock/idle and polkit.
- [ ] G1: Lock, then disconnect and reconnect an external monitor N = 10 times while locked; record shell RSS before and after; fail if RSS grows more than 200 MiB in total or keeps growing (Dux #4259)
- [ ] G2: Lock, suspend, unplug an output, resume: the session unlocks without re-login (Noctalia #5349)
- [ ] G3: Lock the session and wait for the monitors to power off. From a separate login, send normal and critical test notifications to the trial notification provider and confirm the monitors stay off. Press a physical key or move the mouse and confirm the monitors turn on with the session still locked. Send a burst of notifications while locked, then unlock and check that the shell has not crashed (Noctalia #2836 regression).
- [ ] G4: Polkit: exactly one agent is running and an auth prompt appears (Noctalia `polkit_agent` defaults to false; #4565)
- [ ] G5: The shell UI renders on this GPU setup (Noctalia #4714); N/A if not hybrid NVIDIA with the proprietary driver (host currently AMD iGPU + NVIDIA dGPU on nouveau). The test laptop's default boot entry is the `nvidia-open` variant (24 November operator report), so this gate may apply there. Recheck its GPU layout and driver before marking it N/A.
- [ ] G6: capture and pin with the selected capture tool both work under the shell (reported against Flameshot, Noctalia #1325)
- [ ] G7: The shell's IPC works on NixOS/niri (Dux #1153): the shell's documented IPC command responds (for example `dms ipc ...` or `noctalia msg ...`; exact command not confirmed here)
- [ ] G8: U2F unlock works, only if a security key is used (Dux #2789)
- [ ] G9: Notifications have one owner: exactly one `org.freedesktop.Notifications` owner (for example `busctl --user status org.freedesktop.Notifications`)
- [ ] G10: Clipboard history has one owner: the shell's clipboard history is disabled and Vicinae's is active
- [ ] G11: Lock/idle has one owner: exactly one idle controller and exactly one locker run. swayidle with swaylock is one such pair; the shell's own idle or lock service must not run beside it

### Text console recovery on December 31

In a [temporary guest with the laptop applications](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#folder-shortcuts-in-a-disposable-guest),
QEMU ran with `-nic none`. The test stopped Dux and the GTK portal backend
and checked that Niri stayed active. After password login on tty2, the
desktop user started both services and asked logind to lock the graphical
session. After console logout and return to tty1, both the session lock hint
and Veila reported a lock. Password unlock worked.

The GTK backend exposed FileChooser again. The first notification probe
could not run `notify-send`. In a fresh run the notification service
identified itself as Quickshell and returned a positive ID for a test
notification. The guest retrieved its dummy keyring item. The trial did not verify
a visible notification or a new file selection.
G17 still needs a dead locker, a display fault, a real shell crash and
physical console recovery. See the [console steps](../../../platforms/nixos/niri-install.md#recover-a-stopped-bar-or-file-chooser-from-a-text-console).

### Veila lock screen

**Guest checks on 31 December (C04).** All ten Veila checks passed. The guest stored a dummy item, retrieved it while the display was locked, logged out and waited for the user manager and GCR socket to disappear. A fresh password login unlocked the collection and retrieved the same item. The test used no SSH identity. The separate transfer check is below.

**First-login failure in a guest with laptop apps, December 31 (H16).**
One fresh boot of the [temporary graphical guest](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#folder-shortcuts-in-a-disposable-guest)
failed in the original `check_login_access()` before the file trial, before
storing a dummy item and before stopping Dux. The login alias resolved.
Reading the collection's `Locked` property then lost the D-Bus connection.
GNOME Keyring logged a missing client and session, followed by a GLib
assertion and SIGABRT. Other boots of this guest passed that check.

In a later guest with the laptop apps, the Secret Service retained its
unique D-Bus owner across lock, display power-off and password unlock.
The guest retrieved its dummy item during the lock and after unlock.
Logout stopped the user manager and removed the GCR socket. After a
verified change of boot ID, password login unlocked the collection and
the guest retrieved the same item. This probe checked the GCR connection
without using an SSH identity.

The cause of the earlier crash is unknown. The probe used `runuser`, so the previous change away
from the systemd bridge does not rule out this failure. No Git transfer was
attempted on that boot. Keep H16 open. On the next candidate, repeat cold
password login with the application module present, check for daemon exits
and verify dummy item retrieval across logout and reboot. A later successful
login alone cannot establish reliability.

The Niri host enables Veila 0.6.0 with `myConfig.veilaTrial.enable`.
NixOS owns the PAM service, theme and wallpaper under `/etc/veila`. Swayidle
requests a lock at five minutes and asks Niri to blank displays at ten.
These idle actions leave the workstation awake. Sleep waits for confirmed
locking through the graphical user's systemd manager. A session query or
lock failure stops sleep, while the text greeter permits it.

`Super+Alt+L` requests locking and can start a replacement after Niri's red
screen appears. Veila applies a 12-second authentication cooldown after an
abandoned lock. The previous Swaylock generation is the rollback path.

**Graphical guest, 30 December.** `niri-veila-vm-driver` passed eight subtests.
These cover a confirmed lock before the mocked suspend action, refusal when
locking fails, duplicate lock requests, restarting Swayidle while locked,
CLI work while displays are blanked, and authentication after curtain,
supervisor and simultaneous crashes. The guest used one virtual display
and a marker in place of hardware sleep. An earlier 0.4.4 guest also verified
password authentication with missing and corrupt wallpapers.

**NVIDIA laptop, 30 December.** The owner confirmed password unlock, the
lock screen on the laptop panel after unplugging the Dell, and unlock on
wake with and without the Dell. The journal shows `lock_ready=true` before
both manual suspend and suspend triggered by closing the undocked lid.
GitHub SSH authentication through GCR passed
while logind reported the session locked. These observations cover the
installed profile and the displays tested.

**Background Git during screen lock, 31 December ([ADR-0080](../../../architecture/decisions/0080-linux-secret-service.md#ssh-key-lifetime-on-niri)).** Two disposable Veila guests passed all five steps with a temporary test script. The permanent test covers the agent socket and keyring item. The transfer check used OpenSSH on loopback only, with a bare repository and two working copies.

1. After password login, load a disposable identity into GCR and remove the private file. Use the GitHub SSH policy with the destination overridden to loopback, a pinned guest host key, no connection sharing and no prompts. Unset `SSH_AUTH_SOCK` for the Git client so the configured `IdentityAgent` selects GCR.
2. Lock Veila and turn off the display. Pull a new commit from the second working copy through the remote. Push a different commit back. Compare the pulled commit with the source and the pushed commit with the bare repository. The second run confirmed the display was off before and after the transfers and SSH failed with `IdentityAgent=none`.
3. Unlock with the password and repeat with fresh commits. Both transfers and both commit comparisons passed again.
4. Log out and wait for the user manager to stop and the GCR socket to disappear.
5. With the server still running, the old agent could no longer sign (`ssh-add -T`). A fresh `git ls-remote` failed public-key authentication.

The laptop observation above covers SSH authentication. No real repository, saved SSH passphrase or AI client was used in the guest. H16 still needs a dummy application item across a laptop restart.

**Source verification, 2026-12-31.** Commit `d19c40fa` selects GCR in the Niri shell loaders. Commit `d307dd7d` points GitHub SSH at the same socket outside the shell. The loader tests check socket selection, not network transfers.

**Initial nine-check Veila run, December 31.** The [lock test](../../../../nix/tests/niri-veila.py) reads the login collection’s lock flag and checks the GitHub agent setting. The collection was unlocked and GCR accepted a socket connection after password login, while the screen was locked with monitors off and after password unlock. Logout stopped the user manager and removed the socket. A separate run that locked the guest collection during screen lock failed the check. No identity, stored item or Git transfer was involved.

**G02 logout, December 31.** Before the fix, one login produced two starts and two stops of `graphical-session.target`. Soteria retried after Wayland closed and brought the session back up. Dux retried four times without a display.

[Soteria now requires a running graphical session](../../../../nix/hosts/linux-niri/system.nix) and stops with it. All nine Veila guest checks passed, including one start and one stop through logout. In a separate guest, killing Soteria during the session produced an active replacement with a new process ID.

**G02 X11 guest check, December 31.** Niri logged an X11 socket connection and started `xwayland-satellite`. In the same guest, `ghostty --gtk-single-instance=false --title=X11-Window-Probe` with `GDK_BACKEND=x11` opened a window. The satellite and Niri both reported its title, and `pidof Xwayland` succeeded. Logout stopped the user manager and removed the GCR socket.

G02 remains open. Dux and Soteria still reported errors when Wayland closed and the GTK portal failed to start during logout. The graphical guest also reported a failed boot-result service. The encrypted storage guests cover boot counting separately.

**G21 closed for the tested laptop.** The December 30 observations above cover manual suspend, closing the undocked lid and password unlock on wake. The evaluated Btrfs configuration enables Veila and power-profiles-daemon with TLP, auto-cpufreq and TuneD disabled. A rejected password and recovery from a broken locker remain separate checks.

### Window and taskbar gates from ADR-0045

These checks moved here on 2026-12-22, when ADR-0045 was merged into [ADR-0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md). They apply to whichever shell is under trial. A failed P0 check rejects the shell.

- [ ] Tray icons have one owner. Vicinae already exposed a tray watcher on the laptop (25 November baseline), and the Dux trial enables its own tray. Check which one answers `org.kde.StatusNotifierWatcher`.

**P0 — mandatory for this user's desktop**
- [ ] Persistent, visible **running-application/task manager** and favourite pins; bottom placement works. A stronger alternative placement can be chosen only on actual testing.
- [ ] Left-click a running icon **focuses the existing instance**; a non-running favourite launches once; grouped icons cycle or expose all windows. Test three VS Code windows, two browser windows, terminal, Telegram/Vesktop and a second output.
- [x] [Verified in guests](#closing-windows-from-the-dock). User can **close the selected window** from the taskbar/dock with a discoverable mouse action; unsaved-changes prompts work; multi-window app is not killed accidentally. Independently test **close all app windows**, if offered.
- [ ] Hide/restore path (whether this stays P0 is an [open owner question](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md#open-decisions)): where offered, park the correct window, show its hidden status, restore it to the intended current/original workspace and handle multiple windows. If not supported, record this as a failed requirement **rather than implying Niri supports native minimisation**; an explicitly agreed alternate workflow may be evaluated before cutover.
- [ ] No click-to-focus loops, dead taskbar clicks, duplicate launches, wrong-window focus or stale entries after app exit, shell restart, workspace switch or external-monitor hotplug.
- [ ] Niri multi-workspace switching, native Alt+Tab, Vicinae launcher/clipboard and US/Russian keybindings do not conflict. Keep the existing manual shortcut review in ADR-0012.
- [ ] Notifications and tray icons work (including Telegram/Vesktop); exactly one notification provider. Secure lock, idle, unlock and suspend/resume work; exactly one lock/idle owner and one polkit agent.
- [ ] Shell starts **only in the Niri session** and never on the existing GNOME system through the shared Home Manager profile; no user-data or config overwrite. Rollback restores previous shell and app/window behaviour.

**P1 — important for adoption**
- [ ] Dock placement: bottom default, optional side/top, reserved space vs overlay, intelligent auto-hide, multiple docks, per-display settings. A bar may substitute for a dock if it is functionally better.
- [ ] Per-window menu: app title, focus, close, workspace move, optional restore, close-all and drag reordering where supported.
- [ ] Window thumbnails, counts, badges, running-vs-pinned indicators, Task View/search and reliable multi-instance Electron/desktop-entry mapping.
- [ ] Network, Bluetooth, audio, brightness, battery, media, Do Not Disturb, calendar and quick settings work without competing services.
- [ ] Multi-monitor DPI/fractional scaling, output disconnect/reconnect, monitor-specific dock placement and focus; no stranded hidden windows.
- [ ] Flake-lock/closure integrity, shell/plugin versions, offline startup, no unmanaged UI overwrites and reproducible Home Manager/chezmoi state.
- [ ] CPU/RSS/startup/input latency collected identically, including 10 monitor reconnects and one prolonged normal-work session; reject persistent unbounded growth.
- [ ] Community activity/critical bug checks and clean upgrade/downgrade procedure recorded.

**Task scenarios**

1. **Pinned + running:** pin VS Code, Brave, terminal and Telegram. Open three VS Code windows on two workspaces, close only one from the taskbar, focus the others and cycle them without duplicating apps.
2. **Hide + show:** park one browser window and later restore it from another workspace, after a shell restart, and after switching monitors; verify it cannot be lost even if Niri Alt+Tab still sees it.
3. **Close semantics:** test a document with unsaved edits; one-window close, close-all (if implemented), application exit and the absence of zombie task entries.
4. **Layout change:** try bottom taskbar, compact dock, side dock/Island (where available); compare required clicks and keyboard actions, not looks. Test auto-hide and windows covering the edge.
5. **Recovery:** crash/restart only the shell, log out/in, lock/suspend/hotplug, then verify notification history, running-app list, pinned apps, lock, polkit and taskbar input still work.
6. **Developer workday:** switch between VS Code windows, a terminal, browser documentation, chat and file manager; record task-completion time and number of context switches for 10 repetitions.
7. **Nix reproducibility:** rebuild PC 2 from the pinned flake, disconnect network and start the Niri shell; compare managed files and plugin/family versions before and after GUI settings changes.

NixOS generations are not data backups; back up mutable `$HOME` data and secrets separately.

### Shell integration rules from ADR-0045

Moved here on 2026-12-23. They hold for any shell that is tried, also for one that is not in the approved order. They approve no trial. The COSMIC rules are in full under [integration gates](../../../research/niri-shell-other-candidates.md#proposed-integration-gates-research-only): never run its `sudo just install-niri`, fetch nightly builds at run time or enable the native COSMIC module or greeter on the Niri host. Do not weaken capture or authentication policy to get a shell working.

**Common rules**
- The backup, the Nix build and the live regression checks in this ticket come before any additional shell trial.
- A shell's own launcher and menus may be compared, but their conflicting keyboard binds stay off unless [ADR-0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md) is changed.
- Exactly one owner per session for notifications, polkit, idle and lock, and clipboard history.
- Keep the greeter (greetd on the GNOME-free niri install, GDM on the existing system) and the Niri session wiring with the NixOS owner; no general upstream shell installer is permitted to change them.
- Validate the host’s effective user KDL with its packaged Niri. Shells must leave Home Manager’s KDL and the session-scoped systemd services under their declared owners.
- Prefer pinned packages and session-scoped services. Keep **Vicinae** as the incumbent keyboard launcher and clipboard-history baseline for the pilot. The final clipboard owner is open (ADR-0013, ADR-0046 G06) and the launcher is compared in ADR-0048. A *clickable* Start menu/dock launcher may coexist without taking global keyboard shortcuts.
- Test systray/AppIndicator, notification DBus owner, portal/screenshot/screencast, file dialogs, polkit and lock independently. Do not mask service problems by enabling lingering.
- Never grant new groups, automatic updates, broad file permissions or runtime execution of community plugins without review. Record exact package source, closure and permissions.

**Dux:** Resolve current pinned nixpkgs NixOS-module vs Home Manager ownership before permanent install; compare upstream module options with the lockfile/plugin strategy and Niri-only service startup. Verify that a restart does not strand scratchpad windows. The Dux documentation cited here is for 2.2, while the pin is dux-shell 2.1.2: confirm the scratchpad and IPC commands exist in 2.1.2. The pinned `programs.dux-shell` module also turns on `hardware.i2c` and `services.accounts-daemon` by default; review or override both under the common rules.

**Noctalia:** Pin the *native v5* version intended for the test; distinguish its live GUI overrides from declarative TOML. Check which features and commands exist in **that pinned version**, rather than relying on newer v5.6 documentation. Check how taskbar pins interact with workspace grouping and whether the dock avoids the conflict.

**iNiR:** [NixOS guidance](https://inir.space/docs/nixos/) is experimental. Keep `programs.inir.desktop.enable = false` in the trial to avoid taking over desktop services/display manager; disable `programs.inir.niriConfig.seed` to protect the host-owned KDL. Inspect NixOS module-added groups (`video`, `input`, `i2c`, `ydotool`), service scope, mutable `~/.config/quickshell/inir` state and Hub-delivered families. Pin/vendor the actual Waffle/Material/iRiS and Hub assets or explicitly document an offline/reproducibility exception **before** cutover. Do not invoke the generic upstream `./setup install` over the managed system.

**COSMIC on Niri:** See the dated evidence and integration gates in the research page. The adapter is not the official native COSMIC module; its unsupported session and privileged-client bridge need separate review. Preserve current greeter, Niri KDL and portal ownership; no installation or activation approved.

**Waybar fallback:** Prefer Home Manager modules and repo-owned CSS/config; use a prebuilt compatible Niri taskbar extension where possible. For `niri_window_buttons`, verify source, CFFI ABI compatibility, Waybar version and reproducible native build instead of fetching an unmanaged shared library. A tiny alternative with only reliable task buttons can beat a large shell **if** P0 and service ownership pass.

## Verification record

### GNOME-free evaluation, 2026-11-22

Moved here from [ADR-0047](../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) on 2026-12-23. Evaluation only, on a changed copy of the GNOME pilot: GNOME and GDM off, greetd on, `programs.niri.useNautilus = false`. It does not describe `linux-niri` as built today.

| Question | Result |
|---|---|
| Does it evaluate? | Yes; the only login session is `niri` |
| System packages | 239 fall to 149 |
| GNOME-named system packages | 45 fall to 2: `xdg-desktop-portal-gnome` and `gnome-keyring` |
| Does the GNOME portal pull in the desktop? | No. Its runtime closure holds one other GNOME-named path, the `gnome-desktop` library |
| Does gnome-keyring pull in the desktop? | No GNOME-named path besides itself |
| File chooser | GTK portal; Nautilus is not installed |
| Keyring unlock at login | Configured: greetd's PAM includes `login`, where the keyring hook is enabled |

### Checks on the installation candidate

The retained local verification bundle is in the Git-ignored directory **result-niri-verification** at the root of the prepared checkout. It contains the base revision, two independently reviewable source patches, the resulting Git tree ID, artifact identities and observed check exits. The general installer selector and its tests are a separate patch from the host and migration work. The evidence lives outside the candidate so recording outcomes cannot change the code under test.

Working tree based on `c345f55b9e40ba9f43f985efb0cf7569df67ddfb`, 2026-11-22. The tested lockfile SHA-256 is `2301a65066c29c9782acf5c83f2357c417be609cb67c2fe4ed925e7d7dd426ca`. Disko v1.13.0 is the only new lock node. This is development evidence. A physical deployment record needs the final clean commit with its reviewed hardware module and the installer ISO checksum.

- The existing workstation CLI reported Claude Code 2.1.330. `nix run --no-update-lock-file ./nix#install-claude -- --version` ran the target package, 2.1.323.
- The installer ISO with both CLIs is `nixos-minimal-26.11.20261114.5d2b81a-x86_64-linux.iso`, 3,972,317,184 bytes. SHA-256 is `9770b226d1a5216aaa245a8ecc2dc20f0f2cbd44524790f08ab29d5c14ae3022`. Its live system publishes the prebuilt target at `/etc/app-configs/linux-niri-toplevel`.
- The installed system with Claude Code 2.1.323 and Codex 0.169.0 built at `/nix/store/1csjysr94lg1aqjrjdrqwxpy201db40i-nixos-system-linux-niri-26.11.20261114.5d2b81a`. The 1,207 runtime paths passed the checks excluding GDM, GNOME session/Shell, Shell extensions and Nautilus. Android Studio, Obsidian, Syncthing, Telegram and Vesktop were absent from this first-install closure. The generated portal preferences select GTK FileChooser, GNOME ScreenCast and GNOME Keyring Secret.
- **GNOME removal rehearsal.** An offline evaluation used a 136 KiB source copy containing only the locked flake, the Niri host, shared MIME defaults, package overlay, Brave package and public profile variables. With the same configuration revision, it resolved to the exact system store path above, including Codex. Both GNOME host directories, all GNOME Home Manager modules and the legacy GUI helpers were absent.
- Native `nix flake check ./nix --no-update-lock-file`, cross-platform `--all-systems --no-build` evaluation, the existing workstation home activation-package build, `bash ops/install.sh --host linux-niri` and all six ownership-validator evaluations passed. A disposable chezmoi source and home verified host-specific KDL ownership. In an isolated dirty checkout, the update report correctly refused to proceed. The live home diff and live updater were left to the operator because they inspect personal managed files. The complete isolated shell suite finished with 2,044 passing tests and five platform/tool skips.
- The Niri session VM accepted the declared KDL, rejected a bad password, logged into Niri through tuigreet and observed a Ghostty window after the terminal shortcut and a Vicinae window after Alt+Space. The Vicinae first-run welcome window can satisfy that assertion. Logout returned to the greeter. The VM also checked registration of the locked VS Code recents extension and invoked the clipboard and recents commands. On hardware, finish the launcher welcome screen, close Ghostty, press Alt+Space, search for Ghostty and press Enter. Confirm a new Ghostty window opens. Retrieve a known clipboard entry and select the correct project among several Code windows as separate checks.
- **Actual ISO rehearsal.** A second read-only CD supplied the target-specific Disko store export and expected system path, as described in the [prepared offline installation](../../../platforms/nixos/niri-install.md#4-install-enrol-the-account-cold-boot). On a 2,304 MiB UEFI guest with networking disabled, the ordinary live user ran Claude, Codex and its login help. Disko prepared a blank virtual SSD. Offline installation and fallback-loader verification took 482 s after the mounts were checked. The SSD cold-booted with a fresh EFI variable store after removal of the USB image. The installed user authenticated on a TTY and in Niri, ran both assistants and validated the KDL. Niri IPC confirmed Ghostty and Vicinae, and NetworkManager reported the virtual Ethernet link connected. Logout returned to tuigreet. The virtual GPU advertised no display output to Niri, so visible rendering is an older-laptop check.
- **Offline rescue from the project ISO.** On original candidate tree `55b064e3e5a3bb7e49344c05d3763697a19ec224`, ISO SHA-256 `9770b226d1a5216aaa245a8ecc2dc20f0f2cbd44524790f08ab29d5c14ae3022` installed generation 1 and recovered it after generation 2 booted with greetd masked. The operator authenticated on a TTY, restored the generation and bootloader from the offline ISO, then cold-booted the disk and authenticated on a TTY and in Niri. Both running system paths matched generation 1. The LUKS, ext4 and ESP identities and a home sentinel survived. An initial console observer missed a password prompt; the successful continuation reused the installed disk. No physical disk was involved.
- The encrypted installation VM ran Disko and `nixos-install` on a blank disk. It booted the fallback EFI loader, unlocked LUKS, booted a distinct generation with greetd disabled and restored the working generation via password-backed sudo on tty2. The offline installer mounted the existing disk, restored the recorded generation and cold-booted it again.
- The final `niri-install-test.driver` ran all seven subtests successfully in a standalone, resource-limited scope. Driver `/nix/store/9jqx0ylnnfxqkv3w99p6ia3rc1vv0qz4-nixos-test-driver-linux-niri-install-recovery` booted distinct test generations, recovered twice and exited zero. The earlier full run is retained in the timing comparison below.
- The separate 15-package `niri-workflow-apps` bundle built successfully. It stages the application closures for daily-use testing without enabling accounts or starting services.
- A local Kopia 0.23.1 rehearsal snapshotted a sample project, application preferences, public recovery instructions and a disposable KeePassXC database. Restoring into a new directory reproduced every file byte-for-byte. KeePassXC 2.8.0 opened the restored database and listed its test entry. All fixtures were on the same temporary filesystem. An independent storage device and owner-verified access to real backups remain required for migration.

## Performance at each milestone

Repeat the relevant row after changing the host, installer, services, shell or applications. Record the commit, lock digest, system path, hardware or VM limits, storage, cache state and background load. Run one heavy workload at a time. Compare the previous and candidate generations on the same machine and repeat after reverting a suspected regression. Keep the samples with the acceptance record. Report the median, range and change from the baseline. Claim an improvement only when it repeats beyond ordinary run-to-run variation and the same functional tests still pass.

| Milestone | Measurement to repeat |
| --- | --- |
| A · Build | Record system closure bytes, ISO bytes, KDL validation time and validator peak RSS. Time a cold build and a cached build separately on a dedicated builder. Preserve a working configuration before removing any dependency. |
| B · Blank-disk installation | From the same ISO and blank virtual disk, time formatting, copying the closure and reaching the greeter separately. Exclude human passphrase entry. Record guest RAM and vCPUs, host swap and the peak memory of the build or VM cgroup. |
| C · Recovery | Time boot to the known-good greeter after TTY rollback and offline rescue. Record the exact generations, correct login and restore result alongside timings. |
| D · Laptop and daily workflow | With identical displays and power settings, measure three cold boots and fresh logins. Record whole-machine used memory as `MemTotal - MemAvailable` from `/proc/meminfo` after 60 idle seconds at the greeter and again in Niri. Separately sample compositor, launcher and candidate shell user units with `systemctl --user show UNIT -p MemoryCurrent -p MemoryPeak`. Compare bare Niri, Dux and, if trialled, Noctalia. Time shortcut-to-visible terminal/launcher and correct Code-project focus. Repeat the existing lock, hotplug and recovery checks and record surviving processes and memory growth. |

**Initial measurement, 2026-11-22 21:45 UTC.** On the x86-64 support PC, Hyperfine 2.0.0 ran the built Niri 26.04 binary against the exact Home Manager KDL. Seven serial warm measurements after two warmups gave **16.56 ms median** (15.88–19.84 ms) and **19.62 MiB median peak RSS** (19.38–19.71 MiB). This measures launching the validator and parsing the configuration. A bounded ISO build was starting, and host I/O pressure (`some avg10`) was 82% just before measurement. Repeat on a quiet machine before treating it as a comparison baseline.

```bash
hyperfine --warmup 2 --runs 7 --metrics time_wall_clock:ms,memory_peak_resident:MiB \
  '/nix/store/d2r1zcvri3fiz8wfzmj1mbylv3rnvbnl-niri-26.04/bin/niri validate -c /nix/store/i60rvlpwww94ncndns8q3dks6c3qd0jp-hm_config.kdl'
```

**Capped final fixture.** On the 4 GiB VM with host write bandwidth capped at 24 MB/s, `nixos-install --system` took 552.06 s. All seven subtests completed in 973.93 s. They covered install/enrolment (604.48 s), UEFI/LUKS boot and first-user checks (84.55 s), Ethernet (0.43 s), graphical login, apps and logout (26.37 s), booting the failed greeter (77.63 s), authenticated TTY rollback (87.43 s) and offline rescue through cold boot (92.92 s). The test cgroup peaked at 5.37 GiB including page cache, used zero swap and recorded zero OOM or hard-limit events. The host retained at least 10.76 GiB available. The private test disks were removed.

**First installation and recovery timings.** The completed 4 GiB guest rehearsal above took 569.78 s. Blank-disk preparation, installation and enrolment took 176.04 s. The first UEFI/LUKS boot and assertions took 57.38 s. Booting the faulty generation took 35.18 s, authenticated TTY recovery 42.60 s and offline rescue through the final cold boot 258.46 s. These single wall-clock samples include test-driver and passphrase-prompt waits under workstation load. Use the same fixture for comparisons and measure the older laptop separately.

**Installer build with both CLIs.** One Nix job with two compression workers and a 512 MiB compressor cache limit built the 3,972,317,184-byte ISO in 125.1 s. Minimum host `MemAvailable` was 14,699,876 KiB. The sampled peak for the whole Nix daemon cgroup during this build was 9,680,666,624 bytes (9.02 GiB), including cache. The 8 GiB hard ceiling in the source-verification run applied to its own scope. It did not cap the Nix daemon or the workstation. The previous Claude-only image was 405,749,760 bytes smaller. The package list and compression settings both changed, so this is a new build baseline.

**Physical-image rehearsal in QEMU.** UEFI live boot through both CLI checks took at most 48 s. After entering the LUKS passphrase the installed disk reached tuigreet in 27 s. Peak sampled QEMU process RSS was 2,374,644 KiB during installation and 2,330,996 KiB after cold boot. There were two vCPUs, a 150% host CPU quota, a 4 GiB cgroup limit, zero guest-scope swap and host storage rate limits of 40 MB/s read and 24 MB/s write. The 482 s offline install includes the EFI setup.

**Package footprint.** `nix path-info --closure-size` reported 8,115,154,232 bytes for the pre-Codex toplevel and 8,774,464,288 bytes for the system including Codex 0.169.0. The measured increase is 628.77 MiB. Both counts use NAR bytes with transitive dependencies. Whole-project flake evaluation exceeded a 5 GiB client cgroup limit. Both native checks and all-platform evaluation passed sequentially with an 8 GiB limit, zero scope swap and `GC_FREE_SPACE_DIVISOR=8`. The optional workflow bundle and live USB are separate outputs.

For the next generation substitute its store binary and HM KDL. The result above establishes no desktop idle-memory figure, boot-time target or shell ranking. Those baselines require the corresponding VM or hardware measurements.

## Data migration

Restore a project, application data, access-recovery material and a KeePassXC database to an independent destination with Kopia. Verify access before enrolling account-bound services. Real personal data comes after capture-privacy tests and shell acceptance.

## Reference-derived acceptance refinements (2026-12-02)

Source: [bpavlo reference configuration](https://github.com/bpavlo/nix-config/tree/e9664266b84f808f189a292a161643d757a88669/) and [reference review](../../../research/niri-reference-bpavlo-nix-config.md). All checks remain open; these extend existing gates, not the delivery milestone count. Do not advance the shell order or activate optional tools automatically.

- [ ] Before prolonged AI/developer workloads, resolve [T-0064](../T-0064-niri-workload-isolation/ticket.md) on the integrated host. Verify applicable cgroups and ordinary parallel work without intentional physical memory exhaustion.
- [ ] Complete [T-0031](../T-0031-compositor-neutral-window-actions/ticket.md) before parity sign-off: exact VS Code project focus, no duplicate launch, MRU, monitor and resize shortcuts, US/RU layouts.
- [ ] If the Dux trial fails and Noctalia is needed, prepare the exact pinned Noctalia build as a separately reviewable, isolated trial. Compare the reference's declarative bar/control centre/settings, app service placement, night light and lock configuration, not its live greeter or global overrides. Explicitly verify taskbar/dock pinning, running-app groups, one-window close, focus/cycle, hide/restore limitations, one owner for all service slots, offline startup, no mutable drift and shell-stop recovery. Keep swaylock/swayidle, Vicinae, Soteria and current power/hibernation policy during pilot. Record which functions exist in the pinned version.
- [ ] Record real output names/modes, connector and GPU driver with safe read-only diagnostics; reproduce internal/external scaling, lid/suspend, lock and ten hotplug cycles. Use nvtop/inxi/lm_sensors only after package approval or in a disposable environment. No reference hardware-specific parameters or broad OOM tuning.
- [ ] Compare native Niri capture, Flameshot and any approved annotation alternative such as Satty; confirm actual remote OBS/browser capture and KeePassXC exclusion using dummy content for every route. Check cancellation, mixed DPI, clipboard, save and pin; keep the existing ScreenCast and GTK chooser routing unless separately approved and proven.
- [ ] Test restored and fresh XDG defaults (directory, image, audio/video, PDF, browser, VS Code, mailto and app URI), selected utility launches, open/save dialogs and USB audio/storage on the actual session. Preserve restored user choices with the existing mutable MIME merge; optional applications follow the ADR owners and T-0042 selection policy.

Do not use this review to select themes, greeters, Btrfs/Snapper, TPM2/Secure Boot, additional cloud services or runtime plugins. Those remain separate decisions.

## VM verification and laptop handoff (2026-12-08)

The desktop VM candidate was the local `codex-t0066-20261205` worktree at
`1f636c968eae97dd4cc890c89ad80a36e84781eb` plus its Nix and Bash test diff
(SHA-256 `49ef601db451ef268fbb716f0a20265854d2c6e570261990017dbf69609ab820`).
The flake lock SHA-256 was
`1ac949fc26a60449ed786240b17fe07d65676d5ddb2f1039b4440fe28a23735d`.
These results apply to that candidate.

| Check | Result |
| --- | --- |
| `nix build --no-link ./nix#niri-session-vm-test` | 3/3. Includes tuigreet login and availability of FileChooser, ScreenCast and Secret Service. |
| `nix build --no-link ./nix#niri-workload-isolation-vm-test` | 8/8. Includes both bounded OOM cases, the kernel workload ceilings and both lock paths. |
| `niri-graphical-vm-driver` with a test-script override | 27/27 in 209 seconds. Includes GTK open/save, clipboard, native KeePassXC screenshot redaction, exact VS Code project focus, terminal isolation, Dux notification and logout behaviour, Soteria authentication, and keyring persistence. |
| `bats tests/bash/mimeapps-migration.bats` | 7/7 with synthetic restored XDG files. Includes merging existing associations, repeat activation and refusal to overwrite conflicting backups or unexpected links. |
| `niri-btrfs-rehearsal-test.driver` and a continuation on its disposable disk | 12 checks passed on the initial run, including Disko, UEFI/LUKS, staging, rollback, mount-only recovery, Snapper, scrub and interrupted-write recovery. The last three cases passed in a focused continuation on the same disk after adjusting the low-space fixture. |

The original keyring probe used `systemctl --user -M USER@.host`. In the
guest this opened extra PAM sessions through `systemd-stdio-bridge` around
the same time as greetd. All three targeted runs with that probe failed.
One first login had no `login` or `default` Secret Service alias even after
20 seconds. Two runs left the login collection locked after relogin.
Changing only the user-manager probe to
`runuser -u USER -- env XDG_RUNTIME_DIR=/run/user/UID systemctl --user`
resolved the failure in three targeted runs. Every run confirmed an unlocked
login collection before and after a new greetd session and retrieved a dummy
item through a new keyring daemon.

The full graphical repeat used the same rebuilt guest. Its fixture changes
also disable VS Code's first-run sign-in dialog, wait for Dux bar IPC
registration and use `run0` with the guest account to test Soteria. The
fixture checks the actual login collection and confirms that the old user
manager and keyring daemon have exited before relogin. The tested fixture
patch was saved separately for review against the candidate's in-progress
worktree.

The initial Btrfs run stopped at the 1 GiB free-space fixture threshold.
A large reservation returned `ENOSPC` with 1,195,327,488 bytes still
reported available by `df`. The test override tries a smaller reservation
after that error, keeping the 1 GiB threshold, the oversized reservation
failure and the checkpoint hash assertion. A full rerun timed out waiting
for the LUKS prompt on the staged-generation boot. The focused continuation
used the earlier run's disposable disk and passed the low-space, unsafe
mount and checksum-corruption cases. The fixture patch was saved separately.
Run the full storage rehearsal and offline ISO gate again from the chosen
release revision before freezing the kit.

For a read-only keyring check from the installed Niri session, query
`org.freedesktop.Secret.Service.ReadAlias` on `org.freedesktop.secrets`
at `/org/freedesktop/secrets` for the `login` alias. Expect a collection
object path. Check that its `org.freedesktop.Secret.Collection.Locked`
property is false. A running Secret Service or a PAM startup message alone
cannot establish that the login collection is usable. Use a disposable item
to test persistence and clear it afterward.

The laptop delivery count remains 5 of 10. The local storage branch records
39 of 50 Btrfs criteria, including offline installation, staged update, rollback
and snapshot recovery in disposable guests. The older T-0066 row above is the
initial restore checkpoint. The separate independent Kopia restore, benchmark
thresholds and physical Btrfs adoption remain open. Preserve the paired benchmark
results. Repeat the comparison on a host with stable storage I/O before judging
the thresholds again. This session observed `io full avg300` around 77% in
`/proc/pressure/io`, so it ran functional storage checks without collecting
new throughput or latency figures.

For the next laptop session, restore a representative project, vault and app
settings to independent storage before an update or write-capable recovery.
Record the booted closure and NVIDIA entry on the existing Kingston, compare them
with the deployment record, and verify the initial login and filesystem health.
Then prove authenticated TTY fallback and offline USB access before changing the
running generation. Use the existing [recovery and acceptance runbook](../../../platforms/nixos/niri-install.md#5-prove-recovery-before-selecting-a-shell)
and the [physical acceptance checklist](#deferred-physical-acceptance) for the
hardware, a real screen share with dummy sensitive content, and daily workflows.
A new Btrfs installation requires a separately approved blank target.

## Native screenshot privacy on two displays on December 31

In an offline guest, use [two virtual displays](../T-0031-compositor-neutral-window-actions/ticket.md#resize-on-two-displays-on-december-31) at 100% and 275%. Open Ghostty in fullscreen, confirm focus and output, capture both the window and the screen, then move it to the other output and repeat. Do the same with a fresh KeePassXC window and no database. Use Niri’s `screenshot-window` and `screenshot-screen` actions with the pointer and notifications off.

| Screen size | Ghostty window and screen | KeePassXC window and screen |
| --- | --- | --- |
| 1280 × 800 | 190 colours in each | Both solid opaque black |
| 5120 × 2160 | 220 and 218 colours respectively | Both solid opaque black |

All four protected PNGs contained only header, image data and end chunks. The [Niri rule](../../../../nix/hosts/linux-niri/config.kdl) worked for these two capture actions. The guest lacks the installed disk layout and failed the unrelated first-login storage check. G11 and G26 remain open for the laptop and remote viewing.

## Capture privacy on December 31

**Move KeePassXC out of view before selecting a region.** Print, Super+Shift+S and the Satty shortcut use Niri’s interactive picker. It includes visible KeePassXC content in the saved image. [Niri’s window rules](https://github.com/niri-wm/niri/blob/v26.12/docs/wiki/Configuration%3A-Window-Rules.md#block-out-from) distinguish interactive selection from automatic capture.

In two offline Niri 26.12 guests, open KeePassXC without a database, switch to fullscreen and select part of it with Super+Shift+S. The first saved PNG included part of the welcome text. The second (1021 × 681) showed the toolbar, logo and welcome text. In the same session, `screenshot-screen` showed a black window and the pointer. No vault was opened.

**OBS Studio 33.0.3.** In a disposable guest, use the PipeWire desktop source and select the 1280 × 800 display in the GNOME portal. Record a fullscreen terminal, switch to an empty fullscreen KeePassXC window, then return to the terminal and send a critical test notification. Stop recording in OBS before copying the file. An earlier copy made while recording was incomplete and excluded.

FFmpeg decoded the finished 54.5-second H.264 recording without errors. At 26 seconds the terminal text was readable. The picture went black from 32.4 to 40.5 seconds while KeePassXC was in front. At 44 and 46 seconds the terminal was visible with a black rectangle where the local screenshot showed the Dux notification. This covers one virtual display and the saved recording. Repeat on the laptop and check a remote viewer separately.

## Dux controls on December 31

**System monitor.** In an offline Niri guest built from `20037f78`, Dux 2.2.1 left the space between the tray and the gear empty, including after restarting `dms.service`. With the [combined widget](../../../../nix/hosts/linux-niri/dux.nix), CPU and memory percentages appeared alongside download and upload rates. They remained after restarting Dux. In a second guest, clicking the CPU reading opened the process list with CPU, memory and process IDs.

The guests had no network adapter or visible temperature reading. Check real traffic and the CPU temperature on the laptop after activation. The bar’s readouts are separate from the pressure alerts in [T-0069](../T-0069-memory-pressure-monitor/ticket.md).

In an offline Niri guest with Dux 2.2.1, Super+A showed quick settings. With a virtual PipeWire output, the panel followed the volume key from 40% to 45%. Volume down returned it to 40% and `wpctl` reported the virtual output muted after the mute key. Screenshots showed the volume bar and the muted icon. Escape dismissed quick settings and the Ctrl+Alt+Delete power menu.

Holding L in the power menu locked the session. Both logind and Veila reported it locked. The guest password unlocked it. This covers G07 in the shell. Real speakers, microphone, brightness keys and power actions such as shutdown still need hardware checks.

For G04, the bottom dock showed Yazi, VS Code, Ghostty, Brave and KeePassXC in the configured order. We opened two Ghostty windows and one unpinned Volume Control window. After restarting only `dms.service`, Niri reported the same three window IDs. Screenshots before and after showed the same pins, two indicators under one Ghostty icon and a separate Volume Control icon. Closing all three windows through Niri removed the indicators and the unpinned icon. The five pins remained.

After a Dux restart, right-clicking Ghostty showed two window entries with separate close buttons. Left-clicking showed two previews. Clicking the first preview’s close button removed only window 4. The other terminal (5) gained focus and Volume Control (6) stayed open. Both terminals were idle.

### Closing windows from the dock

We opened three VS Code projects with extensions disabled. Each contained a file named `note.txt`. `apricot` and `cherry` were on workspace 1 and `plum` on workspace 2. The dock showed three previews under one icon. Closing `apricot` from its preview left `cherry` and `plum` open. Focusing each twice through Niri preserved both window IDs.

With an unsaved draft in each of two VS Code windows, clicking one preview’s close button brought up the save prompt for that draft. Escape kept both drafts and the original windows open.

In separate guests, **Close All Windows** closed both idle Ghostty windows and left Volume Control running. Ghostty kept its pin without running indicators. With two unsaved VS Code drafts the same action opened two save prompts. Cancelling each with Escape kept both original windows and their unsaved text. Repeat on the laptop before desktop acceptance.

## Keyboard input on December 31

In a disposable Niri guest, Firefox 162.0.2 opened a local form with two fields and a button. Using only the keyboard, type `hello`, press Super+Space, type the physical keys G H B D T N, press Super+Space again and type `world`, separating the words with spaces. Niri reported English, Russian and English in order. The form received exactly `hello привет world`.

Tab to the second field. Press Ctrl+Shift+U, type `20ac` and press Enter. Tab to the button, return with Shift+Tab, then Tab and Enter to submit. The form verified both fields, including `€`. This Unicode method is specific to applications that support it.

**Compose trial.** Neither the [GNOME profile](../../../../nix/modules/home/gnome-keybindings.nix) nor the [Niri configuration](../../../../nix/hosts/linux-niri/config.kdl) assigns a Compose key. In a second guest only, append `compose:ralt` to the XKB options and run `niri validate`. The same layout and navigation checks passed. Right Alt, apostrophe and E produced `é` in the second field. This uses Right Alt for Compose, so confirm the key choice before changing the laptop.

The guest lacked the installed LUKS and EFI layout, so first-login storage checks failed. G20 remains open for the physical keyboard and accessibility checks.

## Display checks on December 31

**G10, docking.** The laptop reported one active internal panel at 150% scale. The docking timer was waiting and its last service run succeeded. The [helper](../../../../nix/hosts/linux-niri/home.nix) is specific to the Dell S3425DW.

In a temporary copy of the built helper, replace Niri with a command recorder and redirect the DRM status lookup to a test directory. Twelve cases passed.

- With one active Dell and a connected kernel status, focus it before switching the panel off. Failure to focus stops the switch. An already docked session stays unchanged.
- Re-enable the panel after unplug, a stale compositor report, missing connector status, two matching Dells or a disabled Dell.
- Leave an active panel alone when there is no Dell or a different monitor. Do nothing with zero or two internal panels.

These checks cover command order. Reconnect the physical monitor and check focus, scale and recovery of the panel after unplug.

**G08, desktop appearance.** In an offline guest Dux changed from dark to light and back. A screenshot showed the light bar, a pointer and the solid plum wallpaper chosen with `dms ipc call wallpaper set`. The wallpaper query returned the test image path.

The laptop reported night mode off at 6500 K with a 4500 K target. No laptop setting changed. In the guest Dux accepted enable and disable. It still reported 4500 K after disabling, despite a 6500 K day setting. Niri reported that the virtual display lacks gamma support. Verify the colour change and return to daytime on a physical panel.

**Cursor.** GTK reported Adwaita. Niri drew a pointer but logged missing default and pointer icons. In a separate disposable guest, explicitly setting the Niri cursor theme to Adwaita passed `niri validate` and the startup warnings did not recur. This used the installed icon package. No cursor override was added to the repository. The guests lacked the installed disk layout, so their first-login storage checks do not establish laptop readiness.

## Brave screen sharing on December 31

In an offline Niri guest, open a local HTML page in Brave. From a button, call `navigator.mediaDevices.getDisplayMedia({video:true,audio:false})`. Play the returned stream in a muted video on the page. Watch for the video track’s `ended` event.

1. Choose Entire Screen in Brave. Select the single virtual display in the GNOME portal and approve sharing. The preview showed a live 1280 × 800 stream.
2. Leave fullscreen and open KeePassXC with no database. Niri reported `org.keepassxc.KeePassXC` focused. Its window was black inside the video while the bar and browser remained visible.
3. Focus Brave and open Ghostty beside it. The preview showed the terminal and its prompt.
4. Focus the sharing control and activate Stop sharing with the keyboard. The control disappeared, the preview went black and the page received `ended`.

**Cancel.** Selecting Cancel in the GNOME picker initially left a black 2 × 2 preview. Repeat with a video frame callback that checks dimensions and RGB values, and record the track state separately. The page observed one black 2 × 2 frame, received `ended` and still showed one frame after 12 more seconds. No desktop content appeared in the observed frame.

**Notification privacy.** Reload and approve a new share. Send a critical dummy notification over D-Bus. Niri listed `dms:notification-popup`. The local display showed the title and body above Ghostty. The same area in Brave’s live video was black while the terminal remained visible. In a separate run an ordinary notification returned an ID without displaying a popup.

The guest had no network adapter. The unrelated first-login storage check failed on the guest disk layout. This checks the local browser stream only. Test the laptop with two monitors, a remote viewer and dummy data before closing G11 or G26.

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| G01 | P0 | Destination hardware, disk identity and boot recovery | The disk layout is validated on a disposable disk and on the laptop | [ADR-0038](../../../architecture/decisions/0038-disko-nixos-anywhere-fresh-hosts.md) |
| G02 | P0 | Session services | X11 guest check passed. Resolve the remaining service errors on logout | None |
| G03 | P0 | Notifications, tray, permission prompts, lock and idle | One provider for each works on the laptop | [ADR-0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md) |
| G04 | P0 | [Done in the guest](#dux-controls-on-december-31) | Pins and running apps survive a Dux restart | [ADR-0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md) |
| G07 | P0 | [Done in the guest](#dux-controls-on-december-31) | Power menu, quick settings and on-screen volume work in Dux | None |
| G08 | P0 | Wallpaper, theme, cursor and night light | The chosen shell or a named tool owns each | [ADR-0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md) |
| G09 | P0 | Shell plugins have no reproducible install or update path | Plugins are pinned, or an exception is recorded | [ADR-0021](../../../architecture/decisions/0021-cross-platform-parity-and-profiles.md) |
| G10 | P0 | Monitor layout, GPU, scaling and hotplug | `niri msg outputs` is captured and reconnecting works on the laptop | None |
| G11 | P0 | Screenshots and screen sharing | Both work on the laptop, including with two monitors | [ADR-0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md) |
| G12 | P0 | File manager and file chooser | The owner picks after a test of Double Commander and the GTK file chooser | [ADR-0079](../../../architecture/decisions/0079-file-managers-by-platform.md) |
| G13 | P0 | Rollback and data restore on the laptop | A distinct older generation boots, a mount-only rescue is rehearsed and data is restored | [ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) |
| G14 | P0 | Validation, pilot and shell regression checks | The checks pass on real graphics hardware, not only in a guest | None |
| G15 | P0 | tuigreet in daily use | Confirm rejected passwords, logout and text-console recovery before ending the trial | [ADR-0041](../../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md) |
| G17 | P0 | Emergency recovery of a broken session | [Console recovery](#text-console-recovery-on-december-31) restored stopped services and requested lock. Verify a dead locker, a shell crash, a display failure and the laptop console. | None |
| G18 | P0 | Portal shortcuts, secrets and routing | Each portal interface has one working provider | [ADR-0080](../../../architecture/decisions/0080-linux-secret-service.md) |
| G19 | P0 | Links and file types | [Generation 6](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#generation-6-after-restart) has no mail handler. [Guest launches](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#file-and-link-launches-in-the-guest) reached the expected applications. Repeat on the laptop and decide how to handle mail. | [ADR-0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) |
| G20 | P0 | Input methods and accessibility | [Guest typing and navigation](#keyboard-input-on-december-31) passed. Confirm Compose and keyboard-only use on the laptop. | [ADR-0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) |
| G21 | Done | [Lock before suspend and password unlock on wake](#veila-lock-screen) | The screen locks before suspend, and resume asks for a password | None |
| G24 | P0 | Audio, network, Bluetooth and removable drives | Microphone, sound routing, Wi-Fi and safe eject work | None |
| G26 | P0 | Privacy during capture | Sensitive windows can be left out of a screen share | [ADR-0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md) |
| G27 | P0 | Acceptance of the Niri-only host | The exact system is built and signs in from a blank disk | None |
| H14 | P0 | Laptop lock, suspend, monitor reconnect, screen sharing, older generation and rescue USB | Each is recorded on the laptop | [ADR-0012](../../../architecture/decisions/0012-desktop-compositor-gnome-niri-hyprland.md), [ADR-0047](../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md), [ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) |
| H16 | P0 | Secret storage after a reboot on Niri | A secret is stored and read back | [ADR-0080](../../../architecture/decisions/0080-linux-secret-service.md) |
| C04 | Done | The [graphical guest](../../../../nix/tests/niri-graphical.py) opened and saved files through GTK. The [Veila guest](../../../../nix/tests/niri-veila.py) read a dummy item while locked and after a fresh login. | Both checks pass without a test script override | None |

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- The new Veila files carry the `TODO(niri-trial)` mark; without it the full test suite failed.
