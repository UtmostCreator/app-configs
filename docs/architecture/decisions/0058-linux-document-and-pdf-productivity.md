---
adr: 58
title: "Native Linux document and PDF productivity"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
areas: [documents, pdf, office, productivity]
permits: [local-document-editing, pdf-annotation, pdf-page-manipulation]
forbids: [automatic-document-upload, unapproved-macro-execution, duplicate-default-mime-ownership]
amends: [36]
supersedes: []
superseded_by: []
related: [14, 21, 22, 33, 47]
documentation:
  schema_version: 1
  id: ADR-0058
  kind: adr
  status: proposed
  summary: "Native Linux document and PDF productivity"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0058: Native Linux document and PDF productivity
Status: proposed · Date: 2026-12-08

## Context and evidence

Brave is the declared PDF default; ADR-0036 defers office apps. Reading, editing and page manipulation are separate needs.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0036](0036-screenshots-media-images-and-pdf.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### PDF viewer — Okular (91/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Okular](https://okular.kde.org/) | Dedicated navigation, annotations, forms. | KDE closure and annotation/form interoperability unverified. | Paper leader. |
| Brave built-in viewer | Existing quick reading. | Less dedicated document workflow. | Keep fallback. |
| [Zathura](https://pwmt.org/projects/zathura/) | Lean keyboard-driven reader. | Different forms/annotation/accessibility UX. | Comparator. |
| [Papers](https://apps.gnome.org/Papers/) | GTK document reader. | Verify feature parity/closure. | Comparator. |

### Office — LibreOffice (90/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [LibreOffice](https://www.libreoffice.org/) | Broad offline suite, open formats. | Office-format fidelity unmeasured. | First trial. |
| [ONLYOFFICE](https://www.onlyoffice.com/desktop.aspx) | Offline Office-format editing. | Compare complex layout, formulas, licence and closure. | Direct trial. |
| [FreeOffice](https://www.freeoffice.com/) | Alternative Office-format suite. | Proprietary terms and packaging need review. | Defer. |
| Browser office tools | Collaboration. | External service and offline limits. | Approved collaboration only. |

### PDF manipulation — PDF Arranger (89/100)

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [PDF Arranger](https://github.com/pdfarranger/pdfarranger) | Focused graphical merge/split/reorder/rotate. | Check metadata, forms and integrity. | Paper leader. |
| [PDFsam Basic](https://pdfsam.org/pdfsam-basic/) | Dedicated split/merge. | Java runtime; compare UX/closure. | Comparator. |
| [Stirling PDF](https://github.com/Stirling-Tools/Stirling-PDF) | Wide PDF processing. | Service and larger maintenance surface. | Defer. |
| [qpdf](https://github.com/qpdf/qpdf) | Scriptable transformations. | Not graphical editing. | Optional CLI. |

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

Prefer Okular/PDF Arranger; compare LibreOffice/ONLYOFFICE before choosing one suite. Keep Brave fallback and existing MIME owner.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Dummy/approved offline files only; preserve originals, no uploads or unsafe macros.
- [ ] P1: Save/reopen annotations, navigation, print, forms; check page transforms and metadata. Round-trip representative DOCX/XLSX/PPTX with tables/formulas/fonts/charts and rendered fidelity. Record licence, exact versions, closure, startup/RSS.
- [ ] P2: Select one office suite; change MIME through existing owner only after approval.

## Consequences and rollback

Restore Brave PDF mapping; remove optional packages without removing documents/annotations.

Installation, defaults, permissions and removals remain deferred.

## Completion note — deliberately unfinished (2026-12-08)

Committed as a proposed comparison draft, not an approved installation or removal.

- [ ] Reconcile actual host package/service inventory with shared and staged declarations.
- [ ] Verify exact upstream release, licence, maintenance/security status, documented features and pinned nixpkgs build for every candidate; record sources.
- [ ] Complete weighted per-candidate matrices with evidence and measurements. Confirm a leader where justified; otherwise present trials or tied choices to owner.
- [ ] Run bounded VM/fixture checks, record tested versions, commands, results, failures, resource costs and rollback. Do not mutate physical host or real data under this ADR alone.
- [ ] Confirm one owner per package/config, profile scope and measured closure; reconcile catalog and central Niri decision register after selection.
- [ ] Obtain owner decision and update status/index together; separately authorise implementation.
