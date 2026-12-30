---
adr: 30
title: "Docker and containers: command line and engine per host"
status: proposed
date: 2026-11-16
platforms: [cross, windows]
domain: developer-tools
areas: [containers, docker, local-services, tool-selection]
permits: []
forbids: [docker-desktop]
amends: [3, 11]
supersedes: []
superseded_by: []
related: [15, 19, 21, T-0038, T-0042]
documentation:
  schema_version: 1
  id: ADR-0030
  kind: adr
  status: proposed
  summary: "Proposed: one Docker CLI, one engine per host, no Docker Desktop"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0030: Docker and containers: command line and engine per host
Status: proposed (no row is owner-decided) · Date: 2026-11-16 · Would amend: ADR-0003 and ADR-0011 (ADR-0011's Docker Desktop deferral would become a discard) · Sources: tool-selection design round 3

**Proposal:** Home Manager supplies the Docker command line. Each host has one engine: the NixOS module on NixOS, the distro engine on other Linux, Colima on macOS and none on Windows itself. Docker Desktop would be discarded on every host.

**Why:** two engines on one machine conflict, and Docker Desktop adds licence terms.

**Still open:** the owner has not accepted the rows. Until then ADR-0011 keeps Docker Desktop deferred, and only WSL rules it out ([ADR-0003](0003-docker-on-wsl-one-engine-in-nixos.md)). `linux-niri` has the Docker engine since 2026-12-30.

**Built ahead of the decision; the owner has not confirmed it.** The command line, buildx, the NixOS engine module and Colima on macOS are in the repo. An engine on a real WSL host is untested. On the Niri laptop the engine runs, and `hello-world` ran on 2026-12-30 ([T-0082](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md#left-to-do-2026-12-30)).

Notation, parity and profiles: [ADR-0021](0021-cross-platform-parity-and-profiles.md). Windows additions are bounded by [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md). The WSL engine is ADR-0003's; the distro choice is [ADR-0097](0097-wsl2-runs-nixos-only.md)'s: NixOS-WSL only.

## Proposed decision
One status per row.

| Job | Pick | Alternatives | P/W | Status | Now |
|---|---|---|---|---|---|
| CLI | Home Manager docker plus buildx on every host that imports `nix/modules/home/dev.nix` (all Unix hosts except `linux-niri`). The package also ships daemon binaries. On the desktop its CLI comes first and talks to the system's daemon; other hosts are unverified ([evidence](../../work/archive/2026/T-0038-colima-darwin-only/evidence/drvpaths.md#docker-command-line-on-the-desktop)). An allowlisted duplicate ([ADR-0078](0078-one-owner-per-binary.md)) | Podman CLI | P+W | Pr | Record |
| compose, Linux | HM composeSupport, checked on the desktop for the desktop and `wsl` packages ([evidence](../../work/archive/2026/T-0038-colima-darwin-only/evidence/drvpaths.md)). A real WSL host is untested | none | P+W | Pr | Record |
| docker-client (optional) | replace the full HM `docker` package with docker-client, which exists in the pin, so no daemon binaries ship from Home Manager | keep the full package | P+W | Pr | Deferred |
| compose, macOS | brew docker-compose (`nix/modules/darwin/homebrew.nix`, reason stated); a possible duplicate if the Nix darwin docker also ships compose (unverified) | none | P+W | Pr | Record; verify (I-08) |
| Engine, NixOS and NixOS-WSL | the NixOS module (ADR-0003) | Podman; rootless Docker | P+W | Pr | Record |
| Engine, linux-cli (non-NixOS) | the distro engine, installed by the user; the repo ships only the CLI | same | P+W | Pr | Record |
| Engine, linux-cli on NixOS | the NixOS module: `ops/system-setup.sh` enables docker there (ENABLE_DOCKER, default on) | same | P+W | Pr | Record |
| Engine and CLI, linux-niri | the NixOS module, enabled in `nix/hosts/linux-niri/system.nix` since 2026-12-30; it brings the CLI too | rootless Podman | P | Pr | Built |
| Engine, macOS | Colima, installed on macOS only since T-0038 (`nix/modules/home/dev.nix`) | OrbStack | P+W | Pr | Record |
| Engine, Windows host | none; use the WSL engine. A docker.cmd shim needs its own ADR (ADR-0019) | none | P+W | Pr | Record |
| Discard | Docker Desktop; XAMPP. Laravel Herd on macOS is undeclared, so inventory it first | none | none | Pr | none |

## Consequences
- Accepting this changes ADR-0003 and ADR-0011 in notes only; no engine changes.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Accept the container set as it runs today, and discard Docker Desktop? | Yes | The repo already works this way. One engine per host avoids conflicts. |
| Should `linux-niri` get Docker? | Answered 2026-12-29: the owner uses Docker ([T-0101](../../work/active/T-0101-replace-gnome-with-niri/ticket.md)) | An unused root daemon costs memory and widens access. |
