---
documentation:
  schema_version: 1
  id: DOC-0156
  kind: research
  status: recorded
  summary: "Linux archive tools compared, and the Ouch test of 2026-12-22"
  relations:
    related: [ADR-0055]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Linux archive tools compared

[ADR-0055](../architecture/decisions/0055-linux-file-search-navigation-and-archives.md) holds the decision: no additional archive tool is installed. This text was moved from that record on 2026-12-23. The candidate table is from reading, not tests; only Ouch was measured.

## Candidates (paper assessment)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Ouch](https://github.com/ouch-org/ouch) | One interface, many/chained archive formats. | RAR extraction/listing only. 7z archives lose symlinks and the executable bit. | Run on demand. |
| [7-Zip](https://www.7-zip.org/) | Broad formats and specialised options. | Less uniform command syntax. | Retain compatibility. [Niri declares `p7zip` directly](../../nix/hosts/linux-niri/home.nix). |
| [atool](https://www.nongnu.org/atool/) | Unified archive wrapper. | Several backend dependencies. | Comparator. |
| [libarchive/bsdtar](https://www.libarchive.org/) | Established portable archive tools. | Less convenient varied interactive compression. | Retain script baseline. |

## Ouch measured on 2026-12-22

Version 0.8.3, with throw-away files. It was fetched, not installed.

| Test | Result |
| --- | --- |
| tar.gz, tar.zst, tar.xz and zip, packed and unpacked | Identical: names with spaces and umlauts, the executable bit and a symlink |
| 7z, packed and unpacked | The content is the same, but the symlink and the executable bit are lost. Use a tar format for programs and projects |
| Archive with `../` or a symlink that points outside | Nothing was written outside. The bad zip unpacks no file and does not say so |
| File already exists | It asks and does not overwrite without an answer |
| Damaged zip, cut-off tar.gz | Exit code 1 |
| Password | Unpacking and listing accept one. Do not use Ouch to encrypt: it was not proven that packing encrypts |

## ZIP expansion limit on 2026-12-31

Ouch 0.8.3 stopped when a disposable Linux filesystem filled. **The filesystem enforced the limit.** Extracting directly into a normal folder could fill its entire filesystem. Failed extractions left partial output.

In a private mount namespace, use a fresh tmpfs for each run. Set the working directory and `TMPDIR` to that mount. Keep the inputs outside it. Run `ouch d` on two deflated ZIP files, each containing 8 MiB of zeros in total.

| Input | 1 MiB tmpfs | 10 MiB tmpfs |
| --- | --- | --- |
| One file, ZIP size 8,265 bytes | Exit 1, one partial file | Exit 0, one file |
| 32 equal files, ZIP size 11,490 bytes | Exit 1, four complete files and an empty fifth | Exit 0, 32 files |

Both failures reported no space left after 1 MiB. Both control runs wrote all 8 MiB. The test bounds extracted data on that mount only. It gives no CPU or memory guarantee.
