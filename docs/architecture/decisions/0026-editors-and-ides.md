---
adr: 26
title: "Code editors and IDEs by platform"
status: partly-decided
date: 2026-11-16
platforms: [cross, windows]
domain: developer-tools
areas: [editors, ide, tool-selection]
permits: []
forbids: []
amends: []
supersedes: []
superseded_by: []
related: [8, 11, 19, 21, 43, T-0037, T-0042]
documentation:
  schema_version: 1
  id: ADR-0026
  kind: adr
  status: partly-decided
  summary: "Notepad++ on Windows, Android Studio on personal Linux; VS Code and Neovim are proposed"
  review:
    approval_ref: "#owner-decisions"
    summary_by: agent
---

# ADR-0026: Code editors and IDEs by platform
Status: partly-decided (owner-decided: Notepad++ on Windows, 2026-11-21, and Android Studio on personal Linux, 2026-12-22; every other row is proposed) · Date: 2026-11-16 · Sources: tool-selection design round 3

**Decision:** Notepad++ is the second editor on Windows. Android Studio is required for now, on personal Linux only. VS Code and Neovim are proposals.

**Why:** the owner asked for Notepad++ on 2026-11-21. The proposals record what is in use.

**Still open:** every row except Notepad++ and Android Studio on personal Linux.

**Built so far:** Notepad++ is in both Windows manifests; no import is recorded. VS Code and Neovim are declared ahead of the decision. Android Studio is installed only with the `personal` profile. `linux-niri` declares VS Code, Neovim and Android Studio. The owner said on 2026-12-30 that Neovim stays ([T-0107](../../work/active/T-0107-choose-one-tool-per-job/ticket.md#answers-of-2026-12-30)).

**Laptop checks:** progress is in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision). Establish a PHP or JS work session before installing the mobile stack.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). ADR-0011 rows are unchanged except the Notepad++ owner exception (2026-11-21), recorded in ADR-0011 and listed in ADR-0043. The git editor is ADR-0008's.

## Owner decisions

- Notepad++, 2026-11-21: "for windows i think it is also good to include notepad++ latest version as a second editor".
- Android Studio, 2026-12-22, summarised: required for now, on personal Linux only ([T-0089](../../work/active/T-0089-discard-review/ticket.md#decided-on-2026-12-22)).

## Decision
One status per row.

| Job | Pick | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| GUI IDE | VS Code | VSCodium; Zed | P+W | Pr | Record |
| Terminal editor | Neovim | Helix; Vim | P+W | Pr | Record |
| GNOME Text Editor | GNOME base on Linux, exempt from parity (tag OS, not Exempt); removal via environment.gnome.excludePackages is a T-0029 option. Not installed on the GNOME-free niri install (ADR-0012) | none | P+W | Pr | Record |
| Android (P) | Android Studio on Linux (`nix/modules/home/gui.nix`); macOS and Windows not added | IntelliJ CE; VS Code plus Flutter | P | D | Record; Deferred on macOS (mobileDev, Q9) |
| Android (W) | none (owner 2026-12-22: personal Linux only) | same | W | D | Not installed |
| Second editor (Windows) | Notepad++, a Windows-only owner exception like HeidiSQL (owner 2026-11-21); latest version, no pin | none | P+W | D | winget manifests (ADR-0043) |
| Discard | PhpStorm (paid); BBEdit (catalog drift); Godot (P, by hand) | none | none | Pr | Manual |

## Consequences
- This ADR removes nothing.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the proposed rows (VS Code, Neovim and the discards)? | Yes | They match what is installed. |
| Should `linux-niri` get Neovim? | Yes, as a small terminal fallback | It is missing only because the host does not import `dev.nix`. |
