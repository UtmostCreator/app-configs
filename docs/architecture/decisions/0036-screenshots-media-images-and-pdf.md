---
adr: 36
title: "Screenshots, media players, image editors and PDF apps per OS"
status: partly-decided
date: 2026-11-16
platforms: [cross, windows]
domain: applications
areas: [screenshots, media, images, pdf, tool-selection]
permits: [flameshot-windows-personal, preview-macos-pdf, edge-pdf-exception, iina-exception, paintnet-exception]
forbids: []
amends: [11]
supersedes: []
superseded_by: []
related: [13, 14, 19, 20, 21, 45, 46, 47, 49, T-0032, T-0042]
documentation:
  schema_version: 1
  id: ADR-0036
  kind: adr
  status: partly-decided
  summary: "Personal Windows: Flameshot, Paint.NET; PDF: Edge, Preview; IINA on macOS; Niri trials imv and mpv"
  review:
    approval_ref: "#owner-decisions-2026-11-16-summarised"
    summary_by: agent
---

# ADR-0036: Screenshots, media players, image editors and PDF apps per OS
Status: partly-decided (Windows personal screenshots, macOS PDF and three exceptions are decided-unverified, owner 2026-11-16; Niri choices below, other rows proposed) · Date: 2026-11-16 · Amends: ADR-0011 (the ShareX rejection reason, "Flameshot runs everywhere", is no longer true: no macOS cask) · Sources: tool-selection design round 3

**Decision:** Flameshot and Paint.NET on personal Windows, Preview for PDF on macOS, Edge for PDF on Windows and IINA on macOS.

**Why:** each is built in, or fills a named gap that the shared tool leaves.

