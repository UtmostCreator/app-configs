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

Status: pending review (the review is finished; the owner questions below are open)

## Result

All 80 ADRs were compared with the code on 2026-12-22. Each one now has a state, one next action and one person who can take it. The [ADR index](../../../architecture/decisions/index.md) shows the states and groups the records by question.

"Resolved" here means **classified with a next step**. It does not mean the owner's choices were made for them.

| State | ADRs |
| --- | ---: |
| Built, checks open | 22 |
| Needs owner | 14 |
| Partly built | 13 |
| Built, needs owner | 8 |
| Needs evidence | 8 |
| Selected, not built | 4 |
| Policy | 4 |
| In trial | 3 |
| Superseded | 3 |
| Implemented | 1 |

Next step belongs to: Owner 42, Agent 19, Hardware 14, None 5.

## Scope

- Names, collisions, splits, facts that the code contradicts, and status labels of every ADR.
- Missing decisions, compared with other configuration repositories.
- Rules for writing ADRs, documentation and commands.
- No package, setting or command changes. Those need the answers below and their own change.

## Owner questions

These are the main questions. Each ADR gives the reasons, and any smaller questions, in its "Open decisions" section.

### Batch 1: agree to the records

Most of these describe what is already installed or done by hand. **A yes changes the records only.** It does not run, install, remove or apply anything, and it does not approve the actions in batches 2 and 3.

| ADR | Accept as recorded |
| --- | --- |
| 0021, 0078 | The remaining app-parity rules, `linux-niri` as a personal host, and the rule that each command has one installer (the check that would warn is not written) |
| 0022, 0025, 0026, 0027 | Browsers, terminal set, editors, and the Linux and macOS desktop tools (except the Niri launcher and clipboard) |
| 0024, 0028, 0079 | Sequel Ace and the `mysql` command, disk and archive tools (including WinDirStat, installed by hand on work PCs), and the current file managers |
| 0029, 0030, 0031, 0032 | Tailscale on personal machines only, OpenSSH everywhere, one Docker engine per host, and the developer and AI tools installed today |
| 0036, 0037, 0064 | The screenshot, media and PDF apps in use, the monitoring tools in use, and btop without a graphical monitor |
| 0041, 0049, 0050 | tuigreet, the staged install order, and the home folders on Niri |
| 0054 | Keep the current memory limits, never empty swap automatically, and add no new process killer (items 1, 4 and 7) |
| 0001, 0011 | Mark both `decided` |
| 0077 | Publish no install images for now |

### Batch 2: real choices, most important first

| Priority | ADR | Question | Recommended |
| --- | --- | --- | --- |
| P0 | 0063 | Never delete system generations by age alone? `ops/system-setup.sh` still sets a 14-day limit | Yes, then fix the script |
| P0 | 0033 | Where is the Kopia repository, and when is one real project restored from it? | Before personal data moves to the laptop |
| P0 | 0075 | Stop `sys-setup --apply` adding your user to `trusted-users`? It gives that user root-level power | Yes, after checking that updates still work |
| P1 | 0051 | Accept the slower Btrfs results for a blank-SSD trial only? | Yes; ext4 stays the default |
| P1 | 0072 | Allow TRIM on encrypted disks after a trial, although it shows which blocks are free? | Yes |
| P1 | 0071 | Microsoft Office for work on Windows and macOS, LibreOffice at home unless the trial favours ONLYOFFICE? | Yes |
| P1 | 0013 | Stop at the first Niri shell that passes, skip iNiR and COSMIC unless both candidates fail, and accept the listed trial limits? Had you already chosen Noctalia? | Yes |
| P1 | 0042 | Allow NixOS-WSL at work when IT approves, and fold the rule into ADR-0015? | Yes |
| P1 | 0009 | Keep fast-forward only for `main`, and correct `pull.rebase = true`? | Yes |
| P1 | 0069 | Run the warn-only monitor on one Linux host for seven days? | Yes, after the guest checks |
| P1 | 0074 | Adopt the command naming rules and make `cleanup:gc` preview first? | Yes |
| P2 | 0052, 0073 | Add step counts and timings, then measure before any partial update? | Yes |
| P2 | 0029 | Run `sys-install --host linux-desktop` once? This runs the full installer, and a later `sys-setup --apply` then turns Tailscale on by default | Yes, when you have time to watch it |
| P2 | 0032 | Move Copilot on macOS from Homebrew to Nix? | Yes, after a build test on a Mac |
| P2 | 0005 | Install the Git hooks right after the base tools, so a stopped install still has them? | Yes |
| P2 | 0010 | Mark it `partly-decided`, because where overrides live is still open? | Yes |
| P2 | 0075 | Measure the two extra Nix caches on the pilot host and keep only what helps? | Yes |
| P2 | 0076 | Review Actions, installer and WSL image pins monthly? | Yes |
| P2 | 0040 | Create Scratch and Archive on the Mac, with report-only cleanup? | Yes |
| P2 | 0038 | Drop the route that prepares an SSD attached to the running PC? | Yes |
| P2 | 0018, 0062 | Build a setup wizard, or automatic text expansion? | No to both for now |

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
| 0037 | Firmware and drive-health services | Yes; firmware updates stay manual |
| 0028, 0036 | An archive tool, an image viewer and `mpv` | Yes, after a short test |
| 0026, 0031 | Neovim, lazygit, delta and difftastic | Yes |
| 0008 | `code --wait` as the Git editor | Yes |
| 0023 | The `op` CLI | Only once the laptop does development work |
| 0030 | Docker | Only when a project needs it |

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

