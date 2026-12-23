---
adr: 77
title: "Publishing ready-made WSL and ISO images"
status: proposed
date: 2026-12-22
platforms: [nixos, wsl]
domain: provisioning
areas: [release, installer, wsl, checksums, local-image-builds, image-digest-in-release-evidence]
permits: []
forbids: [public-image-without-privacy-check, images-containing-secrets]
amends: []
supersedes: []
superseded_by: []
related: [1, 7, 38, 49, 66, 67, T-0047, T-0070]
documentation:
  schema_version: 1
  id: ADR-0077
  kind: adr
  status: proposed
  summary: "Proposed: do not publish install images yet"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0077: Publishing ready-made WSL and ISO images
Status: proposed · Date: 2026-12-22 · Cites: [ADR-0066](0066-immutable-nix-verification.md) (release evidence), [ADR-0001](0001-wsl2-base-nixos-wsl.md) (WSL base)

**Proposal:** do not publish images yet. Keep building them locally, and record their checksums.

**Why:** a ready-made image speeds up a new machine, but it must be rebuilt for security updates and must never contain personal data. With one owner and a few machines, that upkeep costs more than it saves.

**Still open:** the owner has not confirmed "not yet".

## Context

- The Niri installer ISO is built from the flake. The release check records its SHA-256 (`ops/ci-release.sh`), but the workflow uploads only the evidence file, not the ISO.
- WSL starts from the upstream NixOS-WSL image, pinned with a checksum in `ops/windows/bootstrap.ps1`. We build no WSL image of our own.
- Other projects do publish. A web search shows that eh8/chenglab offers a WSL file and an ISO. Whether it publishes checksums was not confirmed.

## Proposed decision

1. Do not publish an image now.
2. Keep the pinned upstream WSL image and the locally built ISO.
3. Reconsider when one of these happens: a third machine would use this same image, a clean install takes longer than an hour, or someone else needs the image.

If images are published later, all of these apply:

- Build from a committed revision that passed the release checks.
- Publish the version, revision, SHA-256 and expiry date with each file.
- Inspect the image contents for names, keys, tokens and personal settings first.
- Boot or import that exact file in a disposable machine before release.

## Comparison

| Option | Use when | Avoid when |
| --- | --- | --- |
| Build locally (proposed) | One owner, few machines | The target cannot build Nix |
| Private release files | Several of your own machines need the same image | Nobody will rebuild them after a security fix |
| Public release files | Others install this setup | The image could reveal personal settings |

## Acceptance criteria

These apply only if publishing is approved: the downloaded checksum matches, a changed file is refused, the content check finds a planted fake secret, and a fresh import reaches a working login.

## Consequences and rollback

A new machine still needs the longer, documented install. Nothing is built or removed by this record.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Agree to publish no images for now? | Yes | Local builds already work, and a stale public image is a risk |
