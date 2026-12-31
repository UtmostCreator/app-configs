---
adr: 10
title: "Cross-OS settings: inventory before alignment"
status: decided
date: 2026-11-15
platforms: [cross, windows]
domain: provisioning
areas: [settings, inventory]
permits: [read-only-inventory]
forbids: [guessed-values]
amends: []
supersedes: []
superseded_by: []
related: [T-0048]
documentation:
  schema_version: 1
  id: ADR-0010
  kind: adr
  status: decided
  summary: "Inventory and compare first; Windows changes only through their own ADRs"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0010: Cross-OS settings: inventory before alignment
Status: decided; three read-only inventories recorded by 2026-12-31 · Date: 2026-11-15 · Sources: T-0048 ticket and windows.yaml (docs/work/active/T-0048-cross-os-settings)

**Decision:** Record each system's real settings first, then compare, then choose a baseline. Never guess a value.

**Why:** Shared defaults taken from outside research were partly wrong for this PC.

**Approval:** The method was a session decision of 2026-11-15; no owner words were kept. The quote below covers only the exception it stands with.

**Still open:** [T-0048](../../work/active/T-0048-cross-os-settings/ticket.md) compares the three inventories. Whether to add a common baseline, per-host overrides or an apply command remains open.

## Decision
- One YAML inventory per system with real values, then compare, then choose a baseline, then per-host overrides, then an optional apply command.
- Apart from the exceptions below, nothing is applied until the WSL2 milestone (T-0047) is done. A value that cannot be read is `unknown`; never guess.
- NixOS-WSL gets no inventory: it inherits display and power from Windows.

### Amendments and exceptions

Amended by ADR-0019: applying Windows settings needs its own ADR.

Amended by ADR-0020 (2026-11-16): for step W's scope only, apply may run before T-0047 completes (owner decision). A committed snapshot, undo.json and `-DryRun` replace the restore point and powercfg requirement for this non-elevated scope. The step-W snapshot is not the phase-3 baseline.

Amended by ADR-0034 and ADR-0035 (2026-11-16): the NVIDIA profile step and the elevated `-MachineWide` mode may also apply before T-0047 completes. Owner decision 2026-11-16, asked "May -MachineWide and the NVIDIA profile step run before T-0047 closes?": "Yes, allow now". Each keeps its own snapshot, restore point or undo export and `-DryRun`.

Exception by [ADR-0044](0044-windows-taskbar-pins-script.md) (2026-11-21): the owner-run taskbar script may write two HKCU Start layout policy values. That ADR holds the owner's request and has its own `-Undo`. It does not say whether the script may run before T-0047 completes.

## Why
- Alignment needs facts from each machine first; every Windows value was read by a stated command.
- Read-only probes change no setting, so phase 1 is safe now.
- Per-device settings (brightness, scaling, audio, fonts) are skipped on purpose.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| Apply "common defaults" from outside research directly | Session decision 2026-11-15: its values were guesses and partly wrong for this PC. Example: display-off here is 5 min on AC and 3 min on battery (windows.yaml). The research values are not recorded in the repo. |

## Discarded
None recorded.

## Consequences
- The phases and their progress are in [T-0048](../../work/active/T-0048-cross-os-settings/ticket.md#summary).
- An apply command that changes Windows power settings needs admin and its own ADR (ADR-0019).
- Later apply steps need a restore point (`powercfg /export`) and a `--dry-run` first.
- The inventories describe the systems at capture time. A configured action still needs a separate check in use.

## Open decisions
[T-0047](../../work/archive/2026/T-0047-nixos-wsl/ticket.md) was closed and archived on 2026-12-24. The two rows below about its end therefore hold nothing up any more.

| Question | Recommended | Why |
|---|---|---|
| Where does per-host override data live: chezmoi data, nix vars or a new directory? | Decide after the baseline exists | The settings that need overrides are not known yet. |
| May the ADR-0044 taskbar script run before T-0047 closes? | Yes | You run it by hand, it changes two values, and `-Undo` removes them. |
| T-0047 reads "done, pending human". Which event lifts the "nothing is applied" rule? | When T-0047 is archived; until then it stays in force | "Done" can be read both ways today. |
| Should this status become `partly-decided`? | Yes | The method is chosen, but the override location is not. |
