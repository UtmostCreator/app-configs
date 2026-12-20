---
adr: 62
title: "Linux system-wide text expansion"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
areas: [productivity, keyboard, wayland, snippets]
permits: [local-text-expansion, declarative-non-sensitive-snippets]
forbids: [secret-expansion, unapproved-input-device-permissions, competing-keyboard-remapping]
amends: [27]
supersedes: []
superseded_by: []
related: [14, 21, 23, 47, 48, 54]
documentation:
  schema_version: 1
  id: ADR-0062
  kind: adr
  status: proposed
  summary: "Linux system-wide text expansion"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0062: Linux system-wide text expansion
Status: proposed · Date: 2026-12-08

## Context and evidence

Fish abbreviations and Vicinae snippets cover explicit insertion; keyd owns remapping. Automatic expansion must justify additional permissions and a resident process.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0027](0027-launcher-clipboard-windows-input-macos-ux.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Text expansion — Espanso (87/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Espanso](https://espanso.org/docs/install/linux/) | Declarative cross-application auto-expansion. | Wayland experimental; layouts, per-app rules, reconnect and permissions need tests. | Controlled trial. |
| [Vicinae](https://github.com/vicinaehq/vicinae) snippets | Existing explicit selection. | Additional invocation; verify snippet parity. | Retain baseline. |
| [AutoKey](https://github.com/autokey/autokey) | Established Linux text automation. | Primarily X11; native Niri unproven. | Defer. |
| Editor snippets + Fish abbreviations | Existing scoped workflow. | Not system-wide. | Retain. |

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

No permanent winner. Trial Espanso vs explicit snippets only if value justifies access. Keep keyd; no autostart or additional permissions until approval.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Dummy non-sensitive snippets only, no credentials/keystroke logs; review permissions. Test dummy auth-field exclusion; do not adopt auto-expansion where reliable exclusion is unavailable.
- [ ] P1: Test native Wayland/XWayland, English/Russian layouts, Unicode/multiline, clipboard, reconnect/resume and false expansion; compare task efficiency and idle RSS.
- [ ] P2: Owner decides if automatic insertion merits resident service; enable startup only after privacy/compatibility/rollback pass.

## Consequences and rollback

Stop isolated instance; remove optional declaration; preserve explicit snippets and keyd.

Installation, defaults, permissions and removals remain deferred.

## Completion note — deliberately unfinished (2026-12-08)

Committed as a proposed comparison draft, not an approved installation or removal.

- [ ] Reconcile actual host package/service inventory with shared and staged declarations.
- [ ] Verify exact upstream release, licence, maintenance/security status, documented features and pinned nixpkgs build for every candidate; record sources.
- [ ] Complete weighted per-candidate matrices with evidence and measurements. Confirm a leader where justified; otherwise present trials or tied choices to owner.
- [ ] Run bounded VM/fixture checks, record tested versions, commands, results, failures, resource costs and rollback. Do not mutate physical host or real data under this ADR alone.
- [ ] Confirm one owner per package/config, profile scope and measured closure; reconcile catalog and central Niri decision register after selection.
- [ ] Obtain owner decision and update status/index together; separately authorise implementation.
