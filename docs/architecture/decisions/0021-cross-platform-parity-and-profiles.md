---
adr: 21
title: "Cross-platform app parity, native exceptions and host profiles"
status: partly-decided
date: 2026-11-16
platforms: [cross, windows]
domain: governance
areas: [tool-selection, parity, profiles]
permits: [linux-macos-parity, windows-follows-winget, native-exception-with-owner-approval, per-host-profile]
forbids: [mandatory-driver-install]
amends: [11]
supersedes: []
superseded_by: []
related: [14, 19, 20, 34, 78, T-0029, T-0041, T-0042]
documentation:
  schema_version: 1
  id: ADR-0021
  kind: adr
  status: partly-decided
  summary: "Linux and macOS first, Windows follows winget; named native exceptions"
  review:
    approval_ref: "#owner-decisions-2026-11-16-quoted"
    summary_by: agent
---

# ADR-0021: Cross-platform app parity, native exceptions and host profiles
Status: partly-decided (P1, P2a, P3a, P4 and the P5a gate are owner-decided 2026-11-16, except the parts marked "not confirmed"; the P2b test wording, the P3b definitions and P5b are proposed; P6 moved to ADR-0078) · Date: 2026-11-16 · Amends: ADR-0011 · Sources: tool-selection design round 3, T-0042

**Decision:** use one tool per job on Linux and macOS, and let Windows follow when winget has it. A free, better native app may replace the shared pick on macOS or Windows. Each host has a personal or work profile.

**Why:** one shared tool set is easier to maintain, but the owner does not want to lose features to parity.

**Still open:** the exact five-part exception test, the work and suspect definitions, and how profile rows get applied.

**Built so far:** `linux-desktop` sets the personal profile and other Home Manager hosts default to work. `nix/profiles/personal.toml` and `work.toml` enable the same groups, so the groups do not separate the profiles yet.

Cites [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md) (Windows additions need an owner decision; the quotes below are that decision). This is the parity and profile authority for the per-category tool-selection ADRs 0022 to 0033, 0036 and 0037; they cite it and do not restate it. ADR-0020 (`-SetupProfile`, Windows built-ins), ADR-0034 and ADR-0035 keep their own mechanics.

