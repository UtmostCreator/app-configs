---
documentation:
  schema_version: 1
  id: DOC-0130
  kind: evidence
  status: recorded
  summary: "Method and results of the first paired encrypted ext4 and Btrfs VM benchmark"
  relations:
    related: [T-0066]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Paired ext4 and Btrfs VM benchmark, 5 December 2026

Moved unchanged from [ADR-0051](../../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md) on 2026-12-22. The [second run](../../../archive/2026/T-0070-nix-verification/progress.md#paired-storage-performance-evidence) is recorded in T-0070.

## Reproduce the paired guest benchmark

The two drivers share the encrypted storage rehearsal and boot the same locked kernel on fresh 48 GiB virtual disks, with four CPUs, 4 GiB RAM and no guest network. Docker uses `overlay2` in each guest. The fixture primes tool and dependency caches, removes per-run build output and prunes the Docker builder cache between repetitions. It pauses scheduled Btrfs work while measuring. The generated Git tree contains deliberately compressible synthetic source and data.

Run the drivers sequentially from the selected revision. Check available RAM, swap, memory and I/O pressure and the actual Nix daemon cgroup before each build. Repeat the commands with `profile=btrfs` after the ext4 driver exits.

```bash
profile=ext4
driver=$(timeout 1600 nix build --max-jobs 2 --cores 4 --no-update-lock-file --no-link \
  --print-out-paths "./nix#niri-$profile-benchmark-test.driver")
build_status=$?
printf 'build exit=%s\n' "$build_status"
if [ "$build_status" -eq 0 ]; then
  scratch=$(mktemp -d /tmp/niri-bench.XXXXXX)
  systemd-run --user --scope -q -p MemoryMax=6G -p MemorySwapMax=2G \
    env TMPDIR="$scratch" XDG_RUNTIME_DIR="$scratch" \
    timeout 1800 "$driver/bin/nixos-test-driver"
  vm_status=$?
  printf 'guest exit=%s\n' "$vm_status"
fi
```

Retain each exit status and the JSON delimited by `NIRI_STORAGE_BENCHMARK_BEGIN` and `NIRI_STORAGE_BENCHMARK_END`. It records per-repetition runtimes, client CPU and maximum RSS, fio p95 and p99 completion latency and throughput, mount options, versions, guest resources, file allocation and snapshot cost. Docker, PostgreSQL and the Nix daemon execute work outside the timed client's process tree. Compare both file allocation samples and the additional Btrfs compressed extent reading. Record host contention when interpreting the measurements.

## Paired encrypted VM results (2026-12-05)

Both drivers built and returned 0 after five repetitions per workload. The candidate was based on `10b461ef24d245cb12a5dcd777b09e9d6c6bb68d` with the unchanged lock. Both guests ran Linux `6.18.66` with four virtual CPUs, 4 GiB configured RAM and Docker `overlay2`. Detected RAM differed by 12 KiB. The host used AMD-V on a Ryzen 7 7840HS and ext4 backed both virtual drives. The fresh guests installed the same workload tools. Before the timed work, `df` reported about 32% used on ext4 and 15% on the compressed Btrfs profile. The host had sustained I/O pressure, and the figures describe this VM comparison.

| Workload | ext4 median (s) | Btrfs median (s) | Btrfs difference |
| --- | ---: | ---: | ---: |
| Composer install and PHPUnit | 0.227 | 0.225 | −1.1% |
| Docker build | 2.573 | 3.596 | +39.8% |
| Git checkout and status | 0.303 | 0.420 | +38.4% |
| Nix build | 0.472 | 0.778 | +64.7% |
| Nix GC | 0.099 | 0.123 | +23.5% |
| pnpm install and build | 0.071 | 0.086 | +20.0% |
| PostgreSQL initialization | 0.474 | 0.563 | +18.8% |
| PostgreSQL transactions | 0.884 | 2.463 | +178.6% |
| qcow2 write, flush and read | 1.287 | 1.310 | +1.8% |

For the 15-second fio workload, median per-run p95 write completion latency was 0.202 ms on ext4 and 0.766 ms on Btrfs. The five p95 values ranged from 0.196 to 0.222 ms on ext4 and 0.668 to 0.913 ms on Btrfs. Median p99 was 0.313 ms and 2.376 ms, and median throughput was 95.6 MB/s and 20.2 MB/s, respectively. The proposed 10% workload and 20% latency limits remain unmet.

The Btrfs follow-up VM returned 0. On one fresh encrypted Btrfs guest it alternated five 10-second direct-write trials on a default scratch file and five on a scratch file individually marked NOCOW. Both used 4 KiB random writes at queue depth four on 256 MiB files. Median p95 was 0.750 ms for the default and 0.643 ms for the NOCOW file. The ranges overlapped and the NOCOW median remained well above the original ext4 median. It also changes file checksumming and compression, so the experiment cannot isolate CoW overhead or explain the application workload regressions. The production layout and integrity policy remain in force. [Btrfs file attributes](https://btrfs.readthedocs.io/en/latest/btrfs-man5.html#file-attributes)

The deliberately compressible fixture added 96 MiB on ext4 and 8 MiB of compressed file extents on Btrfs. The common `du` reading reported 96 MiB on each. Filesystem-wide used space grew by 96.2 MiB and 10.6 MiB, respectively. Btrfs snapshot creation took 0.0087 s at the median and added 28–40 KiB of filesystem use per snapshot. Restoring the fixture file took 0.0042 s at the median and matched its SHA-256. The file-recovery benefit passes the local-recovery alternative in T-0066 item 8 AC4. Physical adoption still depends on the latency and workload findings, independent restore and the physical gates in [T-0066](../ticket.md).
