---
adr: 58
title: "Linux PDF viewing, annotation and page tools"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
domain: applications
areas: [documents, pdf, productivity, pdf-annotation, pdf-page-manipulation]
permits: []
forbids: [automatic-document-upload, unapproved-macro-execution, duplicate-default-mime-ownership]
amends: [36]
supersedes: []
superseded_by: []
related: [14, 21, 22, 33, 47, 71]
documentation:
  schema_version: 1
  id: ADR-0058
  kind: adr
  status: proposed
  summary: "Keep Brave for PDFs on Niri. Consider Okular for forms or notes and PDF Arranger for page changes."
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0058: Linux PDF viewing, annotation and page tools
Status: proposed · Date: 2026-12-08

**Decision for the personal Niri laptop, 2026-12-30.** The owner chose Brave for reading PDFs ([T-0107](../../work/active/T-0107-choose-one-tool-per-job/ticket.md#2-the-ten-close-calls-answered), row 5). Try Okular only when forms or notes are needed. PDF Arranger remains a proposal for merging, splitting and reordering pages.

**Why.** Brave handles reading and the simple form and pen workflow tested below. Rearranging pages is a separate job.

**Still open.** Okular and PDF Arranger remain untried. Brave is the PDF default on both Linux desktops.

On 2026-12-31, [Brave saved a filled and annotated PDF](../../work/active/T-0085-everyday-tool-choices/ticket.md#pdf-form-on-december-31) in an offline Niri guest. Poppler rendered the text and pen stroke. The original was unchanged.

Office suites and document preview moved to [ADR-0071](0071-office-suites-by-profile.md) on 2026-12-22. That decision covers every OS; this one is Linux only.

## Context and evidence

Brave is the declared PDF default. Reading, annotation and page manipulation are separate needs.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0036](0036-screenshots-media-images-and-pdf.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### PDF viewer

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Okular](https://okular.kde.org/) | Dedicated navigation, annotations, forms. | KDE closure and annotation/form interoperability unverified. | Paper leader. |
| Brave built-in viewer | Existing quick reading. | Less dedicated document workflow. | Current default. |
| [Zathura](https://pwmt.org/projects/zathura/) | Lean keyboard-driven reader. | Different forms/annotation/accessibility UX. | Comparator. |
| [Papers](https://apps.gnome.org/Papers/) | GTK document reader. | Verify feature parity/closure. | Comparator. |

### PDF manipulation

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [PDF Arranger](https://github.com/pdfarranger/pdfarranger) | Focused graphical merge/split/reorder/rotate. | Check metadata, forms and integrity. | Paper leader. |
| [PDFsam Basic](https://pdfsam.org/pdfsam-basic/) | Dedicated split/merge. | Java runtime; compare UX/closure. | Comparator. |
| [Stirling PDF](https://github.com/Stirling-Tools/Stirling-PDF) | Wide PDF processing. | Service and larger maintenance surface. | Defer. |
| [qpdf](https://github.com/qpdf/qpdf) | Scriptable transformations. | Not graphical editing. | Optional CLI. |

## Scoring

Earlier paper estimates gave Okular 91/100 and PDF Arranger 89/100. They are not measurements, and rivals were not scored. Final scores use the [shared rubric](index.md#shared-rubric-for-tool-comparisons) and are not done.

## Proposed decision

Keep Brave as the default. A trial of another tool leaves the PDF association alone.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Dummy/approved offline files only; preserve originals, no uploads or unsafe macros.
- [ ] P1: Save/reopen annotations, navigation, print, forms; check page transforms and metadata. Record licence, exact versions, closure, startup/RSS.
- [ ] P2: Change MIME through existing owner only after approval.

## Consequences and rollback

Restore Brave PDF mapping; remove optional packages without removing documents/annotations.

Installation, defaults, permissions and removals remain deferred.

## Completion

Unfinished comparison draft of 2026-12-08, not an approval to install or remove anything. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) before a decision.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| After the trial, should Okular become the default PDF viewer? | Only if annotations and forms survive save and reopen in another viewer | Changing the default affects every PDF link. |
