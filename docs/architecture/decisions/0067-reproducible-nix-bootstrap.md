---
adr: 67
title: "Pinned Nix installer and first-run tools"
status: decided-unverified
date: 2026-12-13
platforms: [linux, macos, wsl]
domain: provisioning
areas: [bootstrap, nix, reproducibility, verified-installer-assets, locked-bootstrap-tools]
permits: []
forbids: [rolling-installer-downloads, mutable-bootstrap-package-resolution]
amends: []
supersedes: []
superseded_by: []
related: [14, 66, T-0008, T-0063, T-0071]
documentation:
  schema_version: 1
  id: ADR-0067
  kind: adr
  status: decided-unverified
  summary: "Installer and first tools are pinned by checksum"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0067: Pinned Nix installer and first-run tools
Status: decided-unverified · Date: 2026-12-13

**Decision:** a first install uses one pinned, checksum-verified Nix installer. Its first tools come from the repository lock.

**Why:** two machines set up on different days then get the same versions.

**Not confirmed by the owner:** this is built and in use, but no owner words approving it were found.

**Still open:** `ops/install.sh`, the only install script since 2026-12-25, does this, and tests cover it. No cold install on Linux, macOS or WSL is recorded yet ([T-0071](../../work/archive/2026/T-0071-reproducible-bootstrap/ticket.md)).

## Decision

When Nix is absent on supported non-NixOS hosts, require a platform-specific
Determinate installer release, checked against the reviewed SHA-256 before
execution. Keep the current installer distribution (Determinate). It was kept, not compared with the upstream Nix installer. Check the installed
Determinate client version and its daemon before proceeding. Existing Nix
installations continue through the existing preflight.

Resolve missing chezmoi, mise, Lefthook and Home Manager from the repository
lock, using individual profile entries where appropriate. Install Home Manager
from the actual Home Manager input. Keep the existing first-switch transition
from a bootstrap Home Manager entry to Home Manager's managed package.

## Updates and verification

Update the installer version and digests together in a reviewed patch. Exercise
cold installation on each supported OS before accepting a new installer.

## Consequences and rollback

- A new installer release needs a reviewed change of its version and checksum.
- An outdated pin stops the first install instead of running unknown code.
- Undo: `git revert` the pin. Machines that already have Nix are not affected.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Do you approve the pinned, checksum-verified Determinate installer that a first install already uses? | Yes | A changed or replaced download then stops the install instead of running. |