**Personal Niri laptop, 2026-12-30.** The owner chose Satty for markup, OBS for optional recording and Brave for PDFs. Pinta waits until Satty falls short. Try `imv` for images ([T-0107, table 2](../../work/active/T-0107-choose-one-tool-per-job/ticket.md#2-the-ten-close-calls-answered)).

**Still open:** `nix/hosts/linux-niri/home.nix` declares `imv` and `mpv`. The trials still need results on the laptop.

**Built so far:** macOS sets Preview as the PDF default (`set-default-browser-macos.sh`). Flameshot and Paint.NET are in the personal Windows manifest, run by hand ([ADR-0043](0043-windows-winget-app-manifests.md)). IINA is not declared. No real run is recorded for these picks.

**Laptop checks:** progress is in the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md#laptop-delivery-by-decision). Use a dummy vault for privacy checks.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). Windows built-ins (Media Player on both profiles) are ADR-0020's.

## Owner decisions (2026-11-16, summarised)
- Screenshots on Windows personal: Flameshot.
- PDF on macOS: Preview.
- O2: all native exceptions approved (here: Edge PDF on Windows, IINA on macOS, Paint.NET on Windows personal).

## Decision
One status per row.

| Job | L / M / Win | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Screenshot, Linux | Flameshot on `linux-desktop`. `linux-niri` uses Niri's own capture (`config.kdl`), and declares Satty to mark up a saved screenshot | see [ADR-0057](0057-wayland-screenshots-and-image-editing.md) | P+W | Pr | Record |
| Screenshot, macOS (CM) | built-in Cmd+Shift+5 (cask removed in commit 7b12d56c, see the Flameshot row in `docs/reference/app-catalog.md`; nixpkgs has darwin builds; the real reason is ADR-0014 ruling out Nix GUI apps on macOS plus the removed cask) | CleanShot X | P+W | Pr | Record |
| Screenshot, Windows P | Flameshot | ShareX | P | DU | By hand, with ADR-0043's `home.json` |
| Screenshot, Windows W (OS, built in) | Snipping Tool (ADR-0021 R3 keeps W installs to a minimum) | none | W | Pr | Manual |
| PDF, Linux | Brave (`nix/modules/home/default-apps.nix`) | Okular | P+W | Pr | Record |
| PDF, macOS | Preview | Acrobat (discard) | P+W | DU | Built: `duti` sets and checks the default |
| PDF, Windows (Ex) | Edge | Okular; SumatraPDF; Acrobat (discard; W only if an employer workflow needs it) | P+W | DU | Manual |
| Media player, Linux | GNOME built-in on the existing GNOME system. Niri declares `mpv` | VLC | P+W | Pr | Trial on Niri |
| Media player, macOS (Ex) | IINA, needing a T-0042 group; built-in player meanwhile | mpv | P | DU | Deferred |
| Media player, Windows | Media Player (ADR-0020, both profiles) | none | none | see ADR-0020 (DU) | ADR-0020 |
| Images | `imv` on trial on Niri, elsewhere built-in viewers (discard JPEGView). Quick edits: Pinta (Linux, deferred), Preview markup (macOS) | Krita; GIMP | P | Pr | Record; Deferred |
| Images, Windows P (Ex) | Paint.NET | Pinta | P | DU | By hand, with ADR-0043's `home.json` |
| Media and office apps | OBS, Audacity, GIMP, LibreOffice, calibre, PureRef: Windows P by hand. Except for OBS on Niri, Linux and macOS deferred until a T-0042 group exists (candidate mediaApps, next to the approved CLI group media, `nix/modules/home/cli.nix:49`) | none | P | Pr | Manual; OBS is declared on `linux-niri` since 2026-12-30; the rest deferred |

## R1 tests for the Ex rows
| Part | Edge PDF (Windows) | IINA (macOS) | Paint.NET (Windows, personal) |
|---|---|---|---|
| (a) licence for that profile | free; built in | free (GPL) | free (freeware); P only in this ADR |
| (b) native or built in | built in | native macOS app | native Windows app |
| (c) named gap against the parity pick | forms and ink, against Brave | native macOS UI, picture-in-picture, system media keys | plugins, maturity |
| (d) dated row | 2026-11-16; replaced pick Brave (the Linux PDF viewer, parity pick); revisit if Brave covers forms and ink | 2026-11-16; replaced pick mpv; revisit if mpv gains a native UI | 2026-11-16; replaced pick Pinta; revisit when Pinta is mature on Windows |
| (e) owner approval | 2026-11-16 | 2026-11-16 | 2026-11-16 |

## Consequences
- The orphaned Flameshot config removal is follow-up I-10 (the chezmoi source `home/dot_config/flameshot/flameshot.ini`, its `home/.chezmoiignore` lines and the `docs/architecture/tool-ownership.md` exception).

## See also

On 2026-12-31, [native window and screen captures](../../work/active/T-0032-niri-trial-session/ticket.md#native-screenshot-privacy-on-two-displays-on-december-31) hid KeePassXC on two virtual displays. [Brave’s live preview](../../work/active/T-0032-niri-trial-session/ticket.md#brave-screen-sharing-on-december-31) also hid KeePassXC on one virtual display. [Interactive regions](../../work/active/T-0032-niri-trial-session/ticket.md#capture-privacy-on-december-31) included KeePassXC. OBS hid KeePassXC and a Dux notification in a guest recording. Remote viewing remains unverified.

Linux screenshots and image editing are in [ADR-0057](0057-wayland-screenshots-and-image-editing.md), Linux PDF tools in [ADR-0058](0058-linux-document-and-pdf-productivity.md), and office suites in [ADR-0071](0071-office-suites-by-profile.md); those are proposals, so the rows above stand until each is decided. Screen sharing is a separate job, owned by [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md#screencast-portal-p0-functionality-p1-replacement-experiment).

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Keep `imv` and `mpv` on Niri? | Decide after real use | The [comparison](../../research/ideas-from-public-configs.md#tools-the-other-setups-use-2026-12-30) shows what other setups use. The laptop trials will show whether these tools meet the owner’s needs. |
| Accept the remaining proposed rows? | Yes, except the Linux rows that ADR-0057, ADR-0058 and ADR-0071 compare | They record what is in use. |
