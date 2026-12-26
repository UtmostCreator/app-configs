---
documentation:
  schema_version: 1
  id: T-0091
  kind: ticket
  status: closed
  summary: "Move decision records to one clear format and repair the faults found in all 89"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0091: Clear decision records, and repair of all 89

Status: closed (2026-12-26)

## Why this is closed

The format, its checks and the repair of the old records are done.

Still open, and tracked elsewhere: Code that contradicts a record: [T-0078](../../../active/T-0078-adr-review/ticket.md#left-over-from-closed-tickets). The owner questions were already there.

Everything below is the ticket as it was. Its last status: in progress, P0 (the format, its checks and the repair are done; the owner's answers are open).

## Problem

A review of all 89 decision records on 2026-12-23 found that a reader cannot tell what the owner approved, what an agent proposed and what is merely built. [ADR-0090](../../../../architecture/decisions/0090-decision-record-format.md) sets the new format. This ticket introduces it and repairs the old records.

## Owner request

The owner's own words, 2026-12-23:

> add this inside adr folder or in main adr folder as template but check what wouold be best practice for its name

> you have to add it for this repo to prevent these identified failures for we identified for all ADRs

With the second message the owner passed on instructions for the work: support both formats, require version 2 for new records, review all 89, protect old decisions, one folder with a `domain` per record, and a generated index. This covers the format, the checks and corrections that do not change a decision. It approves none of the decisions inside the 89 records.

## Done when

- [x] `permits` holds only what has a linked approval, in both formats. The check found nine records that the review had missed. Old `decided` records without a link are exempt.
- [x] New records must be version 2, and both formats are tested.
- [x] Every one of the 89 records was read, and the result is in the [review list](evidence/review-2026-12-23.md).
- [x] Every serious or medium fault that can be proven without the owner is repaired. Text that stays because no better place exists is named in the review list.
- [x] No safety rule, approval or unique evidence was lost. No status changed. Every removed sentence was compared with the rest of the documents by script, then read.
- [x] The main questions for the owner are in one list by priority, in [T-0078](../../../active/T-0078-adr-review/ticket.md#owner-questions). Smaller ones stay in the "Open decisions" of their record.

## Checks

Run on 2026-12-23 on the NixOS desktop, each on a clean copy.

| Commit | Check | Result |
| --- | --- | --- |
| `97250e5b` (all record changes) | Full Bash suite | 2665 of 2667 passed. One failure was a path in the qmd guide, fixed in `234da445`. The other was an updater fault that shows only now and then, fixed in the commit after it |
| `97250e5b` with the updater fix | Full Bash suite | 2667 of 2668 passed; only the guide path failed |
| Every commit of this ticket | Record, index, path, document and front matter tests | Passed |

`NOT_APPLICABLE`: Nix evaluation, because no Nix file changed. `DEFERRED`: the Bash suite on macOS and WSL.

## Not included

- Deciding anything for the owner, or converting `partly-decided` and `decided-unverified` records in bulk.
- Rewriting sound records only to change their layout.
- Building, activating or testing what a record describes.
- The place where RestSift saves its files: [T-0092](../../../active/T-0092-restsift-output-folder/ticket.md).

## Code that contradicts a record

Found during the review and not changed here:

- `nix/hosts/linux-niri/nvidia-open.nix` pins no driver, so the next laptop build takes 620.85.02 ([ADR-0089](../../../../architecture/decisions/0089-nvidia-driver-on-the-gnome-desktop.md)).
- `sys-cleanup --gc` adds `--apply` by itself, and nothing in the code enforces the ban of [ADR-0063](../../../../architecture/decisions/0063-nixos-recovery-retention.md).
- `nix/hosts/linux-niri/maintenance.sh` advises removing an old system version, and `maintenance.nix` accepts a boot menu limit of 2. ADR-0063 asks for at least three.
- `ops/cleanup.sh` suggests `brew cleanup --prune=all`; [ADR-0040](../../../../architecture/decisions/0040-macos-home-layout-and-cleanup-policy.md) asks for a preview first.
- `ops/system-setup.sh` and `ops/readiness.sh` push the login user into `trusted-users` ([ADR-0075](../../../../architecture/decisions/0075-nix-binary-caches-and-trust.md)).
- `home/dot_gitconfig.tmpl` rebases on pull ([ADR-0009](../../../../architecture/decisions/0009-two-machines-one-history.md)) and sets `code --wait` on every host ([ADR-0008](../../../../architecture/decisions/0008-git-editor-per-host-profile.md)).

## Next step

Owner: answer the questions in T-0078, the NVIDIA one first. Agent: then record each answer with its words, and fix the code listed above in its own changes.
