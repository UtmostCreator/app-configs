---
adr: 58
title: "Office suites by profile, document preview and PDF productivity"
status: proposed
date: 2026-12-08
platforms: [cross, windows]
areas: [documents, pdf, office, productivity, profiles, preview]
permits: [local-document-editing, local-document-preview, pdf-annotation, pdf-page-manipulation, employer-managed-office-on-work]
forbids: [automatic-document-upload, unapproved-macro-execution, duplicate-default-mime-ownership, repo-managed-microsoft-office, two-permanent-personal-suites]
amends: [36]
supersedes: []
superseded_by: []
related: [11, 14, 19, 21, 22, 33, 43, 46, 47, T-0042]
documentation:
  schema_version: 1
  id: ADR-0058
  kind: adr
  status: proposed
  summary: "Office suites by profile, document preview and PDF productivity"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0058: Office suites by profile, document preview and PDF productivity
Status: proposed · Date: 2026-12-08 · Extended: 2026-12-22 (office suites on every OS, by profile) · Amends: ADR-0036 (office row) · Cites: [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md) (Windows additions), [ADR-0021](0021-cross-platform-parity-and-profiles.md) (parity and profiles)

The filename keeps its original "linux" slug so existing links work. The office and preview sections cover every OS. The PDF sections still cover Linux only; ADR-0036 owns PDF on macOS and Windows.

## Context and evidence

Brave is the declared PDF default. ADR-0036 defers office apps on Linux and macOS and lists LibreOffice as a hand install on personal Windows. Preview, editing, conversion and PDF page manipulation are separate needs.

## Owner direction (2026-12-22, quoted)

- "work profile would most likely be using ms Office. so include it into comparison mandatory."
- "ms Office would stay at work profile I think and other for personal profile".

