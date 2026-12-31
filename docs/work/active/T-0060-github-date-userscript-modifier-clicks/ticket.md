---
documentation:
  schema_version: 1
  id: T-0060
  kind: ticket
  status: pending_review
  summary: "GitHub date userscript blocks modifier and middle clicks on timestamps (bug)"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0060: GitHub date userscript blocks modifier and middle clicks on timestamps (bug)

Status: pending review. Local Firefox events passed. Installation in Tampermonkey still needs the owner check below.

Written 2026-11-21 against main 0b09964.

## Finding
Before the repair, the [date userscript](../../../../home/dot_config/browser/tampermonkey/github-switchable-date-formats.user.js) blocked modified clicks and middle clicks on dates, preventing users from opening timestamp links in new tabs.

## Repair, 2026-12-30

Only a plain left click is taken over now. Ctrl, Cmd, Shift, Alt and the other mouse buttons go to the browser. The `auxclick` listener is gone, because it only ever saw those buttons. Version `2026-12-30.1`.

The script's own handlers were run in Node with made-up events, before and after:

| Click on a date | Before | After |
| --- | --- | --- |
| Plain | switches the format | switches the format |
| Ctrl, Cmd, Shift | switches the format, link blocked | link works |
| Middle, right | blocked | passes |

**Firefox 162.0.1, 2026-12-31.** The repository script ran in a disposable headless profile on a local page with a linked relative-time element. Synthetic plain clicks switched the displayed date to relative time and back. Ctrl, Meta, Shift, Alt and middle mouse events passed through without cancellation or a format change. A synthetic click does not establish that the installed extension opens a new tab.

**Remaining owner check (T-0105 K).** copy the file into Tampermonkey, open an issue on GitHub, click a comment's date (the format changes), then Ctrl-click it (a new tab opens). Then close this ticket.

No test was added to the repository: the scripts may move to a repository of their own ([T-0105](../../archive/2026/T-0105-owner-questions/ticket.md), question 9).

## Acceptance criteria
- AC1: a plain click still switches the date format.
- AC2: Ctrl/Cmd/Shift-click and middle-click pass through to the link unchanged.
- AC3: a test or a recorded manual check covers plain, modifier and middle clicks.
