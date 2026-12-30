---
adr: 19
title: "Platform scope: Linux, macOS and WSL2 first; Windows stays bounded"
status: decided
date: 2026-11-16
platforms: [cross, windows]
domain: governance
areas: [scope, platform]
permits: [bounded-windows-bootstrap, named-windows-exceptions, wsl-runtime-interop]
forbids: [windows-app-automation, windows-settings-apply, general-windows-layer, wsl-changing-windows]
amends: [2, 10, 11, 18]
supersedes: []
superseded_by: []
related: [20, 34, 35, 43, 44]
documentation:
  schema_version: 1
  id: ADR-0019
  kind: adr
  status: decided
  summary: "The Windows host gets only a bounded bootstrap and named exceptions"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0019: Platform scope: Linux, macOS and WSL2 first; Windows stays bounded
Status: decided (owner decision 2026-11-16) · Date: 2026-11-16 · Amends: ADR-0002, ADR-0010, ADR-0011, ADR-0018 · Sources: owner decision 2026-11-16, [project scope](../project-scope.md)

**Decision:** The project targets Linux, macOS and WSL2. Windows gets only small, separately approved additions.

**Why:** Windows work is complex, shares little with the other systems, and Bats tests do not run there.

**Approval:** The scope is recorded as an owner decision of 2026-11-16, but the words were not kept. Three later exceptions quote the owner: ADR-0043, ADR-0044 and ADR-0091.

**Still open:** Nothing in the scope itself.

## Decision
- The project targets Linux (NixOS, linux-cli), macOS and WSL2. It is not for tailoring Windows 11.
- The Windows host gets only the [approved exceptions](#approved-exceptions-for-windows) and the surface already decided: the ADR-0002 bootstrap and winget for commit tooling, the ADR-0007 safety net, the ADR-0016 status line step, and manual docs and app list (ADR-0011).
- Windows app automation and `winget configure` are not planned (ADR-0011 and ADR-0002 had them open). Applying Windows settings needs its own ADR (ADR-0010 left it open). A Windows frontend for the configuration manager is out of scope (ADR-0018 said "unknown").
- WSL never runs winget or PowerShell to change Windows. Runtime interop (clip.exe, explorer.exe, toast) is allowed.
- Tailscale on the host (ADR-0004) is a manual install. The docker.cmd shim (T-0047) and the native Claude install (ADR-0006) each need their own ADR under this rule.
- Anything the repo installs, writes or automates on the Windows host (a bootstrap step, a winget id it installs, a key or file it writes) needs a new ADR tagged windows citing ADR-0019 and an owner decision. Manual docs and the manual app list stay under ADR-0011.

### Approved exceptions for Windows

These later records narrow the bans above. Nothing else is allowed.

- Amended by ADR-0020 (2026-11-16): windows-app-automation stays forbidden except removing a closed list of inbox apps for the current user and re-registering those packages during `-WindowsRollback` (`Add-AppxPackage -RegisterByFamilyName -MainPackage`, no network install). windows-settings-apply is narrowed to the closed catalogue.
- Amended by ADR-0035 (2026-11-16): machine-scope settings apply under that ADR (personal profile, elevated `-MachineWide`, corporate-device detection).
- Amended by ADR-0034 (2026-11-16): applying an NVIDIA DRS profile (captured Profile Inspector `.nip`, personal profile, NVIDIA hardware only) outside the ADR-0020 catalogue is permitted under ADR-0034.
- Exception by [ADR-0043](0043-windows-winget-app-manifests.md) (2026-11-21; owner: "now create those manifests for installion home/work profiles"): the repo holds one `winget import` file per profile. The owner runs it by hand; no script does.
- Exception by [ADR-0044](0044-windows-taskbar-pins-script.md) (2026-11-21; owner: "add pins for task panel for the apps we install that are avaiable and if we can add script to unpin from it copilot and edge as well as outlook"): an owner-run script sets two HKCU Start layout policy values and unpins those apps.
- Exception by [ADR-0091](0091-windows-fish-terminal-script.md) (2026-12-24; owner: "add automation of this into my windows home profile" and "fish must be deault on my person windows11 profile"): an owner-run script sets up fish and PowerShell 7 in Windows Terminal on the personal PC.

## Why
- Windows work is high-complexity and low-parity: bats does not run there, and ADR-0016 shows how one status line needed a bounded surface and its own guards.
- Before this record, README and tool-ownership said native Windows was unsupported while three ADRs and a bootstrap script implemented a bounded host bootstrap, and ADR-0016 (then proposed) extended it. There was no single statement.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| Full Windows support (chezmoi, DSC, app automation) | The open-ended maintenance burden T-0041 and ADR-0016 already discard. |
| No Windows at all, WSL docs only | The bootstrap and safety net already exist and are used to reach WSL. |

## Discarded
A general Windows configuration layer; Windows app automation; applying Windows settings without a separate ADR.

## Consequences
- ADR-0002, ADR-0010, ADR-0011 and ADR-0018 carry an "Amended by ADR-0019" note.
- ADR frontmatter tags (`platforms`, `permits`, `forbids`) make this boundary searchable before the next ADR; see the index.