## Notation
- Status per row: one of D (decided), DU (decided-unverified), Pr (proposed), O<n> (open owner question n).
- Profile: P = personal (the owner's "home", ADR-0020 `-SetupProfile personal`); W = work.
- Tags, separate from status: Ex (R1 native exception), CM (can't match: no supported install owner for the parity pick on that OS), OS (a job on one OS only), Exempt (owner-decision exemption; no R1 test).

## Owner decisions (2026-11-16, quoted)
- Parity: "0021 option A" (Linux and macOS parity; Windows follows when winget has the tool).
- R1: "we must not sacrifice much features if macos or windows 11. so if native app for any of the systems is free and better we might consider it".
- R2: "ensure work profile won't have drivers as mandatory because video card could be AMD or Nvidia so we must be careful home profile Nvidia ok".
- R3: "check other software programming only in work setup for windows so any suspects must be selected carefully for work profile".
- Host profiles: "all should have personal/home work/corporate. focus on simple for now if it adds complexity nixos personal for now as is macos work (only for now OK as is), windows both".

Summarised, because the words were not kept:

- P5 gate: no host profile changes now; rows that change a host's default derivation are not applied (owner settled this 2026-11-16).

## Decision
One status per row.

| Row | Rule | Status |
|---|---|---|
| P1 Parity | Option A. One tool per job on each in-scope OS that has an unattended install owner (nixpkgs/Home Manager, or a cask that is not disabled; WSL counts for CLIs). Windows follows when winget has the tool. A tool with no Windows build is not disqualified | D 2026-11-16 (owner: "0021 option A") |
| P2a R1 rule | A native, free, better app on macOS or Windows may be considered instead of the parity pick (R1 quote above) | D 2026-11-16 (owner quote) |
| P2b five-part test wording | An Ex row must pass all five tests: (a) free under its licence for that profile; (b) native or built in; (c) closes a named feature gap against the parity pick; (d) is a dated row naming the gap, the replaced pick and a revisit trigger; (e) has a dated owner approval. Without (e) the row stays Pr. CM and Exempt (for example HeidiSQL; no trigger needed) are separate from R1 | Pr |
| P3a Profile rules | R2 and R3 quotes above. Drivers and device software are never mandatory. (The quotes speak of the work profile; using the rule for every profile is not confirmed.) GPU-vendor items are P only (consistent with ADR-0034's forbids `mandatory-driver-install` and `work-profile-gpu-settings`). A suspect app is in W only through an explicit W row | D 2026-11-16 (owner quotes) |
| P3b W and suspect definition | W = programming plus employer-required work tools; nothing personal. Suspect screening applies on every OS: kernel drivers, personal-use-only licences, LAN listeners, unofficial clients, overlays, meeting recorders, AI or data-egress features. The [risk signs](../../../.claude/rules/intake.md#risk-signs) of ADR-0082 are a second, different list for the same purpose; both are proposed | Pr |
| P4 Host profiles | linux-desktop = personal (`myConfig.profile` in `nix/hosts/linux-desktop/home.nix`). macOS, WSL and linux-cli = work (the default in `nix/modules/home/profile.nix`). The quote names NixOS, macOS and Windows; WSL and linux-cli are in use as work, not confirmed. Windows = chosen per run through ADR-0020's `-SetupProfile personal\|work`, which has no default | D 2026-11-16 (owner quote) |
| P5a Gate | No host profile changes now. Rows that would change a host's default derivation are recorded and not applied | D 2026-11-16 (owner, summarised) |
| P5b Applying rows | Applied after acceptance: only owner-decided rows that need no new mechanism. macOS rows that need a profile have no install owner until T-0042 reopens groups: the approved decision allows only the macOS cask group `macInput` ([T-0042 decisions](../../work/archive/2026/T-0042-install-selection/ticket.md#decisions-user-2026-11-14)), the [extension](../../work/archive/2026/T-0042-install-selection/ticket.md#2-selectable-groups-packages-services-and-configuration) is still proposed, and per-package toggles are [out](../../work/archive/2026/T-0042-install-selection/ticket.md#out-of-scope--notes). Such rows are marked "needs a T-0042 group (Q2/Q4/Q9/Q10, [T-0042 section 7](../../work/archive/2026/T-0042-install-selection/ticket.md#7-open-questions-user-decisions))". Windows built-ins belong to ADR-0020; on macOS and Linux, workComms apps are offered but off by default (T-0042 Q4 and [AC-N6](../../work/archive/2026/T-0042-install-selection/ticket.md#5-acceptance-criteria-and-plan)). This answers T-0042 [open question 2](../../work/archive/2026/T-0042-install-selection/ticket.md#open-questions-answer-before-implementation) ("What should each profile actually turn off?") for now: nothing. The P/W columns of ADRs 0022 to 0037 are the target once T-0042's groups land | Pr |
| P6 One owner per binary | Moved to [ADR-0078](0078-one-owner-per-binary.md) on 2026-12-22; still a proposal | Pr |

## Consequences
- This ADR changes no host profile and removes nothing. ADR-0011 has a note.
- ADRs 0022 to 0033, 0036 and 0037 cite this one for parity, profiles and the native exception.
- The P/W split stays a target for macOS until T-0042 groups land; the macOS work host keeps its current apps.
- Unknown: employer policy for W rows.

## Note (2026-11-22): the name `linux-niri` is reserved

The fresh laptop uses `nixosConfigurations.linux-niri`. Its dedicated Home Manager user is part of that system output. Desktop choice, application packages and enrolment in services such as Syncthing are separate decisions. Existing personal/work selections belong to their standalone hosts. [ADR-0049](0049-niri-safest-staged-installation-order.md)

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the proposed rules P2b, P3b and P5b as written? | Yes | The category ADRs already use them to judge and record their rows. |
| Are WSL and linux-cli work hosts, and are drivers optional on every profile? | Yes | Both are in use, but your words did not name them. |
| Use one list for suspect apps: the risk signs, plus the work-only rule here? | Yes | Two lists for one check drift apart. |
| Is `linux-niri` a personal host? | Yes | **Answered by the owner on 2026-12-30:** "current profile is personal". It is the default in `nix/hosts/linux-niri/workflow-apps.nix` ([T-0082](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md)). |
