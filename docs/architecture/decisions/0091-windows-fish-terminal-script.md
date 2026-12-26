---
adr: 91
format: 2
status: accepted
date: 2026-12-24
platforms: [windows]
domain: developer-tools
tags: [windows, terminal, fish, powershell, prompt, profiles]
decided_on: 2026-12-24
approval:
  by: project-owner
  ref: "../../work/archive/2026/T-0041-windows-app-list/ticket.md#decision"
amends: [19, 25]
related: [17, 43, 44, T-0041]
permits: [user-run-terminal-script, native-windows-fish-on-personal, windows-terminal-default-profile-edit]
forbids: [scripted-terminal-setup-from-bootstrap, wsl-running-terminal-script]
documentation:
  schema_version: 1
  id: ADR-0091
  kind: adr
  summary: "fish is the default Windows Terminal shell on the personal PC, set up by an owner-run script"
---

# ADR-0091: fish as the default Windows shell on the personal PC

## Decision

We will make fish the default Windows Terminal shell on the personal Windows PC, set up by a script the owner runs by hand, because the owner asked for fish itself and for the setup to be automated. The work profile is not changed.

- fish comes from MSYS2. Windows Terminal starts it directly, without WSL.
- `ops/windows/terminal.ps1` only reports unless it gets `-Apply` or `-Undo`. No other repo script, WSL or CI runs it (CI runs only its tests).
- It may write its own files, one marked block in the PowerShell 7 profile, and the `defaultProfile` value in the Windows Terminal settings. It may install one package, fish, inside MSYS2.
- MSYS2, PowerShell 7 and Starship are in the home `winget import` file only ([ADR-0043](0043-windows-winget-app-manifests.md)). The script never runs winget.

This adds one exception to [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md) and changes two rows of [ADR-0025](0025-terminal-environment.md) for the personal profile. Everything else in both stays in force.

The owner approved fish as the default and the automation. MSYS2, PowerShell 7 as the fallback, and the file layout are the agent's design.

## Context and decision drivers

- fish has no native Windows build. On Windows it needs MSYS2 or Cygwin.
- Git Bash, the commit hooks and Claude Code must keep working as before.
- The Windows Terminal settings belong to the owner, so the script changes one value there and nothing else.

## Options and rationale

| Option | Relevant benefit | Limitation / cost / risk | Disposition |
| --- | --- | --- | --- |
| fish from MSYS2 | The real shell, with the same prompt as the other hosts | A second Unix layer to update; about 360 MB on disk | chosen |
| PowerShell 7 with suggestions | Native and light | Not fish; the owner asked for fish | kept as the fallback |
| fish inside NixOS on WSL | Already set up | Not a native Windows shell | stays for project work |

## Consequences

- fish starts without `MSYSTEM` and without a login shell. Programs started from fish inherit both, and Git Bash would otherwise read the wrong setup.
- Git and SSH stay the Windows ones, so the SSH agent keeps working.
- winget does not update fish. `pacman -Syu` inside fish does.
- Windows paths need forward slashes or quotes in fish, and PowerShell commands do not run there.
- `-Undo` restores the earlier default shell. It leaves MSYS2, fish and the apps installed.

## Confirmation

- Tests: `tests/windows/terminal.tests.ps1`.
- Still to confirm on the owner's PC: a real `-Apply`, and that the colours reach the PowerShell 7 profile in Windows Terminal.

## Open questions and revisit triggers

- Revisit if fish gets a native Windows build, or if the owner wants the same setup on the work profile.
