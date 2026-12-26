---
documentation:
  schema_version: 1
  id: T-0068
  kind: ticket
  status: closed
  summary: "Reduce GNOME desktop memory and I/O contention"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0068: Reduce GNOME desktop memory and I/O contention

Status: closed (2026-12-26)


## Why this is closed

The incident is documented and the changes are active. On 2026-12-26 the computer had almost no memory stalls. zram: the advice is not to use it beside a disk swap, see [ADR-0054](../../../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md#swap-measured-on-2026-12-26).

Still open, and tracked elsewhere: Two small checks: [T-0078](../../../active/T-0078-adr-review/ticket.md#left-over-from-closed-tickets).

Everything below is the ticket as it was. Its last status: incident documented. GNOME configuration review, activation and host verification are pending.

## The ticket
Opened 2026-12-06 after the owner reported a memory thrash episode on the
standalone `linux-desktop` host. The
[desktop stability runbook](../../../../platforms/nixos/desktop-stability.md#6-december-2026-memory-and-io-incident)
records the measurements, monitoring signals, configuration and rollback.

- [ ] Verify fresh Vicinae desktop launches run in sibling scopes and a
  verified app survives a launcher restart. Check a desktop action and a
  terminal entry, and record remaining extension launch paths separately.
- [ ] Verify the effective LocalSearch roots, indexed document search and
  write rate after indexing settles.
- [ ] Owner decides whether to benchmark the existing zram opt-in after
  these changes. Gradle daemon tuning belongs to the `advanced-gym` repo.

The [Vicinae file index rollout](../T-0067-vicinae-file-index/ticket.md)
has its own verification and database rollback. Integrated Niri launch
coverage is tracked in [T-0064](../../../active/T-0064-niri-workload-isolation/ticket.md).

[T-0076](../../../active/T-0076-heavy-job-isolation/ticket.md) records the 2026-12-19 overload
and gives heavy jobs their own CPU priority, memory ceiling and queue.
