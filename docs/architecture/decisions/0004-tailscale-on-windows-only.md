---
adr: 4
title: "Tailscale on a WSL PC: Windows host only"
status: decided-unverified
date: 2026-11-15
platforms: [windows, wsl]
domain: networking
areas: [vpn]
permits: [tailscale-on-windows]
forbids: [tailscale-inside-wsl]
amends: []
supersedes: []
superseded_by: []
related: [T-0047]
documentation:
  schema_version: 1
  id: ADR-0004
  kind: adr
  status: decided-unverified
  summary: "WSL reaches the tailnet through Windows; other hosts are in ADR-0029"
  review:
    approval_ref: "../../work/archive/2026/T-0047-nixos-wsl/ticket.md#decision-2026-11-15-user"
    summary_by: agent
---

# ADR-0004: Tailscale on a WSL PC: Windows host only
Status: decided-unverified (installed on the Windows PC; reaching the tailnet from WSL not tested) · Date: 2026-11-15 · Sources: T-0047 ticket and plan, docs/platforms/wsl/windows-and-wsl.md

**Decision:** On a personal PC with WSL, Tailscale runs on Windows and not inside WSL.

**Why:** One VPN node per machine avoids routing and DNS conflicts.

**Still open:** Sign in on Windows and reach one tailnet host from WSL.

This ADR covers WSL PCs only; ADR-0029 covers the NixOS desktop. Amended by [ADR-0029](0029-networking-and-remote-access.md): no Tailscale on work hosts (owner 2026-11-16).

## Decision
On a WSL PC, Tailscale is installed on Windows only. `ops/system-setup.sh` leaves `ENABLE_TAILSCALE` at 0 on wsl, and WSL reaches the tailnet through Windows.

## Why
- One VPN node on the machine (owner decision 2026-11-15, [T-0047](../../work/archive/2026/T-0047-nixos-wsl/ticket.md#decision-2026-11-15-user): "Tailscale: Windows only.").
- Fewer routing and DNS conflicts between Windows and WSL (session decision 2026-11-15).
- WSL only needs outbound tailnet access today.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| Tailscale inside NixOS-WSL | Gives WSL its own tailnet IP and Tailscale SSH, but is a second device with its own auth and routing. Only needed for inbound access to WSL; stays the option if that need appears. |
| Both | Most complex; both sets of problems. |

## Discarded
None recorded.

## Consequences
- With Tailscale off, sys-setup does not enable linger: user timers (update timers, the CBM units) run only while a WSL session is open.
- Acceptance checks outbound tailnet access from WSL (T-0047 Slice 4); unverified until then.
- Revisit if inbound access to WSL (its own IP, Tailscale SSH) is needed.
