---
adr: 22
title: "Browsers: Brave stable everywhere, Firefox secondary"
status: partly-decided
date: 2026-11-16
platforms: [cross, windows]
domain: applications
areas: [browsers, tool-selection]
permits: [brave-stable-default, firefox-secondary]
forbids: []
amends: []
supersedes: []
superseded_by: []
related: [11, 19, 20, 21, T-0041, T-0042]
documentation:
  schema_version: 1
  id: ADR-0022
  kind: adr
  status: partly-decided
  summary: "Built-in browsers stay but are not the default"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0022: Browsers: Brave stable everywhere, Firefox secondary
Status: partly-decided (Brave stable and the Beta discard are decided-unverified, owner 2026-11-16; the other rows are proposed) · Date: 2026-11-16 · Sources: tool-selection design round 3

**Decision:** Brave stable is the default browser on every OS. Brave Beta is discarded.

**Why:** the owner asked for "Brave stable everywhere", so every OS uses the same release channel.

**Still open:** Firefox as the second browser, and the rows for built-in browsers.

**Built so far:** Brave stable and Firefox are declared on Linux and macOS (commit 973fd1cb replaced the Beta cask) and are in both Windows manifests. `linux-niri` has Brave, with Firefox only in the optional app bundle. No run on a real Mac is recorded ([T-0046](../../work/active/T-0046-macos-first-run-readiness/ticket.md)), and no Windows import.

**Laptop delivery · 24 November 2026 · 75% (3/4) · P1 · medium complexity.** Brave in base profile. Firefox in optional bundle. The shared home activation preserves independent MIME associations in fixture tests. Check browser, PDF and link handlers in the restored graphical session. The config and legacy data locations can each hold independent preferences. [Decision progress and evidence](0046-niri-desktop-installation-decision-register.md#laptop-delivery-by-decision)

Notation (D, DU, Pr, O<n>; P, W; Ex, CM, OS, Exempt), parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). L / M / Win = Linux / macOS / Windows.

## Owner decision (2026-11-16, quoted)
- "Brave stable everywhere".

## Decision
One status per row.

| Job | L / M / Win | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Default browser: Brave stable | repo-packaged stable / cask `brave-browser` / `Brave.Brave` (id checked in [ADR-0043](0043-windows-winget-app-manifests.md)) | Brave Beta; Firefox; Vivaldi | P+W | DU | Built; macOS and Windows not run |
| Brave Beta | discard after migrating the browser profile by hand (Beta and stable keep data in different directories), then uninstall by hand, because the cask cleanup is "none" | none | P+W | DU (follows the row above) | Cask removed from the repo; profile move and uninstall by hand |
| Firefox (secondary) | Nix / cask / Mozilla.Firefox | LibreWolf; Chromium | P+W | Pr | Record |
| Edge | built in, never the default browser. Autolaunch is ADR-0020's. Its PDF role is in ADR-0036 only | none | P+W | Pr | Record |
| Safari | built in, not the default | none | P+W | Pr | Record |
| Epiphany (GNOME Web) | GNOME base on Linux, exempt from parity (tag OS, not Exempt); removal via environment.gnome.excludePackages is a T-0029 option. Not installed on the GNOME-free niri install (ADR-0012) | none | P+W | Pr | Record |
| duti (brew) | used by `nix/modules/home/scripts/set-default-browser-macos.sh` | SwiftDefaultApps; set by hand | P+W | Pr | Record |
| Mozilla Maintenance Service | optional; removing it means Firefox updates ask for UAC | none | P+W | Pr | Manual |

## Follow-up I-02 (landed)

Commit 973fd1cb switched macOS to the stable cask and made Preview the PDF handler ([ADR-0036](0036-screenshots-media-images-and-pdf.md)). `set-default-browser-macos.sh` sets both with `duti` and checks them.

One step remains on a Mac that had Beta: migrate the browser profile, then uninstall Beta, by hand. A generation rollback does not reverse the profile move.

## Consequences
- The cask cleanup setting is "none", so the repo does not uninstall Beta.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the proposed rows, with Firefox as the second browser on every OS? | Yes | Firefox is already declared on all three, and the other rows describe built-in browsers and helpers. |
