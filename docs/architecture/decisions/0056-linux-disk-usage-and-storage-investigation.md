---
adr: 56
title: "Linux disk usage tools"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
areas: [storage, diagnostics, disk-usage, cli]
permits: [read-only-storage-analysis, interactive-storage-investigation]
forbids: [automatic-file-deletion, automatic-nix-store-deletion, unmanaged-self-updates]
amends: [28, 37]
supersedes: []
superseded_by: []
related: [33, 38, 50, 51, 54]
documentation:
  schema_version: 1
  id: ADR-0056
  kind: adr
  status: proposed
  summary: "Linux disk usage tools"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0056: Linux disk usage tools
Status: proposed · Date: 2026-12-08

**Proposal:** keep QDirStat and dust, and install nothing new. When you want to look around interactively, start gdu once with `nix run nixpkgs#gdu -- --no-delete PATH`.

**Why:** dua, gdu and ncdu gave the same totals in under a second, and there is no weekly need for one. [ADR-0085](0085-tool-selection-and-retirement.md) installs a tool only for a weekly need.

**Still open:** the owner has approved nothing. Speed on a cold cache and Btrfs shared extents were not measured.

Amends ADR-0028 (Linux disk usage) and ADR-0037. This record owns the Linux comparison. ADR-0028 keeps macOS and Windows.

## Context and evidence

Dust is declared in cli.nix; QDirStat is the GUI baseline: installed on `linux-desktop`, and only in the optional app bundle for `linux-niri`; Niri includes SMART/NVMe diagnostics. Capacity incidents motivate investigation rather than automatic cleanup or filesystem changes.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0028](0028-files.md), [ADR-0037](0037-system-monitoring-diagnostics-device-software.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Directory investigation

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Dua](https://github.com/Byron/dua-cli) | Parallel interactive traversal; least memory. | No read-only option found. An unreadable folder shows only as "1 IO Error". | Not chosen. |
| [Gdu](https://github.com/dundee/gdu) | `--no-delete`, and it names the folder it could not read. | About twice the memory of dua. | Run on demand. |
| [ncdu](https://dev.yorhel.nl/ncdu) | Established; has a read-only mode (`-r`, not tested). | Not faster than `du` here. | Second choice. |
| [Dust](https://github.com/bootandy/dust) | Existing quick size overview. | Not a full interactive investigator. | Retain. |

### Filesystem capacity

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Duf](https://github.com/muesli/duf) | Readable filters, inode reports and JSON. | With one filesystem, `df -h` says the same. | Not needed. |
| [Dysk](https://github.com/Canop/dysk) | Customisable Linux tables. | Same as Duf. | Not needed. |
| [GNU df](https://www.gnu.org/software/coreutils/manual/html_node/df-invocation.html) | Standard native baseline. | Less convenient display. | Keep for scripts/recovery. |

### Graphical analysis

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [QDirStat](https://github.com/shundhammer/qdirstat) | Detailed established treemap. | Compare everyday UX. | Retain baseline. |
| [SquirrelDisk](https://github.com/adileo/squirreldisk) | Modern Rust UI with sunburst/treemap. | [Releases](https://github.com/adileo/squirreldisk/releases) document automatic updates and destructive features; disable updater and exclude remote/cloud trials. | Trial only. |
| [Baobab](https://apps.gnome.org/Baobab/) | Simple graphical overview. | Compare features and closure. | Comparator. |

## Measured on 2026-12-22

One folder with 194,000 entries on the desktop, files already in memory, three runs each. The tools were fetched, not installed.

| Tool | Time | Peak memory |
| --- | --- | --- |
| dua 3.1.1 | 0.13 to 0.68 s | 14 MB |
| gdu 6.0.0 | 0.16 to 0.23 s | 31 to 36 MB |
| dust 1.2.8 | 0.27 s | 88 MB |
| ncdu 2.13.0 | 0.56 s | 14 MB |
| du | 0.61 s | 14 MB |

A small test folder held a hard link, a sparse file, a symlink and an unreadable folder. All five reported the right total and counted the hard link once.

Not measured: a cold cache, other mounts inside the folder, Btrfs shared extents and the graphical tools. The earlier paper scores are dropped, because the measurements replace them.

## Proposed decision

1. Keep dust for a quick overview and QDirStat for a picture.
2. Run gdu on demand with `--no-delete`. Declare it only if you use it every week.
3. Do not add Duf or Dysk. `df -h` is enough with one filesystem.
4. Keep QDirStat until SquirrelDisk has reproducible packaging, a disabled updater and a clear advantage.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [x] P0: Report-only default; no auto-cleanup, secure erase, filesystem repair, swap changes or manual Nix-store deletion. Any delete test uses disposable fixtures.
- [x] P1: Three warm runs on one folder: time, peak memory, errors, hard links, symlinks and sparse files.
- [ ] P1: Cold runs, other mounts, apparent against allocated size, Btrfs shared extents, and `df` with inodes. Needed only before a tool is installed for good.
- [ ] P1: Package size and update owner of the graphical tools.
- [ ] P2: Select one interactive and one graphical tool, or keep the baseline. The proposal above keeps the baseline and waits for the owner.

## Consequences and rollback

Remove optional declarations; keep QDirStat, Dust, native diagnostics and all data/snapshots.

Installation, defaults, permissions and removals remain deferred.

## Completion

The comparison is measured, but it is not an approval to install or remove anything. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) before a decision.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Install no new disk usage tool, and run gdu on demand? | Yes | The tools gave the same totals, and there is no weekly need. |
| Delete the hand-installed `gdu` in `~/.local/bin` on the desktop? | Yes | Nothing updates it, and `nix run` gives a current one. |
