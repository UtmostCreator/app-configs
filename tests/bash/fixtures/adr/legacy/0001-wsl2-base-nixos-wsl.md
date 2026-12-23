---
adr: 1
title: "WSL2 system setup: NixOS-WSL with sys-setup and Home Manager"
status: decided-unverified
date: 2026-11-15
platforms: [wsl, nixos]
areas: [wsl, sys-setup, home-manager]
permits: [nixos-wsl, standalone-home-manager, sys-setup]
forbids: [nixosConfigurations-for-wsl]
amends: []
supersedes: []
superseded_by: []
related: []
---

# ADR-0001: WSL2 system setup: NixOS-WSL with sys-setup and Home Manager
Status: decided-unverified (ran on a real WSL install on 2026-11-16; the owner has not yet confirmed the move to `decided`) · Date: 2026-11-15 · Sources: T-0047 ticket and plan (Decision), docs/platforms/wsl/windows-and-wsl.md, `docs/architecture/tool-ownership.md`

Mentions ADR-0015.
