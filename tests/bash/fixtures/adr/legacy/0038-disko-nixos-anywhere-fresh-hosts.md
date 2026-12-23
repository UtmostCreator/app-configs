---
adr: 38
title: "Disk layout for new NixOS installs (Disko, LUKS2)"
status: decided-unverified
date: 2026-11-22
platforms: [nixos]
areas: [install, disks, nixos-system, recovery]
permits: [disko-fresh-host, attached-ssd-preparation, vm-test-first]
forbids: [format-source-desktop-disks, disk-path-not-by-id, disko-in-sys-update, implicit-target-host, copied-host-secrets]
amends: []
supersedes: []
superseded_by: []
related: []
---

# ADR-0038: Disk layout for new NixOS installs (Disko, LUKS2)
Status: decided-unverified · Date: 2026-11-22
