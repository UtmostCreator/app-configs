---
adr: 71
title: "Office suites by profile and document preview"
status: proposed
date: 2026-12-22
platforms: [cross, windows]
domain: applications
areas: [office, documents, preview, profiles, local-document-editing, local-document-preview, employer-managed-office-on-work]
permits: []
forbids: [automatic-document-upload, unapproved-macro-execution, repo-managed-microsoft-office, two-permanent-personal-suites]
amends: [36]
supersedes: []
superseded_by: []
related: [11, 14, 19, 21, 43, 46, 47, 58, T-0042]
documentation:
  schema_version: 1
  id: ADR-0071
  kind: adr
  status: proposed
  summary: "No office suite on the Niri laptop until editing is needed. Microsoft Office at work remains proposed."
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0071: Office suites by profile and document preview
Status: proposed · Date: 2026-12-22 · Amends: ADR-0036 (office row) · Cites: [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md) (Windows additions), [ADR-0021](0021-cross-platform-parity-and-profiles.md) (parity and profiles)

**Decision for the personal Niri laptop, 2026-12-30.** The owner deferred an office suite until documents need editing locally, with LibreOffice first ([T-0107](../../work/active/T-0107-choose-one-tool-per-job/ticket.md#2-the-ten-close-calls-answered), row 6). The proposal for work machines is employer-supplied Microsoft Office.

**Why:** Microsoft Office is the reference for its own formats but has no Linux version.

**Still open:** the other profiles and the result of a compatibility trial. No trial has run.

## Context

[ADR-0036](0036-screenshots-media-images-and-pdf.md) defers office apps on Linux and macOS and lists LibreOffice as a hand install on personal Windows. Preview, editing and conversion are separate needs. Linux PDF tools are in [ADR-0058](0058-linux-document-and-pdf-productivity.md), which held this comparison until 2026-12-22.

## Owner direction (2026-12-22, quoted)

- "work profile would most likely be using ms Office. so include it into comparison mandatory."
- "ms Office would stay at work profile I think and other for personal profile".

This is a direction, not a final selection ("most likely", "I think"), so the status stays `proposed`.

## Proposed decision

- **Work (Windows and macOS):** Microsoft Office, supplied and managed by the employer. The repo only documents it.
- **Personal Niri laptop:** when editing is needed, try LibreOffice first. Compare ONLYOFFICE if compatibility falls short.
- **Other personal systems:** choose one suite by trial. Prefer LibreOffice if neither wins.
- **Preview:** use the built-in or already installed option first. Trial one VS Code viewer. Add `office.yazi` only if LibreOffice is installed on that host.

Installation, defaults and permissions stay deferred until the owner approves.

## Office suite comparison

Evidence labels: **V** = read from a vendor page or package metadata on 2026-12-22; **R** = secondary report; **U** = unverified. Nothing here was installed or measured. The full comparison, the other suites, the preview tools and the sources are in the [office suite comparison](../../research/office-suites-comparison.md).

### Proposed choice by host

P4 in ADR-0021 assigns the profiles. The macOS host is currently **work**, so Microsoft Office applies there as well as on work Windows.

| Host | Profile | Suite | Install owner |
| --- | --- | --- | --- |
| `linux-desktop`, `linux-niri` | personal | Deferred on Niri. Try LibreOffice first when needed | Nix, after acceptance |
| Windows | personal | The winner of the trial | By hand (ADR-0036 today). A winget manifest entry needs an amendment to ADR-0043 and an owner decision |
| Windows | work | **Microsoft Office** | Employer |
| macOS | work | **Microsoft Office** | Employer |
| macOS | personal (no such host today) | The winner of the trial as Linux | Homebrew cask, once T-0042 has a group for it |
| WSL, `linux-cli` | work | None; open files in the host's Office | Not applicable |

The repo does not install, license or configure Microsoft Office. T-0042 already lists Office as employer-managed and docs only. Do not add `Microsoft.Office` to `work.json` or the `microsoft-office` cask: either could conflict with the employer's edition, channel or policy.

### Hard gates

A failed gate excludes a suite from that profile whatever its score.

| Gate | LibreOffice | ONLYOFFICE | Microsoft Office |
| --- | --- | --- | --- |
| Personal: native on Linux, macOS and Windows | Pass (V) | Pass (V) | **Fail**: Windows and macOS only; its system requirements list no Linux version (R) |
| Personal: edits offline with no account or time limit | Pass (V) | Pass (V) | **Fail** for Microsoft 365: needs a connection every 30 days. Office 2024 works offline after activation, with periodic reactivation (V) |
| Work: is the format authority for DOCX, XLSX and PPTX | Fail: reimplementation | Fail: reimplementation | **Pass**: reference implementation |
| Work: allowed by employer policy | U | U | U; assumed, since the owner expects to use it |

### What the comparison settles

- No score selects a suite. An outside AI review put LibreOffice at 95 and ONLYOFFICE at 93: a guess, not a measurement, and too close to choose from. How well each keeps Office files intact is unmeasured. The trial decides.
- Microsoft Office is the only candidate that passes the format gate for work. The employer's policy is not confirmed.

### Safety limits

- Do not install the ONLYOFFICE AI add-on: it can run PowerShell and Bash (V).
- ONLYOFFICE versions before 10.0 are unsafe: 10.0 fixed two macro sandbox bypasses (V). Follow its security releases closely.
- Confirm the default macro security of LibreOffice in the trial (U).

### Tie-break for the personal suite

1. Default to LibreOffice: it converts from the command line, handles ODF best and is the only one of the two that `office.yazi` can use.
2. Choose ONLYOFFICE instead if it is clearly better on files that travel to and from Microsoft Office: fewer layout breaks, or no data loss where LibreOffice loses data.
3. Keep one suite permanently. If ONLYOFFICE wins, use LibreOffice on demand for conversion (`nix shell`) instead of installing both.

### Moving files between profiles

- Work documents stay on work machines. Personal suites are not a route around employer policy.
- When a personal file must reach a Microsoft Office user, send PDF if nobody needs to edit it. Otherwise save as DOCX, XLSX or PPTX and check it in Microsoft Office.
- Missing fonts often cause layout shifts. Trial with metric-compatible fonts: Carlito for Calibri, Caladea for Cambria and Liberation for Arial, Times New Roman and Courier New. nixpkgs has all three. The Niri host gets Liberation from the NixOS default fonts; Carlito and Caladea are missing. Aptos, Microsoft's newer default, has no known equivalent here (U).

## Preview without a full suite

A preview is for reading only. It is not evidence of how a file looks in Microsoft Office.

The [preview tools](../../research/office-suites-comparison.md#preview-tools) were compared from their pages only. Use Quick Look on macOS first. On Windows, QuickLook with its plugin is personal only and needs an owner decision. Test a VS Code viewer with dummy files.

**Scope note:** `yazi` is in the shared `nix/modules/home/cli.nix`. Adding `office.yazi` there would pull LibreOffice onto WSL, `linux-cli` and the work Mac. Declare it only with the personal suite. The repo does not declare `poppler-utils` yet.

VS Code extensions have no owner in this repo; VS Code Settings Sync or a manual install would carry them. A viewer extension runs with VS Code's access to local files, so it stays off work machines unless policy allows it.

## Acceptance criteria and trial plan

- [ ] P0: Made-up offline files only. Keep the originals, no uploads and no unsafe macros.
- [ ] P0: Test offline with networking disabled. Confirm previews leave the original's checksum unchanged and that no macro or external link runs without consent.
- [ ] P1: Use made-up files only, never work documents. Cover tracked changes, comments, a table of contents, formulas, a pivot table, conditional formatting, charts, a slide master, speaker notes, SmartArt, embedded fonts and one harmless macro.
- [ ] P1: Export each file to PDF in Microsoft Office as the reference. Open, save and reopen it in each personal suite, then check the result in Microsoft Office. Record layout breaks separately from data loss.
- [ ] P1: Test with and without the metric-compatible fonts, so font gaps are not blamed on a suite.
- [ ] P1: On Niri, check scaling, clipboard, file dialogs, printing and mixed-DPI monitors. Record cold start and peak RSS; neither suite may leave a background process running.
- [ ] P1: Record the exact version, licence and closure size of each suite tested.
- [ ] P2: Select one suite. Change file associations through the existing owner only after approval.

## Consequences and rollback

- Work and personal use different suites, so a file edited in both can change layout. The rules under "Moving files between profiles" limit that.
- Removing the personal suite must leave documents untouched. ODF files need LibreOffice or another ODF reader afterwards.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Confirm Microsoft Office for work on both Windows and macOS, and which edition the employer supplies? | Yes; the repo only documents it | It matches your direction and needs no code. |
| Which personal suite, after the trial? | LibreOffice, unless ONLYOFFICE is clearly better | It converts from the command line and handles ODF best. |

After the choice, update ADR-0036, and ADR-0043 if a manifest entry is wanted. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) first.
