---
adr: 60
title: "Nix package discovery and on-demand execution"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
areas: [nix, packages, cli, productivity]
permits: [indexed-package-discovery, on-demand-package-execution, pinned-package-resolution]
forbids: [duplicate-package-ownership, unmanaged-package-installation, implicit-system-generation-changes]
amends: [14]
supersedes: []
superseded_by: []
related: [19, 21, 25, 52, 54]
documentation:
  schema_version: 1
  id: ADR-0060
  kind: adr
  status: proposed
  summary: "Nix package discovery and on-demand execution"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0060: Nix package discovery and on-demand execution
Status: proposed · Date: 2026-12-08

## Context and evidence

Shared dev.nix declares nix-index, nh, nvd and nom. Integrated Niri imports cli.nix but not entire dev.nix; standalone timers differ. Avoid permanent installation of occasional tools.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0014](0014-tool-stack-recap.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Discovery/execution — nix-index-database (91/100), Comma (90/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [nix-index-database](https://github.com/nix-community/nix-index-database) + [Comma](https://github.com/nix-community/comma) | Prebuilt full/small index and documented temporary execution integration. | Weekly unstable index may diverge from actual pin; cache and compatibility untested. | Paper leader. |
| [nix-index](https://github.com/nix-community/nix-index) + explicit nix shell | Locally generated index for intended source. | Index generation/storage and upkeep. | Fallback. |
| [nix search/shell/run](https://nix.dev/manual/nix/latest/command-ref/new-cli/nix.html) | Explicit pinned resolution. | Need package identity. | Retain for scripts/CI. |
| nix profile | Persistent availability. | Independent state and duplicate ownership risk. | Avoid for occasional commands. |

### Existing maintenance utilities — nh (89), nvd (87), nom (86)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [nh](https://github.com/nix-community/nh), [nvd](https://github.com/viperML/nvd), [nom](https://github.com/maralorn/nix-output-monitor) | Existing shared maintenance/diff/build output. | Do not replace integrated lifecycle owner. | Reconcile coverage. |
| Native nix/nixos-rebuild and diff-closures | Authoritative lifecycle and closure facts. | Less compact UX. | Retain. |
| [dix](https://github.com/khaneliman/dix) | Potential closure comparison. | Overlap with nvd; advantage unproven. | Defer. |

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

Prefer pinned nix-index-database + Comma, consider executable-only index; no duplicate standalone packages. Preserve pinned CI and sys-update lock ownership; reconcile existing utilities without standalone timers.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Verify exact pin, module/attribute and licence, one owner and future allowlist. No unpinned CI dependencies, implicit profile changes or manual lock commits.
- [ ] P1: Evaluate affected profiles; test harmless lookup/execution, mismatch/cache/offline handling, index size and cold/warm time. Temporary execution is not a sandbox; store growth persists until GC.
- [ ] P2: Verify update/rollback, retain manual index fallback.

## Consequences and rollback

Remove optional module through owner; restore standalone index only where needed; no manual store deletion.

Installation, defaults, permissions and removals remain deferred.

## Completion note — deliberately unfinished (2026-12-08)

Committed as a proposed comparison draft, not an approved installation or removal.

- [ ] Reconcile actual host package/service inventory with shared and staged declarations.
- [ ] Verify exact upstream release, licence, maintenance/security status, documented features and pinned nixpkgs build for every candidate; record sources.
- [ ] Complete weighted per-candidate matrices with evidence and measurements. Confirm a leader where justified; otherwise present trials or tied choices to owner.
- [ ] Run bounded VM/fixture checks, record tested versions, commands, results, failures, resource costs and rollback. Do not mutate physical host or real data under this ADR alone.
- [ ] Confirm one owner per package/config, profile scope and measured closure; reconcile catalog and central Niri decision register after selection.
- [ ] Obtain owner decision and update status/index together; separately authorise implementation.
