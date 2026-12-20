---
documentation:
  schema_version: 1
  id: T-0070
  kind: ticket
  status: in_progress
  summary: "Immutable Nix release verification"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0070: Immutable Nix release verification

Status: In progress. Implements [ADR-0066](../../../architecture/decisions/0066-immutable-nix-verification.md).
The [delivery map and recovery rehearsal](plan.md) track the wider review.
T-0058 owns committed security checks.

## Commands and acceptance

| Level | Entry point | Required evidence |
| --- | --- | --- |
| Fast | `bash ops/ci-local.sh` | Repository checks, native and cross-system evaluation, lightweight activation builds, unchanged lock |
| Integration | `bash ops/ci-local.sh bash ops/ci.sh --level integration` | Clean Git candidate, realised GDM pilot, Niri session and workload isolation tests, unchanged lock |
| Release | `bash ops/ci-local.sh bash ops/ci.sh --level release TARGET` | A clean candidate and recorded Nix outputs for `linux-desktop`, `linux-niri` or `linux-niri-btrfs` |

The GDM pilot tests GNOME as the default and Niri startup via GDM in
separate guest nodes. Same-installation switching and logout isolation remain
part of T-0032's dual-session trial. Confirm hosted runner KVM access and
available storage at the first hosted run. The release matrix runs after
integration on the reviewed main revision.
`linux-desktop` builds standalone Home Manager. Each Niri target builds its
system, ISO and storage-specific install test. The ext4 install test uses an
instrumented installer guest. It does not boot the published ext4 ISO, so
that media still needs a cold-boot test. Btrfs's VM test boots a copy of the
Btrfs ISO with a synthetic first-login bundle. Physical deployment records
must match the built closure and are separate acceptance evidence.

A release JSON report is emitted only after successful builds. It records
the Git revision and tree, lock SHA-256, committed selection tree, empty
override set, target and storage profile, output and derivation paths, and ISO
SHA-256. CI uploads the report for each matrix target. Enable the required
checks in GitHub after a successful hosted run. The first hosted run remains
pending.

Rollback by reverting the verification change independently of the lockfile or
any deployed configuration.

## Local verification (2026-12-13)

Native flake checks, focused shell tests, repository validation, Actionlint
and offline Zizmor passed. The full Bash run reproduced a launcher assertion
against a pre-existing Vicinae change in the working tree. Cross-system flake
evaluation reached Darwin and timed out. The release command rejected the
dirty checkout as designed. Hosted CI and clean-candidate release builds remain
open.

The subsequent fast gate passed in an isolated detached checkout containing
the reviewed base and this plan's working changes. It completed 2,329 Bash
cases, native and all-system Nix verification, Linux activation builds and the
immutable lock check. This clears the earlier local cross-system timeout.
The mixed main checkout still contains the separate Vicinae edit.
