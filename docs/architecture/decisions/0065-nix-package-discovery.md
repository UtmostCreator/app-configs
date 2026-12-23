---
adr: 65
title: "Find and run Nix packages without installing them"
status: proposed
date: 2026-12-13
platforms: [linux, nixos]
domain: developer-tools
areas: [nix, package-discovery, development, tooling, small-executable-index, interactive-comma-trial, pinned-native-nix]
permits: []
forbids: [automatic-command-not-found-execution, comma-in-automation, new-indexing-timer]
amends: []
supersedes: [60]
superseded_by: []
related: [14, 21, 31, 46, 52, 54, 87]
documentation:
  schema_version: 1
  id: ADR-0065
  kind: adr
  status: proposed
  summary: "Proposed: a small command index, plus a test of Comma"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0065: Find and run Nix packages without installing them
Status: proposed · Date: 2026-12-13

**Proposal:** find packages with the small prebuilt index, run them with native `nix shell` or `nix run`, and try Comma for interactive use only.

**Why:** occasional tools then need no permanent install, and repeatable work stays pinned.

**Still open:** nothing is integrated; no profile installs nix-index, so discovery runs on demand with `nix shell` or `nix run`. One VM trial passed. Stale entries, launch failures and cost still need measuring before the owner decides.

## Proposed decision

Use pinned native `nix shell`, `nix run` and project dependencies for
repeatable work. Prefer the executable-only nix-index-database for discovery
once validated. Trial Comma for interactive execution with an explicit package
source and caching disabled. [Commands and validation](../../platforms/nixos/nix-package-discovery.md)

| Option | Proposal |
| --- | --- |
| Small prebuilt index | Preferred. The x86-64 Linux asset was about 1.85 MB versus 113.44 MB for the full index in the [reviewed release](https://github.com/nix-community/nix-index-database/releases/tag/2026-11-29-110327). |
| Full index or local generation | Full index for demonstrated header or library searches. A local index against a selected input is a fallback when pin mismatch matters, and still depends on binary cache coverage. Measure its build cost away from the daily laptop. |
| Comma | Interactive trial only. Preview matches, verify the resolved executable and keep automation on native Nix. |
| Occasional or recurring tools | Use a temporary shell for occasional tools, Home Manager for shared recurring tools and a project flake or mise for project dependencies. Avoid mutable profile installs for occasional tools. |
| Maintenance utilities | Keep existing nh, nvd and nom ownership. Consider nvd for closure diffs on Niri when there is a use case. [ADR-0087](0087-interactive-nix-build-output.md) owns nom. Defer dix. Keep Niri staging, verification and rollback with sys-update. |

## Reproducibility

1. The database is a discovery hint. Its upstream job indexes moving
   nixpkgs. A flake pin fixes the downloaded snapshot, and a nixpkgs
   `follows` aligns wrapper builds. Indexed attributes and versions can still
   differ from the executable package source. Confirm each candidate against
   the intended pin. [Database workflow](https://github.com/nix-community/nix-index-database/blob/8b44a868d76dad6f757029e918541b3803a3539d/.github/workflows/update.yml)
2. Comma needs an explicit package source, an unset `NIX_PATH` and cache
   level 0. [Reasons in the runbook](../../platforms/nixos/nix-package-discovery.md#why-comma-needs-these-settings)
3. An upstream nixpkgs reference uses upstream packages. Continue to use
   repository-configured packages for overlays and Niri's unfree policy.
   Temporary execution can realise store paths and runs under the user's
   normal permissions.

## Ownership and rollout

Start with a disposable x86-64 Linux guest using the pinned upstream wrappers
and sample commands in the runbook. A subsequent integrated Niri trial should
use a dedicated Home Manager module consuming only the
`nix-index-with-small-db` and `comma-with-db` packages. Both have small
database variants in the reviewed upstream source. Prefer those wrappers to
enabling another Home Manager program or command-not-found handler.
If adopting Comma, scope the explicit nixpkgs path, unset `NIX_PATH` and
cache level 0 to both `comma` and `,`. Keep the repo lock under the
existing lifecycle. [Upstream wrapper definitions](https://github.com/nix-community/nix-index-database/blob/8b44a868d76dad6f757029e918541b3803a3539d/default.nix)

Niri imports the shared CLI profile and selects its development tools
individually. Leave standalone development timers with their current
profiles. Validate the Niri and Niri Btrfs outputs first, then evaluate
adoption for Linux desktop and CLI. Check each WSL profile separately.
No profile declares a bare nix-index, so adopting the wrapper needs no
removal.

The [disposable Niri VM trial](../../platforms/nixos/nix-package-discovery.md#disposable-niri-vm-result)
read the small index, matched Comma's GNU hello executable to the exact
pinned native Nix path, and confirmed that a missing executable exited
without invoking Nix. Integration, stale attributes, launch failures,
overhead and release-specific security review remain open. Assess functionality (25%),
reliability (25%), compatibility (20%), resource use (10%), usability (10%)
and maintenance (10%) once those measurements exist.

## Carried over from ADR-0060

[ADR-0060](0060-nix-package-discovery-and-on-demand-execution.md) is superseded by this record. These points were only there:

- `nix search`, `nix shell` and `nix run` stay the method for scripts and CI.
- No unpinned CI dependency, implicit profile change or manual lock commit.
- Temporary execution is not a sandbox, and its store paths stay until garbage collection.
- Keep `nix shell nixpkgs#nix-index` as the manual fallback. Rollback removes the optional module; never delete store paths by hand.

## Consequences and rollback

- Occasional tools need a download at first use, and their files stay until garbage collection.
- The index can name a package that no longer has that command. Check the match before running it.
- Undo: remove the optional module. Native `nix shell` and `nix run` keep working.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Trial the small index with Comma in the Niri profile for 14 days? | Yes, after stale entries and failures are measured in a guest | It changes no default, and automation stays on native Nix. |
| Adopt it on the other hosts at the same time? | No | Prove it on one host first. |
