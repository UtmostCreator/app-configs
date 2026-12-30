---
adr: 25
title: "Terminal, multiplexer, prompt and font"
status: proposed
date: 2026-11-16
platforms: [cross, windows]
domain: developer-tools
areas: [terminal, shell-tools, fonts, tool-selection]
permits: []
forbids: []
amends: []
supersedes: []
superseded_by: []
related: [11, 17, 19, 21, 43, 53, T-0042]
documentation:
  schema_version: 1
  id: ADR-0025
  kind: adr
  status: proposed
  summary: "Ghostty, Windows Terminal, tmux and Starship are installed but not confirmed"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0025: Terminal, multiplexer, prompt and font
Status: proposed (no row is owner-decided) · Date: 2026-11-16 · Sources: tool-selection design round 3

**Proposal:** Ghostty on Linux and macOS and Windows Terminal on Windows, with tmux, Starship and JetBrainsMono Nerd Font.

**Why:** this is the set in use, and the shared Ghostty config already names that font.

**Still open:** the owner has not confirmed any row. Of the Linux hosts, only `linux-niri` declares the Nerd Font.

**Built ahead of the decision; the owner has not confirmed it.** The terminals, tmux and Starship are declared. The font is a macOS cask and is in both Windows manifests.

**Laptop checks:** progress is in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision). Use the installed ordinary account for the first real work session.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). No existing ADR-0011 row changes, so this ADR only relates to ADR-0011. The interactive shell is ADR-0017's.

## Proposed decision
One status per row.

| Job | L / M / Win | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Terminal | Ghostty / Ghostty / Windows Terminal (CM: no Ghostty Windows build, unverified) | WezTerm; Kitty; Alacritty | P+W | Pr | Record |
| GNOME Console | GNOME base on Linux, exempt from parity (tag OS, not Exempt); removal via environment.gnome.excludePackages is a T-0029 option. Not installed on the GNOME-free niri install (ADR-0012) | none | P+W | Pr | Record |
| Multiplexer and prompt | tmux, starship (the Windows prompt is not configured, per ADR-0019; since 2026-12-24 it is on the personal PC, per [ADR-0091](0091-windows-fish-terminal-script.md)) | zellij; oh-my-posh; tide | P+W | Pr | Record |
| Font: JetBrainsMono NF | `linux-niri`: the NixOS system since 2026-12-30 (`nix/hosts/linux-niri/system.nix`). Other Linux hosts: no owner today (see the note in `nix/modules/home/gui.nix`). Proposed owner on hosts with standalone Home Manager: Home Manager (nerd-fonts.jetbrains-mono plus fonts.fontconfig.enable), plus a row in `docs/architecture/tool-ownership.md` and the `ops/validate-config.sh` allowlist if needed / cask (`nix/modules/darwin/homebrew.nix`) / `DEVCOM.JetBrainsMonoNerdFont` in both manifests ([ADR-0043](0043-windows-winget-app-manifests.md)) | Meslo; Iosevka; Fira Code | P+W | Pr | Built on `linux-niri`; deferred on other Linux hosts |
| Meslo | cask in `nix/modules/darwin/homebrew.nix`; drop it only in the same change that repoints `terminal.integrated.fontFamily` in `home/.chezmoitemplates/vscode/settings.full.json` | keep both | P+W | Pr | Deferred |
| PowerShell 7 | optional on Windows, and the fallback next to fish on the personal PC ([ADR-0091](0091-windows-fish-terminal-script.md)); the bootstrap stays on 5.1 | 5.1 only | P+W | Pr | Manual (windowsUtilities; T-0042 Q8 open) |
| Core CLI | Nix on every Unix host | per tool | P+W | Pr | Record (cliConvenience, devExtras: Q7) |

## Consequences
- The font owner and Meslo are follow-ups (I-04), not applied here.
- [ADR-0053](0053-agent-aware-terminal-workspaces-herdr.md) owns any trial that would replace tmux.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the installed terminal set as the baseline? | Yes | It is already declared for each platform the rows name. |
| Add JetBrainsMono Nerd Font on Linux? | Yes | Ghostty is configured for it, but only `linux-niri` declares it, so on the others icons may show as boxes. |