New records for decisions nobody had written down: 0074 (commands), 0075 (Nix caches and trust), 0076 (dependency updates) and 0077 (published images).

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

## Problems found in code

Reading found these. None was fixed here, because this ticket changes documents only.

| Priority | Problem | Belongs to |
| --- | --- | --- |
| P0 | `ops/system-setup.sh` deletes system generations by age, which breaks ADR-0063 | T-0070, after the owner's answer |
| P1 | `sys-cleanup --gc` exits 2 on `linux-niri` without saying why, and the README describes only the other hosts | T-0020 |
| P1 | The Niri file-chooser and keyring guest results used a test override that was never committed | T-0032 |
| P1 | `home/dot_gitconfig.tmpl` rebases on pull, while ADR-0009 requires fast-forward | ADR-0009 answer |
| P2 | `docs/plans/migration/implementation.md` still shows an unpinned Nix installer command | T-0071 |
| P2 | The `sys-update` version report has a spacing defect (`ops/update-version-report.sh`) | T-0010 |
| P2 | Comments in `ops/windows/` and `tests/windows/` name ADR-0020 and ADR-0035 as the contract. Those headings now point to the T-0055 specification | T-0055, with its next code change |
| P2 | Nobody owns the audit that must happen before two context packers are removed | T-0042 |

### Storage audit and restore check still without a home

These came from ADR-0069 and belong to ADR-0056, ADR-0033 and T-0066.

- **P0: prove independent recovery.** The owner restores representative project files, settings and essential credential data from Kopia to independent storage, with the original disk unavailable. Verify contents, permissions and usable access privately. Confirm Time Machine recovery separately. A successful backup, a fixture or a same-disk snapshot does not prove a restore. T-0066 already tracks the Kopia part; the Time Machine check has no ticket.
- **P1: tell storage failures apart.** Extend `ops/audit.sh` to cover the mounts behind root, home, the Nix store and scratch. Check free bytes, free inodes where they are meaningful, and unexpected read-only state. Reuse the Btrfs allocation and metadata checks. Deduplicate shared mounts, and keep unsupported or stale readings unknown. Test full blocks, full inodes and read-only mounts separately.
- **P1: update durability.** Interrupt guest updates at critical publication points, and verify that the previous or the new complete state is usable.

## Compared with other repositories

Direct access to the five suggested repositories was refused in this session. The comparison used local clones, evidence already recorded in T-0020, and web search. timblaktu/nixcfg and kourtni/dotfiles were not found by search, so **nothing here is verified about them**.

