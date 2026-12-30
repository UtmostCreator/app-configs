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

All 86 ADRs were compared with the code on 2026-12-22. Each one now has a state, one next action and one person who can take it. The [ADR index](../../../architecture/decisions/index.md) shows the states and groups the records by question.

"Resolved" here means **classified with a next step**. It does not mean the owner's choices were made for them.

| State | ADRs |
| --- | ---: |
| Built, checks open | 23 |
| Needs owner | 15 |
| Partly built | 17 |
| Built, needs owner | 7 |
| Needs evidence | 6 |
| Policy | 8 |
| Selected, not built | 3 |
| In trial | 3 |
| Superseded | 3 |
| Implemented | 1 |

Next step belongs to: Owner 47, Agent 19, Hardware 14, None 6.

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
| Next | Protects data or access, or needs one short answer | 15 |
| Waits | Needs a Mac, the Windows computer, the Niri laptop or a real disk | 18 |
| Later | Not before the 14 days are over, and then only with a [shown need](../../../../.claude/rules/project.md#finish-and-use-it-before-you-build-more) | 86 |
| Done | Closed | 20 |

"P0" in an older ticket means nothing more than this table says. Listing a gap here records it; **it does not approve the fix**. A gap without an active ticket links to the archived one that describes it, and is tracked only here. Questions for the owner stay in the ADRs, under "Open decisions".

### This ticket

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| D01 | Next | Batch 1 is unanswered: installed choices still count as unapproved | The owner accepts or rejects each row in batch 1 | None |
| D02 | Next | Batch 2 is unanswered: real choices are open | Each row in batch 2 has an answer in its ADR | None |
| D03 | Later | Batch 3 is unanswered: the laptop's extra tools are not chosen | Each row in batch 3 has an answer | None |
| D04 | Later | Three label changes were the agent's choice | The owner confirms or reverses them | [ADR-0043](../../../architecture/decisions/0043-windows-winget-app-manifests.md), [ADR-0045](../../../architecture/decisions/0045-niri-windows-like-desktop-shell-ux.md), [ADR-0053](../../../architecture/decisions/0053-agent-aware-terminal-workspaces-herdr.md) |

### S: data, rollback and system safety

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| S01 | Next | Nothing in the repository deletes versions by age any more. Installed timers are not fixed yet, and no guest has started a kept version after pruning | [T-0079](../T-0079-safe-rollback-generations/ticket.md) |
| S02 | Now | A first backup of two folders was restored and compared on 2026-12-26. Missing: the other folders, a lasting disk and a second copy | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |
| S03 | Waits | Time Machine recovery has never been checked | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |
| S04 | Next | `sys-setup` no longer adds your user to `trusted-users`, which is equal to root. An old entry stays until it is removed on each computer | [T-0081](../T-0081-nix-trust-caches-and-pins/ticket.md) |
| S05 | Later | `ops/audit.sh` does not tell storage failures apart | [T-0066](../T-0066-btrfs-niri-storage/findings.md) |
| S06 | Done | Nobody had tested what an interrupted update leaves behind | [T-0097](../T-0097-real-computer-acceptance/ticket.md#scenarios) |
| S07 | Next | Nix records new store files before they are safely on disk. The setting is built and tested, and not yet active | [T-0066](../T-0066-btrfs-niri-storage/findings.md) |
| S08 | Next | The disk encryption header has no backup | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |
| S09 | Next | Nobody has shown that a backup opens without the password vault | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |
| S10 | Next | Nothing lists the Git projects with work that exists only on this computer | [T-0090](../T-0090-sys-backup/ticket.md) |
| S11 | Next | No backup is checked, restored or watched | [T-0090](../T-0090-sys-backup/ticket.md) |
| S14 | Next | There is no list of what to do when a computer is stolen or an account is taken over | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |

### G: Niri laptop

IDs match the [Niri desktop register](../../../platforms/nixos/niri-desktop-register.md), which holds the evidence and the candidates.

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| G01 | Later | Destination hardware, disk identity and boot recovery | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G02 | Later | Session services | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G03 | Later | Notifications, tray, permission prompts, lock and idle | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G04 | Later | No permanent shell or taskbar is chosen | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G05 | Later | Window switching and bilingual shortcuts are proven only in a guest | [T-0031](../T-0031-compositor-neutral-window-actions/ticket.md) |
| G06 | Later | No final clipboard history provider | [T-0075](../T-0075-clipboard-sanitisation/ticket.md) |
| G07 | Later | Power menu, quick settings and on-screen volume or brightness | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G08 | Later | Wallpaper, theme, cursor and night light | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G09 | Later | Shell plugins have no reproducible install or update path | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G10 | Later | Monitor layout, GPU, scaling and hotplug | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G11 | Later | Screenshots and screen sharing | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G12 | Later | File manager and file chooser | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G13 | Later | Rollback and data restore on the laptop | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G14 | Later | Validation, pilot and shell regression checks | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G15 | Later | Login screen comparison | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G16 | Done | Old migration instructions are stale | [T-0033](../../archive/2026/T-0033-refresh-stale-migration-docs/ticket.md) |
| G17 | Later | Emergency recovery of a broken session | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G18 | Later | Portal shortcuts, secrets and routing | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G19 | Later | Links and file types | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G20 | Later | Input methods and accessibility | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G21 | Later | Lid, suspend and resume security | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G22 | Later | GNOME parts are not retired one by one | [T-0033](../../archive/2026/T-0033-refresh-stale-migration-docs/ticket.md) |
| G23 | Later | Launcher and VS Code projects | [T-0031](../T-0031-compositor-neutral-window-actions/ticket.md) |
| G24 | Later | Audio, network, Bluetooth and removable drives | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G25 | Later | Update ownership and how many generations to keep | [T-0029](../T-0029-nixos-system-ownership/ticket.md) |
| G26 | Later | Privacy during capture | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G27 | Later | Acceptance of the Niri-only host | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| G28 | Later | User environment and installer choice | [T-0042](../../archive/2026/T-0042-install-selection/ticket.md) |
| G29 | Later | Heavy jobs can still slow the session | [T-0064](../T-0064-niri-workload-isolation/ticket.md) |
| G30 | Later | Firmware updates and drive health are off | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G31 | Later | The terminal font is not installed | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G32 | Later | No image viewer or media player | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G33 | Later | F1 may send a media key instead of opening Brave | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G34 | Later | The time zone is unset, so the clock shows UTC | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G35 | Later | `p7zip`, Neovim, lazygit, delta and difftastic are missing | [T-0042](../../archive/2026/T-0042-install-selection/ticket.md) |
| G36 | Later | No container engine | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G37 | Later | `nix-ld` is off, so some downloaded programs will not start | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G38 | Later | Printing and scanning are off, with no decision | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G39 | Later | External monitor brightness cannot be changed | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G40 | Later | Fingerprint and thermal services are off | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G41 | Later | No secret store for system services | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G42 | Later | Secure Boot is off | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G43 | Later | No email client decision on any system | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G44 | Later | Old boot files can fill the 1 GiB boot partition (a check now stops the update first) | [T-0079](../T-0079-safe-rollback-generations/ticket.md) |
| G45 | Later | CPU microcode updates are off | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G46 | Later | No local root shell if early start-up fails | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G47 | Later | No log viewer except `journalctl` | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| G48 | Later | Niri updates leave no log to read later | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |

### D: missing decisions, pages and comparisons

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| D05 | Later | Which apps start automatically is proposed but not approved | [T-0084](../T-0084-startup-apps-and-services/ticket.md) |
| D06 | Later | No page shows what is evaluated, built, booted and proven on each platform | [T-0083](../T-0083-documentation-checks/ticket.md) |
| D07 | Waits | No native Apple Silicon build runs | [T-0046](../T-0046-macos-first-run-readiness/ticket.md#checks-from-closed-tickets) |
| D08 | Later | Commands have few expected-output tests | [T-0020](../../archive/2026/T-0020-mise-tasks/findings.md) |
| D09 | Later | No Linux file-name search tool is chosen | [T-0067](../../archive/2026/T-0067-vicinae-file-index/ticket.md) |
| D10 | Done | No disk usage tool is chosen | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D11 | Later | No annotation tool is chosen for Wayland | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D12 | Later | No PDF editor is chosen | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D13 | Later | The Nix package finder has no measurements | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D14 | Later | No Linux tool for cloud file transfer is chosen | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D15 | Next | The health indicator in the desktop bar waits for the monitor trial | [T-0069](../T-0069-memory-pressure-monitor/ticket.md) |
| D16 | Later | The password manager for work PCs waits on employer policy | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D17 | Later | Herdr has not been compared | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D18 | Later | The system follows a channel that skips the NixOS boot tests | [T-0081](../T-0081-nix-trust-caches-and-pins/ticket.md) |
| D19 | Later | Tools are added but never reviewed or removed | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| D20 | Later | Unused packages, second command names, old files and finished tickets are kept | [T-0089](../T-0089-discard-review/ticket.md) |

### U: decided but not finished

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| U01 | Waits | Windows settings have no snapshot, apply or rollback step | [T-0055](../T-0055-windows-safe-settings/ticket.md) |
| U02 | Waits | Windows telemetry settings and work-PC detection are not built | [T-0055](../T-0055-windows-safe-settings/ticket.md) |
| U03 | Waits | The NVIDIA profile is not captured | [T-0055](../T-0055-windows-safe-settings/ticket.md) |
| U04 | Later | Beekeeper Studio, and the Mac and Windows database entries, are missing | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| U05 | Later | IINA is not declared on macOS | [T-0085](../T-0085-everyday-tool-choices/ticket.md) |
| U06 | Later | The Git editor is not set per host | [T-0093](../T-0093-wsl-follow-ups/ticket.md) |
| U07 | Later | AI command-line tools have no install-only-when-missing script | [T-0093](../T-0093-wsl-follow-ups/ticket.md) |
| U08 | Later | zsh does not match the main shell yet | [T-0036](../T-0036-wsl-open-zsh-bash/ticket.md) |
| U09 | Later | Nobody owns the audit before two context packers are removed | [T-0042](../../archive/2026/T-0042-install-selection/ticket.md) |
| U10 | Later | Settings are not compared across systems | [T-0048](../T-0048-cross-os-settings/ticket.md) |
| U11 | Later | The `op` command is absent on Niri | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| U12 | Later | Nothing warns when two tools install the same command, and some packages were installed by hand | [T-0086](../T-0086-one-installer-per-command/ticket.md) |
| U13 | Later | The Claude remote-control and background-session services were made by hand, so the repository cannot review or rebuild them | [T-0084](../T-0084-startup-apps-and-services/ticket.md) |

### H: built, but not proven on a real machine

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| H01 | Waits | Docker on WSL | [T-0040](../T-0040-wsl-real-host-pass/ticket.md) |
| H02 | Waits | Tailscale reached from WSL | [T-0040](../T-0040-wsl-real-host-pass/ticket.md) |
| H03 | Waits | Git hooks at push on Windows | [T-0040](../T-0040-wsl-real-host-pass/ticket.md#checks-from-closed-tickets) |
| H04 | Waits | Restore of a WSL export | [T-0040](../T-0040-wsl-real-host-pass/ticket.md) |
| H05 | Waits | Ubuntu on WSL | [T-0040](../T-0040-wsl-real-host-pass/ticket.md) |
| H06 | Waits | Claude status line on Windows | [T-0040](../T-0040-wsl-real-host-pass/ticket.md#checks-from-closed-tickets) |
| H07 | Waits | App import on Windows | [T-0040](../T-0040-wsl-real-host-pass/ticket.md#checks-from-closed-tickets) |
| H08 | Waits | Taskbar pins on Windows 11 Home | [T-0048](../T-0048-cross-os-settings/ticket.md) |
| H09 | Waits | First run on a real Mac | [T-0046](../T-0046-macos-first-run-readiness/findings.md) |
| H10 | Waits | Cold bootstrap install | [T-0097](../T-0097-real-computer-acceptance/ticket.md#checks-from-closed-tickets) |
| H11 | Later | Release verification in hosted CI | [T-0070](../../archive/2026/T-0070-nix-verification/findings.md) |
| H12 | Next | Heavy-job limits for a real job | [T-0076](../T-0076-heavy-job-isolation/ticket.md) |
| H13 | Next | Memory-pressure monitor | [T-0069](../T-0069-memory-pressure-monitor/ticket.md) |
| H14 | Waits | Laptop lock, suspend, monitor reconnect, screen sharing, older generation and rescue USB | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| H15 | Waits | Btrfs on a physical disk; its speed limits were missed in the guest | [T-0066](../T-0066-btrfs-niri-storage/findings.md) |
| H16 | Waits | Secret storage after a reboot on Niri | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| H17 | Next | The main Linux PC has no recorded host profile (`detect-host.sh --source` prints `default`) | [T-0097](../T-0097-real-computer-acceptance/ticket.md#checks-from-closed-tickets) |
| H18 | Done | Desktop memory changes and bounded Vicinae indexing | [T-0067](../../archive/2026/T-0067-vicinae-file-index/ticket.md) |
| H19 | Done | On the GNOME desktop, `vicinae.service` and its focus tracker have been stopped since 2026-12-19, and Vicinae runs outside its service | [T-0067](../../archive/2026/T-0067-vicinae-file-index/ticket.md) |
| H20 | Later | The GNOME desktop has no `smartd` or `fwupd`, although `sys-setup` offers them | [T-0029](../T-0029-nixos-system-ownership/ticket.md) |

### C: contradictions and defects

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| C01 | Next | `home/dot_gitconfig.tmpl` rebases on pull, while ADR-0009 requires fast-forward | [T-0087](../T-0087-small-git-and-prompt-defects/ticket.md) |
| C02 | Done | `sys-cleanup --gc` exits 2 on `linux-niri` without saying why, and the README describes only the other hosts | [T-0020](../../archive/2026/T-0020-mise-tasks/findings.md) |
| C03 | Later | `sys-update` behaves differently on Niri and elsewhere under one name | [T-0020](../../archive/2026/T-0020-mise-tasks/findings.md) |
| C04 | Later | The committed Niri tests lack the file-chooser and keyring checks | [T-0032](../T-0032-niri-trial-session/ticket.md) |
| C05 | Done | `mise run cleanup:gc` deletes without a preview or a question | [T-0020](../../archive/2026/T-0020-mise-tasks/findings.md) |
| C06 | Done | `mise run vscode:extensions` installs, although its bare name does not say so | [T-0020](../../archive/2026/T-0020-mise-tasks/findings.md) |
| C07 | Done | the migration implementation plan (removed; in Git history) shows an unpinned Nix installer command | [T-0071](../../archive/2026/T-0071-reproducible-bootstrap/ticket.md) |
| C08 | Done | The `sys-update` version report has a spacing defect (`ops/update-version-report.sh`) | [T-0010](../../archive/2026/T-0010-update-lifecycle/ticket.md) |
| C09 | Done | Comments in `ops/windows/` and `tests/windows/` name ADR-0020 and ADR-0035 as the contract, which moved | [T-0055](../T-0055-windows-safe-settings/ticket.md) |
| C10 | Done | `tests/bash/starship-untracked.bats` test 6 fails, and failed before this review | [T-0087](../T-0087-small-git-and-prompt-defects/ticket.md) |
| C11 | Later | Two extra Nix caches have no measured benefit | [T-0081](../T-0081-nix-trust-caches-and-pins/ticket.md) |
| C12 | Later | Pins for GitHub Actions, the installer and the WSL image have no owner or review date | [T-0081](../T-0081-nix-trust-caches-and-pins/ticket.md) |
| C13 | Later | ADR-0047, 0048, 0041, 0049, 0038 and 0071 still hold research or test details that belong elsewhere | [T-0083](../T-0083-documentation-checks/ticket.md) |
| C14 | Done | `sys-update rollback` does three different things | [T-0020](../../archive/2026/T-0020-mise-tasks/findings.md) |
| C15 | Done | Readers cannot reach some pages by links | [T-0083](../T-0083-documentation-checks/ticket.md) |
| C16 | Done | `.claude/rules/project.md` tells agents to run `bats tests/bash`, which skips the scratch `HOME` and guards in `ops/run-bats.sh` | [T-0083](../T-0083-documentation-checks/ticket.md) |
| C17 | Done | One wrong field makes `ops/check-docs-frontmatter.py` print about 79 KB, which hides the problem | [T-0083](../T-0083-documentation-checks/ticket.md) |
| C18 | Later | The ADR-0066 heading does not match its index title (the test for all other records is done) | [T-0083](../T-0083-documentation-checks/ticket.md) |
| C19 | Later | Commands print results in ten different ways | [T-0088](../T-0088-output-standard/ticket.md) |
| C20 | Done | `sync:apply` and `hms` can pick the desktop setup on the Niri laptop | [T-0089](../T-0089-discard-review/ticket.md) |
| C21 | Later | A file removed from the repository stays on the computer | [T-0089](../T-0089-discard-review/ticket.md) |

### B: waiting for another session's edits

| ID | Priority | Gap | Ticket |
| --- | --- | --- | --- |
| B01 | Later | ADR-0014: edit still needed | [T-0083](../T-0083-documentation-checks/ticket.md) |
| B02 | Done | ADR-0033 did not point to ADR-0086 | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |
| B03 | Later | ADR-0066: edit still needed | [T-0083](../T-0083-documentation-checks/ticket.md) |
| B04 | Done | `docs/work/index.md` left out the newest tickets | [T-0083](../T-0083-documentation-checks/ticket.md) |
| B05 | Done | `AGENTS.md`: edit still needed | [T-0083](../T-0083-documentation-checks/ticket.md) |
| B06 | Later | The session re-entry guide in the managed agent docs: deleted, but still linked | [T-0083](../T-0083-documentation-checks/ticket.md) |

## Owner questions

These are the main questions. Each ADR gives the reasons, and any smaller questions, in its "Open decisions" section.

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
| P0 | 0089 | Does the hold on NVIDIA 620.85.02 also cover the laptop (`linux-niri`)? Its next build would take that driver | Yes; pin an accepted version there **before the next build** |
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
| P0 | 0051 | Accept the slower Btrfs results for a blank-SSD trial only? | Yes; ext4 stays the default |
| P0 | 0072 | Allow TRIM on encrypted disks after a trial, although it shows which blocks are free? | Yes |
| P0 | 0071 | Microsoft Office for work on Windows and macOS, LibreOffice at home unless the trial favours ONLYOFFICE? | Yes |
| P0 | 0013 | Stop at the first Niri shell that passes, skip iNiR and COSMIC unless both candidates fail, and accept the listed trial limits? Had you already chosen Noctalia? | Yes |
| P0 | 0042 | Allow NixOS-WSL at work when IT approves, and fold the rule into ADR-0015? | Yes |
| P0 | 0009 | Keep fast-forward only for `main`, correct `pull.rebase = true`, and allow a force-push only when you ask for it? | Yes |
| P0 | 0069 | After the seven-day trial (review about 2026-12-30), keep the monitor and its alert values, and then try it on Niri? | Decide at the review |
| P0 | 0074 | Confirm the new name `vscode:extensions:install`, keep the old one until 2027-03-22, and leave `just` out? The naming rules are answered | Yes |
| P0 | 0052, 0073, 0088 | Add step counts and timings, then measure before any partial update? | Yes |
| P0 | 0051 | Accept seven daily and four weekly snapshots, warnings at 80% and 90%, and a monthly scrub for the Btrfs trial? | Yes, for the trial |
| P0 | 0017, 0053 | When do the fish and the Herdr trials end? | Name a day for each |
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
| 0053 | `proposed` to `trial` | You asked for the Herdr trial, and the launcher exists |
| 0043 | `decided` to `decided-unverified` | No `winget import` run is recorded |

### Batch 3: what the Niri laptop should get

| ADR | Tool | Recommended |
| --- | --- | --- |
| 0025 | JetBrainsMono Nerd Font | Yes; the terminal is configured for it |
| 0037 | Firmware and drive-health services, on the GNOME desktop too | Yes; firmware updates stay manual |
| 0036 | An image viewer and `mpv` | Yes, after a short test. No archive tool: you answered that on 2026-12-22 |
| 0026, 0031 | Neovim, lazygit, delta and difftastic | Yes |
| 0008 | `code --wait` as the Git editor | Yes |
| 0023 | The `op` CLI | Only once the laptop does development work |
| 0030 | Docker | Only when a project needs it |

## Left over from closed tickets

Moved here on 2026-12-26, all **Later**:

- **Code that contradicts a record** ([T-0091](../../archive/2026/T-0091-adr-format-and-repair/ticket.md)): `nix/hosts/linux-niri/nvidia-open.nix` pins no driver; `sys-cleanup --gc` adds `--apply` by itself; the Niri maintenance advice and a boot menu limit of 2 against at least three kept versions; `ops/cleanup.sh` names `brew cleanup --prune=all` without a preview. The Git pull setting is in [T-0087](../T-0087-small-git-and-prompt-defects/ticket.md). **Do the first one before the next build for the laptop.**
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
| 0053 was `proposed`, but the owner had asked for the trial | Status is `trial` |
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
| 0047 | Move candidate research and the old PC's retirement gates | Useful, but not needed to find the decision | Agent: move to `docs/research/` and the Niri migration plan at the next edit |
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

| ADR | Title | State | Who | Next action |
| --- | --- | --- | --- | --- |
| [0001](../../../architecture/decisions/0001-wsl2-base-nixos-wsl.md) | WSL2 system setup: NixOS-WSL with sys-setup and Home Manager | Built, checks open | Owner | Agree that the record may become `decided` |
| [0002](../../../architecture/decisions/0002-windows-provisioning-bootstrap-winget.md) | Windows provisioning is one PowerShell bootstrap; winget is the only package manager | Implemented | None | Done |
| [0003](../../../architecture/decisions/0003-docker-on-wsl-one-engine-in-nixos.md) | Docker on WSL is one declarative engine inside NixOS-WSL | Built, checks open | Hardware | Enable Docker on the WSL PC and test it |
| [0004](../../../architecture/decisions/0004-tailscale-on-windows-only.md) | Tailscale on a WSL PC: Windows host only | Built, checks open | Owner | Log in to Tailscale on Windows and reach one host from WSL |
| [0005](../../../architecture/decisions/0005-commit-tooling-first-hooks-everywhere.md) | Git hooks and secret scanning: installed before the first commit | Built, checks open | Hardware | Push once from the Windows clone and close T-0051 |
| [0006](../../../architecture/decisions/0006-ai-clis-claude-code-and-codex.md) | AI coding CLIs: Claude Code and Codex, installed only when missing | Partly built | Agent | Build the install-only-when-missing script (T-0047) |
| [0007](../../../architecture/decisions/0007-safety-net-restore-points-and-pinned-downloads.md) | WSL setup recovery: restore points, exports and pinned downloads | Built, checks open | Hardware | Import a saved WSL export and record the result |
| [0008](../../../architecture/decisions/0008-git-editor-per-host-profile.md) | Git editor per host profile | Selected, not built | Agent | Write the failing template test, then set the editor (T-0047) |
| [0009](../../../architecture/decisions/0009-two-machines-one-history.md) | Git sync between machines: fast-forward only, desktop first | Policy | Owner | Settle fast-forward against `pull.rebase = true` |
| [0010](../../../architecture/decisions/0010-cross-os-settings-inventory-first.md) | Cross-OS settings: inventory before alignment | Partly built | Agent | Record the NixOS settings inventory (T-0048) |
| [0011](../../../architecture/decisions/0011-windows-edition-and-apps.md) | Windows edition (Home is enough) and where each app is decided | Partly built | Owner | Agree that the record may become `decided` |
| [0012](../../../architecture/decisions/0012-desktop-compositor-gnome-niri-hyprland.md) | Desktop compositor: GNOME, Niri or Hyprland | Built, checks open | Hardware | Check lock, suspend and monitor reconnect on the laptop (T-0032) |
| [0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md) | Desktop shell for Niri: bar, notifications and tray | Built, checks open | Hardware | Run the shell gates on the laptop (T-0032) |
| [0014](../../../architecture/decisions/0014-tool-stack-recap.md) | Tool stack recap: one owner per concern | Policy | Agent | Apply the title and stale-pointer fixes once the file is free |
| [0015](../../../architecture/decisions/0015-wsl-distro-selection-nixos-or-ubuntu.md) | WSL distro: NixOS-WSL by default, Ubuntu supported; one profile | Built, checks open | Hardware | Run the Ubuntu checks (T-0040) |
| [0016](../../../architecture/decisions/0016-native-windows-claude-status-line.md) | Claude Code status line on native Windows | Built, checks open | Hardware | Run the status-line step on the Windows PC (T-0052) |
| [0017](../../../architecture/decisions/0017-interactive-shell-fish-or-zsh.md) | Interactive shell: fish as primary, on trial against zsh | In trial | Agent | Finish zsh parity (T-0036), then the owner ends the trial |
| [0018](../../../architecture/decisions/0018-interactive-config-manager-frontend.md) | Setup wizard: an optional frontend for choosing profile and groups | Needs owner | Owner | Accept, defer or reject the wizard |
| [0019](../../../architecture/decisions/0019-platform-scope-linux-macos-wsl2-first.md) | Platform scope: Linux, macOS and WSL2 first; Windows stays bounded | Policy | None | In force |
| [0020](../../../architecture/decisions/0020-windows-safe-settings-snapshot-first.md) | Windows settings: committed snapshot, opt-in apply and rollback | Partly built | Agent | Build the snapshot step (T-0055 T4) |
| [0021](../../../architecture/decisions/0021-cross-platform-parity-and-profiles.md) | Cross-platform app parity, native exceptions and host profiles | Policy | Owner | Accept the remaining parity rules |
| [0022](../../../architecture/decisions/0022-browsers.md) | Browsers: Brave stable everywhere, Firefox secondary | Built, checks open | Owner | Accept the recorded browser rows |
| [0023](../../../architecture/decisions/0023-password-managers-and-secrets-cli.md) | Password managers and developer secrets CLI | Partly built | Owner | Say whether the Niri laptop needs `op` |
| [0024](../../../architecture/decisions/0024-database-clients.md) | Database clients: Beekeeper Studio everywhere, DBeaver on macOS, HeidiSQL on Windows | Partly built | Agent | Add Beekeeper and the Mac and Windows entries after a ticket allows it |
| [0025](../../../architecture/decisions/0025-terminal-environment.md) | Terminal, multiplexer, prompt and font | Built, needs owner | Owner | Accept the installed terminal set and a Linux Nerd Font |
| [0026](../../../architecture/decisions/0026-editors-and-ides.md) | Code editors and IDEs by platform | Built, checks open | Owner | Accept VS Code and Neovim; Android Studio is settled |
| [0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) | Launcher, clipboard, window and input tools by platform | Partly built | Owner | Accept the recorded Linux and macOS rows |
| [0028](../../../architecture/decisions/0028-files.md) | Disk usage, duplicate finders and archives by platform | Built, checks open | Owner | Accept the recorded rows |
| [0029](../../../architecture/decisions/0029-networking-and-remote-access.md) | Tailscale, SSH and file transfer by profile | Built, checks open | Owner | Accept the recorded rows; decide when to run `sys-install --host linux-desktop` |
| [0030](../../../architecture/decisions/0030-containers-and-local-services.md) | Docker and containers: command line and engine per host | Built, needs owner | Owner | Accept the container set that runs today |
| [0031](../../../architecture/decisions/0031-dev-runtimes-git-clients-api-client.md) | Dev runtimes, Git clients and API client | Partly built | Owner | Accept the other developer tools; Bruno is settled |
| [0032](../../../architecture/decisions/0032-ai-clis-context-tools-and-desktop-apps.md) | AI command-line tools, context packers and desktop apps | Partly built | Agent | Audit, then remove the two context packers |
| [0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) | Communication, sync, notes and backup: Kopia plus Time Machine | Partly built | Owner | Choose a lasting disk; a first backup was restored on 2026-12-26 |
| [0034](../../../architecture/decisions/0034-nvidia-3d-settings-as-code.md) | Windows NVIDIA 3D settings: captured profile, personal PCs only | Selected, not built | Hardware | Capture the NVIDIA profile on the Windows PC (T-0055) |
| [0035](../../../architecture/decisions/0035-windows-telemetry-reduction.md) | Windows telemetry: reduced on personal PCs, untouched on work PCs | Partly built | Agent | Build work-PC detection (T-0055 T8) |
| [0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md) | Screenshots, media players, image editors and PDF apps per OS | Partly built | Agent | Add IINA on macOS; test a viewer and `mpv` on Niri |
| [0037](../../../architecture/decisions/0037-system-monitoring-diagnostics-device-software.md) | System monitoring, diagnostics and device software | Built, needs owner | Owner | Accept the recorded rows and drive monitoring on Niri |
| [0038](../../../architecture/decisions/0038-disko-nixos-anywhere-fresh-hosts.md) | Disk layout for new NixOS installs (Disko, LUKS2) | Partly built | Owner | Keep or drop the attached-SSD route |
| [0039](../../../architecture/decisions/0039-windows-work-password-manager.md) | Windows work PCs: KeePassXC or Bitwarden, installed by hand | Selected, not built | Owner | Check employer policy, then install by hand |
| [0040](../../../architecture/decisions/0040-macos-home-layout-and-cleanup-policy.md) | macOS home folders and report-only cleanup | Needs owner | Owner | Accept the two folders and report-only cleanup |
| [0041](../../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md) | Login greeter: tuigreet on Niri, GDM on GNOME | Built, needs owner | Owner | Confirm tuigreet |
| [0042](../../../architecture/decisions/0042-wsl-ubuntu-on-corporate-machines.md) | WSL2 on corporate machines: Ubuntu when IT requires a standard distro, NixOS-WSL otherwise | Needs owner | Owner | Allow NixOS-WSL at work when IT approves |
| [0043](../../../architecture/decisions/0043-windows-winget-app-manifests.md) | Windows apps: one winget import manifest per profile, run by hand | Built, checks open | Hardware | Run `winget import` once and record failures |
| [0044](../../../architecture/decisions/0044-windows-taskbar-pins-script.md) | Windows taskbar: pin and unpin apps with a user-run script | Built, checks open | Hardware | Run the pin script on Windows 11 Home |
| [0045](../../../architecture/decisions/0045-niri-windows-like-desktop-shell-ux.md) | Niri desktop shell: taskbar, dock, window controls, features and ecosystem | Superseded | None | Replaced by ADR-0013 |
| [0046](../../../architecture/decisions/0046-niri-desktop-installation-decision-register.md) | One owner per Niri desktop component | Partly built | Agent | Work through the gaps in the Niri desktop register |
| [0047](../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) | GNOME components kept and excluded on Niri | Built, checks open | Hardware | Share a window and a screen from the laptop (T-0032) |
| [0048](../../../architecture/decisions/0048-niri-launcher-vscode-project-workflows.md) | App launcher and VS Code project opening on Niri | Built, checks open | Hardware | Press Alt+E with several VS Code projects open |
| [0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) | Staged installation and recovery of linux-niri | Built, checks open | Hardware | Boot the previous generation and the rescue USB |
| [0050](../../../architecture/decisions/0050-nixos-niri-home-layout.md) | NixOS and Niri home directory layout | Built, needs owner | Owner | Confirm the folder layout |
| [0051](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md) | Filesystem for new NixOS installs: Btrfs over ext4 | Built, checks open | Owner | Accept or refuse the missed speed limits before a real-disk trial |
| [0052](../../../architecture/decisions/0052-sys-update-download-build-progress.md) | Show progress and timings during sys-update | Needs owner | Owner | Approve stage counts and timings only |
| [0053](../../../architecture/decisions/0053-agent-aware-terminal-workspaces-herdr.md) | Terminal workspaces for AI agents: tmux, Herdr or Zellij | In trial | Owner | Use Herdr for five sessions and compare |
| [0054](../../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md) | Linux memory limits, swap safety and workload isolation | Built, needs owner | Owner | Accept items 1, 4 and 7, and no swap change for now |
| [0055](../../../architecture/decisions/0055-linux-file-search-navigation-and-archives.md) | Linux file-name search and archive tools | Policy | Agent | Test Vicinae file search first |
| [0056](../../../architecture/decisions/0056-linux-disk-usage-and-storage-investigation.md) | Linux disk usage tools | Policy | None | Nothing |
| [0057](../../../architecture/decisions/0057-wayland-screenshots-and-image-editing.md) | Linux screenshots and image editing | Needs evidence | Agent | Test Satty and Swappy against Flameshot |
| [0058](../../../architecture/decisions/0058-linux-document-and-pdf-productivity.md) | Linux PDF viewing, annotation and page tools | Needs evidence | Agent | Test annotate, fill, save and reopen with dummy PDFs |
| [0059](../../../architecture/decisions/0059-linux-system-resource-monitoring.md) | Linux system resource monitoring and diagnostics | Superseded | None | Replaced by ADR-0064 |
| [0060](../../../architecture/decisions/0060-nix-package-discovery-and-on-demand-execution.md) | Nix package discovery: first comparison | Superseded | None | Replaced by ADR-0065 |
| [0061](../../../architecture/decisions/0061-linux-cloud-storage-transfer-and-recovery.md) | Linux cloud file transfer | Needs evidence | Owner | Name a provider only if one is needed |
| [0062](../../../architecture/decisions/0062-linux-system-wide-text-expansion.md) | Linux text expansion and snippets | Needs owner | Owner | Say whether automatic text expansion is wanted |
| [0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) | Which NixOS generations to keep for rollback | Partly built | Agent | Start a kept version in a guest after pruning (T-0079) |
| [0064](../../../architecture/decisions/0064-niri-resource-monitoring.md) | Linux resource monitoring tools: btop, cgroups, GPU and network | Built, checks open | Owner | Confirm that btop is enough |
| [0065](../../../architecture/decisions/0065-nix-package-discovery.md) | Find and run Nix packages without installing them | Needs evidence | Agent | Measure index size, speed and stale entries in a test VM |
| [0066](../../../architecture/decisions/0066-immutable-nix-verification.md) | Immutable Nix verification levels | Built, checks open | Owner | Start the verification workflow once on `main` |
| [0067](../../../architecture/decisions/0067-reproducible-nix-bootstrap.md) | Pinned Nix installer and first-run tools | Built, checks open | Agent | Run one cold install in a disposable VM |
| [0068](../../../architecture/decisions/0068-heavy-job-slice-and-queue.md) | Heavy developer jobs: own resource limits and one-at-a-time queue | Built, checks open | Agent | Record a baseline, then move one real job to `heavy-run` |
| [0069](../../../architecture/decisions/0069-workstation-resource-health-and-rollout.md) | Linux and macOS resource health monitor and alert rules | Needs owner | Owner | Review the trial that runs now, about 2026-12-30 |
| [0070](../../../architecture/decisions/0070-desktop-resource-health-display.md) | Resource health indicator in the desktop bar | Needs evidence | Agent | Wait for the monitor trial in ADR-0069 |
| [0071](../../../architecture/decisions/0071-office-suites-by-profile.md) | Office suites by profile and document preview | Needs owner | Owner | Confirm Office for work; then the personal trial starts |
| [0072](../../../architecture/decisions/0072-luks-trim-on-encrypted-disks.md) | TRIM on encrypted SSDs (LUKS discards) | Needs owner | Owner | Accept or refuse the TRIM privacy cost |
| [0073](../../../architecture/decisions/0073-partial-sys-update-runs.md) | Partial sys-update runs: locked, maintenance and selected inputs | Needs owner | Owner | Allow measurement, then one locked mode |
| [0074](../../../architecture/decisions/0074-command-names-and-safe-defaults.md) | Command names, previews and safe defaults | Partly built | Owner | Two small questions |
| [0075](../../../architecture/decisions/0075-nix-binary-caches-and-trust.md) | Nix binary caches and trusted users | Built, needs owner | Owner | Decide whether your user belongs in `trusted-users` |
| [0076](../../../architecture/decisions/0076-dependency-update-ownership.md) | Dependency updates: who updates what, and when | Needs owner | Owner | Accept a monthly review of other pins |
| [0077](../../../architecture/decisions/0077-published-install-images.md) | Publishing ready-made WSL and ISO images | Needs owner | Owner | Agree not to publish images yet |
| [0078](../../../architecture/decisions/0078-one-owner-per-binary.md) | One owner per installed command | Needs owner | Owner | Accept one installer per command |
| [0079](../../../architecture/decisions/0079-file-managers-by-platform.md) | File managers by platform | Built, checks open | Owner | Accept yazi; the dual-pane rule is settled |
| [0080](../../../architecture/decisions/0080-linux-secret-service.md) | Linux Secret Service and keyring provider | Needs evidence | Hardware | Store and read back a secret after a laptop reboot |
| [0081](../../../architecture/decisions/0081-autostart-apps-and-services.md) | What starts at login, at boot or on demand | Needs owner | Owner | Accept the start rules and answer the seven questions |
| [0082](../../../architecture/decisions/0082-new-tool-and-ticket-intake.md) | New tools and tickets: a short check before work starts | Policy | Owner | Confirm the questions and risk signs |
| [0083](../../../architecture/decisions/0083-command-output-standard.md) | Command output: one format, and a reason for every output | Partly built | Owner | Confirm the words and rules; T-0088 continues |
| [0084](../../../architecture/decisions/0084-logs-on-nixos-and-niri.md) | Logs on NixOS and Niri: one store, one tool per goal | Needs owner | Owner | Answer the seven questions, first the lazyjournal trial |
| [0085](../../../architecture/decisions/0085-tool-selection-and-retirement.md) | Tools: choose by daily value, review every three months, drop what is unused | Policy | Owner | Confirm the review times and the trial limit |
| [0086](../../../architecture/decisions/0086-backup-scope-verification-and-recovery.md) | Backups: what to save, how to prove it and how to recover | Needs owner | Owner | Choose where the two copies live |

## Acceptance

- [x] Every ADR has one index row, a state that fits its status, and one next action here.
- [x] Every record that answered the same question as another was merged, or says how it differs.
- [x] Every owner question has a recommended answer.
- [ ] The owner answers batch 1.
- [ ] Every gap in the index is closed in its ticket, or the owner has accepted the gap in writing.
- [ ] The files held by another session are updated.
