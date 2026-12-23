---
documentation:
  schema_version: 1
  id: TPL-0023
  kind: reference
  status: active
  summary: "Languages, tools and version sources used in app-configs"
  review:
    approval_ref: unknown
    summary_by: agent
---

<!-- glyphbrace: seeded once and yours to edit. Glyphbrace never rewrites or removes it. -->
# Stack

**What is it built with, and where does each version come from?**

| Part | Technology | Version comes from |
| --- | --- | --- |
| Programs and user services | Nix flake, Home Manager | `nix/flake.lock` |
| macOS system and apps | nix-darwin, Homebrew | `nix/flake.lock`; Homebrew apps are not locked |
| Dotfiles | chezmoi templates | The first install uses `nix/flake.lock`; `sys-update` can upgrade chezmoi later |
| Repository tasks | mise | The same as chezmoi |
| Scripts | Bash, and a few Python helpers | `nix/flake.lock` in the GitHub checks. Some scripts must also run in the Bash 3.2 of macOS |
| Windows setup | PowerShell 5.1 | Windows |
| Shell tests | Bats | `nix/flake.lock` |
| Windows tests | Plain PowerShell scripts in `tests/windows/` | None needed |
| Git hooks | Lefthook, started by `ops/githooks/` | The same as chezmoi |
| Checks on every push to `main` | GitHub Actions: Linux and Windows. No Mac | Tools are listed in `ops/ci-packages.txt` |

There is no web server, database or API.

## Which check to run

[Make a change](conventions.md#4-check-it) lists the check for each kind of change.
[Bug detection](../../reference/bug-detection.md) lists every check and what it finds.
