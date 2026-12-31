---
adr: 24
title: "Database clients: Beekeeper Studio everywhere, DBeaver on macOS, HeidiSQL on Windows"
status: partly-decided
date: 2026-11-16
platforms: [cross, windows]
domain: applications
areas: [database-clients, tool-selection]
permits: [beekeeper-studio, dbeaver-macos, heidisql-windows-exception]
forbids: []
amends: [11]
supersedes: []
superseded_by: []
related: [19, 21, T-0042]
documentation:
  schema_version: 1
  id: ADR-0024
  kind: adr
  status: partly-decided
  summary: "Sequel Ace stays on macOS until confirmed"
  review:
    approval_ref: "#owner-decisions-2026-11-16-quoted"
    summary_by: agent
---

# ADR-0024: Database clients: Beekeeper Studio everywhere, DBeaver on macOS, HeidiSQL on Windows
Status: partly-decided (Beekeeper, DBeaver on macOS and HeidiSQL are decided-unverified, owner 2026-11-16; Sequel Ace is inferred and needs confirmation; the mysql CLI row is proposed) · Date: 2026-11-16 · Amends: ADR-0011 (HeidiSQL changes from discarded to a permanent exception) · Sources: tool-selection design round 3

**Decision:** Beekeeper Studio on every OS, DBeaver as well on macOS, and HeidiSQL as a Windows-only exception. Since 2026-12-30, DBeaver waits until Beekeeper lacks something: see the Niri laptop below.

**Why:** the owner asked for each by name. Beekeeper is the shared tool; the others are additions.

**Still open:** whether Sequel Ace stays on macOS, and the `mysql` command line row.

**Built so far:** HeidiSQL is in both Windows manifests, and Sequel Ace is a macOS cask. Beekeeper is declared on the Niri laptop since 2026-12-30, and on no other system. DBeaver is not declared anywhere. On 2026-12-31, [Beekeeper queried a disposable SQLite database](../../work/active/T-0085-everyday-tool-choices/ticket.md#beekeeper-studio-on-december-31) in an offline Niri guest.

**Niri laptop, 2026-12-30:** the owner answered "Beekeeper Studio, unless DBeaver demonstrates a required advantage" ([T-0107](../../work/active/T-0107-choose-one-tool-per-job/ticket.md), row 3). An earlier list of the same day had named DBeaver. This keeps the decision of 2026-11-16. On macOS, DBeaver then waits for such an advantage too.

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md).

## Owner decisions (2026-11-16, quoted)
- "both Beekeeper Studio and hidesql" (Beekeeper on every OS; HeidiSQL on Windows, which is the owner exception already referenced in ADR-0011).
- "macos also add beaverdb" (DBeaver Community on macOS).
- Sequel Ace stays on macOS: inferred from "also add", because the owner did not ask to remove it (an inference, not a quote).

## Decision
One status per row. HeidiSQL is Exempt (an owner-decision exemption; no R1 test applies).

| Job | L / M / Win | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| Beekeeper Studio Community | `nix/modules/home/gui.nix`, ungrouped (nixpkgs beekeeper-studio 6.2.1 is available for Linux and aarch64-darwin in the pinned nixpkgs (meta.platforms evaluated, not built)) / cask (unverified) / manual | DBeaver CE; DataGrip | P+W | DU | Deferred (follow-up I-06) |
| DBeaver Community | none / cask dbeaver-community (unverified; nixpkgs dbeaver-bin 26.2.4: version confirmed by the reviewer; the darwin availability is attributed to the NixOS session's evaluation) / none | none | P+W | DU | Deferred (I-06) |
| HeidiSQL (Exempt) | none / none / `HeidiSQL.HeidiSQL`, permanent | none | P+W (GPL) | DU | In both manifests ([ADR-0043](0043-windows-winget-app-manifests.md)), run by hand |
| Sequel Ace | none / cask, kept as is / none | none | P+W | Pr (inferred from the DBeaver answer; needs owner confirmation) | Record |
| mysql CLI | Nix `mariadb` (`nix/modules/home/dev.nix`, Linux only) / brew mysql-client (keg-only, reason stated) / none | mycli; usql | P+W | Pr | Record |

## Follow-up I-06 (separate authorised change)
Beekeeper in `nix/modules/home/gui.nix` and a cask; DBeaver as a cask; a Windows entry for Beekeeper; update `docs/reference/app-options.yaml` and `docs/reference/app-catalog.md` (this ADR only cites them).

## Consequences
- The Beekeeper and DBeaver cask tokens and builds are unverified.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Keep Sequel Ace on macOS beside Beekeeper and DBeaver? | Yes for now; remove it if unused | It is installed, but the record only infers your answer. |
| Accept the `mysql` command line row? | Yes | It records what Linux and macOS install today. |
