---
documentation:
  schema_version: 1
  id: DOC-0089
  kind: evidence
  status: recorded
  summary: "NixOS implementation meter"
  relations:
    related: [T-0070]
  review:
    approval_ref: unknown
    summary_by: agent
---

# NixOS implementation meter

Updated 2026-12-13. **0 of 6 batches accepted.** Count a batch only when its
required acceptance gates have evidence. An implemented component, a VM result,
and a physical acceptance result each have their own status.

| Batch | Current implementation | Evidence on hand | Gate to close |
| --- | --- | --- | --- |
| 1. CI and reproducible bootstrap | Implemented locally | The fast gate and all three integration VM tests passed on the isolated plan patch. Fast verification included 2,329 Bash cases, native and cross-system Nix checks, Linux activation builds and the unchanged lock check. The Linux installer hash and version were verified. | Resolve the Vicinae assertion in its owning change. Run integration and release against a clean reviewed candidate, validate hosted workflows, and verify fresh installs on supported platforms. |
| 2. Recovery and deployment lifecycle | Partial. Protection design and read-only release-to-system comparison are implemented | Both encrypted storage rehearsals passed install, cold boot, protected GC, generation rollback and offline recovery. Btrfs also passed its fault-injection and snapshot checks. The deployment comparison distinguishes the checkout, built closure, staged profile, running system and booted system. | Integrate dependency preparation and staging contracts, restore an independent backup, then verify generation 17 and the offline fallback on the target after approval. |
| 3. Repository-owned GNOME | Build preparation only | Existing generation 17 identified. The intended PC1 flake output is absent. The current pilot starts GNOME and Niri in separate test nodes. | Obtain the sanitised PC1 inventory and exact baseline input details, build a GNOME-only closure, and review it against generation 17. Verify the approved runtime and cold boot. |
| 4. Optional Niri through GDM | Pending the accepted GNOME baseline | Existing pilot evidence covers default GNOME and Niri start under GDM | Exercise both sessions on one installation, verify Niri logout cleanup with a persistent user manager, and accept daily work on physical hardware. |
| 5. Typed modules and Home Manager parity | Planned | Existing common modules and standalone and integrated profile entry points | Review typed module boundaries and broad overrides. Verify profile parity and fresh and existing-home transitions. |
| 6. Cache, trust and remaining improvements | Partial audit | Trusted daemon account and configured cache policy recorded. OpenClaw exception inventoried below. | Demonstrate exact closure transfer and measure cache benefit. Verify an unprivileged builder and cache policy. Track remaining exceptions and drift. Evaluate encrypted machine secrets only after an unattended consumer is identified. |

The [delivery plan](plan.md) defines scope and rollback. Optional work such
as project dev shells and GNOME retirement remains subject to its own
adoption decision.

## Current constraints

