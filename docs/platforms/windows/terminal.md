---
documentation:
  schema_version: 1
  id: DOC-0158
  kind: guide
  status: active
  summary: "fish, PowerShell 7, prompt and colours in Windows Terminal"
  review:
    approval_ref: unknown
    summary_by: agent
---

# fish in Windows Terminal

For the personal PC only. `ops/windows/terminal.ps1` makes fish the default shell in Windows Terminal, with
suggestions while you type, the Starship prompt and the Nord colours. PowerShell 7 gets the same look and stays
available as the fallback ([ADR-0091](../../architecture/decisions/0091-windows-fish-terminal-script.md)).

## Set it up
In Windows PowerShell from the repo root:

```powershell
# 1. Install MSYS2, PowerShell 7, Starship and the font (installed apps are skipped).
winget import -i ops\windows\winget\home.json

# 2. Report: what would be written. Changes nothing.
powershell -ExecutionPolicy Bypass -File ops\windows\terminal.ps1

# 3. Set it up. The first run also installs fish inside MSYS2, which takes about a minute.
powershell -ExecutionPolicy Bypass -File ops\windows\terminal.ps1 -Apply
```

Close every Windows Terminal window and open it again. It starts in fish.

- Right arrow accepts the grey suggestion. Up and Down search the history for what you typed.
- Your own fish settings go in `%USERPROFILE%\.config\fish\config.fish`. The script never writes that file.
- Run `-Apply` again after the shared Starship config changes, or after you install the font.
- Update fish with `pacman -Syu` inside fish. winget does not update it.

## Differences from PowerShell
- Write paths with forward slashes or in quotes: `cd C:/Users` or `cd 'C:\Users'`.
- PowerShell commands such as `Get-Process` need PowerShell: choose it from the arrow next to the tabs.
- `git` and `ssh` are the Windows ones, so your SSH agent works as before.

## Undo
```powershell
powershell -ExecutionPolicy Bypass -File ops\windows\terminal.ps1 -Undo
```

This restores the earlier default shell and removes the files the script wrote. The apps stay installed.
