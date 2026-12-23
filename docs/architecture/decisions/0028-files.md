---
adr: 28
title: "Disk usage, duplicate finders and archives by platform"
status: partly-decided
date: 2026-11-16
platforms: [cross, windows]
domain: applications
areas: [disk-usage, duplicates, archives, tool-selection]
permits: [grandperspective-exception, wiztree-personal-exception]
forbids: [automatic-duplicate-deletion]
amends: [11]
supersedes: []
superseded_by: []
related: [19, 21, 43, 55, 56, 79, T-0042]
documentation:
  schema_version: 1
  id: ADR-0028
  kind: adr
  status: partly-decided
  summary: "GrandPerspective and WizTree for disk usage; duplicates and archives by platform"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0028: Disk usage, duplicate finders and archives by platform
Status: partly-decided (the two disk-usage exceptions are decided-unverified, owner 2026-11-16; the other rows are proposed) · Date: 2026-11-16 · Amends: ADR-0011 (resolves the T-0042 Q8 7-Zip item) · Sources: tool-selection design round 3

**Decision:** GrandPerspective shows disk usage on macOS, and WizTree on personal Windows PCs.

**Why:** each is a native app that fills a named gap. WizTree is free for personal use only, so it is not allowed on work PCs.

**Still open:** the other rows are proposals. File managers are in [ADR-0079](0079-file-managers-by-platform.md).

**Built so far:** GrandPerspective is a macOS cask, and WizTree is in the personal Windows manifest, run by hand. No run on either system is recorded. QDirStat, dust, Czkawka and p7zip are declared on Linux ahead of the decision; the owner has not confirmed them.

Amended by ADR-0055, ADR-0056 and ADR-0079: ADR-0056 compares Linux disk usage tools, ADR-0055 compares Linux archive tools, and ADR-0079 holds file managers. ADR-0055 and ADR-0056 are proposals, so the rows below stand until they are decided.

**Laptop delivery · 23 November 2026 · 50% (2/4) · P1 · medium complexity.** GTK chooser selected. Double Commander and disk tools staged. Exercise graphical open and save, then test required file operations on the laptop. Keep alternative file managers optional until the required workflows pass. [Decision progress and evidence](0046-niri-desktop-installation-decision-register.md#laptop-delivery-by-decision)

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md).

## Owner decision (2026-11-16, quoted)
- O2: all native exceptions approved (here: GrandPerspective on macOS, WizTree on Windows personal).

## Decision
One status per row.

| Job | L / M / Win | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| File managers | see [ADR-0079](0079-file-managers-by-platform.md) | see ADR-0079 | P+W | Pr | see ADR-0079 |
| Disk usage, Linux | QDirStat and dust | compared in [ADR-0056](0056-linux-disk-usage-and-storage-investigation.md) | P+W | Pr | Record |
| Disk usage, macOS (Ex) | GrandPerspective and dust | DaisyDisk | P+W | DU | Record. Discard TreeSize |
| Disk usage, Windows P (Ex) | WizTree | WinDirStat | P | DU | In `home.json` ([ADR-0043](0043-windows-winget-app-manifests.md)), run by hand |
| Disk usage, Windows W | WinDirStat (GPL) | none | W | Pr | Manual |
| Duplicates | Czkawka / not added (untested, Q9) / on demand | dupeGuru | P | Pr | Record |
| Archives | p7zip on every host that imports `nix/modules/home/dev.nix`; `linux-niri` does not, so it has none / same / built-in extraction (unverified), NanaZip optional | PeaZip; 7-Zip; WinRAR (discard) | P+W | Pr | Record; Manual |

## R1 tests for the Ex rows
| Part | GrandPerspective (macOS) | WizTree (Windows, personal only) |
|---|---|---|
| (a) licence for that profile | free (GPL) | free for personal use only, so P only |
| (b) native or built in | native macOS app | native Windows app |
| (c) named gap against the parity pick | native and maintained; QDirStat's macOS build is a community port. If the only reason were the install owner this would be CM; the owner approved it as an exception, so it stays Ex | MFT scan speed |
| (d) dated row | 2026-11-16; replaced pick QDirStat; revisit when QDirStat has a maintained macOS build | 2026-11-16; replaced pick WinDirStat (a KDirStat-family tool like QDirStat); revisit if the licence changes or work use is needed |
| (e) owner approval | 2026-11-16 | 2026-11-16 |

## Consequences
- WizTree is not allowed on W (licence).

## Linux duplicate finders compared

Moved from ADR-0055 on 2026-12-22. A paper assessment, not a test. No tool here may delete files automatically.

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Czkawka/Krokiet](https://github.com/qarmin/czkawka) | Existing project, duplicate/similarity GUI. | The pinned `czkawka` package ships the `krokiet` GUI (`nix/modules/home/gui.nix`). | Keep. |
| [dupeGuru](https://dupeguru.voltaicideas.net/) | Graphical duplicate review. | No demonstrated advantage over existing workflow. | Defer. |
| [Fclones](https://github.com/pkolaczk/fclones) | CLI duplicate reports. | Not equivalent GUI. | Report-only comparator. |
| [rmlint](https://github.com/sahib/rmlint) | Scriptable redundancy detection. | Generated cleanup needs explicit approval. | Defer. |

## Niri file manager and portal comparison

Moved to [ADR-0079](0079-file-managers-by-platform.md).

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the proposed rows for WinDirStat on work PCs, Czkawka and p7zip? | Yes | Czkawka and p7zip are already installed. WinDirStat has no work-use limit. |
| Does `linux-niri` need p7zip? | Yes, or `ouch` if ADR-0055 picks it | It has no 7z tool today. |
