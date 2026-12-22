---
adr: 4
title: "Tailscale runs on the Windows host only"
status: decided-unverified
date: 2026-11-15
platforms: [windows, wsl]
areas: [vpn]
permits: [tailscale-on-windows]
forbids: []
amends: []
supersedes: []
superseded_by: []
related: [T-0047]
documentation:
  schema_version: 1
  id: ADR-0004
  kind: adr
  status: decided-unverified
  summary: "Tailscale runs on the Windows host only"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0004: Tailscale runs on the Windows host only
Status: decided-unverified (not yet verified) · Date: 2026-11-15 · Sources: T-0047 ticket and plan, docs/platforms/wsl/windows-and-wsl.md

Amended by ADR-0029 (partly-decided: no Tailscale on work hosts, owner 2026-11-16; Tailscale is personal-profile only).

## Decision
Tailscale is installed on Windows only. sys-setup runs with `ENABLE_TAILSCALE=0` on wsl, and WSL reaches the tailnet through Windows.

## Why
- One VPN node on the machine (session decision 2026-11-15).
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
