---
documentation:
  schema_version: 1
  id: T-0102
  kind: ticket
  status: pending_review
  summary: "After an installer image is written to a USB stick, show what was written, to which device, its size and when"
  relations:
    related: [T-0032, T-0066, T-0101]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0102: Show what was written after an installer USB is made

Status: pending_review (checked on 2026-12-30, was open). Left first: The first real write of a USB stick. Earlier note: open. The script is written; the first real write is not done. The owner asked for this ticket on 2026-12-29.

## Problem

The write script of the Niri Btrfs kit ends with `OK: the stick matches the image. You can unplug it.` It does not say which image or which stick, so there is nothing to note down or check later. The script is in the private kit folder, not in this repository.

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

## Open point (answered: the script moved into this repository)

Where the write script should live. Today each kit has its own copy, so a change to one copy does not reach the next kit. If the script moves into this repository, it becomes code that erases a disk and needs its limits written down first, as the [project rules](../../../../.claude/rules/project.md#finish-and-use-it-before-you-build-more) require.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- The USB writer refuses a disk when a check of its mounts or users fails. Before, a failed check counted as "nothing uses it". A test showed the fault first.
