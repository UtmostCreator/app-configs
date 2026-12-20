---
adr: 56
title: "Linux disk usage and storage investigation"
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
  summary: "Linux disk usage and storage investigation"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0056: Linux disk usage and storage investigation
Status: proposed · Date: 2026-12-08

## Context and evidence

Dust is declared in cli.nix; QDirStat is the shared/staged GUI baseline; Niri includes SMART/NVMe diagnostics. Capacity incidents motivate investigation rather than automatic cleanup or filesystem changes.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0028](0028-files.md), [ADR-0037](0037-system-monitoring-diagnostics-device-software.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Directory investigation — Dua (91/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Dua](https://github.com/Byron/dua-cli) | Parallel interactive traversal. | Memory scales with entries; deletion UI needs care. | First trial. |
| [Gdu](https://github.com/dundee/gdu) | Parallel SSD-oriented scanner. | RSS, accuracy and mount behaviour unmeasured. | Direct trial. |
| [ncdu](https://dev.yorhel.nl/ncdu) | Established interactive/read-only mode. | Relative performance unmeasured. | Direct trial. |
| [Dust](https://github.com/bootandy/dust) | Existing quick size overview. | Not a full interactive investigator. | Retain. |

### Filesystem capacity — Duf (88/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Duf](https://github.com/muesli/duf) | Readable filters, inode reports and JSON. | Additional package; verify mount semantics. | Paper leader. |
| [Dysk](https://github.com/Canop/dysk) | Customisable Linux tables. | Linux-focused; compare fields. | Comparator. |
| [GNU df](https://www.gnu.org/software/coreutils/manual/html_node/df-invocation.html) | Standard native baseline. | Less convenient display. | Keep for scripts/recovery. |

### Graphical analysis — SquirrelDisk (87/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [QDirStat](https://github.com/shundhammer/qdirstat) | Detailed established treemap. | Compare everyday UX. | Retain baseline. |
| [SquirrelDisk](https://github.com/adileo/squirreldisk) | Modern Rust UI with sunburst/treemap. | [Releases](https://github.com/adileo/squirreldisk/releases) document automatic updates and destructive features; disable updater and exclude remote/cloud trials. | Trial only. |
| [Baobab](https://apps.gnome.org/Baobab/) | Simple graphical overview. | Compare features and closure. | Comparator. |

## Weighted decision rubric (unfinished)

The usefulness scores above are prior capability-gap estimates, not measured comparative results.

| Dimension | Weight |
| --- | ---: |
| Functional completeness | 25% |
| Reliability and safety | 25% |
| NixOS/Niri compatibility | 20% |
| Resource efficiency | 10% |
| Usability and workflow gain | 10% |
| Maintenance and reproducibility | 10% |

0 = unusable, 50 = major gaps, 80 = good fit, 100 = strongest fit for this host. Weighted score = sum(weight × dimension score / 100). Unknown dimensions stay unknown. P0 failure overrides scores. Compare only like-for-like responsibilities. A gap of five points or less, overlapping uncertainty or unknown critical requirements means trial/owner choice. Prefer fewer services and less migration risk if tied. Final candidate scores are TODO, not fabricated benchmarks.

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

## Completion note — deliberately unfinished (2026-12-08)

Committed as a proposed comparison draft, not an approved installation or removal.

- [ ] Reconcile actual host package/service inventory with shared and staged declarations.
- [ ] Verify exact upstream release, licence, maintenance/security status, documented features and pinned nixpkgs build for every candidate; record sources.
- [ ] Complete weighted per-candidate matrices with evidence and measurements. Confirm a leader where justified; otherwise present trials or tied choices to owner.
- [ ] Run bounded VM/fixture checks, record tested versions, commands, results, failures, resource costs and rollback. Do not mutate physical host or real data under this ADR alone.
- [ ] Confirm one owner per package/config, profile scope and measured closure; reconcile catalog and central Niri decision register after selection.
- [ ] Obtain owner decision and update status/index together; separately authorise implementation.
