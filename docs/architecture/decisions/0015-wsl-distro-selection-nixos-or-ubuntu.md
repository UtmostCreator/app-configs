---
adr: 15
title: "WSL distro: NixOS-WSL by default, Ubuntu supported; one profile"
status: decided-unverified
date: 2026-11-15
platforms: [wsl, nixos]
domain: provisioning
areas: [wsl, distro, nixos-wsl-default, ubuntu-on-wsl]
permits: []
forbids: [distro-profile-multiplication, silent-dual-install, bootstrap-touching-other-distros]
amends: [1]
supersedes: []
superseded_by: []
related: [T-0047]
documentation:
  schema_version: 1
  id: ADR-0015
  kind: adr
  status: decided-unverified
  summary: "NixOS-WSL is the default; Ubuntu support is in use as a rule, not confirmed by the owner"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0015: WSL distro: NixOS-WSL by default, Ubuntu supported; one profile
Status: decided-unverified 2026-11-15 (the owner chose NixOS-WSL on 2026-11-15, see [T-0047](../../work/archive/2026/T-0047-nixos-wsl/ticket.md#decision-2026-11-15-user); an agent acting as architect added Ubuntu support the same day, which the owner has not confirmed; NixOS-WSL implemented and verified on a real PC 2026-11-16, T-0047; Ubuntu path untested) · Date: 2026-11-15 · Amends: ADR-0001 · Sources: session decision 2026-11-15 (architect ruling), user-supplied outside research (unverified where it cites Microsoft docs), `nix/hosts/wsl/home.nix`, `ops/detect-host.sh`, `ops/system-setup.sh`

**Decision:** NixOS-WSL is the default distro. Ubuntu is supported where an employer requires a standard one (in use as a rule, not confirmed by the owner). Both use the `wsl` profile.

**Why:** One profile avoids copies, and Ubuntu keeps the setup usable at work.

**Still open:** The owner's answer on Ubuntu support (see "Open decisions"). Ubuntu has also never run on a real distro; [T-0040](../../work/active/T-0040-wsl-real-host-pass/ticket.md) tracks that.

Amends [ADR-0001](0001-wsl2-base-nixos-wsl.md), which says how the NixOS system is applied. [ADR-0042](0042-wsl-ubuntu-on-corporate-machines.md) (proposed) would allow NixOS-WSL on a work PC.

## Decision
- Both distros are supported under the one host profile `wsl`. Install only the one a machine needs: NixOS-WSL on the personal PC, Ubuntu where an employer requires a standard distro. They can coexist.
- One extra Home Manager output, wsl-nixos (the wsl home with `targets.genericLinux` forced off). `ops/detect-host.sh --hm-attr` (implemented) is the only place that chooses the output: NixOS gives wsl-nixos, otherwise wsl.
- The Windows bootstrap keeps targeting the distro named NixOS and never touches another distro.
- Ubuntu is installed by short manual steps: `wsl --install -d Ubuntu`, a user, wsl.conf with systemd, clone, `ops/install.sh`. Never sys-setup.

## Why
- Safe to allow: Microsoft supports side-by-side distros with separate filesystems, users and /nix stores (outside research, unverified). Shared (same caveat): the WSL VM (CPU/RAM), the network namespace (port clashes if both run the same service), the global .wslconfig, the Windows default distro.
- Home Manager's genericLinux is meant for non-NixOS distros only: on for Ubuntu, off for NixOS (the user's rule: keep genericLinux for non-NixOS Linux, off on NixOS).
- No profile-name multiplication: everything keyed on the name `wsl` stays.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| NixOS-only `wsl` profile, refuse other distros (first D0 design) | Simplest, but breaks Ubuntu at work. |
| New profile name from detect-host for NixOS-WSL | Touches every wsl-keyed site: chezmoiignore, readiness, install, seed, validators, tests. |
| genericLinux left on for both | Breaks the rule; effect on NixOS unproven. |
| A `-Distro NixOS or Ubuntu` switch in the Windows bootstrap now | Deferred. Trigger: a work machine needs Ubuntu provisioned automatically. Estimated medium effort; needs a second, apt-based system path. |

## Discarded
Separate repos or branches per distro; duplicated Home Manager modules; a generic distro-management framework; copying credentials or projects between distros; silently installing both.

## Consequences
- With both running: watch ports, memory and disk (two /nix stores). Pick the distro with `wsl -d <name>`; run `wsl --set-default NixOS` if Ubuntu was registered first.
- Corporate machines: WSL, the distro, Nix itself, external caches and proxy/certificates need employer approval. Ubuntu does not remove a ban on Nix; the installer must report the blocked dependency, not switch architecture.
- The Ubuntu path is covered only by detect-host, hm-switch and eval tests until someone runs the [six Ubuntu checks](../../platforms/wsl/setup.md#alternative-ubuntu) on a real Ubuntu distro.
- Where this record differs from the T-0047 plan, [the plan's outcome section](../../work/archive/2026/T-0047-nixos-wsl/plan.md#final-design-and-outcome-2026-11-16) lists the differences: genericLinux stays on in the `wsl` output for Ubuntu, and preflight does not refuse a non-NixOS WSL host.

## Open decisions
| Question | Recommended | Why |
|---|---|---|
| Is Ubuntu a supported, manually installed WSL alternative where an employer requires it, with NixOS-WSL as the default? | Yes | An employer may accept only a standard distro. The rule is already in the setup guide, but only an agent decided it. |
