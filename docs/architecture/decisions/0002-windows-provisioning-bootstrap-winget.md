---
adr: 2
title: "Windows provisioning is one PowerShell bootstrap; winget is the only package manager"
status: decided
date: 2026-11-15
platforms: [windows, wsl]
domain: provisioning
areas: [bootstrap, packages]
permits: [powershell-bootstrap, winget-commit-tooling]
forbids: [other-windows-package-managers, elevated-full-run, gum-fzf-menu]
amends: []
supersedes: []
superseded_by: []
related: [T-0047, T-0041, T-0042]
documentation:
  schema_version: 1
  id: ADR-0002
  kind: adr
  status: decided
  summary: "One committed script; no Chocolatey or Scoop"
  review:
    approval_ref: "../../work/archive/2026/T-0047-nixos-wsl/ticket.md#decision-2026-11-15-user"
    summary_by: agent
---

# ADR-0002: Windows provisioning is one PowerShell bootstrap; winget is the only package manager
Status: decided (built; full run exit 0 on a real PC 2026-11-16) · Date: 2026-11-15 · Sources: T-0047 ticket and plan, docs/platforms/base.md, `docs/work/archive/2026/T-0041-windows-app-list/ticket.md`, `docs/work/archive/2026/T-0042-install-selection/ticket.md` (lines 407, 530), the migration implementation plan (removed; in Git history) (Appendix A)

**Decision:** One PowerShell script, `ops/windows/bootstrap.ps1`, prepares Windows for WSL. winget is the only Windows package manager.

**Why:** Setting up WSL by hand was not repeatable, and winget comes with Windows 11.

**Still open:** The replacement of the script. On 2026-12-30 the owner chose to replace `bootstrap.ps1` with a short guide and the least automation that recovers WSL ([answer 6](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). That is not done yet. Until then this record describes the present setup. Three later opt-in modes are decided elsewhere and not built (see Consequences).

## Decision
- One re-runnable script, ops/windows/bootstrap.ps1 (dry-run, stops for human steps; only the WSL install step is elevated).
- winget is the only Windows package manager. The script uses it automatically only for commit tooling (chezmoi, gitleaks, lefthook); the owner installs apps by hand, from the list in T-0041 or the import files of [ADR-0043](0043-windows-winget-app-manifests.md).
- Approval: the owner chose one script on 2026-11-15 ([T-0047](../../work/archive/2026/T-0047-nixos-wsl/ticket.md#decision-2026-11-15-user)). That answer also said "winget stays manual". Automatic winget for commit tooling is covered later, by the owner decision in [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md), which lists it as part of the allowed Windows surface.
- Reverses "Windows provisioning stays manual" (2026-05; Appendix A excludes PowerShell automation and Windows package managers).

## Why
- winget comes with Windows 11 (App Installer): no extra installer, install by exact id (T-0042).
- T-0042 judges it capable enough; the limits are UAC, scope and missing manifests, not a missing feature.
- Largest catalogue and installer hashes in manifests: session decision 2026-11-15, not stated in a repo file.
- The WSL install was re-derived by hand each time; fully manual lost on reproducibility.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| Scoop | T-0042: "weak on proprietary apps", no gain over winget (marked unverified in the source). Also a second manager to bootstrap. |
| Chocolatey | T-0042: "needs admin and offers little over winget" (marked unverified in the source). |
| Fully manual (the 2026-05 decision) | Not reproducible; superseded by this ADR. |

## Discarded
Homebrew on Linux/WSL (a second manager next to Nix), a new app-selection menu on gum/fzf (the T-0042 install selection exists), running the whole bootstrap elevated.

## Consequences
- Contradiction to know: T-0041 discards "a repo-run windows/ layer (setup.ps1, doctor.ps1, DSC)" as an open-ended maintenance burden; the bootstrap partly reverses that. Keep it to WSL and commit tooling. ADR-0016 adds one opt-in step to that limit (Claude status line; jq via winget).
- Amended by ADR-0019: app-list automation and `winget configure` are not planned.
- Amended by ADR-0020: one more opt-in step W (`-WindowsSnapshot`, `-WindowsSettings`, `-WindowsRollback`) may join the bootstrap; non-elevated, HKCU only, never in the default run. Not built.
- Amended by ADR-0034: a further elevated opt-in step `-NvidiaProfile` (personal profile, NVIDIA hardware only; staged, not built).
- Amended by ADR-0035: an elevated opt-in `-MachineWide` mode (personal telemetry, machine scope) may join the single elevated WSL step. Not built.
- Settled: ADR-0043 commits `winget import` files that the owner runs by hand. ADR-0019 rules out `winget configure` (DSC), which was deferred here "if the plain list proves insufficient".
- Commit-tooling step (step C) ran on a real PC on 2026-11-15 and 2026-11-16 ([expected results](../../platforms/wsl/expected-results.md), row 2; [final run evidence](../../work/archive/2026/T-0047-nixos-wsl/evidence/final-run-2026-11-16.md)).
