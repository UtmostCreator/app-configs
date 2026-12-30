---
documentation:
  schema_version: 1
  id: DOC-0001
  kind: index
  status: active
  summary: "Decision register, status definitions and rules for adding an ADR"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Architecture decision records

Each record says what was chosen, what lost and why. Find your question below, then open one record. Every row shows two things: **Status** is who decided, and **State** is what exists today.

- **Looking for a topic?** Use the groups under [Decisions by question](#decisions-by-question), or the other views at their end.
- **Deciding something?** Start with the main owner questions in [T-0078](../../work/active/T-0078-adr-review/ticket.md#owner-questions). Smaller ones are in each record's "Open decisions".
- **Writing a record?** Start at [Before writing a new ADR](#before-writing-a-new-adr).

Scope of the whole repository: [project scope](../project-scope.md) (ADR-0019).

## What the labels mean

The **status** says only what was decided. New records (version 2) use these:

| Status | Meaning |
|--------|---------|
| `proposed` | Not approved yet; what we have stays in force |
| `accepted` | The owner approved exactly this scope. It does not mean built, tested or allowed to run |
| `rejected` | Considered and refused |
| `superseded` | Replaced by a later accepted record; see `superseded_by` |
| `retired` | No longer needed, and nothing replaces it |

ADR-0001 to ADR-0089 can still have a version 1 status, which mixes the decision with the build:

| Version 1 status | Meaning |
|--------|-------------|
| `decided` | Chosen and, where it has code, built |
| `decided-unverified` | Chosen; not yet built or fully exercised on a real machine |
| `partly-decided` | Some points chosen, others open |
| `trial` | Being tried; nothing selected |

The **state** says what exists today. It is one line per record in [delivery-state.tsv](delivery-state.tsv).

| State | What exists today | What happens next |
|-------|-------------------|-------------------|
| Implemented | Built and proven in real use | Nothing |
| Built, checks open | The code exists; a real-machine check or the owner's sign-off is missing | Run the check |
| Partly built | Some chosen parts exist | Build the rest |
| Selected, not built | Chosen, no code yet | Build it |
| Policy | A rule; nothing to build | Follow it |
| Built, needs owner | It runs today, but the owner never confirmed it | Owner confirms or refuses |
| Needs owner | A proposal waits for an owner answer | Owner answers |
| Needs evidence | A test or measurement must come first | Run the trial |
| In trial | Being used to decide | Finish the trial |
| Superseded, Rejected, Retired | Kept as history | Nothing |

A State never upgrades a Status. `ops/adr-index.py` refuses a pair that does not fit. `platforms: [cross]` means all targets. `windows` means the ADR adds or changes something on the Windows host, and is bounded by ADR-0019.

## Decisions by question

<!-- generated: python3 ops/adr-index.py --write -->

### Governance

What does this repo cover, who owns what, and which rules hold?

| ID | Decision in one line | Status | State | Date | Platforms |
|----|----------------------|--------|-------|------|-----------|
| [0014](0014-tool-stack-recap.md) | **Tool stack recap: one owner per concern.** chezmoi, mise, Nix with Home Manager, nix-darwin and lefthook each own one job | decided | Policy | unknown | cross |
| [0018](0018-interactive-config-manager-frontend.md) | **Setup wizard: an optional frontend for choosing profile and groups.** Proposed, build not recommended now: it would sit on the existing selection and never install anything itself | proposed | Needs owner | 2026-11-16 | linux, macos |
| [0019](0019-platform-scope-linux-macos-wsl2-first.md) | **Platform scope: Linux, macOS and WSL2 first; Windows stays bounded.** The Windows host gets only a bounded bootstrap and named exceptions | decided | Policy | 2026-11-16 | cross, windows |
| [0021](0021-cross-platform-parity-and-profiles.md) | **Cross-platform app parity, native exceptions and host profiles.** Linux and macOS first, Windows follows winget; named native exceptions | partly-decided | Policy | 2026-11-16 | cross, windows |
| [0074](0074-command-names-and-safe-defaults.md) | **Command names, previews and safe defaults.** One name each, `--dry-run` everywhere, no `just`; eight naming rules for new ones | partly-decided | Partly built | 2026-12-22 | cross |
| [0078](0078-one-owner-per-binary.md) | **One owner per installed command.** Proposed: each command has one installer; duplicates only warn | proposed | Needs owner | 2026-12-22 | linux, nixos, macos, wsl |
| [0082](0082-new-tool-and-ticket-intake.md) | **New tools and tickets: a short check before work starts.** Record every selected tool and check new ones; the questions and risk signs are proposed | partly-decided | Policy | 2026-12-22 | cross |
| [0083](0083-command-output-standard.md) | **Command output: one format, and a reason for every output.** One standard, a reason for every output, owner approval first; exact words and rules are proposed | partly-decided | Partly built | 2026-12-22 | cross |
| [0085](0085-tool-selection-and-retirement.md) | **Tools: choose by daily value, review every three months, drop what is unused.** Keep tools of real everyday value and review them; all numbers are proposed | partly-decided | Policy | 2026-12-22 | cross |
| [0090](0090-decision-record-format.md) | **Decision records: one decision, its approval and its limits.** The status says only what was decided; build and test state live elsewhere; the index is generated | accepted | Policy | 2026-12-23 | cross |
| [0093](0093-length-of-a-decision-record.md) | **How long a decision record is.** Proposed: a few sentences for an ordinary choice, a comparison for strong rivals, a full record only for real trade-offs | proposed | Needs owner | 2026-12-24 | cross |
| [0094](0094-how-much-to-check-and-test.md) | **How much to check, and when a test may exist.** Proposed: run the cheapest check that can catch the mistake, and keep only tests that guard behaviour | proposed | Needs evidence | 2026-12-24 | cross |
| [0095](0095-windows-setup-named-replacements.md) | **Replacing your files from the Windows setup.** Proposed: the Windows setup passes on the files that you name for replacement, and approves none by itself | proposed | Built, needs owner | 2026-12-26 | windows |

### Provisioning

How is a machine installed, set up and configured?

| ID | Decision in one line | Status | State | Date | Platforms |
|----|----------------------|--------|-------|------|-----------|
| [0001](0001-wsl2-base-nixos-wsl.md) | **WSL2 system setup: NixOS-WSL with sys-setup and Home Manager.** NixOS settings and user settings are applied separately | decided-unverified | Built, checks open | 2026-11-15 | wsl, nixos |
| [0002](0002-windows-provisioning-bootstrap-winget.md) | **Windows provisioning is one PowerShell bootstrap; winget is the only package manager.** One committed script; no Chocolatey or Scoop | decided | Implemented | 2026-11-15 | windows, wsl |
| [0010](0010-cross-os-settings-inventory-first.md) | **Cross-OS settings: inventory before alignment.** Inventory and compare first; Windows changes only through their own ADRs | decided | Partly built | 2026-11-15 | cross, windows |
| [0015](0015-wsl-distro-selection-nixos-or-ubuntu.md) | **WSL distro: NixOS-WSL by default, Ubuntu supported; one profile.** NixOS-WSL is the default; Ubuntu support is in use as a rule, not confirmed by the owner | superseded | Superseded | 2026-11-15 | wsl, nixos |
| [0020](0020-windows-safe-settings-snapshot-first.md) | **Windows settings: committed snapshot, opt-in apply and rollback.** Snapshot first, then an opt-in apply with rollback | decided-unverified | Partly built | 2026-11-16 | windows |
| [0042](0042-wsl-ubuntu-on-corporate-machines.md) | **WSL2 on corporate machines: Ubuntu when IT requires a standard distro, NixOS-WSL otherwise.** Proposal: NixOS-WSL on a work PC when IT approves; otherwise follow ADR-0015 | superseded | Superseded | 2026-11-21 | wsl |
| [0043](0043-windows-winget-app-manifests.md) | **Windows apps: one winget import manifest per profile, run by hand.** One winget file for home and one for work, run by hand | decided-unverified | Built, checks open | 2026-11-21 | windows |
| [0049](0049-niri-safest-staged-installation-order.md) | **Staged installation and recovery of linux-niri.** In use, not confirmed by the owner: build, blank disk, recovery, then real use | decided-unverified | Built, checks open | 2026-11-22 | linux, nixos |
| [0067](0067-reproducible-nix-bootstrap.md) | **Pinned Nix installer and first-run tools.** Installer and first tools are pinned by checksum | decided-unverified | Built, checks open | 2026-12-13 | linux, macos, wsl |
| [0077](0077-published-install-images.md) | **Publishing ready-made WSL and ISO images.** Proposed: do not publish install images yet | proposed | Needs owner | 2026-12-22 | nixos, wsl |
| [0092](0092-nixos-system-configuration-owner.md) | **Who owns the NixOS system configuration.** This repository describes the whole NixOS system, so one lock file covers all of it | accepted | Partly built | 2026-12-24 | nixos, wsl |
| [0097](0097-wsl2-runs-nixos-only.md) | **Which Linux distribution runs in WSL2.** WSL2 runs NixOS-WSL only; no other distro is supported | accepted | Partly built | 2026-12-28 | wsl, nixos |

### Desktop

What does the desktop use, and why? The full Niri component list and its open gaps are in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md).

| ID | Decision in one line | Status | State | Date | Platforms |
|----|----------------------|--------|-------|------|-----------|
| [0012](0012-desktop-compositor-gnome-niri-hyprland.md) | **Desktop compositor: GNOME, Niri or Hyprland.** Niri is the desktop to come. GNOME stays on the existing PC until Niri is accepted, and is then deleted | partly-decided | Built, checks open | 2026-11-15 | linux, nixos |
| [0013](0013-desktop-shell-bar-notifications-trial.md) | **Desktop shell for Niri: bar, notifications and tray.** Dux is the shell on Niri and starts with every session | decided-unverified | Built, checks open | 2026-11-15 | linux, nixos |
| [0027](0027-launcher-clipboard-windows-input-macos-ux.md) | **Launcher, clipboard, window and input tools by platform.** Raycast and PowerToys on Windows; the Linux and macOS tools are proposed | partly-decided | Partly built | 2026-11-16 | cross, windows |
| [0034](0034-nvidia-3d-settings-as-code.md) | **Windows NVIDIA 3D settings: captured profile, personal PCs only.** Import a captured NVIDIA profile on personal PCs only | decided-unverified | Selected, not built | 2026-11-16 | windows |
| [0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md) | **Login greeter: tuigreet on Niri, GDM on GNOME.** Proposed: a tuigreet text login on Niri; GDM stays on the GNOME PC | proposed | Built, needs owner | 2026-11-22 | linux, nixos |
| [0044](0044-windows-taskbar-pins-script.md) | **Windows taskbar: pin and unpin apps with a user-run script.** A user-run script pins the profile's apps | decided-unverified | Built, checks open | 2026-11-21 | windows |
| [0045](0045-niri-windows-like-desktop-shell-ux.md) | **Niri desktop shell: taskbar, dock, window controls, features and ecosystem.** Compared taskbars and window controls; replaced by ADR-0013 | superseded | Superseded | 2026-11-22 | linux, nixos |
| [0046](0046-niri-desktop-installation-decision-register.md) | **One owner per Niri desktop component.** Proposed: each desktop job has one owning program and configuration; in use | partly-decided | Partly built | 2026-11-22 | linux, nixos |
| [0047](0047-gnome-dependency-retirement-and-wayland-components.md) | **GNOME components kept and excluded on Niri.** No GNOME desktop on Niri; two GNOME services stay for now, not confirmed | partly-decided | Built, checks open | 2026-11-22 | linux, nixos |
| [0048](0048-niri-launcher-vscode-project-workflows.md) | **App launcher and VS Code project opening on Niri.** Alt+E opens the chosen VS Code project; Vicinae is in use, not confirmed | partly-decided | Built, checks open | 2026-11-22 | linux, nixos |
| [0070](0070-desktop-resource-health-display.md) | **Resource health indicator in the desktop bar.** Proposed: a read-only indicator that shows only real problems | proposed | Needs evidence | 2026-12-20 | linux, nixos, macos |
| [0089](0089-nvidia-driver-on-the-gnome-desktop.md) | **NVIDIA driver on the GNOME desktop.** On trial: NVIDIA from a second boot entry on 595; default only after the checks | trial | In trial | 2026-12-23 | nixos |
| [0099](0099-laptop-power-and-battery.md) | **Laptop power and battery on Niri.** Proposed: power-profiles-daemon and UPower on the Niri laptop, power off at critical battery; no TLP, no automatic tuning | proposed | Built, needs owner | 2026-12-30 | linux, nixos |
| [0100](0100-printing-and-scanning.md) | **Printing and scanning on Niri.** Proposed: CUPS alone on the Niri laptop, managed through its web page; discovery, scanning and a settings window only when a device needs them | proposed | Built, needs owner | 2026-12-30 | linux, nixos |

### Developer tools

What do I type in, edit with and build with?

| ID | Decision in one line | Status | State | Date | Platforms |
|----|----------------------|--------|-------|------|-----------|
| [0003](0003-docker-on-wsl-one-engine-in-nixos.md) | **Docker on WSL is one declarative engine inside NixOS-WSL.** One Docker engine inside NixOS-WSL; no automatic `docker` group | decided-unverified | Built, checks open | 2026-11-15 | wsl, nixos |
| [0006](0006-ai-clis-claude-code-and-codex.md) | **AI coding CLIs: Claude Code and Codex, installed only when missing.** Install both when missing; Claude runs in WSL; the Nix packages on Niri are not confirmed | decided-unverified | Partly built | 2026-11-15 | linux, nixos, wsl |
| [0008](0008-git-editor-per-host-profile.md) | **Git editor per host profile.** Neovim on WSL and Linux CLI hosts, `code --wait` elsewhere | decided-unverified | Built, checks open | 2026-11-15 | linux, macos, wsl |
| [0016](0016-native-windows-claude-status-line.md) | **Claude Code status line on native Windows.** Opt-in bootstrap step runs the repo script through Git Bash | decided-unverified | Built, checks open | 2026-11-15 | windows |
| [0017](0017-interactive-shell-fish-or-zsh.md) | **Interactive shell: fish as primary, on trial against zsh.** fish is the interactive shell on trial; zsh stays supported | trial | In trial | 2026-11-16 | linux, nixos, macos, wsl |
| [0025](0025-terminal-environment.md) | **Terminal, multiplexer, prompt and font.** Ghostty, Windows Terminal, tmux and Starship are installed but not confirmed | proposed | Built, needs owner | 2026-11-16 | cross, windows |
| [0026](0026-editors-and-ides.md) | **Code editors and IDEs by platform.** Notepad++ on Windows, Android Studio on personal Linux; VS Code and Neovim are proposed | partly-decided | Built, checks open | 2026-11-16 | cross, windows |
| [0030](0030-containers-and-local-services.md) | **Docker and containers: command line and engine per host.** Proposed: one Docker CLI, one engine per host, no Docker Desktop | proposed | Built, needs owner | 2026-11-16 | cross, windows |
| [0031](0031-dev-runtimes-git-clients-api-client.md) | **Dev runtimes, Git clients and API client.** Bruno for work only; Nix runtimes, lazygit, gh and delta are proposed | partly-decided | Partly built | 2026-11-16 | cross, windows |
| [0032](0032-ai-clis-context-tools-and-desktop-apps.md) | **AI command-line tools, context packers and desktop apps.** Two context packers and DeepSeek Harness are removed; the other tools are not confirmed | partly-decided | Partly built | 2026-11-16 | linux, nixos, macos, wsl, windows |
| [0053](0053-agent-aware-terminal-workspaces-herdr.md) | **Terminal workspaces for AI agents: tmux, Herdr or Zellij.** Herdr is on trial at the owner's request; tmux stays in use as the default | trial | In trial | 2026-12-03 | linux, nixos, macos, wsl |
| [0060](0060-nix-package-discovery-and-on-demand-execution.md) | **Nix package discovery: first comparison.** Replaced by ADR-0065 | superseded | Superseded | 2026-12-08 | linux, nixos |
| [0065](0065-nix-package-discovery.md) | **Find and run Nix packages without installing them.** Proposed: a small command index, plus a test of Comma | proposed | Needs evidence | 2026-12-13 | linux, nixos |
| [0087](0087-interactive-nix-build-output.md) | **Interactive Nix build output.** Proposed: nix-output-monitor on demand, with a trial on Niri | proposed | Built, needs owner | 2026-12-23 | linux, nixos, macos, wsl |
| [0091](0091-windows-fish-terminal-script.md) | **fish as the default Windows shell on the personal PC.** fish is the default Windows Terminal shell on the personal PC, set up by an owner-run script | accepted | Built, checks open | 2026-12-24 | windows |

### Applications

Which app do I use for this job?

| ID | Decision in one line | Status | State | Date | Platforms |
|----|----------------------|--------|-------|------|-----------|
| [0011](0011-windows-edition-and-apps.md) | **Windows edition (Home is enough) and where each app is decided.** Windows 11 Home is enough; apps are installed by hand, and other ADRs choose them | partly-decided | Partly built | 2026-11-14 | windows |
| [0022](0022-browsers.md) | **Browsers: Brave stable everywhere, Firefox secondary.** Brave stable everywhere; Firefox and the rows for built-in browsers are proposed | partly-decided | Built, checks open | 2026-11-16 | cross, windows |
| [0024](0024-database-clients.md) | **Database clients: Beekeeper Studio everywhere, DBeaver on macOS, HeidiSQL on Windows.** Sequel Ace stays on macOS until confirmed | partly-decided | Partly built | 2026-11-16 | cross, windows |
| [0028](0028-files.md) | **Disk usage, duplicate finders and archives by platform.** GrandPerspective on macOS, WizTree on personal Windows; duplicate finders are proposed | partly-decided | Built, checks open | 2026-11-16 | cross, windows |
| [0033](0033-communication-sync-notes-and-backup.md) | **Communication, sync, notes and backup: Kopia plus Time Machine.** Kopia plus Time Machine for backup; chat, sync and notes as recorded | partly-decided | Partly built | 2026-11-16 | cross, windows |
| [0036](0036-screenshots-media-images-and-pdf.md) | **Screenshots, media players, image editors and PDF apps per OS.** Personal Windows: Flameshot, Paint.NET; PDF: Edge, Preview; IINA on macOS; Linux is proposed | partly-decided | Partly built | 2026-11-16 | cross, windows |
| [0055](0055-linux-file-search-navigation-and-archives.md) | **Linux file-name search and archive tools.** No additional archive tool; test the launcher's file search first | partly-decided | Policy | 2026-12-08 | linux, nixos |
| [0057](0057-wayland-screenshots-and-image-editing.md) | **Linux screenshots and image editing.** Keep Flameshot; test Satty and Swappy | proposed | Needs evidence | 2026-12-08 | linux, nixos |
| [0058](0058-linux-document-and-pdf-productivity.md) | **Linux PDF viewing, annotation and page tools.** Keep Brave for reading; test Okular and PDF Arranger | proposed | Needs evidence | 2026-12-08 | linux, nixos |
| [0061](0061-linux-cloud-storage-transfer-and-recovery.md) | **Linux cloud file transfer.** Proposed: copy files to a cloud by hand with Rclone, once a provider is needed; not a backup | proposed | Needs evidence | 2026-12-08 | linux, nixos |
| [0062](0062-linux-system-wide-text-expansion.md) | **Linux text expansion and snippets.** No tool chosen; needs a yes or no first | proposed | Needs owner | 2026-12-08 | linux, nixos |
| [0071](0071-office-suites-by-profile.md) | **Office suites by profile and document preview.** Proposed: Microsoft Office at work; LibreOffice or ONLYOFFICE at home after a trial | proposed | Needs owner | 2026-12-22 | cross, windows |
| [0079](0079-file-managers-by-platform.md) | **File managers by platform.** Double Commander is optional and stays until something stronger replaces it | partly-decided | Built, checks open | 2026-12-22 | cross, windows |
| [0098](0098-tools-taken-from-other-public-setups.md) | **Which tools to take from other public setups.** Proposed: from 52 public setups take mpv, an image viewer, udiskie, dig and mtr for Niri; replace nothing | proposed | Needs owner | 2026-12-30 | linux, nixos |

### Security

What is trusted, what stays private and where do secrets live?

| ID | Decision in one line | Status | State | Date | Platforms |
|----|----------------------|--------|-------|------|-----------|
| [0005](0005-commit-tooling-first-hooks-everywhere.md) | **Git hooks and secret scanning: installed before the first commit.** gitleaks scans at push; CI scans committed history as a backstop | decided | Built, checks open | 2026-11-15 | cross, windows |
| [0023](0023-password-managers-and-secrets-cli.md) | **Password managers and developer secrets CLI.** KeePassXC first, Bitwarden allowed, `op` for developer secrets | partly-decided | Partly built | 2026-11-16 | cross, windows |
| [0035](0035-windows-telemetry-reduction.md) | **Windows telemetry: reduced on personal PCs, untouched on work PCs.** Reduce telemetry on personal PCs; never touch work PCs | decided-unverified | Partly built | 2026-11-16 | windows |
| [0039](0039-windows-work-password-manager.md) | **Windows work PCs: KeePassXC or Bitwarden, installed by hand.** KeePassXC or Bitwarden on Windows, by hand; use on work PCs is not confirmed | decided-unverified | Selected, not built | 2026-11-20 | windows |
| [0075](0075-nix-binary-caches-and-trust.md) | **Nix binary caches and trusted users.** Proposed: trust the official cache, review every other one, add no trusted users | proposed | Built, needs owner | 2026-12-22 | linux, nixos, macos, wsl |
| [0080](0080-linux-secret-service.md) | **Linux Secret Service and keyring provider.** Proposed: GNOME Keyring stays the only provider; oo7 and KeePassXC compared | proposed | Needs evidence | 2026-12-22 | linux, nixos |

### Storage

How are disks and home folders laid out, encrypted and cleaned?

| ID | Decision in one line | Status | State | Date | Platforms |
|----|----------------------|--------|-------|------|-----------|
| [0038](0038-disko-nixos-anywhere-fresh-hosts.md) | **Disk layout for new NixOS installs (Disko, LUKS2).** Pinned Disko with a separate boot partition, LUKS2 and ext4 | decided-unverified | Partly built | 2026-11-22 | nixos |
| [0040](0040-macos-home-layout-and-cleanup-policy.md) | **macOS home folders and report-only cleanup.** Proposed: add Scratch and Archive, and only report what could be cleaned; nothing is deleted automatically | proposed | Needs owner | 2026-11-20 | macos |
| [0050](0050-nixos-niri-home-layout.md) | **NixOS and Niri home directory layout.** Proposed: Projects, Scratch and Archive on the Niri host; in use | proposed | Built, needs owner | 2026-11-22 | nixos |
| [0051](0051-nixos-ext4-vs-btrfs.md) | **Filesystem for new NixOS installs: Btrfs over ext4.** Btrfs is chosen for new Niri installs; ext4 stays the default until a real disk passes | decided-unverified | Built, checks open | 2026-12-03 | nixos |
| [0056](0056-linux-disk-usage-and-storage-investigation.md) | **Linux disk usage tools.** Install nothing new; run gdu on demand | decided | Policy | 2026-12-08 | linux, nixos |
| [0072](0072-luks-trim-on-encrypted-disks.md) | **TRIM on encrypted SSDs (LUKS discards).** Proposed: allow TRIM through LUKS after a trial; off until the owner accepts the privacy cost | proposed | Needs owner | 2026-12-22 | nixos |

### Recovery

How do I get back to a working state? ADR-0033 chose the backup tools; ADR-0086 says how to use Kopia.

| ID | Decision in one line | Status | State | Date | Platforms |
|----|----------------------|--------|-------|------|-----------|
| [0007](0007-safety-net-restore-points-and-pinned-downloads.md) | **WSL setup recovery: restore points, exports and pinned downloads.** Restore point, exports and a pinned image give three separate ways back | decided | Built, checks open | 2026-11-15 | windows, wsl, nixos |
| [0063](0063-nixos-recovery-retention.md) | **Which NixOS generations to keep for rollback.** Never delete by age alone; always keep at least three. No real version is pruned until a guest test passes | decided-unverified | Partly built | 2026-12-13 | nixos |
| [0086](0086-backup-scope-verification-and-recovery.md) | **Backups: what to save, how to prove it and how to recover.** Proposed: two encrypted Kopia copies; a backup counts only after a compared restore; one first copy exists | proposed | Needs owner | 2026-12-22 | linux, nixos, macos, wsl |

### Operations

How do I update and check a machine, why is it slow, and what protects it?

| ID | Decision in one line | Status | State | Date | Platforms |
|----|----------------------|--------|-------|------|-----------|
| [0009](0009-two-machines-one-history.md) | **Git sync between machines: fast-forward only, desktop first.** The desktop is prepared first; each machine owns its files | decided | Policy | 2026-11-15 | cross |
| [0037](0037-system-monitoring-diagnostics-device-software.md) | **System monitoring, diagnostics and device software.** Proposed: btop, Stats and TrafficMonitor Lite; driver tools stay manual | proposed | Built, needs owner | 2026-11-16 | cross, windows |
| [0052](0052-sys-update-download-build-progress.md) | **Show progress and timings during sys-update.** Proposed: step counts and timings first; download counts only where Nix reports them | proposed | Needs owner | 2026-12-03 | linux, nixos, macos, wsl |
| [0054](0054-linux-memory-pressure-and-workload-isolation.md) | **Linux memory limits, swap safety and workload isolation.** Limits on apps and terminals, no automatic swap cycling, no new process killer; not confirmed | proposed | Built, needs owner | 2026-12-03 | linux, nixos |
| [0059](0059-linux-system-resource-monitoring.md) | **Linux system resource monitoring and diagnostics.** Replaced by ADR-0064 | superseded | Superseded | 2026-12-08 | linux, nixos |
| [0064](0064-niri-resource-monitoring.md) | **Linux resource monitoring tools: btop, cgroups, GPU and network.** btop and the built-in system tools are in use, not confirmed; a graphical monitor is optional | partly-decided | Built, checks open | 2026-12-13 | linux, nixos |
| [0066](0066-immutable-nix-verification.md) | **Immutable Nix verification levels.** Three levels: fast, integration and release | decided-unverified | Built, checks open | 2026-12-13 | linux, nixos, macos, wsl |
| [0068](0068-heavy-job-slice-and-queue.md) | **Heavy developer jobs: own resource limits and one-at-a-time queue.** One heavy job at a time in its own limited slice, through `heavy-run`; other work is not bounded | decided-unverified | Built, checks open | 2026-12-19 | linux, nixos |
| [0069](0069-workstation-resource-health-and-rollout.md) | **Linux and macOS resource health monitor and alert rules.** Proposed: one warn-only monitor owns health data and alerts; seven-day trial on linux-desktop | proposed | Needs owner | 2026-12-20 | linux, nixos, macos |
| [0073](0073-partial-sys-update-runs.md) | **Partial sys-update runs: locked, maintenance and selected inputs.** Proposed: after measuring, one locked mode that keeps the committed inputs | proposed | Needs evidence | 2026-12-22 | linux, nixos, macos, wsl |
| [0076](0076-dependency-update-ownership.md) | **Dependency updates: who updates what, and when.** `sys-update` owns the lock; proposed: an owner and a monthly review for other pins | proposed | Needs owner | 2026-12-22 | cross |
| [0081](0081-autostart-apps-and-services.md) | **What starts at login, at boot or on demand.** Proposed: start input, session, protection and always-listening services; open the rest by hand | proposed | Needs owner | 2026-12-22 | linux, nixos, macos |
| [0084](0084-logs-on-nixos-and-niri.md) | **Logs on NixOS and Niri: one store, one tool per goal.** Proposed: the system journal stays the only store; lazyjournal to browse, lnav to analyse | proposed | Needs owner | 2026-12-22 | linux, nixos |
| [0088](0088-nix-build-and-update-performance.md) | **Reduce repeated work in Nix builds and updates.** Proposed: measure phases, reuse verified output and try resource settings | proposed | Needs evidence | 2026-12-23 | linux, nixos, macos, wsl |
| [0096](0096-operational-command-implementation-language.md) | **Which language for the repository's own commands.** Proposed: Nix stays the core and Bash starts tools; Python only for new or often-broken logic, first in sys-backup; tidy update-all.sh before moving it; Ruff checks Python now; no rewrite | proposed | Needs owner | 2026-12-28 | linux, nixos, macos, wsl |

### Networking

How do machines reach each other?

| ID | Decision in one line | Status | State | Date | Platforms |
|----|----------------------|--------|-------|------|-----------|
| [0004](0004-tailscale-on-windows-only.md) | **Tailscale on a WSL PC: Windows host only.** WSL reaches the tailnet through Windows; other hosts are in ADR-0029 | decided-unverified | Built, checks open | 2026-11-15 | windows, wsl |
| [0029](0029-networking-and-remote-access.md) | **Tailscale, SSH and file transfer by profile.** No Tailscale on work hosts; WinSCP on Windows; OpenSSH everywhere is proposed | partly-decided | Built, checks open | 2026-11-16 | linux, nixos, macos, wsl, windows |

### Other ways to look

| View | Count | Records |
|------|------:|---------|
| Waiting for the owner | 27 | [0018](0018-interactive-config-manager-frontend.md), [0025](0025-terminal-environment.md), [0030](0030-containers-and-local-services.md), [0037](0037-system-monitoring-diagnostics-device-software.md), [0040](0040-macos-home-layout-and-cleanup-policy.md), [0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md), [0050](0050-nixos-niri-home-layout.md), [0052](0052-sys-update-download-build-progress.md), [0054](0054-linux-memory-pressure-and-workload-isolation.md), [0062](0062-linux-system-wide-text-expansion.md), [0069](0069-workstation-resource-health-and-rollout.md), [0071](0071-office-suites-by-profile.md), [0072](0072-luks-trim-on-encrypted-disks.md), [0075](0075-nix-binary-caches-and-trust.md), [0076](0076-dependency-update-ownership.md), [0077](0077-published-install-images.md), [0078](0078-one-owner-per-binary.md), [0081](0081-autostart-apps-and-services.md), [0084](0084-logs-on-nixos-and-niri.md), [0086](0086-backup-scope-verification-and-recovery.md), [0087](0087-interactive-nix-build-output.md), [0093](0093-length-of-a-decision-record.md), [0095](0095-windows-setup-named-replacements.md), [0096](0096-operational-command-implementation-language.md), [0098](0098-tools-taken-from-other-public-setups.md), [0099](0099-laptop-power-and-battery.md), [0100](0100-printing-and-scanning.md) |
| Waiting for a check or trial | 37 | [0001](0001-wsl2-base-nixos-wsl.md), [0003](0003-docker-on-wsl-one-engine-in-nixos.md), [0004](0004-tailscale-on-windows-only.md), [0005](0005-commit-tooling-first-hooks-everywhere.md), [0007](0007-safety-net-restore-points-and-pinned-downloads.md), [0008](0008-git-editor-per-host-profile.md), [0012](0012-desktop-compositor-gnome-niri-hyprland.md), [0013](0013-desktop-shell-bar-notifications-trial.md), [0016](0016-native-windows-claude-status-line.md), [0017](0017-interactive-shell-fish-or-zsh.md), [0022](0022-browsers.md), [0026](0026-editors-and-ides.md), [0028](0028-files.md), [0029](0029-networking-and-remote-access.md), [0043](0043-windows-winget-app-manifests.md), [0044](0044-windows-taskbar-pins-script.md), [0047](0047-gnome-dependency-retirement-and-wayland-components.md), [0048](0048-niri-launcher-vscode-project-workflows.md), [0049](0049-niri-safest-staged-installation-order.md), [0051](0051-nixos-ext4-vs-btrfs.md), [0053](0053-agent-aware-terminal-workspaces-herdr.md), [0057](0057-wayland-screenshots-and-image-editing.md), [0058](0058-linux-document-and-pdf-productivity.md), [0061](0061-linux-cloud-storage-transfer-and-recovery.md), [0064](0064-niri-resource-monitoring.md), [0065](0065-nix-package-discovery.md), [0066](0066-immutable-nix-verification.md), [0067](0067-reproducible-nix-bootstrap.md), [0068](0068-heavy-job-slice-and-queue.md), [0070](0070-desktop-resource-health-display.md), [0073](0073-partial-sys-update-runs.md), [0079](0079-file-managers-by-platform.md), [0080](0080-linux-secret-service.md), [0088](0088-nix-build-and-update-performance.md), [0089](0089-nvidia-driver-on-the-gnome-desktop.md), [0091](0091-windows-fish-terminal-script.md), [0094](0094-how-much-to-check-and-test.md) |
| Platform: linux | 73 | [0005](0005-commit-tooling-first-hooks-everywhere.md), [0006](0006-ai-clis-claude-code-and-codex.md), [0008](0008-git-editor-per-host-profile.md), [0009](0009-two-machines-one-history.md), [0010](0010-cross-os-settings-inventory-first.md), [0012](0012-desktop-compositor-gnome-niri-hyprland.md), [0013](0013-desktop-shell-bar-notifications-trial.md), [0014](0014-tool-stack-recap.md), [0017](0017-interactive-shell-fish-or-zsh.md), [0018](0018-interactive-config-manager-frontend.md), [0019](0019-platform-scope-linux-macos-wsl2-first.md), [0021](0021-cross-platform-parity-and-profiles.md), [0022](0022-browsers.md), [0023](0023-password-managers-and-secrets-cli.md), [0024](0024-database-clients.md), [0025](0025-terminal-environment.md), [0026](0026-editors-and-ides.md), [0027](0027-launcher-clipboard-windows-input-macos-ux.md), [0028](0028-files.md), [0029](0029-networking-and-remote-access.md), [0030](0030-containers-and-local-services.md), [0031](0031-dev-runtimes-git-clients-api-client.md), [0032](0032-ai-clis-context-tools-and-desktop-apps.md), [0033](0033-communication-sync-notes-and-backup.md), [0036](0036-screenshots-media-images-and-pdf.md), [0037](0037-system-monitoring-diagnostics-device-software.md), [0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md), [0045](0045-niri-windows-like-desktop-shell-ux.md), [0046](0046-niri-desktop-installation-decision-register.md), [0047](0047-gnome-dependency-retirement-and-wayland-components.md), [0048](0048-niri-launcher-vscode-project-workflows.md), [0049](0049-niri-safest-staged-installation-order.md), [0052](0052-sys-update-download-build-progress.md), [0053](0053-agent-aware-terminal-workspaces-herdr.md), [0054](0054-linux-memory-pressure-and-workload-isolation.md), [0055](0055-linux-file-search-navigation-and-archives.md), [0056](0056-linux-disk-usage-and-storage-investigation.md), [0057](0057-wayland-screenshots-and-image-editing.md), [0058](0058-linux-document-and-pdf-productivity.md), [0059](0059-linux-system-resource-monitoring.md), [0060](0060-nix-package-discovery-and-on-demand-execution.md), [0061](0061-linux-cloud-storage-transfer-and-recovery.md), [0062](0062-linux-system-wide-text-expansion.md), [0064](0064-niri-resource-monitoring.md), [0065](0065-nix-package-discovery.md), [0066](0066-immutable-nix-verification.md), [0067](0067-reproducible-nix-bootstrap.md), [0068](0068-heavy-job-slice-and-queue.md), [0069](0069-workstation-resource-health-and-rollout.md), [0070](0070-desktop-resource-health-display.md), [0071](0071-office-suites-by-profile.md), [0073](0073-partial-sys-update-runs.md), [0074](0074-command-names-and-safe-defaults.md), [0075](0075-nix-binary-caches-and-trust.md), [0076](0076-dependency-update-ownership.md), [0078](0078-one-owner-per-binary.md), [0079](0079-file-managers-by-platform.md), [0080](0080-linux-secret-service.md), [0081](0081-autostart-apps-and-services.md), [0082](0082-new-tool-and-ticket-intake.md), [0083](0083-command-output-standard.md), [0084](0084-logs-on-nixos-and-niri.md), [0085](0085-tool-selection-and-retirement.md), [0086](0086-backup-scope-verification-and-recovery.md), [0087](0087-interactive-nix-build-output.md), [0088](0088-nix-build-and-update-performance.md), [0090](0090-decision-record-format.md), [0093](0093-length-of-a-decision-record.md), [0094](0094-how-much-to-check-and-test.md), [0096](0096-operational-command-implementation-language.md), [0098](0098-tools-taken-from-other-public-setups.md), [0099](0099-laptop-power-and-battery.md), [0100](0100-printing-and-scanning.md) |
| Platform: nixos | 83 | [0001](0001-wsl2-base-nixos-wsl.md), [0003](0003-docker-on-wsl-one-engine-in-nixos.md), [0005](0005-commit-tooling-first-hooks-everywhere.md), [0006](0006-ai-clis-claude-code-and-codex.md), [0007](0007-safety-net-restore-points-and-pinned-downloads.md), [0009](0009-two-machines-one-history.md), [0010](0010-cross-os-settings-inventory-first.md), [0012](0012-desktop-compositor-gnome-niri-hyprland.md), [0013](0013-desktop-shell-bar-notifications-trial.md), [0014](0014-tool-stack-recap.md), [0015](0015-wsl-distro-selection-nixos-or-ubuntu.md), [0017](0017-interactive-shell-fish-or-zsh.md), [0019](0019-platform-scope-linux-macos-wsl2-first.md), [0021](0021-cross-platform-parity-and-profiles.md), [0022](0022-browsers.md), [0023](0023-password-managers-and-secrets-cli.md), [0024](0024-database-clients.md), [0025](0025-terminal-environment.md), [0026](0026-editors-and-ides.md), [0027](0027-launcher-clipboard-windows-input-macos-ux.md), [0028](0028-files.md), [0029](0029-networking-and-remote-access.md), [0030](0030-containers-and-local-services.md), [0031](0031-dev-runtimes-git-clients-api-client.md), [0032](0032-ai-clis-context-tools-and-desktop-apps.md), [0033](0033-communication-sync-notes-and-backup.md), [0036](0036-screenshots-media-images-and-pdf.md), [0037](0037-system-monitoring-diagnostics-device-software.md), [0038](0038-disko-nixos-anywhere-fresh-hosts.md), [0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md), [0045](0045-niri-windows-like-desktop-shell-ux.md), [0046](0046-niri-desktop-installation-decision-register.md), [0047](0047-gnome-dependency-retirement-and-wayland-components.md), [0048](0048-niri-launcher-vscode-project-workflows.md), [0049](0049-niri-safest-staged-installation-order.md), [0050](0050-nixos-niri-home-layout.md), [0051](0051-nixos-ext4-vs-btrfs.md), [0052](0052-sys-update-download-build-progress.md), [0053](0053-agent-aware-terminal-workspaces-herdr.md), [0054](0054-linux-memory-pressure-and-workload-isolation.md), [0055](0055-linux-file-search-navigation-and-archives.md), [0056](0056-linux-disk-usage-and-storage-investigation.md), [0057](0057-wayland-screenshots-and-image-editing.md), [0058](0058-linux-document-and-pdf-productivity.md), [0059](0059-linux-system-resource-monitoring.md), [0060](0060-nix-package-discovery-and-on-demand-execution.md), [0061](0061-linux-cloud-storage-transfer-and-recovery.md), [0062](0062-linux-system-wide-text-expansion.md), [0063](0063-nixos-recovery-retention.md), [0064](0064-niri-resource-monitoring.md), [0065](0065-nix-package-discovery.md), [0066](0066-immutable-nix-verification.md), [0068](0068-heavy-job-slice-and-queue.md), [0069](0069-workstation-resource-health-and-rollout.md), [0070](0070-desktop-resource-health-display.md), [0071](0071-office-suites-by-profile.md), [0072](0072-luks-trim-on-encrypted-disks.md), [0073](0073-partial-sys-update-runs.md), [0074](0074-command-names-and-safe-defaults.md), [0075](0075-nix-binary-caches-and-trust.md), [0076](0076-dependency-update-ownership.md), [0077](0077-published-install-images.md), [0078](0078-one-owner-per-binary.md), [0079](0079-file-managers-by-platform.md), [0080](0080-linux-secret-service.md), [0081](0081-autostart-apps-and-services.md), [0082](0082-new-tool-and-ticket-intake.md), [0083](0083-command-output-standard.md), [0084](0084-logs-on-nixos-and-niri.md), [0085](0085-tool-selection-and-retirement.md), [0086](0086-backup-scope-verification-and-recovery.md), [0087](0087-interactive-nix-build-output.md), [0088](0088-nix-build-and-update-performance.md), [0089](0089-nvidia-driver-on-the-gnome-desktop.md), [0090](0090-decision-record-format.md), [0092](0092-nixos-system-configuration-owner.md), [0093](0093-length-of-a-decision-record.md), [0094](0094-how-much-to-check-and-test.md), [0096](0096-operational-command-implementation-language.md), [0097](0097-wsl2-runs-nixos-only.md), [0098](0098-tools-taken-from-other-public-setups.md), [0099](0099-laptop-power-and-battery.md), [0100](0100-printing-and-scanning.md) |
| Platform: macos | 48 | [0005](0005-commit-tooling-first-hooks-everywhere.md), [0008](0008-git-editor-per-host-profile.md), [0009](0009-two-machines-one-history.md), [0010](0010-cross-os-settings-inventory-first.md), [0014](0014-tool-stack-recap.md), [0017](0017-interactive-shell-fish-or-zsh.md), [0018](0018-interactive-config-manager-frontend.md), [0019](0019-platform-scope-linux-macos-wsl2-first.md), [0021](0021-cross-platform-parity-and-profiles.md), [0022](0022-browsers.md), [0023](0023-password-managers-and-secrets-cli.md), [0024](0024-database-clients.md), [0025](0025-terminal-environment.md), [0026](0026-editors-and-ides.md), [0027](0027-launcher-clipboard-windows-input-macos-ux.md), [0028](0028-files.md), [0029](0029-networking-and-remote-access.md), [0030](0030-containers-and-local-services.md), [0031](0031-dev-runtimes-git-clients-api-client.md), [0032](0032-ai-clis-context-tools-and-desktop-apps.md), [0033](0033-communication-sync-notes-and-backup.md), [0036](0036-screenshots-media-images-and-pdf.md), [0037](0037-system-monitoring-diagnostics-device-software.md), [0040](0040-macos-home-layout-and-cleanup-policy.md), [0052](0052-sys-update-download-build-progress.md), [0053](0053-agent-aware-terminal-workspaces-herdr.md), [0066](0066-immutable-nix-verification.md), [0067](0067-reproducible-nix-bootstrap.md), [0069](0069-workstation-resource-health-and-rollout.md), [0070](0070-desktop-resource-health-display.md), [0071](0071-office-suites-by-profile.md), [0073](0073-partial-sys-update-runs.md), [0074](0074-command-names-and-safe-defaults.md), [0075](0075-nix-binary-caches-and-trust.md), [0076](0076-dependency-update-ownership.md), [0078](0078-one-owner-per-binary.md), [0079](0079-file-managers-by-platform.md), [0081](0081-autostart-apps-and-services.md), [0082](0082-new-tool-and-ticket-intake.md), [0083](0083-command-output-standard.md), [0085](0085-tool-selection-and-retirement.md), [0086](0086-backup-scope-verification-and-recovery.md), [0087](0087-interactive-nix-build-output.md), [0088](0088-nix-build-and-update-performance.md), [0090](0090-decision-record-format.md), [0093](0093-length-of-a-decision-record.md), [0094](0094-how-much-to-check-and-test.md), [0096](0096-operational-command-implementation-language.md) |
| Platform: wsl | 54 | [0001](0001-wsl2-base-nixos-wsl.md), [0002](0002-windows-provisioning-bootstrap-winget.md), [0003](0003-docker-on-wsl-one-engine-in-nixos.md), [0004](0004-tailscale-on-windows-only.md), [0005](0005-commit-tooling-first-hooks-everywhere.md), [0006](0006-ai-clis-claude-code-and-codex.md), [0007](0007-safety-net-restore-points-and-pinned-downloads.md), [0008](0008-git-editor-per-host-profile.md), [0009](0009-two-machines-one-history.md), [0010](0010-cross-os-settings-inventory-first.md), [0014](0014-tool-stack-recap.md), [0015](0015-wsl-distro-selection-nixos-or-ubuntu.md), [0017](0017-interactive-shell-fish-or-zsh.md), [0019](0019-platform-scope-linux-macos-wsl2-first.md), [0021](0021-cross-platform-parity-and-profiles.md), [0022](0022-browsers.md), [0023](0023-password-managers-and-secrets-cli.md), [0024](0024-database-clients.md), [0025](0025-terminal-environment.md), [0026](0026-editors-and-ides.md), [0027](0027-launcher-clipboard-windows-input-macos-ux.md), [0028](0028-files.md), [0029](0029-networking-and-remote-access.md), [0030](0030-containers-and-local-services.md), [0031](0031-dev-runtimes-git-clients-api-client.md), [0032](0032-ai-clis-context-tools-and-desktop-apps.md), [0033](0033-communication-sync-notes-and-backup.md), [0036](0036-screenshots-media-images-and-pdf.md), [0037](0037-system-monitoring-diagnostics-device-software.md), [0042](0042-wsl-ubuntu-on-corporate-machines.md), [0052](0052-sys-update-download-build-progress.md), [0053](0053-agent-aware-terminal-workspaces-herdr.md), [0066](0066-immutable-nix-verification.md), [0067](0067-reproducible-nix-bootstrap.md), [0071](0071-office-suites-by-profile.md), [0073](0073-partial-sys-update-runs.md), [0074](0074-command-names-and-safe-defaults.md), [0075](0075-nix-binary-caches-and-trust.md), [0076](0076-dependency-update-ownership.md), [0077](0077-published-install-images.md), [0078](0078-one-owner-per-binary.md), [0079](0079-file-managers-by-platform.md), [0082](0082-new-tool-and-ticket-intake.md), [0083](0083-command-output-standard.md), [0085](0085-tool-selection-and-retirement.md), [0086](0086-backup-scope-verification-and-recovery.md), [0087](0087-interactive-nix-build-output.md), [0088](0088-nix-build-and-update-performance.md), [0090](0090-decision-record-format.md), [0092](0092-nixos-system-configuration-owner.md), [0093](0093-length-of-a-decision-record.md), [0094](0094-how-much-to-check-and-test.md), [0096](0096-operational-command-implementation-language.md), [0097](0097-wsl2-runs-nixos-only.md) |
| Platform: windows | 33 | [0002](0002-windows-provisioning-bootstrap-winget.md), [0004](0004-tailscale-on-windows-only.md), [0005](0005-commit-tooling-first-hooks-everywhere.md), [0007](0007-safety-net-restore-points-and-pinned-downloads.md), [0010](0010-cross-os-settings-inventory-first.md), [0011](0011-windows-edition-and-apps.md), [0016](0016-native-windows-claude-status-line.md), [0019](0019-platform-scope-linux-macos-wsl2-first.md), [0020](0020-windows-safe-settings-snapshot-first.md), [0021](0021-cross-platform-parity-and-profiles.md), [0022](0022-browsers.md), [0023](0023-password-managers-and-secrets-cli.md), [0024](0024-database-clients.md), [0025](0025-terminal-environment.md), [0026](0026-editors-and-ides.md), [0027](0027-launcher-clipboard-windows-input-macos-ux.md), [0028](0028-files.md), [0029](0029-networking-and-remote-access.md), [0030](0030-containers-and-local-services.md), [0031](0031-dev-runtimes-git-clients-api-client.md), [0032](0032-ai-clis-context-tools-and-desktop-apps.md), [0033](0033-communication-sync-notes-and-backup.md), [0034](0034-nvidia-3d-settings-as-code.md), [0035](0035-windows-telemetry-reduction.md), [0036](0036-screenshots-media-images-and-pdf.md), [0037](0037-system-monitoring-diagnostics-device-software.md), [0039](0039-windows-work-password-manager.md), [0043](0043-windows-winget-app-manifests.md), [0044](0044-windows-taskbar-pins-script.md), [0071](0071-office-suites-by-profile.md), [0079](0079-file-managers-by-platform.md), [0091](0091-windows-fish-terminal-script.md), [0095](0095-windows-setup-named-replacements.md) |
| Status: `accepted` | 4 | [0090](0090-decision-record-format.md), [0091](0091-windows-fish-terminal-script.md), [0092](0092-nixos-system-configuration-owner.md), [0097](0097-wsl2-runs-nixos-only.md) |
| Status: `decided` | 8 | [0002](0002-windows-provisioning-bootstrap-winget.md), [0005](0005-commit-tooling-first-hooks-everywhere.md), [0007](0007-safety-net-restore-points-and-pinned-downloads.md), [0009](0009-two-machines-one-history.md), [0010](0010-cross-os-settings-inventory-first.md), [0014](0014-tool-stack-recap.md), [0019](0019-platform-scope-linux-macos-wsl2-first.md), [0056](0056-linux-disk-usage-and-storage-investigation.md) |
| Status: `decided-unverified` | 20 | [0001](0001-wsl2-base-nixos-wsl.md), [0003](0003-docker-on-wsl-one-engine-in-nixos.md), [0004](0004-tailscale-on-windows-only.md), [0006](0006-ai-clis-claude-code-and-codex.md), [0008](0008-git-editor-per-host-profile.md), [0013](0013-desktop-shell-bar-notifications-trial.md), [0016](0016-native-windows-claude-status-line.md), [0020](0020-windows-safe-settings-snapshot-first.md), [0034](0034-nvidia-3d-settings-as-code.md), [0035](0035-windows-telemetry-reduction.md), [0038](0038-disko-nixos-anywhere-fresh-hosts.md), [0039](0039-windows-work-password-manager.md), [0043](0043-windows-winget-app-manifests.md), [0044](0044-windows-taskbar-pins-script.md), [0049](0049-niri-safest-staged-installation-order.md), [0051](0051-nixos-ext4-vs-btrfs.md), [0063](0063-nixos-recovery-retention.md), [0066](0066-immutable-nix-verification.md), [0067](0067-reproducible-nix-bootstrap.md), [0068](0068-heavy-job-slice-and-queue.md) |
| Status: `partly-decided` | 24 | [0011](0011-windows-edition-and-apps.md), [0012](0012-desktop-compositor-gnome-niri-hyprland.md), [0021](0021-cross-platform-parity-and-profiles.md), [0022](0022-browsers.md), [0023](0023-password-managers-and-secrets-cli.md), [0024](0024-database-clients.md), [0026](0026-editors-and-ides.md), [0027](0027-launcher-clipboard-windows-input-macos-ux.md), [0028](0028-files.md), [0029](0029-networking-and-remote-access.md), [0031](0031-dev-runtimes-git-clients-api-client.md), [0032](0032-ai-clis-context-tools-and-desktop-apps.md), [0033](0033-communication-sync-notes-and-backup.md), [0036](0036-screenshots-media-images-and-pdf.md), [0046](0046-niri-desktop-installation-decision-register.md), [0047](0047-gnome-dependency-retirement-and-wayland-components.md), [0048](0048-niri-launcher-vscode-project-workflows.md), [0055](0055-linux-file-search-navigation-and-archives.md), [0064](0064-niri-resource-monitoring.md), [0074](0074-command-names-and-safe-defaults.md), [0079](0079-file-managers-by-platform.md), [0082](0082-new-tool-and-ticket-intake.md), [0083](0083-command-output-standard.md), [0085](0085-tool-selection-and-retirement.md) |
| Status: `proposed` | 36 | [0018](0018-interactive-config-manager-frontend.md), [0025](0025-terminal-environment.md), [0030](0030-containers-and-local-services.md), [0037](0037-system-monitoring-diagnostics-device-software.md), [0040](0040-macos-home-layout-and-cleanup-policy.md), [0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md), [0050](0050-nixos-niri-home-layout.md), [0052](0052-sys-update-download-build-progress.md), [0054](0054-linux-memory-pressure-and-workload-isolation.md), [0057](0057-wayland-screenshots-and-image-editing.md), [0058](0058-linux-document-and-pdf-productivity.md), [0061](0061-linux-cloud-storage-transfer-and-recovery.md), [0062](0062-linux-system-wide-text-expansion.md), [0065](0065-nix-package-discovery.md), [0069](0069-workstation-resource-health-and-rollout.md), [0070](0070-desktop-resource-health-display.md), [0071](0071-office-suites-by-profile.md), [0072](0072-luks-trim-on-encrypted-disks.md), [0073](0073-partial-sys-update-runs.md), [0075](0075-nix-binary-caches-and-trust.md), [0076](0076-dependency-update-ownership.md), [0077](0077-published-install-images.md), [0078](0078-one-owner-per-binary.md), [0080](0080-linux-secret-service.md), [0081](0081-autostart-apps-and-services.md), [0084](0084-logs-on-nixos-and-niri.md), [0086](0086-backup-scope-verification-and-recovery.md), [0087](0087-interactive-nix-build-output.md), [0088](0088-nix-build-and-update-performance.md), [0093](0093-length-of-a-decision-record.md), [0094](0094-how-much-to-check-and-test.md), [0095](0095-windows-setup-named-replacements.md), [0096](0096-operational-command-implementation-language.md), [0098](0098-tools-taken-from-other-public-setups.md), [0099](0099-laptop-power-and-battery.md), [0100](0100-printing-and-scanning.md) |
| Status: `superseded` | 5 | [0015](0015-wsl-distro-selection-nixos-or-ubuntu.md), [0042](0042-wsl-ubuntu-on-corporate-machines.md), [0045](0045-niri-windows-like-desktop-shell-ux.md), [0059](0059-linux-system-resource-monitoring.md), [0060](0060-nix-package-discovery-and-on-demand-execution.md) |
| Status: `trial` | 3 | [0017](0017-interactive-shell-fish-or-zsh.md), [0053](0053-agent-aware-terminal-workspaces-herdr.md), [0089](0089-nvidia-driver-on-the-gnome-desktop.md) |

<!-- end generated -->

## Before writing a new ADR

For a new tool, follow [choosing, keeping and dropping tools](../../../.claude/rules/tools.md), then answer the [intake questions](../../../.claude/rules/intake.md).

1. Decide whether you need one. Write a record for a choice that is costly to undo, sets a lasting rule, moves a boundary or owner, touches security, privacy, recovery or data, or changes an accepted record. For anything else a ticket, a catalogue row or the setting itself is enough.
2. Search the front matter for overlap: `grep -l "windows" docs/architecture/decisions/0*.md`, or grep the `platforms:`, `permits:`, `forbids:` and `areas:`/`tags:` lines for your keywords. What is only proposed is in `areas` or `tags`, never in `permits`.
3. Read every related ADR found, and check whether yours amends or supersedes one.
4. Copy the [template](adr-template.md). Add one line to [delivery-state.tsv](delivery-state.tsv), then run `python3 ops/adr-index.py --write`. Never edit the lists above by hand.
5. Run `python3 ops/check-adr-layout.py`. It checks the parts, the approval link and the links between records.
6. An ADR numbered above 19 with the `windows` platform must cite ADR-0019 in `amends` or `related`, and needs an explicit owner decision. Earlier ADRs are not retro-required to cite ADR-0019 unless it amends them.

## Frontmatter

Every ADR starts with a YAML block. Version 1 records also carry the [common documentation fields](../../shared/operations/documentation-maintenance.md#front-matter) and a "Status: ... · Date: ..." line that repeats the status.

| Key | Version 2 | Meaning |
|-----|:--------:|---------|
| `adr` | yes | Integer equal to the filename number |
| `format` | yes | `2`. Records up to ADR-0089 may leave it out |
| `status` | yes | One of the [status values](#what-the-labels-mean); a `superseded` ADR also needs `superseded_by` |
| `date` | yes | The day the record was first written |
| `platforms` | yes | Closed set: `linux`, `nixos`, `macos`, `wsl`, `windows`, `cross` |
| `domain` | yes, also in version 1 | The main responsibility: one of the group names above |
| `decided_on`, `approval` (`by`, `ref`) | when accepted or rejected | The day, the person and a link to the exact words |
| `documentation` | yes | `schema_version`, `id` (`ADR-0090`), `kind: adr` and `summary`, the answer shown in the index |
| `amends`, `supersedes`, `superseded_by` | when they apply | Lists of ADR numbers (no leading zeros); each must exist. Version 1 needs them, even as `[]` |
| `retired_on`, `retirement_ref` | when retired | The day, and a link to that decision |
| `tags` | optional | Search words. Reuse existing ones. Version 1 calls them `areas` |
| `permits` | optional | Keywords for what the owner approved; the check refuses them without a linked approval. Proposed things go in `tags` |
| `forbids` | optional | Keywords for what the ADR rules out (ruled out, not merely deferred) |
| `related` | optional | Ticket ids or related ADR numbers (e.g. T-0047, 19) |

## Layout and split rules

- One decision per ADR. Split a record when its parts have different platforms, owners or approval dates. Extend the existing record when only a candidate or evidence is new. A different choice gets a new record.
- A second ADR on the same topic must state how it differs, or supersede the first. Move anything unique into the newer record and keep the older one as history.
- Name the subject, not the tool that won: a plain title of about nine words, topic first. Keep the file name when a title changes, so links stay valid.
- Version 2 needs four sections: Decision, Context and decision drivers, Options and rationale, Consequences. Add Confirmation, Open questions and revisit triggers, and References only when they apply.
- Keep test logs, runbooks and long candidate research in the ticket's `evidence/`, `docs/platforms/` or `docs/research/`.
- All records stay in this one folder. The groups come from `domain`, so a record never has to move.
- Version 1 records keep their own section order until their content changes. Their title line is `# ADR-NNNN: Title`, and the next line starts `Status: <status>`.

### Shared rubric for tool comparisons

Optional. Use it only when a choice is hard to undo and the options are close. For most tools, a short table of facts marked measured, documented or unknown is better than a score.

| Dimension | Weight |
| --- | ---: |
| Functional completeness | 25% |
| Reliability and safety | 25% |
| NixOS/Niri compatibility | 20% |
| Resource efficiency | 10% |
| Usability and workflow gain | 10% |
| Maintenance and reproducibility | 10% |

Scale: 0 = unusable, 50 = major gaps, 80 = good fit, 100 = strongest fit for the host. Weighted score = sum(weight × dimension score / 100). Unknown dimensions stay unknown. P0 failure overrides scores. Compare only like-for-like responsibilities. A gap of five points or less, overlapping uncertainty or unknown critical requirements means trial/owner choice. Prefer fewer services and less migration risk if tied.

### Checklist before a comparison draft is decided

- Reconcile actual host package/service inventory with shared and staged declarations.
- Verify exact upstream release, licence, maintenance/security status, documented features and pinned nixpkgs build for every candidate; record sources.
- Where the rubric is worth it, complete weighted per-candidate matrices with evidence and measurements. Confirm a leader where justified; otherwise present trials or tied choices to owner.
- Run bounded VM/fixture checks, record tested versions, commands, results, failures, resource costs and rollback. Do not mutate physical host or real data under this ADR alone.
- Confirm one owner per package/config, profile scope and measured closure; reconcile catalog and central Niri decision register after selection.
- Obtain owner decision, then update the record and rebuild the index; separately authorise implementation.

## Statuses

The allowed values and their meaning are under [What the labels mean](#what-the-labels-mean). In a version 1 record, change the frontmatter `status`, `documentation.status` and the Status line together, then run `python3 ops/adr-index.py --write`.

## Layers

```mermaid
flowchart TD
  W["Windows host (bootstrap, winget, Tailscale)"] --> L["WSL2 / NixOS-WSL"]
  L --> S["System layer (sys-setup, /etc/nixos, Docker)"]
  S --> U["User layer (Home Manager, chezmoi, mise)"]
  U --> T["Tools (CLIs, hooks, AI CLIs)"]
```

The NixOS desktop uses the same system, user and tools layers without the two top boxes.

## Legacy records

The migration decisions record of 2026-05 (removed; in Git history) is the earlier record. Its "primary host: wsl" row is stale.
