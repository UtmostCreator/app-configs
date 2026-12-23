---
adr: 78
title: "One owner per installed command"
status: proposed
date: 2026-12-22
platforms: [linux, nixos, macos, wsl]
domain: governance
areas: [path-owners, audit, packages]
permits: [owner-duplicate-allowlist]
forbids: [removing-hm-copy-of-allowlisted-duplicate]
amends: [21]
supersedes: []
superseded_by: []
related: [6, 14, 30, T-0029, T-0047]
documentation:
  schema_version: 1
  id: ADR-0078
  kind: adr
  status: proposed
  summary: "Each command has one installer; duplicates only warn"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0078: One owner per installed command
Status: proposed (no owner quote covers this rule; the check is not written) · Date: 2026-12-22 (moved from ADR-0021 P6, written 2026-11-16) · Amends: [ADR-0021](0021-cross-platform-parity-and-profiles.md) (takes over its P6 row)

**Proposal:** each command has one install owner. A short allowlist names the duplicates that must stay. An audit check warns about the rest.

**Why:** when two copies are installed, PATH order decides which one runs, and an old copy can hide an update. On the desktop, the system copy of VS Code was 1.119 while Home Manager had 1.146.

**Still open:** the owner has not approved the rule. The check and the clean-up are not done.

[ADR-0014](0014-tool-stack-recap.md) assigns owners per concern; this record adds a rule per binary, with the owner directories and allowlist below.

## Proposed decision

Each command has one install owner from the list below. A short allowlist names the duplicates that stay. An audit check warns about every other duplicate and never removes anything.

