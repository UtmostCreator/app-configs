---
adr: 55
title: "Linux file search, navigation and archive management"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
areas: [files, search, archives, productivity]
permits: [local-file-indexing, interactive-file-management, archive-processing]
forbids: [unbounded-system-indexing, automatic-duplicate-deletion, competing-default-file-manager-ownership]
amends: [28]
supersedes: []
superseded_by: []
related: [14, 21, 46, 47, 50, 54]
documentation:
  schema_version: 1
  id: ADR-0055
  kind: adr
  status: proposed
  summary: "Linux file search, navigation and archive management"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0055: Linux file search, navigation and archive management
Status: proposed · Date: 2026-12-08

## Context and evidence

fd, ripgrep, ripgrep-all, fzf and Yazi are in the shared CLI profile. Double Commander and Czkawka are shared/staged desktop packages; staging does not prove installation. Indexed GUI filename discovery and a uniform archive interface are gaps.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0028](0028-files.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Indexed filename search — FSearch (94/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [FSearch](https://github.com/cboxdoerfer/fsearch) | Indexed names/paths, filters and regex; Everything-like workflow. | Index size, privacy, refresh and local latency unmeasured. | Paper leader; trial. |
| [Catfish](https://docs.xfce.org/apps/catfish/start) | Conventional GTK search. | Backend and indexed-query parity unverified. | Comparator. |
| [Recoll](https://www.recoll.org/) | Document contents and metadata indexing. | Broader parsing and indexing than filename search requires. | Defer unless content search required. |
| [fd](https://github.com/sharkdp/fd) + fzf | Existing CLI; no persistent index. | Not indexed graphical search. | Retain. |

### File navigation — Thunar (87/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Double Commander](https://doublecmd.sourceforge.io/) | Existing dual-pane/bulk workflow. | Traditional browsing and portal ownership are separate. | Retain baseline. |
| [Thunar](https://docs.xfce.org/xfce/thunar/start) | Conventional GTK file browser. | Overlap; mounts/trash and usability need testing. | Optional trial. |
| [Dolphin](https://apps.kde.org/dolphin/) | Rich split view and network browsing. | KDE/KIO closure and integration need assessment. | Defer. |
| [COSMIC Files](https://github.com/pop-os/cosmic-files) | Modern standalone file manager. | Niri integration unverified. | Comparator. |

### Duplicate detection — Krokiet (86/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Czkawka/Krokiet](https://github.com/qarmin/czkawka) | Existing project, duplicate/similarity GUI. | Confirm exact pinned frontend. | Verify, do not duplicate. |
| [dupeGuru](https://dupeguru.voltaicideas.net/) | Graphical duplicate review. | No demonstrated advantage over existing workflow. | Defer. |
| [Fclones](https://github.com/pkolaczk/fclones) | CLI duplicate reports. | Not equivalent GUI. | Report-only comparator. |
| [rmlint](https://github.com/sahib/rmlint) | Scriptable redundancy detection. | Generated cleanup needs explicit approval. | Defer. |

### Archives — Ouch (90/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Ouch](https://github.com/ouch-org/ouch) | One interface, many/chained archive formats. | RAR extraction/listing only; encrypted and overwrite behaviour need testing. | Paper leader for interactive use. |
| [7-Zip](https://www.7-zip.org/) | Broad formats and specialised options. | Less uniform command syntax. | Retain compatibility. |
| [atool](https://www.nongnu.org/atool/) | Unified archive wrapper. | Several backend dependencies. | Comparator. |
| [libarchive/bsdtar](https://www.libarchive.org/) | Established portable archive tools. | Less convenient varied interactive compression. | Retain script baseline. |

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

Trial FSearch and Ouch first; retain existing file tools. Verify Krokiet; Thunar is optional, not a mandatory replacement. Preserve file chooser ownership.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Scope indexing to approved roots; exclude secrets, /nix/store, caches and generated dependencies; no network indexing or automated deletion. Extract dummy archives without traversal, overwrites or uncontrolled expansion.
- [ ] P1: Measure index build/size/RSS/refresh and cold/warm p50/p95 query latency on identical data. Verify file rename/delete visibility, default-open, mounts and trash. Compare ZIP, 7z, tar.gz, tar.zst and encrypted fixtures with hashes.
- [ ] P2: Select a default graphical browser only after meaningful workflow improvement.

## Consequences and rollback

Restore original defaults and shortcuts through their owners; remove optional declarations only; preserve files and existing archive tools.

Installation, defaults, permissions and removals remain deferred.

## Completion note — deliberately unfinished (2026-12-08)

Committed as a proposed comparison draft, not an approved installation or removal.

- [ ] Reconcile actual host package/service inventory with shared and staged declarations.
- [ ] Verify exact upstream release, licence, maintenance/security status, documented features and pinned nixpkgs build for every candidate; record sources.
- [ ] Complete weighted per-candidate matrices with evidence and measurements. Confirm a leader where justified; otherwise present trials or tied choices to owner.
- [ ] Run bounded VM/fixture checks, record tested versions, commands, results, failures, resource costs and rollback. Do not mutate physical host or real data under this ADR alone.
- [ ] Confirm one owner per package/config, profile scope and measured closure; reconcile catalog and central Niri decision register after selection.
- [ ] Obtain owner decision and update status/index together; separately authorise implementation.
