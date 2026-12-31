---
documentation:
  schema_version: 1
  id: T-0078
  kind: ticket
  status: pending_review
  summary: "Review of every ADR: names, collisions, splits, real state and the next action for each"
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0078: Review every decision record

Status: pending review (the review is finished; the gap index and the owner questions below are open)

## Result

The December 22 review classified the original 86 records. On December 31 the [ADR index](../../../architecture/decisions/index.md) covered 100 records. [ADR status](../../adr-status.md) gives the next action and who can take it. Classification alone does not settle owner choices.

| State | ADRs |
| --- | ---: |
| Built, checks open | 27 |
| Partly built | 19 |
| Needs owner | 14 |
| Needs evidence | 11 |
| Policy | 9 |
| Built, needs owner | 8 |
| Superseded | 5 |
| In trial | 3 |
| Implemented | 2 |
| Selected, not built | 2 |

## Scope

- Names, collisions, splits, facts that the code contradicts, and status labels of every ADR.
- Missing decisions, compared with other configuration repositories.
- Rules for writing ADRs, documentation and commands.
- No package, setting or command changes. Those need the answers below and their own change.

## Gap index: every gap is P0

The title is old and stays, because many pages link to it.

The owner set every gap to P0 on 2026-12-22, and asked on 2026-12-26 to "update priorities". One label for everything ranks nothing, so each gap now has a place in the order. The order is the agent's proposal and follows the [finish line](../T-0097-real-computer-acceptance/ticket.md#finish-line).

