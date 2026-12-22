---
adr: 60
title: "Nix package discovery and on-demand execution"
status: superseded
date: 2026-12-08
platforms: [linux, nixos]
areas: [nix, packages, cli, productivity]
permits: [indexed-package-discovery, on-demand-package-execution, pinned-package-resolution]
forbids: [duplicate-package-ownership, unmanaged-package-installation, implicit-system-generation-changes]
amends: [14]
supersedes: []
superseded_by: [65]
related: [19, 21, 25, 52, 54]
documentation:
  schema_version: 1
  id: ADR-0060
  kind: adr
  status: superseded
  summary: "Nix package discovery and on-demand execution"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0060: Nix package discovery and on-demand execution
Status: superseded by [ADR-0065](0065-nix-package-discovery.md) on 2026-12-22 · Date: 2026-12-08

Both records covered Nix package discovery. ADR-0065 is newer, has a VM trial and now holds the remaining criteria from this draft. Kept as history; do not act on the proposals below.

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

## Scoring

Scores in the tables above are earlier paper estimates, not measurements. Final scores use the [shared rubric](index.md#shared-rubric-for-tool-comparisons) and are not done.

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

## Completion

Unfinished comparison draft of 2026-12-08, not an approval to install or remove anything. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) before a decision.