This is a direction, not a final selection ("most likely", "I think"), so the status stays `proposed`.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0036](0036-screenshots-media-images-and-pdf.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### PDF viewer — Okular (91/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Okular](https://okular.kde.org/) | Dedicated navigation, annotations, forms. | KDE closure and annotation/form interoperability unverified. | Paper leader. |
| Brave built-in viewer | Existing quick reading. | Less dedicated document workflow. | Keep fallback. |
| [Zathura](https://pwmt.org/projects/zathura/) | Lean keyboard-driven reader. | Different forms/annotation/accessibility UX. | Comparator. |
| [Papers](https://apps.gnome.org/Papers/) | GTK document reader. | Verify feature parity/closure. | Comparator. |

### Office suites

See [Office suite comparison](#office-suite-comparison-2026-12-22). It replaces the four-row paper table of 2026-12-08.

### PDF manipulation — PDF Arranger (89/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [PDF Arranger](https://github.com/pdfarranger/pdfarranger) | Focused graphical merge/split/reorder/rotate. | Check metadata, forms and integrity. | Paper leader. |
| [PDFsam Basic](https://pdfsam.org/pdfsam-basic/) | Dedicated split/merge. | Java runtime; compare UX/closure. | Comparator. |
| [Stirling PDF](https://github.com/Stirling-Tools/Stirling-PDF) | Wide PDF processing. | Service and larger maintenance surface. | Defer. |
| [qpdf](https://github.com/qpdf/qpdf) | Scriptable transformations. | Not graphical editing. | Optional CLI. |

## Office suite comparison (2026-12-22)

Evidence labels: **V** = read from a vendor page or package metadata on 2026-12-22; **R** = secondary report; **U** = unverified. Nothing here was installed or measured. Links are under [Sources](#office-sources).

### Proposed choice by host

P4 in ADR-0021 assigns the profiles. The macOS host is currently **work**, so Microsoft Office applies there as well as on work Windows.

| Host | Profile | Suite | Install owner |
| --- | --- | --- | --- |
| `linux-desktop`, `linux-niri` | personal | Trial winner: LibreOffice or ONLYOFFICE | Nix, after acceptance |
| Windows | personal | The same winner | By hand (ADR-0036 today). A winget manifest entry needs an amendment to ADR-0043 and an owner decision |
| Windows | work | **Microsoft Office** | Employer |
| macOS | work | **Microsoft Office** | Employer |
| macOS | personal (no such host today) | The same winner as Linux | Homebrew cask, once T-0042 has a group for it |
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

### Detailed comparison

| Aspect | LibreOffice | ONLYOFFICE Desktop Editors | Microsoft Office |
| --- | --- | --- | --- |
| Version checked | 26.8.3 (V) | 10.0.0 (V) | Microsoft 365 Apps; Office 2024 is the one-time purchase (V) |
| Licence | MPL-2.0 and LGPL-3.0+ (V) | AGPL-3.0 (V) | Proprietary; subscription or one-time purchase (V) |
| Linux | Kernel 4.18+, glibc 2.27+ (V) | 64-bit, kernel 3.8+; arm64 since 9.2.1 (V) | No desktop version. Office on the web needs a connection |
| macOS | 11+, Intel and Apple silicon (V) | 10.13+, Intel and Apple silicon (V) | Three most recent versions (R); the cask needs macOS 15+ (V) |
| Windows | 10 and 11 (V) | 7 to 11 x64, 11 Arm64 (V) | 11; Windows 10 is no longer supported (R) |
| Nix package at the pinned revision | `libreoffice` 26.8.3.1, Linux only (V) | `onlyoffice-desktopeditors` 10.0.0, Linux only (V) | None |
| Homebrew cask | `libreoffice` (V) | `onlyoffice`, self-updating (V) | `microsoft-office`, self-updating; not used (V) |
| winget id (winstall.app listing) | `TheDocumentFoundation.LibreOffice` (V) | `ONLYOFFICE.DesktopEditors` (V) | `Microsoft.Office`, which is Microsoft 365 Apps for enterprise; not used (V) |
| Full Nix closure, before sharing | 2.7 GiB (V) | 1.9 GiB (V) | Not applicable |
| Stated minimum RAM | 256 MB, 512 MB recommended (V) | 2 GB (V) | U |
| Niri and Wayland | Native Wayland expected (U) | Reported to run through XWayland, with an older report of slowness (R); Niri config has `xwayland-satellite` | Not applicable |
| Native format | ODF; imports and exports OOXML | OOXML | OOXML |
| DOCX, XLSX and PPTX fidelity | Unmeasured. 26.8.1 and 26.8.3 fixed several OOXML faults (R) | Unmeasured. The best-fidelity claim is the vendor's own (R) | Reference |
| ODF files | Native, strongest | Supported; quality U | Supported; quality U |
| Legacy DOC, XLS, PPT | Broad import and export | Opens; save path U | Native |
| Interface | Menus or optional tabbed layout | Ribbon-like, closest to Microsoft Office | The original ribbon |
| Advanced Excel (Power Query, Power Pivot, data model) | No equivalent assumed; U | No equivalent assumed; U | Full on Windows; parts are missing on macOS (U) |
| VBA macros | Partial: "not complete" by its own help (V) | Not run natively; JavaScript macros, with a VBA converter since 9.0 (R) | Full on Windows and macOS |
| Macro safety | Security levels; default to confirm in the trial (U) | 10.0 fixed two macro sandbox bypasses, so older versions are unsafe (V) | On Windows, blocks macros in files from the internet; this does not cover macOS (V) |
| Command-line conversion | **Yes**: `soffice --headless --convert-to pdf` (V) | Not documented for the desktop app; Document Builder is a separate product (R) | Microsoft neither recommends nor supports unattended automation (V) |
| AI features | None built in (R) | Not in the default package since 10.0. The add-on can run PowerShell and Bash, so do not install it (V) | Copilot and connected experiences; employer policy decides |
| Telemetry | Opt-in expected (U) | U | Optional diagnostic data is on by default. Required service data is sent even at the lowest level (V) |
| Live co-editing | No | Through a connected server | Through OneDrive or SharePoint |
| Extra maintenance | Lowest: one Nix package | Track security releases closely | Employer |

### Scores

| Suite | Personal | Work | Basis |
| --- | --- | --- | --- |
| LibreOffice | 95/100, best overall engineering utility | Not eligible as the main suite | Owner request, 2026-12-22, from a pasted AI review |
| ONLYOFFICE | 93/100, best Microsoft-format candidate | Not eligible as the main suite | Owner request, 2026-12-22, from a pasted AI review |
| Microsoft Office | Excluded by the gates | **Selected by the gates** | Not scored: its lead comes from being the reference, not from a weighted total |

The supplied scores are provisional suitability estimates, not measurements. The [rubric below](#weighted-decision-rubric-unfinished) treats a gap of five points or less as a trial or owner choice. **The two-point gap therefore does not select LibreOffice**; the trial does.

### Tie-break for the personal suite

1. Default to LibreOffice: it converts from the command line, handles ODF best and is the only one of the two that `office.yazi` can use.
2. Choose ONLYOFFICE instead if it is clearly better on files that travel to and from Microsoft Office: fewer layout breaks, or no data loss where LibreOffice loses data.
3. Keep one suite permanently. If ONLYOFFICE wins, use LibreOffice on demand for conversion (`nix shell`) instead of installing both.

### Moving files between profiles

- Work documents stay on work machines. Personal suites are not a route around employer policy.
- When a personal file must reach a Microsoft Office user, send PDF if nobody needs to edit it. Otherwise save as DOCX, XLSX or PPTX and check it in Microsoft Office.
- Missing fonts often cause layout shifts. Trial with metric-compatible fonts: Carlito for Calibri, Caladea for Cambria and Liberation for Arial, Times New Roman and Courier New. nixpkgs has all three; the repo declares none. Aptos, Microsoft's newer default, has no known equivalent here (U).

### Other suites considered

| Suite | Why it is not a finalist |
| --- | --- |
| Collabora Office | LibreOffice technology with a newer interface. Desktop version is about a year old; nixpkgs has 25.04 while upstream is at 26.04. Revisit in 2027 |
| FreeOffice, SoftMaker Office | Proprietary; blocked by the current nixpkgs settings. Only if both finalists fail |
| WPS Office | Proprietary, and needs a privacy review first |
| Apple iWork | macOS only, and must export to Office formats |
| Apache OpenOffice | Limited modern Office-format saving; LibreOffice covers the same ground |
| Calligra | No established parity across the three systems |
| Google Docs, Office on the web | Not offline |

## Preview without a full suite (2026-12-22)

A preview is for reading only. It is not evidence of how a file looks in Microsoft Office.

| Tool | OS | Needs | Assessment |
| --- | --- | --- | --- |
| Quick Look | macOS | Nothing | Built in; use it first. Office previews are basic (R) |
| [QuickLook](https://github.com/QL-Win/QuickLook/wiki/Available-Plugins) with OfficeViewer | Windows | Plugin | Works without Microsoft Office (V). Personal only; needs an owner decision |
| [PowerToys Peek](https://learn.microsoft.com/en-us/windows/powertoys/peek) | Windows | Possibly Office | Supports Office documents; the page does not say whether Office is required (V) |
| [Aurochs Office Viewer](https://marketplace.visualstudio.com/items?itemName=trkbt10.aurochs-office-viewer) | VS Code, all | Nothing | MIT, read-only, offline, also reads legacy formats and PDF (V). Very young: 1,350 installs, no ratings, 18 GitHub stars. Trial with dummy files |
| [Office Viewer](https://marketplace.visualstudio.com/items?itemName=imfing.office-viewer-vscode) | VS Code, all | Nothing | Claims offline rendering of DOCX, XLSX and PPTX; 7,122 installs, version 0.1.2 (V). Licence and source not confirmed |
| [office.yazi](https://github.com/macydnah/office.yazi) | Linux, macOS, Windows | **LibreOffice** and `pdftoppm` | MIT (V). Packaged as `yaziPlugins.office`. See the scope note below |
| `pandoc` into `glow` | Linux, macOS, WSL | `pandoc` | Text only. pandoc 3.11 reads DOCX, XLSX, PPTX and ODT (V) |
| `doxx`, `xleak` | Linux, macOS, WSL | Nothing | About 50 MiB each; Word and Excel only; early 0.x versions |
| `rga` | Every Home Manager host | Already declared | Searches inside documents; which Office formats work is U |
| GNOME Sushi | Linux | Nautilus | Skip: the Niri install has no GNOME desktop (ADR-0047) |

**Scope note:** `yazi` is in the shared `nix/modules/home/cli.nix`. Adding `office.yazi` there would pull LibreOffice onto WSL, `linux-cli` and the work Mac. Declare it only with the personal suite. The repo does not declare `poppler-utils` yet.

VS Code extensions have no owner in this repo; VS Code Settings Sync or a manual install would carry them. A viewer extension runs with VS Code's access to local files, so it stays off work machines unless policy allows it.

## Weighted decision rubric (unfinished)

The usefulness scores above are prior capability-gap estimates, not measured comparative results.

| Dimension | Weight |
| --- | ---: |
| Functional completeness | 25% |
| Reliability and safety | 25% |
| NixOS/Niri compatibility | 20% |
| Resource efficiency | 10% |
| Usability and workflow gain | 10% |
| Maintenance and reproducibility | 10% |

0 = unusable, 50 = major gaps, 80 = good fit, 100 = strongest fit for this host. Weighted score = sum(weight × dimension score / 100). Unknown dimensions stay unknown. P0 failure overrides scores. Compare only like-for-like responsibilities. A gap of five points or less, overlapping uncertainty or unknown critical requirements means trial/owner choice. Prefer fewer services and less migration risk if tied. Final candidate scores are TODO, not fabricated benchmarks.

## Proposed decision

- **Work (Windows and macOS):** Microsoft Office, supplied and managed by the employer. The repo only documents it.
- **Personal (Linux and Windows):** one suite, LibreOffice or ONLYOFFICE, chosen by the trial. LibreOffice is the default if the trial shows no clear difference.
- **Preview:** use the built-in or already installed option first. Trial one VS Code viewer. Add `office.yazi` only if LibreOffice is installed on that host.
- **PDF on Linux:** prefer Okular and PDF Arranger. Keep Brave as the fallback and keep the existing MIME owner.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Dummy/approved offline files only; preserve originals, no uploads or unsafe macros.
- [ ] P0: Test offline with networking disabled. Confirm previews leave the original's checksum unchanged and that no macro or external link runs without consent.
- [ ] P1: Save/reopen annotations, navigation, print, forms; check page transforms and metadata. Round-trip representative DOCX/XLSX/PPTX with tables/formulas/fonts/charts and rendered fidelity. Record licence, exact versions, closure, startup/RSS.
- [ ] P1: Use made-up files only, never work documents. Cover tracked changes, comments, a table of contents, formulas, a pivot table, conditional formatting, charts, a slide master, speaker notes, SmartArt, embedded fonts and one harmless macro.
- [ ] P1: Export each file to PDF in Microsoft Office as the reference. Open, save and reopen it in each personal suite, then check the result in Microsoft Office. Record layout breaks separately from data loss.
- [ ] P1: Test with and without the metric-compatible fonts, so font gaps are not blamed on a suite.
- [ ] P1: On Niri, check scaling, clipboard, file dialogs, printing and mixed-DPI monitors. Record cold start and peak RSS; neither suite may leave a background process running.
- [ ] P2: Select one office suite; change MIME through existing owner only after approval.

## Consequences and rollback

- Work and personal use different suites, so a file edited in both can change layout. The rules under "Moving files between profiles" limit that.
- Removing the personal suite must leave documents untouched. ODF files need LibreOffice or another ODF reader afterwards.

Restore Brave PDF mapping; remove optional packages without removing documents/annotations.

Installation, defaults, permissions and removals remain deferred.

## Completion note — deliberately unfinished (2026-12-08)

Committed as a proposed comparison draft, not an approved installation or removal.

- [ ] Reconcile actual host package/service inventory with shared and staged declarations.
- [ ] Verify exact upstream release, licence, maintenance/security status, documented features and pinned nixpkgs build for every candidate; record sources.
- [ ] Complete weighted per-candidate matrices with evidence and measurements. Confirm a leader where justified; otherwise present trials or tied choices to owner.
- [ ] Run bounded VM/fixture checks, record tested versions, commands, results, failures, resource costs and rollback. Do not mutate physical host or real data under this ADR alone.
- [ ] Confirm one owner per package/config, profile scope and measured closure; reconcile catalog and central Niri decision register after selection.
- [ ] Owner: confirm Microsoft Office for work on both Windows and macOS, and which edition the employer supplies.
- [ ] Owner: approve the personal suite after the trial, then update ADR-0036, and ADR-0043 if a manifest entry is wanted.
- [ ] Obtain owner decision and update status/index together; separately authorise implementation.

## Office sources

Read on 2026-12-22.

- **LibreOffice:** [system requirements](https://www.libreoffice.org/get-help/system-requirements/), [command-line parameters](https://help.libreoffice.org/latest/en-US/text/shared/guide/start_parameters.html), [VBA support](https://help.libreoffice.org/latest/en-US/text/sbasic/shared/vbasupport.html), [26.8.1 fixes](https://linuxiac.com/libreoffice-26-8-1-lands-with-40-fixes-across-the-office-suite/) (secondary), [26.8.3 fixes](https://windowsreport.com/libreoffice-fixes-excel-and-powerpoint-compatibility-issues-in-latest-update/) (secondary), [no AI in 26.8](https://itsfoss.com/news/libreoffice-26-8-release/) (secondary). The official 26.8 release notes blocked automated reading, so check them by hand.
- **ONLYOFFICE:** [system requirements](https://helpcenter.onlyoffice.com/desktop/installation/desktop-sys-reqs), [Windows install](https://helpcenter.onlyoffice.com/desktop/installation/desktop-install-windows.aspx), [licence and offline use](https://github.com/ONLYOFFICE/DesktopEditors), [changelog](https://github.com/ONLYOFFICE/DesktopEditors/blob/master/CHANGELOG.md), [Wayland request](https://feedback.onlyoffice.com/forums/966080-your-voice-matters/suggestions/50869367-add-native-wayland-support-on-the-desktop-linux-cl), [slowness report](https://community.onlyoffice.com/t/desktop-editors-poor-performance-wayland-ubuntu-24-04/9278).
- **Microsoft Office:** [activation and the 30-day rule](https://learn.microsoft.com/en-us/microsoft-365-apps/licensing-activation/overview-licensing-activation-microsoft-365-apps), [Microsoft 365 and Office 2024](https://support.microsoft.com/en-us/office/what-s-the-difference-between-microsoft-365-and-office-2024-ed447ebf-6060-46f9-9e90-a239bd27eb96), [system requirements](https://support.microsoft.com/en-us/office/system-requirements/system-requirements-for-microsoft-365-for-business-education-and-government-use), [privacy controls](https://learn.microsoft.com/en-us/microsoft-365-apps/privacy/overview-privacy-controls), [macro blocking](https://learn.microsoft.com/en-us/microsoft-365-apps/security/internet-macros-blocked), [unattended automation](https://learn.microsoft.com/en-us/office/client-developer/integration/considerations-unattended-automation-office-microsoft-365-for-unattended-rpa).
- **Packages:** nixpkgs revision `898d20eb25585b8c1943adfe41b3da52a14f4575` (the pinned lock), the Homebrew cask API and [winstall.app](https://winstall.app/).