- Initial preflight found 111 GiB available, about 26 million free inodes
  and 23 GiB of available RAM. The earlier ext4 rehearsal timed out during
  closure copy. The retry completed its full test script in 391 seconds. A later same-window sample measured 82% full I/O pressure
  while the root NVMe was 1% busy and only eight swap pages were read.
  Vicinae was stopped and four surviving Ghostty threads were waiting in
  `io_cqring_wait`, matching the four reported I/O-blocked tasks. Idle
  `io_uring` waits can inflate that counter. Use measured device latency,
  queue activity, swap deltas and actual build progress when deciding
  whether the host can sustain another rehearsal. No remote builder is
  configured. [Ghostty upstream discussion](https://github.com/ghostty-org/ghostty/discussions/10700)
- The worktree contains separate Vicinae changes. The full-suite launcher failure remains with that change. The isolated
  checkout used the recorded main revision and copied only the plan changes.
  The immutable release entry point requires a clean reviewed candidate.
- Read-only host inspection resolved both running and booted pointers to the
  recorded generation 17 closure. The profile still points to `system-17-link`
  and both GC timers are active. The boot menu and independent restore remain
  unverified.
- The booted generation reports the full nixpkgs revision
  `331800de5053fcebacf6813adb5db9c9dca22a0c` and no configuration revision.
  The repository lock resolves nixpkgs to
  `478c8314389ef60a6286b825d8ab363ab62f73bd`. PC1 therefore needs a
  separately reviewed baseline input before it can be an ownership-only
  change. It also needs a sanitised account, hardware and services
  inventory, including non-secret requirements from its auxiliary module.
  The repository paths that can still write legacy configuration are
  `ops/system-setup.sh` and `tailscale-setup.sh`. Audit how each caller
  will be redirected before retiring a writer.
- A hosted workflow run, physical activation, and write-capable recovery
  require their separate approvals. Preserve recovery artifacts and current
  profile links.

## Record deployment evidence

Run this on the intended NixOS target with a release receipt from the reviewed
candidate. It needs no sudo and makes no changes.

```bash
bash ops/niri/deployment-state.sh /path/to/release.json
```

Keep the report with the release receipt. After activation, compare
`running` and `booted` against the recorded target closure or its
specialisation. `staged` describes the system profile. It does not verify
the EFI default or a one-shot selection. Track independent bootloader and
backup-restore evidence in the recovery checklist. The focused verification
and maintenance suites passed all 20 cases, including refusal of ambiguous
release receipts.

## Dependency exception register

| Input | Consumer | Reason recorded in source | Review and retirement |
| --- | --- | --- | --- |
| `nixpkgs-last-good` at `f20cd90e28fe0403873f473b29e42662cd86e8c4` | OpenClaw package, gateway, and runtime outputs for standalone Linux desktop Home Manager | Current nixpkgs causes an OpenClaw build regression | Check fixes and relevant advisories for the retained packages. Remove the fallback after the current locked nixpkgs builds the desktop activation package and OpenClaw starts through its normal entry point. No upstream issue has been recorded here. |

See the [flake input and overlay](../../../../../nix/flake.nix)
and [existing system ownership ticket](../../../active/T-0029-nixos-system-ownership/ticket.md).


## Launcher scope evidence

The installed Vicinae is 0.30.1. Its service is stopped and launches from
the previous service instance still occupy that cgroup. The current
checkout already has a GNOME `systemd-run --user --scope` candidate.
A synthetic launcher test placed an application and its children in a
sibling scope under `app.slice`, preserved a literal dollar-prefixed
argument, and kept the application scope active when its launcher service
stopped. Real Vicinae launches, extension paths and the Niri path remain
acceptance checks. [Vicinae 0.31.0 indexer fixes](https://github.com/vicinaehq/vicinae/releases/tag/v0.31.0)

## Shared-module audit

Both desktop profiles already share the CLI, default application and memory
policy modules. The standalone desktop imports the full development profile,
including update and remote-control timers. Niri selects overlapping PHP,
Node, Python and GitHub tools individually under its system generation.
A shared tool module can cover those package selections once the two
activation paths pass their checks. Keep the timers and session services
with their current owners. Python's standalone package includes extra
modules, so confirm the required interpreter environment before unifying it.

Each audited `mkForce` sets one value. The four uses cover the WSL
default user, the selected Home Manager profile, the OpenClaw restart
delay and the ordinary Btrfs scrub command.

## Recovery and staging evidence

The ext4 guest verified generation and boot-entry retention through GC,
cold-booted a second generation, selected the known-good entry using the
shipped rollback command, then restored the original generation from
the offline installer and booted it again. Nix returned success for
`/nix/store/yiqddd9lsysd5x8s37kq41dfsbggjn9l-vm-test-run-linux-niri-ext4-rehearsal`.
This VM evidence leaves the physical generation 17 and backup-restore gates open.

The Niri updater's candidate build and next-boot staging now explicitly
disable both lockfile updates and lockfile writes. The targeted Bash
suite checks both flags at both call sites. The isolated checkout also
passed its focused verification, staging, ADR and test-hygiene cases.

The first Btrfs retry passed encrypted install, cold boot, pinned staging,
offline recovery, snapshot restore and retention, read-only scrub and
power-loss checkpoints. Its space-exhaustion fixture then hit ENOSPC on a
large preallocation with 1,098,936,320 bytes still reported available.
The fixture now retries with smaller chunks while retaining its original
low-space threshold, oversized-allocation rejection and data integrity
assertions. The full Btrfs rerun passed in 342 seconds, including low-space
refusal, unsafe mount and missing-health-data rejection, and detection of a
corrupted data block. Nix returned
`/nix/store/y1fa1a69r9yhig959dgxywk3jprsb9vs-vm-test-run-linux-niri-btrfs-rehearsal`.
The independent backup restore, paired benchmarks and physical Btrfs
acceptance still need their own evidence.


## Integration VM evidence

The GDM pilot, Niri login and workload-isolation VM tests passed on the
isolated checkout. The GDM pilot uses separate GNOME and Niri nodes.
The first workload-isolation run hit a fork race in the swaylock cleanup
step. The corrected fixture requires delivery of an unlock signal and
keeps both original session-slice assertions. The rerun passed the lock,
cgroup and guest OOM containment checks.

- GDM pilot `/nix/store/fj2lwhyfmv16m62sfpbc4k2jhgkrv6ms-vm-test-run-linux-desktop-pilot-vm`
- Niri login `/nix/store/601blcqykld1q564s4jl4cjjchwmbk4s-vm-test-run-linux-niri-session`
- Workload isolation `/nix/store/sx1q8h26lm3dhhmbfjb4ax255pb93qg3-vm-test-run-linux-niri-workload-isolation`

## Paired storage performance evidence

Both encrypted VM benchmarks completed five repetitions on Linux 6.18.66
with matching tool versions, four vCPUs, identical reported guest memory
and Docker overlay2. The guests ran sequentially. The host NVMe was busy
92% of the ext4 workload window and 87% of the Btrfs window. These are
measurements of this VM workload and host.

| Metric | ext4 | Btrfs | Btrfs change |
| --- | ---: | ---: | ---: |
| Random-write p95 latency | 0.187 ms | 0.594 ms | +217% |
| PostgreSQL transactions, median | 1.400 s | 3.916 s | +180% |
| Nix build, median | 0.473 s | 0.764 s | +62% |
| Git checkout and status, median | 0.293 s | 0.419 s | +43% |
| Docker build, median | 2.941 s | 3.936 s | +34% |
| Allocated bytes for the compressible fixture | 96 MiB | 8 MiB | −92% |

The rerun exceeds the proposed 20% p95-latency and 10% critical-workload
regression limits. The recovery rehearsals passed and the storage benefit
is measurable. Performance acceptance and physical adoption remain open.

[ext4 raw measurements](evidence/2026-12-13-ext4-vm-benchmark.json)
· [Btrfs raw measurements](evidence/2026-12-13-btrfs-vm-benchmark.json)
· [Storage acceptance criteria](../../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md#acceptance-criteria-and-benchmark-plan)
