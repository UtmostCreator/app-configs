---
adr: 19
title: "Platform scope: Linux, macOS and WSL2 first; Windows stays bounded"
status: decided
date: 2026-11-16
platforms: [cross, windows]
areas: [scope, platform]
permits: [bounded-windows-bootstrap, wsl-runtime-interop]
forbids: [windows-app-automation, windows-settings-apply, general-windows-layer, wsl-changing-windows]
amends: [18]
supersedes: []
superseded_by: []
related: []
---

# ADR-0019: Platform scope: Linux, macOS and WSL2 first; Windows stays bounded
Status: decided (owner decision 2026-11-16) · Date: 2026-11-16 · Amends: ADR-0002, ADR-0010, ADR-0011, ADR-0018 · Sources: owner decision 2026-11-16, project scope

Mentions ADR-0004, ADR-0016, ADR-0018.
