---
documentation:
  schema_version: 1
  id: DOC-0132
  kind: evidence
  status: recorded
  summary: "Guest results for staged updates, the live ISO, snapshots, scrub and failure handling"
  relations:
    related: [T-0066]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Btrfs update, live ISO and operations rehearsals, 5 December 2026

Moved unchanged from [ADR-0051](../../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md) on 2026-12-22.

## Staged Btrfs update rehearsal (2026-12-05)

The candidate based on `df55e5aa0360db1bae30d14f3cff16546fc0964e` passed all ten Btrfs storage rehearsal subtests in a disposable encrypted UEFI guest. The shipped `sys-update --apply` evaluated the clean fixture's Git revision and resolved its pinned Btrfs flake output to the prebuilt local Nix closure. It staged a different generation while retaining the running system. The guest booted the candidate and the next boot after `sys-update rollback` returned to the original closure. The system profile still pointed to the candidate after the one-shot boot. Mount-only rescue also passed. This covers T-0066 item 4 AC4 and AC5.

## Btrfs live ISO rehearsal (2026-12-05)

The candidate based on `22d3c6057b98024a5dc73adce1adf02b88e38877` passed five of five subtests (exit 0) using the production `niri-btrfs-installer-iso` and a synthetic deployment bundle. The UEFI guest had no network interface. The live installer rejected unsuitable targets and then copied the prebuilt `linux-niri-btrfs` closure onto a blank 48 GiB virtual USB disk. It released the mapper and all mounts. The stock installed closure cold-booted from that disk alone, verified its LUKS2 layout and ESP, and accepted an authenticated Niri session through tuigreet. The ext4 ISO and `linux-niri` remain the default. Physical acceptance, storage monitoring and the independent backup gate are still open. [T-0066 evidence](../ticket.md#3-installer-and-iso-p0)

## Experimental snapshot and health operations (2026-12-05)

The Btrfs candidate uses Snapper for daily read-only home snapshots. The existing `@snapshots` subvolume is also mounted at `/home/.snapshots` with root-only traversal. The timeline retains seven daily and four weekly slots. A disposable guest restored a deleted file with matching content and metadata, retained ten distinct snapshots across the seven daily and four weekly slots, and collected an unreferenced Nix store path. Snapper has no scheduled root, `/var` or `/nix` snapshots. Boot generations own system rollback, and independent Kopia storage remains the data recovery gate.

The NixOS Btrfs timer schedules a monthly read-only scrub. The service writes a sanitized receipt for the ordinary-user storage verifier. An active timer, the read-only service and its clean result passed in the guest. The verifier also reports device use, allocated and unallocated bytes, and separate metadata headroom. The experimental 80% and 90% levels are advisory. Missing evidence appears as unknown. Device errors still fail the required storage checks.

The encrypted guest based on `cf5d791621b745257d38ff29048632cca1f5b868` passed all 15 storage rehearsal subtests. The guest kept a synced checkpoint after power loss during a write and after making the filesystem return ENOSPC. Wrong, missing or read-only mounts and missing device counters blocked readiness and staged updates with boot selection preserved. A corrupted block failed both the read and the scrub, and the normal-user verifier showed the persistent error counter. These results were on a disposable VM disk. [T-0066](../ticket.md)

LUKS discards remain disabled in both pilot profiles. Passing discards through the mapping would reveal which encrypted blocks have been freed on the raw device. A future opt-in remains an owner decision recorded separately from the scrub and capacity policy.
