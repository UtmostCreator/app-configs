---
adr: 78
title: "One owner per installed command"
status: proposed
date: 2026-12-22
platforms: [linux, nixos, macos, wsl]
domain: governance
areas: [path-owners, audit, packages, owner-duplicate-allowlist]
permits: []
forbids: [removing-hm-copy-of-allowlisted-duplicate]
amends: []
supersedes: []
superseded_by: []
related: [6, 14, 21, 30, T-0029, T-0047, T-0086]
documentation:
  schema_version: 1
  id: ADR-0078
  kind: adr
  status: proposed
  summary: "Proposed: each command has one installer; duplicates only warn"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0078: One owner per installed command
Status: proposed (no owner quote covers this rule; the check is not written) · Date: 2026-12-22 (moved from ADR-0021 P6, written 2026-11-16) · Takes over the proposed row P6 of [ADR-0021](0021-cross-platform-parity-and-profiles.md)

**Proposal:** each command has one install owner. A short allowlist names the duplicates that must stay. An audit check warns about the rest.

**Why:** when two copies are installed, PATH order decides which one runs, and an old copy can hide an update. On the desktop, the system copy of VS Code was 1.119 while Home Manager had 1.146.

**Still open:** the owner has not approved the rule. The check and the clean-up are not done.

[ADR-0014](0014-tool-stack-recap.md) assigns owners per concern; this record adds a rule per binary, with the owner directories and allowlist below.

## Proposed decision

Each command has one install owner from the list below. A short allowlist names the duplicates that stay. An audit check warns about every other duplicate and never removes anything.

## Owner directories
1. Home Manager: the `home-manager-path` element of the user's nix profile, and, where Home Manager is part of the system, `/etc/profiles/per-user/<user>/bin`: macOS (`useUserPackages` in `nix/flake.nix`) and `linux-niri` (`nix/hosts/linux-niri/system.nix`).
2. Other imperative nix profile elements: only chezmoi, mise, home-manager and lefthook are allowed. This four-element allowlist is new. `linux-niri` needs none of them: its system supplies chezmoi, mise and lefthook, and step B in [T-0105](../../work/archive/2026/T-0105-owner-questions/ticket.md#to-do-at-the-laptop) removes the old copies. Today `live_nix_profile` only flags files that collide with Home Manager (`profile_hm_conflicts` in `ops/lib/profile-conflicts.sh`, called from `ops/audit.sh`); the planned `live_owner_duplicates` check enforces the allowlist. The desktop already breaks this allowlist; see [known duplicates](../../work/active/T-0086-one-installer-per-command/ticket.md#known-duplicates-on-the-desktop).
3. `/run/current-system/sw/bin` (NixOS, and nix-darwin on macOS).
4. The Homebrew prefix: `bin`, plus `opt/*/bin` for keg-only formulae.
5. mise installs and shims.
6. `~/.local/bin`: vendor binaries (ADR-0006) and chezmoi scripts.

Not owners: OS base directories (`/usr/bin`, `/bin`, `/usr/sbin`, the macOS `/usr/bin/git` and `curl` shims, Ubuntu's apt `/usr/bin/docker`). They are ignored; PATH order decides which copy runs. The NixOS base and desktop-module packages (for example xz, man-db, glib, shared-mime-info, wireplumber) also appear in /run/current-system/sw/bin and duplicate Home Manager copies; the NixOS base set is ignored like the OS base directories, so the planned WARN does not flag it. Only packages the repo or the hand-edited system configuration add on top of that set are checked.

## Allowlist of intentional duplicates
| Binary | Where it comes from | Why both stay |
|---|---|---|
| fish | NixOS `programs.fish` (`ops/system-setup.sh`) and Home Manager (`nix/modules/home/cli.nix`) | the system copy is the login shell; the HM copy is the interactive tool set |
| git, curl | HM `nix/modules/common/packages.nix` on every host except `linux-niri`, where git comes from the system only; the NixOS-WSL system (`ops/system-setup.sh`); curl also comes from the NixOS base packages on the desktop, while git is not in the desktop system path | bootstrap needs them before Home Manager exists |
| docker | HM `nix/modules/home/dev.nix` and `nix/modules/nixos/docker.nix`. The HM `docker` is the full package (CLI plus moby daemon binaries; dockerd resolves to moby), not only the CLI; ADR-0030 proposes docker-client as an optional row | until the 0030 docker-client row is decided, the allowlist covers the full HM docker package (including dockerd, containerd and runc); docker-client still ships the HM docker binary. HM is the only owner on hosts without NixOS (linux-cli non-NixOS, macOS); on NixOS the daemon module adds a second copy (see ADR-0030), except on `linux-niri`, where that module is the only owner |

The HM copy of an allowlisted duplicate is never removed.

## Known duplicates and the check

The duplicates found on the desktop, and the design of the check, are in [T-0086](../../work/active/T-0086-one-installer-per-command/ticket.md#known-duplicates-on-the-desktop). None is removed by this record. The check gives WARN, not FAIL, because the audit timer raises a notification on any FAIL.

## Options compared

| Option | Use when | Avoid when |
| --- | --- | --- |
| No rule, as now | One tool installs everything | Several do, as here: an old copy can hide an update |
| One owner, and a warning for the rest (proposed) | Some duplicates must stay | A duplicate must stop an update |
| The check fails | Every known duplicate is solved | Today: each audit would raise an alarm |
| Remove duplicates automatically | Never here | A removed copy can be the one that bootstrap or login needs |

## Consequences
- Nothing is removed by this ADR. System copies are cleaned up under [T-0029](../../work/active/T-0029-nixos-system-ownership/ticket.md).
- Unknown: PATH order for allowlisted duplicates (check with `type -a <binary>`).

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Should each command have one install owner, with this allowlist and a WARN-only audit check? | Yes | Unexplained duplicates still exist on the desktop. A warning finds them without blocking an update. |
| Move the hand-installed profile packages into Home Manager, or remove them? | Decide per tool; declare the ones in weekly use | The four-element allowlist cannot pass until they have an owner. |
