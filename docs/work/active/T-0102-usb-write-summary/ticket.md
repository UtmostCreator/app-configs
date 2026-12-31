---
documentation:
  schema_version: 1
  id: T-0102
  kind: ticket
  status: open
  summary: "After an installer image is written to a USB stick, show what was written, to which device, its size and when"
  relations:
    related: [T-0032, T-0066, T-0101]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0102: Show what was written after an installer USB is made

Status: open. Identity and discovery checks are fixed in source. A real write still needs verification. The final comparison and report passed isolated tests.

## Problem

The original kit reported only that the stick matched the image. The operator needs enough information to identify the image and device after comparison.

## Wanted

After the comparison succeeds, show:

| Line | Content |
| --- | --- |
| Result | written and compared, or the failure |
| Image | file name, size in bytes and GiB, SHA-256 |
| Built from | revision of this repository and the system it installs, as recorded in the kit |
| Device | `/dev/disk/by-id` name, device node, vendor, model, serial |
| Device size | GB and GiB |
| Time | date and time with time zone, and how long the write took |

## Acceptance

- The success summary appears only after the comparison passes. A failed or interrupted write never shows it.
- Values come from the image and the device at run time, not from text typed into the script.
- The script still asks for `ERASE` and still refuses a disk that is not the expected removable USB stick.
- The serial number and device name are shown on screen only. They are not written to Git.

## Before building

- **Need:** the owner asked, after writing a stick with this script.
- **Existing tools:** `lsblk`, `stat`, `sha256sum` and `date` give every value. No new tool or package.
- **Replaces:** the single `OK` line.

## State, 2026-12-30

`ops/niri/write-usb.sh` is in this repository. It builds the image, adds the Git bundle and the revision marker, writes one USB stick after `ERASE`, compares every byte and prints the summary above. Its limits are in the header of the script. The owner asked for it in the repository on 2026-12-30.

Checked: the refusals in `tests/bash/niri-write-usb.bats`, and on a Niri laptop the stick check accepted a USB stick and refused the internal SSD. **Not run:** the build inside the script, the write, the comparison and the summary. The first real write is the acceptance of this ticket.

## Failed identity query on 2026-12-31

**Fixed in source.** In an isolated test of [the target check](../../../../ops/niri/write-usb.sh), a simulated `lsblk` printed a plausible USB identity and exited 1. The check returned 0 and accepted the same size and serial as the successful control. The shell read the line but lost the producer's exit status. Partition, mount and holder results were synthetic. No device was opened.

The writer now requires one successful identity result with a positive byte count. The [selection test](../../../../tests/bash/niri-write-usb.bats) reproduced the failure before confirmation and again after `ERASE`. Both now stop before the write. The second check also rejects a by-id lookup that prints the expected path and then fails.

**Automatic discovery fixed in source.** In the same disposable fixture, `lsblk -dnpro NAME,TRAN,TYPE` returned one candidate and exited 1. The old writer offered that disk for erasure. It now discards the list before showing a disk or requesting privileges. It keeps any diagnostic from `lsblk` and reports “no stick chosen”. The test caught the old writer and a version that ignored the failure. No physical device was used.

## Comparison and summary check, 2026-12-31

[The USB tests](../../../../tests/bash/niri-write-usb.bats) run the final write and report section with regular files, simulated write and flush results and a real byte comparison. A failed write, an interruption reported as exit 130, a failed flush and a one-byte mismatch each suppress the success report. This includes a failed rewrite when the previous bytes already match. The matching case reports the image, digest, revision, system and device.

The check caught three faults in isolated copies. Ignoring the write error, skipping the flush and skipping comparison each failed the test. This does not exercise the hardware or the full installer build.

At the next approved write, check the on-screen fields against the intended image and stick after readback. Record the revision, storage layout and pass or failure here. Keep the serial number and device name private.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- The USB writer refuses a disk when a check of its mounts or users fails. Before, a failed check counted as "nothing uses it". A test showed the fault first.
