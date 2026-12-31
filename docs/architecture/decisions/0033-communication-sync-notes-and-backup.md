---
adr: 33
title: "Communication, sync, notes and backup: Kopia plus Time Machine"
status: partly-decided
date: 2026-11-16
platforms: [cross, windows]
domain: applications
areas: [communication, sync, notes, backup, tool-selection]
permits: [kopia-backup, time-machine-macos]
forbids: []
amends: [11]
supersedes: []
superseded_by: []
related: [19, 20, 21, 38, 46, 47, 86, T-0041, T-0042, T-0089]
documentation:
  schema_version: 1
  id: ADR-0033
  kind: adr
  status: partly-decided
  summary: "Kopia plus Time Machine for backup; chat, sync and notes as recorded"
  review:
    approval_ref: "#owner-decision-2026-11-16-quoted"
    summary_by: agent
---

# ADR-0033: Communication, sync, notes and backup: Kopia plus Time Machine
Status: partly-decided (the backup choice is decided-unverified, owner 2026-11-16; LocalSend and Granola 2026-12-22; the other rows are proposed) · Date: 2026-11-16 · Amends: ADR-0011 (Telegram narrowed to P; the Syncthing deferral reversed; the T-0042 Q8 items for Vesktop, Slack and Zoom resolved) · Sources: tool-selection design round 3

**Decision:** back up with Kopia, and with Time Machine as well on macOS. LocalSend and Granola are personal only.

**Why:** Kopia encrypts, keeps history and works on every system, so one tool covers all of them.

**Still open:** Kopia is installed on `linux-niri`, but there is no schedule and no lasting backup yet. A first copy was restored and compared on 2026-12-26, and a capture of 46 sources was checked and restored on 2026-12-29 ([T-0080](../../work/active/T-0080-backup-and-restore-proof/ticket.md#linux-restore-test)). The owner named the first disk on 2026-12-30 ([answer 1](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)); it still has to be checked. [ADR-0086](0086-backup-scope-verification-and-recovery.md) owns what is saved, how it is proven and how to recover. The other apps in the table are proposed.

Amended by ADR-0051 (2026-12-05): the experimental Btrfs profile passed local file recovery from its read-only home snapshots in a disposable guest. Kopia remains the independent backup. The restore of representative personal data from the intended repository is still an owner gate in [T-0066](../../work/active/T-0066-btrfs-niri-storage/ticket.md#7-recovery-and-failure-containment-p0).

On December 30 the owner chose [LocalSend for phone transfers](../../work/active/T-0107-choose-one-tool-per-job/ticket.md#2-the-ten-close-calls-answered) on personal Niri. Start it when needed. [Receiving files](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md) still needs approval to open port 53317.

Progress on the laptop is in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision). Enable personal sync only after recovery and account enrolment.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). Teams and Outlook on Windows are ADR-0020's.

## Owner decision (2026-11-16, quoted)
- O4, backup: "Kopia + Time Machine".

The LocalSend and Granola choices of 2026-12-22 are recorded in [T-0089](../../work/active/T-0089-discard-review/ticket.md#decided-on-2026-12-22), without the owner's exact words.

## Decision
One status per row.

| App | L / M / Win | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Backup | Kopia on every OS; Time Machine on macOS (OS, built in) as well. A synced kdbx is not a backup. Target and schedule not decided | restic | P; W: employer | DU | Installed on `linux-niri`; not set up |
| Telegram, Vesktop (discard Discord) | today, in the personal gate (`nix/modules/home/gui.nix`, the `myConfig.profile == "personal"` block) / only where a Mac is used privately ([answer 26](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)) / manual | Signal; Discord; web | P | Pr | Record; Deferred (M); Manual |
| Signal | not installed: the owner has no job for it (2026-12-30, [answer 16](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)) | none | P | Pr | Not installed |
| Teams, Outlook, Windows | owned by ADR-0020 (W only) | Slack | W | see ADR-0020 (DU) | ADR-0020 |
| Teams, Outlook, Linux and macOS | workComms, offered and off by default (Q4, AC-N6). Teams on Linux: PWA (Q5) | Slack | W | Pr | Deferred |
| Slack, Zoom | workComms, off by default; on Windows W, by hand per employer | PWA | W | Pr | Deferred; Manual |
| Syncthing | Home Manager service (today) / needs a group (personalSync) / Syncthing plus Syncthing Tray (unverified) | SyncTrayzor; Nextcloud | P | Pr | Record; Deferred; Manual |
| LocalSend | personal profile / personal profile / manual. It listens on the local network | KDE Connect; Warpinator | P | DU | Built on Linux and macOS |
| Notes | Obsidian everywhere | Logseq; Joplin; Notesnook | P+W | Pr | Record |
| Granola | personal profile on macOS only, never on a work Mac: it records meetings | none | P | DU | Built |

## Consequences
- Nothing is installed by this ADR. kopia 0.23.1 exists in nixpkgs for Linux and darwin (verified); kopia-ui is Linux-only, so a macOS GUI would need a cask.


## Niri migration backup tool comparison (2026-11-22)

**Do not silently replace the existing owner-selected Kopia recommendation with restic.** [ADR-0046](0046-niri-desktop-installation-decision-register.md) G13 and [ADR-0038](0038-disko-nixos-anywhere-fresh-hosts.md) G01 require a **real restored-data test**, not a backup-app popularity verdict.

| Backup option | Pros for two NixOS PCs | Cons / open conditions | Status |
|---|---|---|---|
| **Kopia** (existing ADR choice) | Encryption, snapshots, retention, GUI/CLI, cross-platform; aligns existing backup policy | Repo/storage and restore keys still need configuring; a GUI is not proof of tested recovery | **Selected.** Real copies were made and restored on 2026-12-26 and 2026-12-29 (T-0080); no lasting backup yet |
| **restic** | Mature CLI, many backends, scripted encrypted backups and straightforward unattended runs | CLI/GUI convenience and configuration policy differ; switching would reverse a recorded owner choice, and Kopia repositories exist since 2026-12-26 | **Strong comparison candidate only** |
| **BorgBackup** | Efficient deduplicated archives, mature retention and integrity tooling | Storage transport/repository coupling; additional backup stack to maintain | Alternate |
| **Btrfs snapshots** | Local recovery of files from Btrfs snapshots | Same-disk recovery only; ADR-0051 selects Btrfs for future Niri installations | Complementary to independent Kopia backup |

**P0:** capture and restore `$HOME`, projects, KeePassXC database, browser/app settings and `/etc/nixos` **without leaking secrets into the repo**; separately recover bootloader/EFI, disk encryption keys and previous NixOS generation. Review restore time and off-device copies. The strongest available option is whichever meets this evidence with least extra management; only then amend the previous selection.

Cloud file copies are a separate question: [ADR-0061](0061-linux-cloud-storage-transfer-and-recovery.md). How to find the backup and restore commands is in [T-0020](../../work/archive/2026/T-0020-mise-tasks/ticket.md#prioritised-command-improvements).

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Accept the rows marked Pr (chat, meetings, sync and notes) as recorded? | Yes | They describe what is installed or done by hand today |
