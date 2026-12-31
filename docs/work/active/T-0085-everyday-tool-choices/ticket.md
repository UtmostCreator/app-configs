---
documentation:
  schema_version: 1
  id: T-0085
  kind: ticket
  status: open
  summary: "Test and choose the remaining everyday tools"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0085: Test and choose the remaining everyday tools

Status: open (checked on 2026-12-30, was proposed). Left first: Try Satty and Beekeeper once on the laptop. Earlier note: proposed, P0 (disk usage and archive tools are measured; the rest has not started)

## Problem

Several ADRs compare tools but have no test result, so nobody can choose. Others chose an app that is still not declared.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| D10 | P0 | **Done 2026-12-22:** compared and written down. The owner decided to install nothing new. Was: No disk usage tool is chosen | dua, gdu and ncdu are compared on one read-only folder | [ADR-0056](../../../architecture/decisions/0056-linux-disk-usage-and-storage-investigation.md) |
| D11 | P0 | The owner chose Satty on 2026-12-30 ([T-0107](../T-0107-choose-one-tool-per-job/ticket.md)). [Guest markup passed](#satty-on-december-31). Laptop use remains open | Satty marks up and saves one real screenshot. Swappy and Flameshot are compared only if it fails | [ADR-0057](../../../architecture/decisions/0057-wayland-screenshots-and-image-editing.md) |
| D12 | Done | [Brave preserved a form entry and a pen stroke](#pdf-form-on-december-31) in a disposable Niri guest. | Annotate, fill, save and reopen pass with dummy files | [ADR-0058](../../../architecture/decisions/0058-linux-document-and-pdf-productivity.md) |
| D13 | P0 | [Three guest checks](../../../platforms/nixos/nix-package-discovery.md#disposable-niri-vm-result) passed. Stale entries, launch failures and resource use remain unmeasured. | Index size, speed and stale entries are measured in a guest | [ADR-0065](../../../architecture/decisions/0065-nix-package-discovery.md) |
| D14 | P0 | No Linux tool for cloud file transfer is chosen | The owner names a cloud provider, or says none is needed | [ADR-0061](../../../architecture/decisions/0061-linux-cloud-storage-transfer-and-recovery.md) |
| D16 | P0 | The password manager for work PCs waits on employer policy | The owner checks it, then installs by hand | [ADR-0039](../../../architecture/decisions/0039-windows-work-password-manager.md) |
| D17 | Done | Keep Herdr alongside tmux | Answered 2026-12-31: the owner ended the trial and keeps Herdr. The permanent launcher is `herdr` | [ADR-0053](../../../architecture/decisions/0053-agent-aware-terminal-workspaces-herdr.md) |
| D19 | P0 | The [first review](../../../architecture/decisions/0085-tool-selection-and-retirement.md#first-review) finished on 22 December. The review thresholds still need the owner’s decision. | Record which thresholds the owner accepts | [ADR-0085](../../../architecture/decisions/0085-tool-selection-and-retirement.md) |
| U04 | P0 | Beekeeper Studio is declared on the Niri laptop since 2026-12-30. [A guest query passed](#beekeeper-studio-on-december-31). Beekeeper Studio is missing on macOS and Windows | A ticket allows them and they are declared | [ADR-0024](../../../architecture/decisions/0024-database-clients.md) |
| U05 | P0 | IINA is not declared on macOS | It is declared and opens a video | [ADR-0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md) |

## Satty on December 31

In an offline Niri guest, press F13, select an area of a disposable Ghostty window and press Enter. Niri saved the region and opened Satty. Select the arrow tool in the toolbar and drag across the image. Press Ctrl+Shift+S, choose a new filename in the save dialog and save. Reopening the 401 × 321 PNG showed the orange arrow.

Earlier pointer simulations saved an unmarked image. Check the mark itself when repeating on the laptop. A separate window capture with an explicit Satty output path also retained the arrow. Pinning and repeating a region remain open.

## Beekeeper Studio on December 31

In a fresh offline guest, create a SQLite database containing a `fruit` table with two rows. Open its file in Beekeeper Studio. In the query editor run `select name, pieces from fruit order by name` with F5. The result showed apple (5) followed by pear (12). A separate read-only SQLite query confirmed the same values.

The graphical guests lack the installed disk layout. Their first-login storage check failed. These trials cover local applications only. Laptop use, remote databases, password storage and the other operating systems remain open.

## PDF form on December 31

Open a one-page local AcroForm in Brave in an offline Niri guest. Tab into the text field, enter `orange` and leave the field. Choose the pen and draw a diagonal stroke below the field. Save to a second file with Ctrl+S and reopen the copy.

The saved copy retained the field value. Poppler’s `pdftotext` extracted `orange` only from the copy. A full-page rendering with `pdftoppm` showed both the value and the stroke. A byte comparison confirmed the input was unchanged. This completes D12 for the dummy form. Printing, complex forms, page rearrangement and use on the laptop remain unverified. No editor was added.

## Order of work

1. Guest checks passed for screenshots ([ADR-0057](../../../architecture/decisions/0057-wayland-screenshots-and-image-editing.md)) and PDF editing ([ADR-0058](../../../architecture/decisions/0058-linux-document-and-pdf-productivity.md)).
2. Measure the package finder in a guest ([ADR-0065](../../../architecture/decisions/0065-nix-package-discovery.md)).
3. Done by the owner's answer of 2026-12-31: Herdr stays without the five sessions ([ADR-0053](../../../architecture/decisions/0053-agent-aware-terminal-workspaces-herdr.md)).
4. On the remaining systems, declare Beekeeper Studio ([ADR-0024](../../../architecture/decisions/0024-database-clients.md)) and IINA ([ADR-0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md)), after their open questions are answered.
5. Ask about a cloud provider ([ADR-0061](../../../architecture/decisions/0061-linux-cloud-storage-transfer-and-recovery.md)) and the employer's password policy ([ADR-0039](../../../architecture/decisions/0039-windows-work-password-manager.md)).

## Not included

New candidates, unless every current one fails. Office apps stay in [ADR-0071](../../../architecture/decisions/0071-office-suites-by-profile.md), and Vicinae file search in [T-0067](../../archive/2026/T-0067-vicinae-file-index/ticket.md).

## Next step

On the laptop, try F13 and Save As in Satty. In Beekeeper Studio, open a test database and run a read-only query.

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
