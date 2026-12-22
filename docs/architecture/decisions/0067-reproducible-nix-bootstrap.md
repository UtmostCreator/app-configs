---
adr: 67
title: "Reproducible Nix bootstrap inputs"
status: decided-unverified
date: 2026-12-13
platforms: [linux, macos, wsl]
areas: [bootstrap, nix, reproducibility]
permits: [verified-installer-assets, locked-bootstrap-tools]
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
  summary: "Reproducible Nix bootstrap inputs"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0067: Reproducible Nix bootstrap inputs
Status: decided-unverified · Date: 2026-12-13

## Decision

When Nix is absent on supported non-NixOS hosts, require a platform-specific
Determinate installer release, checked against the reviewed SHA-256 before
execution. Keep the current installer distribution. Check the installed
Determinate client version and its daemon before proceeding. Existing Nix
installations continue through the existing preflight.

Resolve missing chezmoi, mise, Lefthook and Home Manager from the repository
lock, using individual profile entries where appropriate. Install Home Manager
from the actual Home Manager input. Keep the existing first-switch transition
from a bootstrap Home Manager entry to Home Manager's managed package.

## Updates and verification

Update the installer version and digests together in a reviewed patch. Exercise
cold installation on each supported OS before accepting a new installer.
