---
adr: 97
format: 2
status: accepted
date: 2026-12-28
platforms: [wsl, nixos]
domain: provisioning
tags: [wsl, distro, nixos-wsl]
decided_on: 2026-12-28
approval:
  by: "owner"
  ref: "../../work/active/T-0040-wsl-real-host-pass/ticket.md#decision-2026-12-28-nixos-only"
supersedes: [15, 42]
related: [1, 92, T-0040]
permits: [nixos-wsl]
forbids: [other-wsl-distros]
documentation:
  schema_version: 1
  id: ADR-0097
  kind: adr
  summary: "WSL2 runs NixOS-WSL only; no other distro is supported"
---

# ADR-0097: Which Linux distribution runs in WSL2

## Decision

On WSL2 this repository supports NixOS-WSL only. No other distribution is supported or documented.

This does not authorise a change to any computer. Code written for another distribution is removed in a separate, tested change.

## Context and decision drivers

- NixOS-WSL is the only distribution proven on a real PC.
- A second distribution was documented but never run, and added steps, tests and a second Home Manager output to keep.

## Options and rationale

| Option | Relevant benefit | Limitation / cost / risk | Disposition |
| --- | --- | --- | --- |
| Keep a second distribution as an alternative | Usable where an employer accepts only a standard distribution | Never tested; more to maintain | rejected |
| NixOS-WSL only | One path, the tested one | Nothing to offer where NixOS is not allowed | chosen |

## Consequences

- Benefits: less to document, test and keep.
- Costs and accepted risks: a work computer that may not run NixOS-WSL gets no setup from this repository.
- Obligations: none.
