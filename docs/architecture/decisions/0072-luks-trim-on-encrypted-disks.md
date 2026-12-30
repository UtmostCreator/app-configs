---
adr: 72
title: "TRIM on encrypted SSDs (LUKS discards)"
status: proposed
date: 2026-12-22
platforms: [nixos]
domain: storage
areas: [disks, encryption, trim, privacy, discard-trial-in-guest]
permits: []
forbids: [luks-discards-without-owner-approval]
amends: []
supersedes: []
superseded_by: []
related: [38, 51, T-0066]
documentation:
  schema_version: 1
  id: ADR-0072
  kind: adr
  status: proposed
  summary: "Proposed: allow TRIM through LUKS after a trial; off until the owner accepts the privacy cost"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0072: TRIM on encrypted SSDs (LUKS discards)
Status: proposed · Date: 2026-12-22

**Proposal:** allow TRIM through LUKS on personal SSDs, with one trim mechanism, after a trial.

**Why:** the weekly trim timer is on, but in the rehearsal guest it could trim nothing, because the encrypted layer blocks it.

**Still open:** the way to get there. On 2026-12-30 the owner said yes to TRIM, only after a backup that was restored ([answer 5](../../work/active/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). The table with that question names the cost: the raw disk then shows which blocks are free. Nothing is switched on yet.

## Context

This question was part of [ADR-0051](0051-nixos-ext4-vs-btrfs.md) and moved here on 2026-12-22. It applies to ext4 and Btrfs alike, and it needs its own approval. ADR-0051 chooses the filesystem and does not authorise changing discards.

Neither layout enables discards today: [layout.nix](../../../nix/hosts/linux-niri/layout.nix) sets no `allowDiscards`, and [layout-btrfs.nix](../../../nix/hosts/linux-niri/layout-btrfs.nix) reuses its LUKS settings.

TRIM needs its own decision, for ext4 as much as for Btrfs. The host already enables the weekly `fstrim.timer` (the NixOS default), and its LUKS mapping does not pass discards. In the rehearsal guest, which uses the same LUKS settings, `fstrim /` answered "the discard operation is not supported", so the timer trims nothing and Btrfs's own asynchronous discard stays off. Passing discards through LUKS lets an observer of the raw disk see which blocks are free: cryptsetup-open(8) warns that it "can make filesystem-level operations visible on the physical device" and ends "If in doubt, do not use it." btrfs(5) gives asynchronous discard as the default "when devices support it since 6.2" and names `fstrim` as the batch alternative when blocks need not be discarded at once. Whether asynchronous discard switches itself on once LUKS passes discards was not tested here. Choose deliberately, and settle on one trim mechanism instead of running two.

## Proposed decision

This is the recommendation recorded in ADR-0051 on 2026-12-04. It comes from an external assessment. The owner's yes of 2026-12-30 covers TRIM itself, not the other parts of the text.

> Opt in on personal SSDs, accepting that the raw device then shows which blocks are in use. One trim mechanism. Try it in a guest and on an approved spare SSD before the Kingston. Do not attribute the earlier ext4 incident to missing TRIM

## Consequences and rollback

Until a backup was restored, discards stay off for both filesystems. To roll back, remove the setting and reopen the mapping. Blocks already trimmed stay visible on the raw device until they are written again.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| May encrypted personal SSDs pass TRIM to the drive? | Answered 2026-12-30: yes, after a backup that was restored. Still recommended first: a guest trial and a trial on an approved spare SSD. | The drive learns which blocks are free. The cost is that someone with the raw disk can see how much is used and where. |
