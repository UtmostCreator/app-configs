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
| S06 | P0 | Done. [T-0097](../T-0097-real-computer-acceptance/ticket.md#scenarios) covers interruptions during the switch, after the update and during rollback. | Guest updates are interrupted at the critical publication points, and the previous or the new complete state is usable | None |
| S07 | P0 | Done. Both sync settings are on in [generation 6](../T-0096-critical-script-faults/ticket.md#disk-settings). The [Btrfs guest](#interrupted-build-on-2026-12-31) passed. | Measure the cost and check all store contents after a simulated power cut during a build. | None |
| H15 | P0 | Btrfs on a physical disk; its speed limits were missed in the guest | The owner accepts the results, then a blank-disk trial passes | [ADR-0051](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md) |

## Interrupted build on 2026-12-31

A disposable NixOS guest used Btrfs for the writable store layer and Nix database. A regular user built a fresh 32 MiB output through the daemon each time. We restarted the daemon after each setting change and kept `fsync-metadata` on.

Four builds with `fsync-store-paths` on took 210–228 ms each. Four with it off took 208–241 ms. Including a final `sync`, the ranges were 280–295 ms and 278–310 ms respectively. The ranges overlap. These small builds cannot predict the cost of a full laptop update.

With both options on, we built a control package and ran `nix-store --verify --check-contents`. A second builder wrote 32 MiB and paused before writing its completion marker. We stopped the VM with `machine.crash()` while that build was active and booted the same disk. Nix still recognised the control package and rejected the unfinished output. Retrying the same derivation produced the expected path, size and marker. The full store check passed before the cut, after reboot and after retry.

This exercises an interrupted build in a VM. The cause of November's 14 missing paths remains unknown.
