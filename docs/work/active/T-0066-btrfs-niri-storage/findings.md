---
documentation:
  schema_version: 1
  id: DOC-0135
  kind: findings
  status: active
  summary: "T-0066: open gaps found by the ADR review"
  relations:
    related: [T-0066]
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0066: open gaps found by the ADR review

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

They are kept beside [the ticket](ticket.md) because another session was editing it on 2026-12-22. Move them into the ticket when it is free.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| S05 | P0 | `ops/audit.sh` does not tell storage failures apart | It checks free bytes, free inodes where meaningful, and unexpected read-only state for the mounts behind root, home, the Nix store and scratch. It reuses the Btrfs allocation and metadata checks, counts shared mounts once, and reports unsupported or stale readings as unknown. Full blocks, full inodes and read-only mounts are tested separately | [ADR-0056](../../../architecture/decisions/0056-linux-disk-usage-and-storage-investigation.md) |
| S06 | P0 | Nobody has tested what an interrupted update leaves behind | Guest updates are interrupted at the critical publication points, and the previous or the new complete state is usable | None |
| S07 | P0 | On 2026-12-31 the [generation 6 laptop check](../T-0096-critical-script-faults/ticket.md#disk-settings) confirmed both `fsync-store-paths` and `fsync-metadata` enabled in the system configuration. This does not establish the cause of the 14 missing paths in November. The storage guest checked a synced file after power loss, not a Nix build interrupted mid-write. | The cost is measured in the storage guest. Then the setting is on, and cutting power during a build leaves a store that `nix-store --verify --check-contents` accepts | None |
| H15 | P0 | Btrfs on a physical disk; its speed limits were missed in the guest | The owner accepts the results, then a blank-disk trial passes | [ADR-0051](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md) |