## Owner directories
1. Home Manager: the `home-manager-path` element of the user's nix profile, and on macOS the nix-darwin HM directory `/etc/profiles/per-user/<user>/bin` (`useUserPackages` in `nix/flake.nix`).
2. Other imperative nix profile elements: only chezmoi, mise, home-manager and lefthook are allowed. This four-element allowlist is new. Today `live_nix_profile` only flags files that collide with Home Manager (`profile_hm_conflicts` in `ops/lib/profile-conflicts.sh`, called from `ops/audit.sh`); the planned `live_owner_duplicates` check enforces the allowlist. The desktop already breaks this allowlist; see [Known violations](#known-violations-not-allowlisted).
3. `/run/current-system/sw/bin` (NixOS, and nix-darwin on macOS).
4. The Homebrew prefix: `bin`, plus `opt/*/bin` for keg-only formulae.
5. mise installs and shims.
6. `~/.local/bin`: vendor binaries (ADR-0006) and chezmoi scripts.

Not owners: OS base directories (`/usr/bin`, `/bin`, `/usr/sbin`, the macOS `/usr/bin/git` and `curl` shims, Ubuntu's apt `/usr/bin/docker`). They are ignored; PATH order decides which copy runs. The NixOS base and desktop-module packages (for example xz, man-db, glib, shared-mime-info, wireplumber) also appear in /run/current-system/sw/bin and duplicate Home Manager copies; the NixOS base set is ignored like the OS base directories, so the planned WARN does not flag it. Only packages the repo or the hand-edited system configuration add on top of that set are checked.

## Allowlist of intentional duplicates
| Binary | Where it comes from | Why both stay |
|---|---|---|
| fish | NixOS `programs.fish` (`ops/system-setup.sh`) and Home Manager (`nix/modules/home/cli.nix`) | the system copy is the login shell; the HM copy is the interactive tool set |
| git, curl | HM `nix/modules/common/packages.nix` on every host; the NixOS-WSL system (`ops/system-setup.sh`); curl also comes from the NixOS base packages on the desktop, while git is not in the desktop system path | bootstrap needs them before Home Manager exists |
| docker | HM `nix/modules/home/dev.nix` and `nix/modules/nixos/docker.nix`. The HM `docker` is the full package (CLI plus moby daemon binaries; dockerd resolves to moby), not only the CLI; ADR-0030 proposes docker-client as an optional row | until the 0030 docker-client row is decided, the allowlist covers the full HM docker package (including dockerd, containerd and runc); docker-client still ships the HM docker binary. HM is the only owner on hosts without NixOS (Ubuntu WSL, linux-cli non-NixOS, macOS); on NixOS the daemon module adds a second copy (see ADR-0030) |

The HM copy of an allowlisted duplicate is never removed.

## Known violations (not allowlisted)
Found by the live inventory of the linux-desktop host on 2026-11-16, with the imperative elements re-read on 2026-12-22. Each is proposed for removal or a decision; none is applied by this ADR. HM wins on PATH for all system copies.

| Item | Where it comes from | Follow-up | Status |
|---|---|---|---|
| brave, keepassxc, neovim, vscode, opencode, wget (system copies) | the hand-edited /etc/nixos/configuration.nix environment.systemPackages (lines 150-161 as of 2026-11-16; machine-local, will drift). HM wins: vscode 1.119 vs 1.146, neovim 0.12.2 vs 0.12.6, opencode 1.15.13 vs 2.2.6 | remove the system copies: T-0029 | Pr |
| firefox (system copy) | programs.firefox.enable in the hand-edited /etc/nixos/configuration.nix (line 146 as of 2026-11-16; machine-local, will drift) | remove: T-0029 | Pr |
| universal-ctags (system copy) | the hand-edited /etc/nixos/configuration.nix environment.systemPackages, not `nix/modules/nixos/default.nix` (only the build-only pilot host imports that module; see T-0029:34 and :42). Unintended: no reason recorded in commit 8aaa94ef | remove the system copy: T-0029 | Pr |
| gcc, gnumake, gnupg, sqlite, yamllint; new since November: google-cloud-sdk, libxml2, maestro, miller (imperative nix profile elements) | outside the four-element allowlist | per element: keep (move into Home Manager) or remove (new follow-up row). python312 is resolved: `python3` is in `nix/modules/home/dev.nix` (owner decision 2026-11-17), and the element was gone from the live profile on 2026-12-22 | Pr |
| rg, fd, jq, node, shellcheck, actionlint (mise global shadows of the HM copies) | mise globals (2026-11-16; not re-checked since) | remove: ADR-0014 makes mise per-project only, and this ADR asks for one owner | Pr |
| uv in ~/.local/bin, first on PATH before the HM uv | owner directory 6 allows only vendor binaries (ADR-0006) and chezmoi scripts | remove | Pr |
| `jq` and `gdu` in ~/.local/bin (seen 2026-12-22) | not vendor binaries under ADR-0006, and not chezmoi scripts | decide per tool: declare it or remove it | Pr |

## The planned check
- `live_owner_duplicates` in `ops/audit.sh --live` (planned, not yet written; the check, not the ADRs). It skips what `live_nix_profile` already reports.
- Severity WARN, not FAIL: the repo-audit timer runs `--live` and raises a toast on any FAIL (`nix/modules/home/scripts/repo-audit.sh`).
- Tests: planned tests/bash/audit-owner-duplicates.bats (not yet created), with seeded directories, one allowlisted and one unlisted duplicate. A change to `ops/audit.sh` or `ops/lib/*` runs the full `bats tests/bash` suite (AGENTS.md).
- The planned check must define how it recognises the NixOS base and desktop-module set (for example system-path entries not declared by the repo systemPackages or programs.* settings or by the hand-edited configuration, computed from an eval or from a named static list), and the planned audit-owner-duplicates.bats gets a case for it. The method is left to follow-up I-01.

## Consequences
- Nothing is removed by this ADR. System copies are cleaned up under [T-0029](../../work/active/T-0029-nixos-system-ownership/ticket.md).
- Unknown: PATH order for allowlisted duplicates (check with `type -a <binary>`).

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Should each command have one install owner, with this allowlist and a WARN-only audit check? | Yes | Unexplained duplicates still exist on the desktop. A warning finds them without blocking an update. |
| Move the hand-installed profile packages into Home Manager, or remove them? | Decide per tool; declare the ones in weekly use | The four-element allowlist cannot pass until they have an owner. |
