---
adr: 33
title: "Communication, sync, notes and backup: Kopia plus Time Machine"
status: partly-decided
date: 2026-11-16
platforms: [cross, windows]
areas: [communication, sync, notes, backup, tool-selection]
permits: [kopia-backup, time-machine-macos]
forbids: []
amends: [11]
supersedes: []
superseded_by: []
related: [19, 20, 21, 38, 46, 47, T-0041, T-0042]
documentation:
  schema_version: 1
  id: ADR-0033
  kind: adr
  status: partly-decided
  summary: "Communication, sync, notes and backup: Kopia plus Time Machine"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0033: Communication, sync, notes and backup: Kopia plus Time Machine
Status: partly-decided (the backup choice is decided-unverified, owner 2026-11-16; the other rows are proposed; nothing here is built) · Date: 2026-11-16 · Amends: ADR-0011 (Telegram narrowed to P; the Syncthing deferral reversed; the T-0042 Q8 items for Vesktop, Slack and Zoom resolved) · Sources: tool-selection design round 3

Amended by ADR-0051 (2026-12-05): the experimental Btrfs profile passed local file recovery from its read-only home snapshots in a disposable guest. Kopia remains the independent backup. The restore of representative personal data from the intended repository is still an owner gate in [T-0066](../../work/active/T-0066-btrfs-niri-storage/ticket.md#7-recovery-and-failure-containment-p0).

**Laptop delivery · 23 November 2026 · 50% (2/4) · P0 before data · high complexity.** Kopia selected and packaged. Same-filesystem fixture restored. Restore from intended repository onto independent media, then verify owner access to recovered data. Enable personal sync after recovery and account enrolment. [Decision progress and evidence](0046-niri-desktop-installation-decision-register.md#laptop-delivery-by-decision)

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). Teams and Outlook on Windows are ADR-0020's.

## Owner decision (2026-11-16, quoted)
- O4, backup: "Kopia + Time Machine".

## Decision
One status per row.

| App | L / M / Win | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Backup | Kopia on every OS; Time Machine on macOS (OS, built in) as well. A synced kdbx is not a backup. Target and schedule not decided | restic | P; W: employer | DU | Deferred |
| Telegram, Vesktop (discard Discord) | today, in the personal gate (`nix/modules/home/gui.nix`, the `myConfig.profile == "personal"` block) / needs a T-0042 group (personalChat; Q2/Q9) / manual | Signal; Discord; web | P | Pr | Record; Deferred (M); Manual |
| Signal | add to the personal gate (changes the linux-desktop derivation) / needs a group / manual | none | P | Pr | Deferred; Manual |
| Teams, Outlook, Windows | owned by ADR-0020 (W only) | Slack | W | see ADR-0020 (DU) | ADR-0020 |
| Teams, Outlook, Linux and macOS | workComms, offered and off by default (Q4, AC-N6). Teams on Linux: PWA (Q5) | Slack | W | Pr | Deferred |
| Slack, Zoom | workComms, off by default; on Windows W, by hand per employer | PWA | W | Pr | Deferred; Manual |
| Syncthing | Home Manager service (today) / needs a group (personalSync) / Syncthing plus Syncthing Tray (unverified) | SyncTrayzor; Nextcloud | P | Pr | Record; Deferred; Manual |
| LocalSend | today / cask today, on the W host: a suspect (LAN listener), kept as is per ADR-0021 P4 / manual | KDE Connect; Warpinator | P target | Pr | Record; removal from W deferred |
| Notes | Obsidian everywhere | Logseq; Joplin; Notesnook | P+W | Pr | Record |
| Granola | ungrouped cask on the W macOS host today. A suspect (it records meetings): in W only with employer consent. Moving it to P needs a T-0042 group | none | P; W with consent | Pr | Record |

## Consequences
- Nothing is installed by this ADR. kopia 0.23.1 exists in nixpkgs for Linux and darwin (verified); kopia-ui is Linux-only, so a macOS GUI would need a cask.


## Niri migration backup tool comparison (2026-11-22)

**Do not silently replace the existing owner-selected Kopia recommendation with restic.** [ADR-0046](0046-niri-desktop-installation-decision-register.md) G13 and [ADR-0038](0038-disko-nixos-anywhere-fresh-hosts.md) G01 require a **real restored-data test**, not a backup-app popularity verdict.

| Backup option | Pros for two NixOS PCs | Cons / open conditions | Status |
|---|---|---|---|
| **Kopia** (existing ADR choice) | Encryption, snapshots, retention, GUI/CLI, cross-platform; aligns existing backup policy | Repo/storage and restore keys still need configuring; a GUI is not proof of tested recovery | **Existing selected intent, not verified deployed** |
| **restic** | Mature CLI, many backends, scripted encrypted backups and straightforward unattended runs | CLI/GUI convenience and configuration policy differ; switching would reverse a recorded owner choice, though no Kopia repository exists yet to migrate | **Strong comparison candidate only** |
| **BorgBackup** | Efficient deduplicated archives, mature retention and integrity tooling | Storage transport/repository coupling; additional backup stack to maintain | Alternate |
| **Btrfs snapshots** | Local recovery of files from Btrfs snapshots | Same-disk recovery only; ADR-0051 selects Btrfs for future Niri installations | Complementary to independent Kopia backup |

**P0:** capture and restore `$HOME`, projects, KeePassXC database, browser/app settings and `/etc/nixos` **without leaking secrets into the repo**; separately recover bootloader/EFI, disk encryption keys and previous NixOS generation. Review restore time and off-device copies. The strongest available option is whichever meets this evidence with least extra management; only then amend the previous selection.

### Proposed follow-up: ADR-0061 (2026-12-08)

[ADR-0061](0061-linux-cloud-storage-transfer-and-recovery.md) records an unfinished comparison draft. Existing owner decisions and validation requirements stay in force; complete that ADR before implementation.

### Proposed backup command follow-up (2026-12-22)

- **P0** Keep the independent restore gate in
  [T-0066](../../work/active/T-0066-btrfs-niri-storage/ticket.md#7-recovery-and-failure-containment-p0)
  before relying on the destination for personal data. Record recovery of
  representative data from the intended Kopia repository onto independent
  media.
- **P1** In [T-0020](../../work/active/T-0020-mise-tasks/ticket.md#prioritised-command-improvements),
  make the managed-dotfile snapshot, the update rollback, and the
  independent backup/restore procedure findable from the command guide.
  Start with the existing tools and a disposable restore example. A copy
  into an explicit unused destination is the first restore path. Give
  each operation a clear source, scope and destination.
- **P2** Consider a thin snapshot entry point only if the walkthrough
  shows repeated friction. Reuse `ops/snapshot-home.sh`, its manifest and
  `DOTFILES_SNAPSHOT_ROOT`. Use the backend's own controls for off-device
  backup and restoration.