| Priority | Meaning | Gaps |
| --- | --- | ---: |
| Now | Part of the finish line, being worked on | 1 |
| Next | Protects data or access, or needs one short answer | 13 |
| Waits | Needs a Mac, the Windows computer, the Niri laptop or a real disk | 16 |
| Later | Not before the 14 days are over, and then only with a [shown need](../../../../.claude/rules/project.md#finish-and-use-it-before-you-build-more) | 62 |
| Done | Closed | 48 |

"P0" in an older ticket means nothing more than this table says. Listing a gap here records it; **it does not approve the fix**. A gap without an active ticket links to the archived one that describes it, and is tracked only here. Questions for the owner stay in the ADRs, under "Open decisions".

### This ticket

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| D01 | Next | Check remaining approvals individually. ADR-0099 and ADR-0100 are decided. ADR-0041 remains in trial. | The owner accepts or rejects each row in batch 1 | None |
| D02 | Next | Some choices are settled in T-0105. Use the current ADR for each remaining choice. | Each row in batch 2 has an answer in its ADR | None |
| D03 | Later | Most tools are selected. The op CLI remains open in T-0082. | Each row in batch 3 has an answer | None |
| D04 | Later | Two historical label changes remain. The owner settled Herdr. | The owner confirms or reverses them | [ADR-0043](../../../architecture/decisions/0043-windows-winget-app-manifests.md), [ADR-0045](../../../architecture/decisions/0045-niri-windows-like-desktop-shell-ux.md), [ADR-0053](../../../architecture/decisions/0053-agent-aware-terminal-workspaces-herdr.md) |

### S: data, rollback and system safety

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| S01 | Next | A guest booted a kept version after pruning. Niri and WSL timers checked. Check the GNOME computer | [T-0079](../T-0079-safe-rollback-generations/ticket.md) |
| S02 | Now | All 46 snapshots passed verification and restore on one drive. Prove independent recovery. | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |
| S03 | Waits | Time Machine recovery has never been checked | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |
| S04 | Next | `sys-setup` no longer adds your user to `trusted-users`, which is equal to root. An old entry stays until it is removed on each computer | [T-0081](../T-0081-nix-trust-caches-and-pins/ticket.md) |
| S05 | Later | `ops/audit.sh` does not tell storage failures apart | [T-0066](../T-0066-btrfs-niri-storage/findings.md) |
| S06 | Done | Guest updates recovered after interruptions during the switch and rollback. | [T-0097](../T-0097-real-computer-acceptance/ticket.md#scenarios) |
| S07 | Done | Measured sync cost in a Btrfs guest. Full store checks passed before the simulated power cut, after reboot and after retry. | [T-0066](../T-0066-btrfs-niri-storage/findings.md) |
| S08 | Next | The disk encryption header has no backup | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |
| S09 | Next | Nobody has shown that a backup opens without the password vault | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |
| S10 | Next | Local Git checks passed on Linux fixtures. Remote-only comparisons and the macOS run remain open. | [T-0090](../T-0090-sys-backup/ticket.md) |
| S11 | Next | Verification and restore passed on one drive. Monitoring and independent recovery remain open. | [T-0090](../T-0090-sys-backup/ticket.md) |
| S14 | Next | Print the loss and exposure checklist and rehearse it from a second trusted device. | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |

### G: Niri laptop

IDs match the [Niri desktop register](../../../platforms/nixos/niri-desktop-register.md), which holds the evidence and the candidates.

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| G01 | Later | Destination hardware, disk identity and boot recovery | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G02 | Later | Session services | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G03 | Later | Notifications, tray, permission prompts, lock and idle | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G04 | Done | Five pins, two grouped terminal windows and one unpinned app survived a Dux restart in the guest. | [T-0032](../T-0032-niri-trial-session/ticket.md#dux-controls-on-december-31) |
| G05 | Later | Window switching and bilingual shortcuts are proven only in a guest | [T-0031](../T-0031-compositor-neutral-window-actions/ticket.md) |
| G06 | Later | Guest history recall passed. Test on ChatGPT after installation on the laptop and decide the history provider. | [T-0075](../T-0075-clipboard-sanitisation/ticket.md) |
| G07 | Done | Dux showed volume and mute changes in the guest. The power menu locked through Veila. | [T-0032](../T-0032-niri-trial-session/ticket.md#dux-controls-on-december-31) |
| G08 | Later | Wallpaper, theme, cursor and night light | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G09 | Later | Shell plugins have no reproducible install or update path | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G10 | Later | Monitor layout, GPU, scaling and hotplug | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G11 | Later | Screenshots and screen sharing | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G12 | Later | [Both folder preferences and two-pane copying](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#folder-shortcuts-in-a-disposable-guest) passed in a guest. Confirm daily use and GTK dialogs on the laptop. | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G13 | Later | Rollback and data restore on the laptop | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G14 | Later | Validation, pilot and shell regression checks | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G15 | Later | The [guest trial](../../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md#guest-login-and-recovery-on-31-december) passed. Repeat failed login, logout and console recovery on the laptop. | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G16 | Done | Old migration instructions are stale | [T-0033](../../archive/2026/T-0033-refresh-stale-migration-docs/ticket.md) |
| G17 | Later | [Offline console recovery](../T-0032-niri-trial-session/ticket.md#text-console-recovery-on-december-31) restored Dux and GTK. Locker, crash, display and laptop checks remain. | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G18 | Later | Portal shortcuts, secrets and routing | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G19 | Later | [Generation 6](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#generation-6-after-restart) has no mail handler. Repeat the [guest launches](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#file-and-link-launches-in-the-guest) on the laptop. | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G20 | Later | English, Russian and Unicode passed in Firefox. Verify Compose and keyboard navigation on the laptop. | [T-0032](../T-0032-niri-trial-session/ticket.md#keyboard-input-on-december-31) |
| G21 | Done | Veila locked before suspend and required a password on wake. See the laptop evidence in T-0032. | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G22 | Later | [GTK chooser checks](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#thunar-and-gtk-dialogs) covered hidden files in a guest. Keep the working GNOME profile through recovery and daily-use checks. | [T-0101](../T-0101-replace-gnome-with-niri/ticket.md) |
| G23 | Later | Launcher and VS Code projects | [T-0031](../T-0031-compositor-neutral-window-actions/ticket.md) |
| G24 | Later | [Virtual USB copy and removal](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#removable-storage-in-a-guest) passed. Check physical drives, audio, network and Bluetooth. | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G25 | Later | Niri owns pin updates. Verify upgrade, restart and rollback with retained generations. | [T-0029](../T-0029-nixos-system-ownership/ticket.md) |
| G26 | Next | Decide how to handle KeePassXC in region captures. Check the [capture results](../T-0032-niri-trial-session/ticket.md#capture-privacy-on-december-31) before laptop and remote tests. | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G27 | Later | Acceptance of the Niri-only host | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G28 | Later | User environment and installer choice | [T-0042](../../archive/2026/T-0042-install-selection/ticket.md) |
| G29 | Later | Heavy jobs can still slow the session | [T-0064](../T-0064-niri-workload-isolation/ticket.md) |
| G30 | Done | Firmware and health services are enabled. The laptop checks remain in T-0082 step 5. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G31 | Done | The laptop has JetBrainsMono Nerd Font. Ghostty rendered the icons in two guests. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G32 | Done | Both viewers rendered generated files on an isolated Wayland display. Daily use remains a separate trial. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G33 | Later | Test F1 on the laptop. The owner declined keyd. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G34 | Done | The laptop uses Europe/London. Fresh guest logins confirmed both seasonal offsets. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G35 | Later | Niri declares all five packages directly. Confirm the Git tools in ADR-0031 and resolve the archive choice in ADR-0028. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md#done-when) |
| G36 | Done | The December 30 hello-world test passed. The 60% limit was confirmed again on generation 4. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G37 | Done | Leave nix-ld off until a real failure demonstrates a need. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G38 | Done | ADR-0100 keeps printing, scanning and discovery off until needed. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G39 | Later | External monitor brightness cannot be changed | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G40 | Done | The Legion has no fingerprint reader and uses an AMD processor. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G41 | Later | No secret store for system services | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G42 | Later | Secure Boot is off | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G43 | Later | No email client decision on any system | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G44 | Later | The fallback guest passed with at most 16 MiB free. Generation retention still needs a cleanup policy. | [T-0079](../T-0079-safe-rollback-generations/ticket.md) |
| G45 | Later | AMD and the microcode revision reported by the kernel were verified. The shared image still enables both vendors. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G46 | Later | The owner chose the installer USB. Prove physical recovery under T-0103. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G47 | Done | Use journalctl and run lnav on demand. No lazyjournal trial. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G48 | Done | A simulated staging failure left a private log and `sys-update-log` returned the failure. | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |

### D: missing decisions, pages and comparisons

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| D05 | Later | Which apps start automatically is proposed but not approved | [T-0084](../T-0084-startup-apps-and-services/ticket.md) |
| D06 | Done | The README and profiles page show platform evidence. | [T-0083](../../archive/2026/T-0083-documentation-checks/ticket.md) |
| D07 | Waits | The Apple Silicon workflow is written. A hosted run waits for publication. | [T-0046](../T-0046-macos-first-run-readiness/ticket.md#checks-from-closed-tickets) |
| D08 | Later | Commands have few expected-output tests | [T-0020](../../archive/2026/T-0020-mise-tasks/findings.md) |
| D09 | Later | [Vicinae found 1,000 test files](../../../architecture/decisions/0055-linux-file-search-navigation-and-archives.md#vicinae-in-an-offline-niri-guest-on-2026-12-31). Check nested build folders on the laptop. | [T-0067](../../archive/2026/T-0067-vicinae-file-index/ticket.md) |
| D10 | Done | No disk usage tool is chosen | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D11 | Later | Satty is selected. Verify annotation on the laptop. | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D12 | Done | Brave saved a filled and annotated dummy form. Poppler showed both changes after reopening. | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D13 | Later | [Three guest checks](../../../platforms/nixos/nix-package-discovery.md#disposable-niri-vm-result) passed. Stale entries, launch failures and resource use remain unmeasured. | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D14 | Later | No Linux tool for cloud file transfer is chosen | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D15 | Next | The health indicator in the desktop bar waits for the monitor trial | [T-0069](../T-0069-memory-pressure-monitor/ticket.md) |
| D16 | Later | The password manager for work PCs waits on employer policy | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D17 | Done | The owner kept Herdr alongside tmux and ended the trial. The launcher name remains in T-0085. | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D18 | Later | The system follows a channel that skips the NixOS boot tests | [T-0081](../T-0081-nix-trust-caches-and-pins/ticket.md) |
| D19 | Later | The [first review](../../../architecture/decisions/0085-tool-selection-and-retirement.md#first-review) finished on 22 December. The review thresholds still need the owner’s decision. | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D20 | Later | Unused packages, second command names, old files and finished tickets are kept | [T-0089](../T-0089-discard-review/ticket.md) |

### U: decided but not finished

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| U01 | Waits | Windows settings have no snapshot, apply or rollback step | [T-0055](../T-0055-windows-safe-settings/ticket.md) |
| U02 | Waits | Windows telemetry settings and work-PC detection are not built | [T-0055](../T-0055-windows-safe-settings/ticket.md) |
| U03 | Waits | The NVIDIA profile is not captured | [T-0055](../T-0055-windows-safe-settings/ticket.md) |
| U04 | Later | Beekeeper queried SQLite in a Niri guest. Check the laptop and settle Mac and Windows entries. | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| U05 | Later | IINA is not declared on macOS | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| U06 | Done | The per-profile editor test failed before the fix and passes now. T-0093 C5 tracks live use. | [T-0093](../T-0093-wsl-follow-ups/ticket.md) |
| U07 | Later | Nix owns the WSL tools. Verify on WSL and decide the linux-cli path. | [T-0093](../T-0093-wsl-follow-ups/ticket.md) |
| U08 | Later | zsh does not match the main shell yet | [T-0036](../T-0036-wsl-open-zsh-bash/ticket.md) |
| U09 | Later | Nobody owns the audit before two context packers are removed | [T-0042](../../archive/2026/T-0042-install-selection/ticket.md) |
| U10 | Later | The first comparison covers all three desktops. The baseline and overrides remain open. | [T-0048](../T-0048-cross-os-settings/ticket.md) |
| U11 | Later | The `op` command is absent on Niri | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| U12 | Later | Nothing warns when two tools install the same command, and some packages were installed by hand | [T-0086](../T-0086-one-installer-per-command/ticket.md) |
| U13 | Later | The Claude remote-control and background-session services were made by hand, so the repository cannot review or rebuild them | [T-0084](../T-0084-startup-apps-and-services/ticket.md) |

### H: built, but not proven on a real machine

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| H01 | Waits | Docker on WSL | [T-0040](../T-0040-wsl-real-host-pass/ticket.md) |
| H02 | Waits | Tailscale reached from WSL | [T-0040](../T-0040-wsl-real-host-pass/ticket.md) |
| H03 | Waits | Git hooks at push on Windows | [T-0040](../T-0040-wsl-real-host-pass/ticket.md#checks-from-closed-tickets) |
| H04 | Done | The December 23 VHDX import booted. The tar import failed. | [T-0040](../T-0040-wsl-real-host-pass/ticket.md) |
| H05 | Done | ADR-0097 limits WSL support to NixOS-WSL. Ubuntu needs no acceptance run. | [T-0040](../T-0040-wsl-real-host-pass/ticket.md) |
| H06 | Waits | Claude status line on Windows | [T-0040](../T-0040-wsl-real-host-pass/ticket.md#checks-from-closed-tickets) |
| H07 | Waits | App import on Windows | [T-0040](../T-0040-wsl-real-host-pass/ticket.md#checks-from-closed-tickets) |
| H08 | Waits | Taskbar pins on Windows 11 Home | [T-0048](../T-0048-cross-os-settings/ticket.md) |
| H09 | Waits | First run on a real Mac | [T-0046](../T-0046-macos-first-run-readiness/findings.md) |
| H10 | Waits | Cold bootstrap install | [T-0097](../T-0097-real-computer-acceptance/ticket.md#checks-from-closed-tickets) |
| H11 | Later | Release verification in hosted CI | [T-0070](../../archive/2026/T-0070-nix-verification/findings.md) |
| H12 | Done | [Build and guest baseline](../T-0076-heavy-job-isolation/evidence/niri-baseline-2026-12-31.md) recorded with the active heavy-job limits. | [T-0076](../T-0076-heavy-job-isolation/ticket.md) |
| H13 | Next | Decide the scan limit. The guest service found one of five scopes at 48 entries and all five at 384. | [T-0069](../T-0069-memory-pressure-monitor/ticket.md) |
| H14 | Waits | Lock and suspend passed on the tested laptop. Check monitor reconnect, screen sharing, an older generation and rescue USB. | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| H15 | Waits | Btrfs on a physical disk; its speed limits were missed in the guest | [T-0066](../T-0066-btrfs-niri-storage/findings.md) |
| H16 | Waits | Three guest reboots passed. A different login lost the keyring daemon. Investigate and repeat on the laptop. | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| H17 | Next | The main Linux PC has no recorded host profile (`detect-host.sh --source` prints `default`) | [T-0097](../T-0097-real-computer-acceptance/ticket.md#checks-from-closed-tickets) |
| H18 | Done | Desktop memory changes and bounded Vicinae indexing | [T-0067](../../archive/2026/T-0067-vicinae-file-index/ticket.md) |
| H19 | Done | On the GNOME desktop, `vicinae.service` and its focus tracker have been stopped since 2026-12-19, and Vicinae runs outside its service | [T-0067](../../archive/2026/T-0067-vicinae-file-index/ticket.md) |
| H20 | Later | The GNOME desktop has no `smartd` or `fwupd`, although `sys-setup` offers them | [T-0029](../T-0029-nixos-system-ownership/ticket.md) |

### C: contradictions and defects

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| C01 | Done | The installed `git up` and `git pull` fast-forwarded and refused divergence on Niri. | [T-0087](../../archive/2026/T-0087-small-git-and-prompt-defects/ticket.md) |
| C02 | Done | `sys-cleanup --gc` exits 2 on `linux-niri` without saying why, and the README describes only the other hosts | [T-0020](../../archive/2026/T-0020-mise-tasks/findings.md) |
| C03 | Later | `sys-update` behaves differently on Niri and elsewhere under one name | [T-0020](../../archive/2026/T-0020-mise-tasks/findings.md) |
| C04 | Done | The Niri guests check GTK open and save and retrieve a dummy keyring item after logout and login. | [T-0032](../T-0032-niri-trial-session/ticket.md#veila-lock-screen) |
| C05 | Done | `mise run cleanup:gc` deletes without a preview or a question | [T-0020](../../archive/2026/T-0020-mise-tasks/findings.md) |
| C06 | Done | `mise run vscode:extensions` installs, although its bare name does not say so | [T-0020](../../archive/2026/T-0020-mise-tasks/findings.md) |
| C07 | Done | the migration implementation plan (removed; in Git history) shows an unpinned Nix installer command | [T-0071](../../archive/2026/T-0071-reproducible-bootstrap/ticket.md) |
| C08 | Done | The `sys-update` version report has a spacing defect (`ops/update-version-report.sh`) | [T-0010](../../archive/2026/T-0010-update-lifecycle/ticket.md) |
| C09 | Done | Comments in `ops/windows/` and `tests/windows/` name ADR-0020 and ADR-0035 as the contract, which moved | [T-0055](../T-0055-windows-safe-settings/ticket.md) |
| C10 | Done | The full prompt test passed with a terminal type that lets Starship render it. | [T-0087](../../archive/2026/T-0087-small-git-and-prompt-defects/ticket.md) |
| C11 | Later | Two extra Nix caches have no measured benefit | [T-0081](../T-0081-nix-trust-caches-and-pins/ticket.md) |
| C12 | Later | Pins for GitHub Actions, the installer and the WSL image have no owner or review date | [T-0081](../T-0081-nix-trust-caches-and-pins/ticket.md) |
| C13 | Done | ADR-0047 links to its research and retirement gates. Other editorial moves wait for the next relevant edit. | [T-0083](../../archive/2026/T-0083-documentation-checks/ticket.md) |
| C14 | Done | `sys-update rollback` does three different things | [T-0020](../../archive/2026/T-0020-mise-tasks/findings.md) |
| C15 | Done | Readers cannot reach some pages by links | [T-0083](../../archive/2026/T-0083-documentation-checks/ticket.md) |
| C16 | Done | `.claude/rules/project.md` tells agents to run `bats tests/bash`, which skips the scratch `HOME` and guards in `ops/run-bats.sh` | [T-0083](../../archive/2026/T-0083-documentation-checks/ticket.md) |
| C17 | Done | One wrong field makes `ops/check-docs-frontmatter.py` print about 79 KB, which hides the problem | [T-0083](../../archive/2026/T-0083-documentation-checks/ticket.md) |
| C18 | Done | ADR-0066 heading and index now agree. | [T-0083](../../archive/2026/T-0083-documentation-checks/ticket.md) |
| C19 | Later | Commands print results in ten different ways | [T-0088](../T-0088-output-standard/ticket.md) |
| C20 | Done | `sync:apply` and `hms` can pick the desktop setup on the Niri laptop | [T-0089](../T-0089-discard-review/ticket.md) |
| C21 | Later | A file removed from the repository stays on the computer | [T-0089](../T-0089-discard-review/ticket.md) |

### B: waiting for another session's edits

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| B01 | Done | ADR-0014 covers Niri and identifies the replacement for ADR-0060. | [T-0083](../../archive/2026/T-0083-documentation-checks/ticket.md) |
| B02 | Done | ADR-0033 did not point to ADR-0086 | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |
| B03 | Done | ADR-0066 uses the standard heading. | [T-0083](../../archive/2026/T-0083-documentation-checks/ticket.md) |
| B04 | Done | `docs/work/index.md` left out the newest tickets | [T-0083](../../archive/2026/T-0083-documentation-checks/ticket.md) |
| B05 | Done | The agent instructions link to the rules index | [T-0083](../../archive/2026/T-0083-documentation-checks/ticket.md) |
| B06 | Done | The session re-entry guide is linked again. | [T-0083](../../archive/2026/T-0083-documentation-checks/ticket.md) |

**Checks on December 31.** RestSift is available. With jv 0.7.0 on PATH, `mise run docs:frontmatter` checked 370 documents and 131 related IDs after both shared templates gained review metadata. `mise run arch:check` still exits 3 because `ops/` has 45 production files and the error threshold is 40. Track the directory work in [T-0099](../T-0099-refactor-order/ticket.md).

## Owner questions

These are the original questions. Check the [owner answers](../../archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30) and [ADR status](../../adr-status.md) before asking again. Of the six approvals in T-0105, ADR-0041, ADR-0078, ADR-0081 and ADR-0098 remain open under D01.

### Batch 1: agree to the records

Most of these describe what is already installed or done by hand. **A yes changes the records only.** It does not run, install, remove or apply anything, and it does not approve the actions in batches 2 and 3.

| ADR | Accept as recorded |
| --- | --- |
| 0021, 0078 | The remaining app-parity rules, `linux-niri` as a personal host, and the rule that each command has one installer (the check that would warn is not written) |
| 0022, 0025, 0026, 0027 | Browsers, terminal set, editors, and the Linux and macOS desktop tools (except the Niri launcher and clipboard) |
| 0024, 0028, 0079 | Sequel Ace and the `mysql` command, WinDirStat by hand on work PCs, Czkawka and p7zip where they are installed today, and the current file managers |
| 0029, 0030, 0031, 0032 | Tailscale on personal machines only, OpenSSH everywhere, one Docker engine per host, and the developer and AI tools installed today |
| 0036, 0037, 0064 | The screenshot, media and PDF apps in use, the monitoring tools in use, and btop without a graphical monitor |
| 0041, 0049, 0050 | tuigreet, the staged install order, and the home folders on Niri |
| 0038, 0067 | The disk layout in use (Disko, 1 GiB boot partition, LUKS2 with a passphrase, zram, no hibernation) and the pinned Determinate installer |
| 0046, 0047, 0048, 0080 | The four ownership rules on Niri, GNOME Keyring and the GNOME portal, and Vicinae as launcher |
| 0006 | Claude Code and Codex on Niri from the locked Nix packages |
| 0068 | The limits per heavy job of 2026-12-20 and the memory check `--needs` of 2026-12-23 |
| 0063 | The file `keep-generations`, in which you record verified and protected versions |
| 0054 | Keep the current memory limits, never empty swap automatically, and add no new process killer (items 1, 4 and 7) |
| 0001, 0011 | Mark both `decided` |
| 0077 | Publish no install images for now |

Without a yes, 0038, 0046, 0049, 0064 and 0067 should become `proposed`, because no approval is on record. The agent has not changed them.

### Batch 2: real choices, most important first

| Priority | ADR | Question | Recommended |
| --- | --- | --- | --- |
| P0 | 0089 | Does the driver hold cover Niri? | Answered. The running driver on generation 6 is 620.73.04. Stability remains unverified. |
| P0 | 0063 | Never delete system generations by age alone? | **Answered yes on 2026-12-22.** The weekly timers are fixed |
| P0 | 0033, 0086 | Where do the two Kopia copies live, and when is one real project restored from them? | An encrypted external disk now, a second one in another building next. Restore before personal data moves to the laptop |
| P0 | 0086 | Keep Kopia's default history? It deletes older backups. May the next part of `sys-backup` be built with throw-away repositories? Can you add the exact words of your approval note of 2026-12-22? | History: only after the first proven restore. Next part: yes |
| P0 | 0075 | Stop `sys-setup --apply` adding your user to `trusted-users`? It gives that user root-level power | Yes, after checking that updates still work |
| P0 | 0039, 0015 | On work PCs: may KeePassXC or Bitwarden be used, and is Ubuntu a manual alternative where an employer requires it? | Yes to both, where the employer allows it |
| P0 | 0006, 0032 | May the AI installer run on work computers, and may opencode and Copilot stay there? | Only after you check the employer's policy |
| P0 | 0020, 0034, 0035 | May the machine-wide telemetry entries run through `-MachineWide` only, and must `-NvidiaProfile` refuse managed PCs? | Yes to both |
| P0 | 0082, 0083, 0085 | Use the numbers and rules an agent added: two levels of check and the eight questions; output rules 1 to 11; weekly use, a 14-day trial and a review every three months; a pinned version only where the installer can pin? | Yes to all. They are in use and can change later |
| P0 | 0021 | Do WSL and `linux-cli` count as work, and should graphics drivers stay out of every profile? | Decide per record; the reasons are in 0021 |
| P0 | 0081 | Accept the start rules, and open the Codebase Memory page by hand? | Yes. Start OpenClaw by hand too, unless you message it daily |
| P0 | 0051 | Has the Btrfs trial passed on hardware? | The laptop boots Btrfs. Physical acceptance remains open. Keep ext4 available. |
| P0 | 0072 | Allow TRIM on encrypted disks after a trial, although it shows which blocks are free? | Yes |
| P0 | 0071 | Should work computers use employer-supplied Office? | Yes if the employer provides it. Personal Niri is settled. Install nothing until local editing requires LibreOffice. |
| P0 | 0013 | Which Niri shell should stay? | Dux is selected. Finish laptop checks in T-0032. |
| P0 | 0042 | Allow NixOS-WSL at work when IT approves, and fold the rule into ADR-0015? | Yes |
| P0 | 0009 | Keep fast-forward only for `main`, correct `pull.rebase = true`, and allow a force-push only when you ask for it? | Yes |
| P0 | 0069 | Keep the monitor and its alert values after review? | The Niri sampler is running. Check alert quality and the GNOME trial results before adopting the values. |
| P0 | 0074 | Confirm the new name `vscode:extensions:install`, keep the old one until 2027-03-22, and leave `just` out? The naming rules are answered | Yes |
| P0 | 0052, 0073, 0088 | Add step counts and timings, then measure before any partial update? | Yes |
| P0 | 0051 | Accept seven daily and four weekly snapshots, warnings at 80% and 90%, and a monthly scrub for the Btrfs trial? | Yes, for the trial |
| P0 | 0017, 0053 | When do the fish and the Herdr trials end? | Herdr ended on 2026-12-31 and stays on personal profiles. Set the fish review date separately. |
| P0 | 0029 | Run `sys-install --host linux-desktop` once? This runs the full installer, and a later `sys-setup --apply` then turns Tailscale on by default | Yes, when you have time to watch it |
| P0 | 0032 | Move Copilot on macOS from Homebrew to Nix? | Yes, after a build test on a Mac |
| P0 | 0005 | Install the Git hooks right after the base tools, so a stopped install still has them? | Yes |
| P0 | 0010 | Mark it `partly-decided`, because where overrides live is still open? What lifts its gate is asked in the record | Yes |
| P0 | 0075 | Measure the two extra Nix caches on the pilot host, keep only what helps, and then choose: used by default or only on request? | Yes |
| P0 | 0076 | Review Actions, installer and WSL image pins monthly, and stay on `nixos-unstable`? | Yes |
| P0 | 0040 | Create Scratch and Archive on the Mac, with report-only cleanup? | Yes |
| P0 | 0038 | Drop the route that prepares an SSD attached to the running PC? | Yes |
| P0 | 0018, 0062 | Build a setup wizard, or automatic text expansion? | No to both for now |

### Confirm three label changes made in this review

These follow the label definitions, but the choice was the agent's. Say so if you want one reversed.

| ADR | Change | Reason |
| --- | --- | --- |
| 0045 | `proposed` to `superseded` by 0013 | Both chose the Niri shell. The open points moved to 0013 as questions |
| 0053 | Formerly `trial` | The owner ended the Herdr trial on December 31. It stays on personal profiles. |
| 0043 | `decided` to `decided-unverified` | No `winget import` run is recorded |

### Batch 3: what the Niri laptop should get

| ADR | Tool | December 31 evidence and remaining decisions |
| --- | --- | --- |
| 0025 | JetBrainsMono Nerd Font | Fontconfig found the font on the laptop. Ghostty rendered the icons in a guest. |
| 0037 | Firmware and drive health | Both services ran on Niri. Check firmware availability. The GNOME profile is retiring. |
| 0036 | imv and mpv | Both rendered test files. The owner trial remains separate. |
| 0026, 0031 | Neovim, lazygit, delta and difftastic | Generation 6 resolved all four executables. Confirm the Git tool selection. |
| 0008 | Git editor | VS Code is installed. Verify a real edit with `code --wait`. |
| 0023 | `op` CLI | Absent. Decide whether a project needs it. |
| 0030 | Docker | The laptop ran hello-world on December 30. The general container policy remains open. |

## Left over from closed tickets

Moved here on 2026-12-26, all **Later**:

- **Code that contradicts a record** ([T-0091](../../archive/2026/T-0091-adr-format-and-repair/ticket.md)): `nix/hosts/linux-niri/nvidia-open.nix` pins no driver; `sys-cleanup --gc` adds `--apply` by itself; the Niri maintenance advice and a boot menu limit of 2 against at least three kept versions; `ops/cleanup.sh` names `brew cleanup --prune=all` without a preview. The Git pull setting is in [T-0087](../../archive/2026/T-0087-small-git-and-prompt-defects/ticket.md). **Do the first one before the next build for the laptop.**
- **Comfort of the mise tasks** ([T-0020](../../archive/2026/T-0020-mise-tasks/ticket.md)): test one file by name, a guided first run, short names, and the gaps C03 and D08.
- **The release workflow on GitHub** was never started (H11, [T-0070](../../archive/2026/T-0070-nix-verification/ticket.md)).
- **Small notes on the rollback** (R4-02, R4-03, R4-05, R5-01 to R5-03, [T-0010](../../archive/2026/T-0010-update-lifecycle/ticket.md)).
- **Desktop search:** which folders LocalSearch really reads, and whether apps from the launcher survive its restart ([T-0068](../../archive/2026/T-0068-desktop-memory-io/ticket.md)); a file-name search tool (D09, [T-0067](../../archive/2026/T-0067-vicinae-file-index/ticket.md)).
- **GNOME parts** one by one: kept or removed (G22, [T-0033](../../archive/2026/T-0033-refresh-stale-migration-docs/ticket.md)).

## Names, collisions and splits

| Finding | What changed |
| --- | --- |
| 0013 and 0045 both chose the Niri shell, with different rules | 0013 keeps it, because it records the trial order you chose. Its "stop at the first pass" rule has no recorded approval, so it is now a question. 0045 is superseded and stays as history |
| 0046 was a 7,000-word register, not a decision | It now holds one rule. The tables moved to the [Niri desktop register](../../../platforms/nixos/niri-desktop-register.md) |
| 0060 and 0065 had the same title | Both were renamed |
| 0028 and 0055 preferred different Linux file managers | One comparison in 0079; the disagreement is stated there |
| 0021 also held the one-installer rule | Split into 0078 |
| 0023 also compared secret services | Split into 0080 |
| 0051 also held TRIM and all test logs | TRIM is 0072. Test logs moved to [T-0066 evidence](../T-0066-btrfs-niri-storage/evidence/) |
| 0052 also designed partial updates | Split into 0073 |
| 0069 repeated 0054, 0068 and other records | Cut to the monitor and its alerts |
| 0020 and 0035 carried a full implementation contract | Moved to the [T-0055 specification](../T-0055-windows-safe-settings/spec.md) |
| 0053 was `proposed`, but the owner had asked for the trial | Trial ended. The remaining choices are in ADR-0053. |
| 0043 was `decided`, with no recorded import run | Status is `decided-unverified` |
| Many titles named the winner or the mechanism | Titles now start with the subject. File names did not change, so links stay valid |

New records for decisions nobody had written down: 0074 (commands), 0075 (Nix caches and trust), 0076 (dependency updates) and 0077 (published images). What starts automatically is 0081. The check for new tools and tickets is 0082.

### Considered, not changed

| Record | Suggested change | Why it stayed | Next action |
| --- | --- | --- | --- |
| 0027 | Split by platform | One owner answer covers the Windows rows, and the Niri text now points to its own records | Split only if a platform needs its own approval |
| 0036 | Split by job | The Linux jobs already have their own records | None |
| 0032, 0071 | Split out packers, or document preview | A reader would open two records for one answer | Split 0071 when a viewer is chosen |
| 0004, 0029 | One Tailscale record | They cover different hosts, and 0029 now says so | None |
| 0047 | Move candidate research and the old PC’s retirement gates | Moved to the research page, ADR-0080 and the migration plan | Done |
| 0048 | Move the VS Code test matrix to T-0031 | The laptop check still uses it | Agent: move after that check |
| 0041, 0049 | Move trial checks and shell steps to T-0032 | T-0032 is large and in use | Agent: move when the laptop checks close |
| 0038 | Move the progress paragraph to T-0032 | Many Niri records share that paragraph style | Agent: replace all of them with register links together |

## Compared with other repositories

**The test for selection:** it closes a gap that exists here, keeps one owner per concern, and makes a result easier to reproduce or a decision easier to trust. Popular but overlapping ideas were refused.

The GitHub repositories could not be opened in this session. Their rows use the owner's pasted review of 2026-12-22, web search and evidence in T-0020. **What those projects do is therefore reported, not verified; the state of this repository was checked.** The AWS study repository and the assessment template were read locally.

Priorities here rank improvements. They do not change the gap index.

### Selected

| Priority | From | Improvement | Why it earns a place | Home |
| --- | --- | --- | --- | --- |
| P0 | kourtni/dotfiles | Build the Mac system on Apple Silicon, with the shell tests | CI only evaluates it on Linux. Run it once by hand; add a schedule only if the time is worth it | T-0070, D07 |
| P0 | AWS study repository | One "Which undo do I need?" table, with a short glossary | A wrong guess about rollback costs most during a failure | C14 |
| P0 | AWS study repository | Tell Codex to read the path rules | Claude loads them by path; Codex gets no pointer | B05 |
| P1 | kourtni/dotfiles | Test newer inputs on a schedule, in a temporary copy | Warns before `sys-update` fails. It must only report: `sys-update` stays the only writer of the lock | ADR-0076 |
| P1 | timblaktu/nixcfg | Repeat a clean WSL install from a named commit, then run it again | One real install is recorded, at `531c4d8`. A repeat proves the current code and that a second run is safe | T-0047, T-0040 |
| P1 | sebastienrousseau/dotfiles | Expected-output tests for `sys-readiness` and the Niri maintenance command | These outputs guide decisions. One such test exists already, so no new tool is needed | T-0020, D08 |
| P1 | sebastienrousseau/dotfiles | A support page: evaluated, built, booted, real host | Every cell links to dated proof, or says unknown | D06 |
| P1 | AWS study repository | A test for broken links, anchors and unreachable pages | The rule exists, but nothing checks it | C15 |
| P1 | AWS study repository | A path rule for tests that names the isolated runner | Direct `bats` runs skip the safety guards | C16 |
| P1 | Owner's assessment template | Dated evidence, remaining risk and recheck reasons for new tools | **Done** in ADR-0082 | ADR-0082 |
| P2 | AWS study repository | Check that every active ticket has an index row | T-0078 is missing one today | B04 |

### Nothing selected

| Repository | Decision | Reason |
| --- | --- | --- |
| Misterio77/Foundry | 0 now | Remote builders, a private cache, signed deployment and Prometheus each add a service or key for one person with a few computers. Checked in [T-0089](../T-0089-discard-review/findings.md#outside-reviews) |
| Misterio77/nix-starter-configs | 0 | A teaching template; everything useful in it exists here |
| borland502/nix-config | 0 now | Closest match, so most of it exists here. Go Task and Scoop would add second owners. SOPS waits for G41 |
| eh8/chenglab | 0 now | Published images need upkeep and a privacy check for no current user (ADR-0077). Impermanence adds data-loss risk before restore is proven (S02) |
| dc-tec/nixos-config | 0 now | ZFS reopens ADR-0051. An own cache adds a signing key and a service without a measured need (ADR-0075) |
| tskovlund/nix-config | 0 | Private identity is already a gitignored local file. A second flake would add an input to keep in step |
| nixcafe-develop/nix-config | 0 | Host templates suit many machines. Here they would be an abstraction with one user |
| natsukium/dotfiles, mwdavisii/nyx | 0 | Module style and breadth, with no gap that they close |
| nix-config-pavlo, nixos-config (local clones) | 0 more | The useful Niri points are already in the [reference review](../../../research/niri-reference-bpavlo-nix-config.md) |
| The other 15 or so in the pasted catalogue | 0 | One line of description each is too little evidence to select from. Look at Keobkeig/nixos-config only if the Niri shell trial gets stuck |

**Refused because they would weaken this repository:** a second task runner, native package managers beside Nix, bots that change the lock, updates merged because a build passed, and automatic age-based clean-up. Installer fuzzing and signed releases wait until something is published.

## Books and local references used

Read through the [QMD library](../../../guides/qmd-library.md). Open a passage with `qmd --index library get "<path>:<line>"`. The paths below leave out the author and year.

| Source | QMD path and lines | Used for |
| --- | --- | --- |
| *Touch Design for Mobile Interfaces*, ch. 11 | `ebooks/programming/UI and UX/Touch Design for Mobile Interfaces`, 8629-8661 | Grouping by question, because people arrive by search |
| *The PARA Method* | `pm/The PARA Method`, 642-648 | Putting open, actionable items first |
| *Making Work Visible*, "Create an Aging Report" | `pm/Making Work Visible`, 2178-2210 | Looking for decisions that have not moved |
| *Making Things Happen*, ch. 7 and 8 | `pm/Making Things Happen`, 5514-5546 and 6091-6118 | One owner per open question; always compare with doing nothing |
| *Clean Code*, "Use Intention-Revealing Names" | `library/programming/Refactoring Testing/txt/Clean Code and Coder Collection`, 1607-1612 | Subject-first titles |
| *Refactoring*, ch. 3, "Mysterious Name" | `library/programming/Refactoring Testing/txt/Refactoring`, 3955-3969 | Treating a hard-to-name record as a sign to split |
| *Practical UI*, on the inverted pyramid and progressive disclosure | `ebooks/programming/UI and UX/Practical UI`, 14030-14048 and 2849-2856 | The answer first, evidence later |

The library has no book dedicated to learning, technical writing or decision records. From the AWS study repository came rules that load by path, one owner per explanation, and "use when / avoid when" comparisons. Its quizzes, lesson structure and `justfile` were left out on purpose.

## Every ADR and its next action

Moved on 2026-12-30 to the [status of every decision record](../../adr-status.md), which also covers 0087 to 0100. The old table described 2026-12-22; Git keeps it.

## Acceptance

- [x] Every ADR has one index row, a state that fits its status, and one next action here.
- [x] Every record that answered the same question as another was merged, or says how it differs.
- [x] Every owner question has a recommended answer.
- [ ] The owner answers batch 1.
- [ ] Every gap in the index is closed in its ticket, or the owner has accepted the gap in writing.
- [x] All six cross-session edits (B01–B06) are complete.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- False statements in 60 decision records are corrected.
- The same is done on the platform and reference pages.
