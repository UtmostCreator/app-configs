---
adr: 3
title: "Docker on WSL is one declarative engine inside NixOS-WSL"
status: decided-unverified
date: 2026-11-15
platforms: [wsl, nixos]
domain: developer-tools
areas: [docker]
permits: [nixos-docker-engine, explicit-docker-group]
forbids: [automatic-docker-group]
amends: []
supersedes: []
superseded_by: []
related: [T-0047]
documentation:
  schema_version: 1
  id: ADR-0003
  kind: adr
  status: decided-unverified
  summary: "One Docker engine inside NixOS-WSL; no automatic `docker` group"
  review:
    approval_ref: "../../work/archive/2026/T-0047-nixos-wsl/ticket.md#decision-2026-11-15-user"
    summary_by: agent
---

# ADR-0003: Docker on WSL is one declarative engine inside NixOS-WSL
Status: decided-unverified (built; never enabled on a real WSL host; rootless on WSL unverified) · Date: 2026-11-15 · Sources: T-0047 ticket and plan, docs/platforms/wsl/windows-and-wsl.md, `nix/modules/nixos/docker.nix`

**Decision:** Docker on WSL is one engine, run by NixOS inside NixOS-WSL and off by default.

**Why:** The desktop module already does this, and one engine avoids two daemons.

**Still open:** A real run on WSL, and whether rootless works there.

This ADR owns the WSL engine. [ADR-0030](0030-containers-and-local-services.md) (proposed) covers the Docker CLI and the other hosts, and leaves this engine unchanged.

## Decision
- NixOS `virtualisation.docker` through the existing docker module, enabled by sys-setup on request (off by default on wsl).
- On WSL, never added to the docker group automatically: the group is root-equivalent. (The desktop module does add the repo user by default.) Access is explicit (`DOCKER_GROUP=1`) or rootless (`DOCKER_ROOTLESS=1`, to be measured).
- A Windows `docker` command is not part of this decision. The idea is an open item in [T-0047](../../work/archive/2026/T-0047-nixos-wsl/ticket.md#open).

## Why
- One engine, one owner: the module already exists for the desktop.
- Declarative: rolls back with the system generation.
- No daemon, binary or TCP listener on the Windows side.
- Refused when Docker Desktop integration is present, so two daemons never meet.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| Docker Desktop | Good Windows integration, but a second daemon that conflicts with an engine inside the distro, plus licence terms (T-0041 deferred it as a "licence and integration choice"; it stays out on WSL). |
| Ubuntu `docker.io` via a WSL-only script | Imperative, and a WSL-only copy of what the NixOS module already does. |
| `docker.exe` + SSH context | A real Windows client, but needs sshd, keys and a listening port in WSL. |

## Discarded
Daemon on TCP 2375 (unauthenticated root), automatic docker group, a second engine on Windows.

## Consequences
- Acceptance exports the distro first (ADR-0007), then measures rootless; fallback is rootful plus group.
- Revisit if rootless fails on WSL or a Windows-side `docker` need appears that a shim cannot meet.
