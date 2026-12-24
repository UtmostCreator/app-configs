---
documentation:
  schema_version: 1
  id: DOC-0019
  kind: plan
  status: active
  summary: "Active follow-ups"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Active follow-ups

**Niri migration status:** see [ADR-0046](../../architecture/decisions/0046-niri-desktop-installation-decision-register.md) for the selected PC 2 Niri trial and remaining P0–P2 gaps; older entries here are historical follow-ups until T-0033 reconciles them.

This file contains only unresolved repository work. Completed migration history is
available in Git and is intentionally not duplicated here.

## Repository cleanup

| Item | Current evidence | Next action |
| --- | --- | --- |
| Legacy package audit helper | `repo-docs/install-dev-tools.sh` is used only by `ops/generate-package-matrix.sh` and still describes a zsh/Homebrew-era install flow. | Retire the helper and its validator dependencies in one focused change, or update it as a supported macOS fallback. |

## Product decisions

| Item | Current evidence | Next action |
| --- | --- | --- |
| Niri deployment | Niri is selected for the fresh laptop. | Prove the blank-disk deployment, recovery and laptop workflows in [T-0032](../../work/active/T-0032-niri-trial-session/ticket.md). Hyprland remains parked. |
| macOS validation | The full system evaluates on Linux (`nix eval ./nix#darwinConfigurations.macos.config.system.build.toplevel.drvPath`, 2026-11-13). Not built or switched: `darwin-rebuild check/switch` needs a Mac. Untested there: the moved default-browser activation script, the new casks (`grandperspective` needs macOS 14+, `nimble-commander`, `localsend`), and the GitHub SSH rewrite against real Keychain/Homebrew Git. | On the Mac: `darwin-rebuild check --flake ./nix#macos`, then `switch`, then `sys-readiness`; confirm `git config --get-all credential.helper` prints only an empty value. |
| WSL validation | `nix build ./nix#homeConfigurations.wsl.activationPackage` builds (checked 2026-11-13 on x86_64-linux), and the first-install dry run, host detection and seeding are covered by `tests/bash/bootstrap-safety.bats`. Activation, systemd user timers and `ops/wsl-check.sh` passed on a real NixOS-WSL host ([2026-12-24](../../work/archive/2026/T-0047-nixos-wsl/evidence/live-acceptance-2026-12-24.md)). Not verified there: the Windows bridges, which are tested with stubs only: `clipcopy` through `clip.exe` (UTF-16LE), `wsl-open` through `explorer.exe`, and the AI login toast through `powershell.exe`. | On a WSL host, copy non-ASCII text in tmux, open a link and wait for a login toast. |
| GitHub SSH rewrite on first run | `url."git@github.com:".insteadOf https://github.com/` (dot_gitconfig.tmpl) sends every GitHub Git operation over SSH. Background timers only download over HTTP and are unaffected; mise installs nothing by Git. lazy.nvim's first plugin install and `sys-update`'s `git pull` on an HTTPS clone need a GitHub-registered SSH key. | Add the SSH key to GitHub before the first `nvim` launch or `sys-update` on a new host (`docs/platforms/wsl/setup.md`). |
| macOS/WSL CLI parity | Not measurable yet: readiness checks presence, not versions or behaviour across hosts. | Build `sys-parity` (shared inventory, version comparison, functional smoke tests) as a separate change. |

## Refactor audit

| Item | Current evidence | Next action |
| --- | --- | --- |
| OpenCode OTEL event handler | RestSift ranked `home/dot_config/opencode/plugins/otel-tracing.ts` at priority 69 because `event@178-260` combines session-idle and completed-message handling. Duplication remained 0%. | Extract the two event paths into focused helpers in a separate behavior-preserving change with plugin tests or captured event fixtures. |
