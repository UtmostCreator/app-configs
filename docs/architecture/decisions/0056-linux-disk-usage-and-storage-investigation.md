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

**Proposal:** keep QDirStat and dust. Add `duf` for a readable free-space view, and compare dua, gdu and ncdu before choosing an interactive tool.

**Why:** dust gives a quick overview but is not an interactive investigator.

**Still open:** nothing has been measured, and the owner has approved nothing.

Amends ADR-0028 (Linux disk usage) and ADR-0037. This record owns the Linux comparison. ADR-0028 keeps macOS and Windows.

## Context and evidence

Dust is declared in cli.nix; QDirStat is the GUI baseline: installed on `linux-desktop`, and only in the optional app bundle for `linux-niri`; Niri includes SMART/NVMe diagnostics. Capacity incidents motivate investigation rather than automatic cleanup or filesystem changes.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0028](0028-files.md), [ADR-0037](0037-system-monitoring-diagnostics-device-software.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Directory investigation

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Dua](https://github.com/Byron/dua-cli) | Parallel interactive traversal. | Memory scales with entries; deletion UI needs care. | First trial. |
| [Gdu](https://github.com/dundee/gdu) | Parallel SSD-oriented scanner. | RSS, accuracy and mount behaviour unmeasured. | Direct trial. |
| [ncdu](https://dev.yorhel.nl/ncdu) | Established interactive/read-only mode. | Relative performance unmeasured. | Direct trial. |
| [Dust](https://github.com/bootandy/dust) | Existing quick size overview. | Not a full interactive investigator. | Retain. |

### Filesystem capacity

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Duf](https://github.com/muesli/duf) | Readable filters, inode reports and JSON. | Additional package; verify mount semantics. | Paper leader. |
| [Dysk](https://github.com/Canop/dysk) | Customisable Linux tables. | Linux-focused; compare fields. | Comparator. |
| [GNU df](https://www.gnu.org/software/coreutils/manual/html_node/df-invocation.html) | Standard native baseline. | Less convenient display. | Keep for scripts/recovery. |

### Graphical analysis

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [QDirStat](https://github.com/shundhammer/qdirstat) | Detailed established treemap. | Compare everyday UX. | Retain baseline. |
| [SquirrelDisk](https://github.com/adileo/squirreldisk) | Modern Rust UI with sunburst/treemap. | [Releases](https://github.com/adileo/squirreldisk/releases) document automatic updates and destructive features; disable updater and exclude remote/cloud trials. | Trial only. |
| [Baobab](https://apps.gnome.org/Baobab/) | Simple graphical overview. | Compare features and closure. | Comparator. |

## Scoring

Earlier paper estimates, not measurements, were Dua 91/100, Duf 88/100 and SquirrelDisk 87/100. Final scores use the [shared rubric](index.md#shared-rubric-for-tool-comparisons) and are not done.

## Proposed decision

Prefer Duf alongside df. Trial Dua/Gdu/ncdu rather than assume a winner. Keep QDirStat until SquirrelDisk has reproducible packaging, disabled updater and a material advantage.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Report-only default; no auto-cleanup, secure erase, filesystem repair, swap changes or manual Nix-store deletion. Any delete test uses disposable fixtures.
- [ ] P1: Three cold/warm runs on bounded SSD fixtures: elapsed time, peak RSS, errors, apparent/allocated bytes, hardlinks, symlinks, mounts, sparse files. Distinguish Btrfs shared extents from logical sizes; compare native df/inodes. Verify GUI closure and update owner.
- [ ] P2: Select one interactive and one GUI tool, or retain baseline if inconclusive.

## Consequences and rollback

Remove optional declarations; keep QDirStat, Dust, native diagnostics and all data/snapshots.

Installation, defaults, permissions and removals remain deferred.

## Completion

Unfinished comparison draft of 2026-12-08, not an approval to install or remove anything. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) before a decision.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Approve a read-only comparison of dua, gdu and ncdu? | Yes | It needs no permanent install. The desktop already has an undeclared `gdu` in `~/.local/bin` (seen 2026-12-22). |
| Add `duf`? | Yes, if the shared checklist passes | It only reads, and `df` stays for scripts. |