| Idea | Where it stands here |
| --- | --- |
| Native Apple Silicon build | Proposed in T-0070; no new ADR needed |
| Fresh WSL2 install test | T-0047 and T-0040 |
| Published WSL and ISO images with checksums | ADR-0077 recommends not yet |
| Checked dependency updates | ADR-0076 |
| Own binary cache | ADR-0075 recommends not now |
| Secrets for system services | Deferred until a service needs one (gap G41 in the register) |
| Expected-output tests for commands | The pattern exists in `tests/bash/system-setup.bats`; extend it in T-0020 |
| Support matrix | ADR-0019 and ADR-0021 decide the scope; one page showing evaluated, built, booted and real-host status is still missing |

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

## Waiting for another session's edits

These files had uncommitted changes from other work, so they were left alone.

| File | Still to do |
| --- | --- |
| ADR-0014 | Plainer title "Configuration ownership: one tool per concern"; remove the pointer to superseded ADR-0060; name `linux-niri` in the system-services row |
| ADR-0033 | Split backup into its own record and add the Kopia notes kept in ADR-0061 |
| ADR-0066 | Standard title line, a "Decision" heading and a plainer title |
| `docs/work/index.md` | Add the row for this ticket |
| `AGENTS.md` | Mention the new rule files for agents other than Claude |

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
| [0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md) | Desktop shell for Niri: bar, notifications and tray | In trial | Hardware | Run the Dux trial on the laptop (T-0032) |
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
| [0026](../../../architecture/decisions/0026-editors-and-ides.md) | Code editors and IDEs by platform | Built, checks open | Owner | Accept the recorded editor rows |
| [0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) | Launcher, clipboard, window and input tools by platform | Partly built | Owner | Accept the recorded Linux and macOS rows |
| [0028](../../../architecture/decisions/0028-files.md) | Disk usage, duplicate finders and archives by platform | Built, checks open | Owner | Accept the recorded rows |
| [0029](../../../architecture/decisions/0029-networking-and-remote-access.md) | Tailscale, SSH and file transfer by profile | Built, checks open | Owner | Accept the recorded rows; decide when to run `sys-install --host linux-desktop` |
| [0030](../../../architecture/decisions/0030-containers-and-local-services.md) | Docker and containers: command line and engine per host | Built, needs owner | Owner | Accept the container set that runs today |
| [0031](../../../architecture/decisions/0031-dev-runtimes-git-clients-api-client.md) | Dev runtimes, Git clients and API client | Built, needs owner | Owner | Accept the developer tools that are installed today |
| [0032](../../../architecture/decisions/0032-ai-clis-context-tools-and-desktop-apps.md) | AI command-line tools, context packers and desktop apps | Partly built | Agent | Audit, then remove the two context packers |
| [0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) | Communication, sync, notes and backup: Kopia plus Time Machine | Partly built | Owner | Choose the Kopia location and restore one real project |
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
| [0054](../../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md) | Linux memory limits, swap safety and workload isolation | Built, needs owner | Owner | Accept items 1, 4 and 7 |
| [0055](../../../architecture/decisions/0055-linux-file-search-navigation-and-archives.md) | Linux file-name search and archive tools | Needs evidence | Agent | Test Vicinae file search first |
| [0056](../../../architecture/decisions/0056-linux-disk-usage-and-storage-investigation.md) | Linux disk usage tools | Needs evidence | Agent | Compare dua, gdu and ncdu on one read-only folder |
| [0057](../../../architecture/decisions/0057-wayland-screenshots-and-image-editing.md) | Linux screenshots and image editing | Needs evidence | Agent | Test Satty and Swappy against Flameshot |
| [0058](../../../architecture/decisions/0058-linux-document-and-pdf-productivity.md) | Linux PDF viewing, annotation and page tools | Needs evidence | Agent | Test annotate, fill, save and reopen with dummy PDFs |
| [0059](../../../architecture/decisions/0059-linux-system-resource-monitoring.md) | Linux system resource monitoring and diagnostics | Superseded | None | Replaced by ADR-0064 |
| [0060](../../../architecture/decisions/0060-nix-package-discovery-and-on-demand-execution.md) | Nix package discovery: first comparison | Superseded | None | Replaced by ADR-0065 |
| [0061](../../../architecture/decisions/0061-linux-cloud-storage-transfer-and-recovery.md) | Linux cloud file transfer | Needs evidence | Owner | Name a provider only if one is needed |
| [0062](../../../architecture/decisions/0062-linux-system-wide-text-expansion.md) | Linux text expansion and snippets | Needs owner | Owner | Say whether automatic text expansion is wanted |
| [0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) | Which NixOS generations to keep for rollback | Selected, not built | Owner | Confirm the rule; the 14-day cleanup breaks it today |
| [0064](../../../architecture/decisions/0064-niri-resource-monitoring.md) | Linux resource monitoring tools: btop, cgroups, GPU and network | Built, checks open | Owner | Confirm that btop is enough |
| [0065](../../../architecture/decisions/0065-nix-package-discovery.md) | Find and run Nix packages without installing them | Needs evidence | Agent | Measure index size, speed and stale entries in a test VM |
| [0066](../../../architecture/decisions/0066-immutable-nix-verification.md) | Immutable Nix verification levels | Built, checks open | Owner | Start the verification workflow once on `main` |
| [0067](../../../architecture/decisions/0067-reproducible-nix-bootstrap.md) | Pinned Nix installer and first-run tools | Built, checks open | Agent | Run one cold install in a disposable VM |
| [0068](../../../architecture/decisions/0068-heavy-job-slice-and-queue.md) | Heavy developer jobs: own resource limits and one-at-a-time queue | Built, checks open | Agent | Record a baseline, then move one real job to `heavy-run` |
| [0069](../../../architecture/decisions/0069-workstation-resource-health-and-rollout.md) | Linux and macOS resource health monitor and alert rules | Needs owner | Owner | Allow a seven-day warn-only trial |
| [0070](../../../architecture/decisions/0070-desktop-resource-health-display.md) | Resource health indicator in the desktop bar | Needs evidence | Agent | Wait for the monitor trial in ADR-0069 |
| [0071](../../../architecture/decisions/0071-office-suites-by-profile.md) | Office suites by profile and document preview | Needs owner | Owner | Confirm Office for work; then the personal trial starts |
| [0072](../../../architecture/decisions/0072-luks-trim-on-encrypted-disks.md) | TRIM on encrypted SSDs (LUKS discards) | Needs owner | Owner | Accept or refuse the TRIM privacy cost |
| [0073](../../../architecture/decisions/0073-partial-sys-update-runs.md) | Partial sys-update runs: locked, maintenance and selected inputs | Needs owner | Owner | Allow measurement, then one locked mode |
| [0074](../../../architecture/decisions/0074-command-names-and-safe-defaults.md) | Command names, previews and safe defaults | Needs owner | Owner | Adopt the naming rules |
| [0075](../../../architecture/decisions/0075-nix-binary-caches-and-trust.md) | Nix binary caches and trusted users | Built, needs owner | Owner | Decide whether your user belongs in `trusted-users` |
| [0076](../../../architecture/decisions/0076-dependency-update-ownership.md) | Dependency updates: who updates what, and when | Needs owner | Owner | Accept a monthly review of other pins |
| [0077](../../../architecture/decisions/0077-published-install-images.md) | Publishing ready-made WSL and ISO images | Needs owner | Owner | Agree not to publish images yet |
| [0078](../../../architecture/decisions/0078-one-owner-per-binary.md) | One owner per installed command | Needs owner | Owner | Accept one installer per command |
| [0079](../../../architecture/decisions/0079-file-managers-by-platform.md) | File managers by platform | Needs owner | Owner | Accept the recorded file managers |
| [0080](../../../architecture/decisions/0080-linux-secret-service.md) | Linux Secret Service and keyring provider | Needs evidence | Hardware | Store and read back a secret after a laptop reboot |

## Acceptance

- [x] Every ADR has one index row, a state that fits its status, and one next action here.
- [x] Every record that answered the same question as another was merged, or says how it differs.
- [x] Every owner question has a recommended answer.
- [ ] The owner answers batch 1.
- [ ] The files held by another session are updated.
