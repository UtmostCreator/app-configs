---
adr: 55
title: "Linux file-name search and archive tools"
status: proposed
date: 2026-12-08
platforms: [linux, nixos]
areas: [search, archives, productivity]
permits: [local-file-indexing, archive-processing]
forbids: [unbounded-system-indexing]
amends: [28]
supersedes: []
superseded_by: []
related: [14, 21, 48, 50, 54, 79, T-0067]
documentation:
  schema_version: 1
  id: ADR-0055
  kind: adr
  status: proposed
  summary: "Linux file-name search and archive tools"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0055: Linux file-name search and archive tools
Status: proposed · Date: 2026-12-08

**Proposal:** test the file search that Vicinae already provides. Trial FSearch only if it falls short, and trial Ouch for everyday archives.

**Why:** a second file indexer costs disk space and exposes file names twice. Archive commands differ for each format today.

**Still open:** no tool has been measured, and the owner has approved nothing.

Amends ADR-0028 (Linux archive tools). Amended by ADR-0079, which took over file managers on 2026-12-22. Duplicate finders moved to [ADR-0028](0028-files.md#linux-duplicate-finders-compared).

## Context and evidence

fd, ripgrep, ripgrep-all and fzf are in the shared CLI profile. A uniform archive interface is a gap.

Indexed graphical file search already exists: `nix/modules/home/vicinae.nix` sets Vicinae's file provider to index Desktop, Documents, Downloads, Pictures and Projects. [T-0067](../../work/active/T-0067-vicinae-file-index/ticket.md) bounded those folders after the index reached 9.58 GB. On 2026-12-15 it stood at 15.81 GB, and the check that the new limits are live is still pending.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0028](0028-files.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Indexed filename search

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Vicinae](https://github.com/vicinaehq/vicinae) files provider | Already installed and indexing five home folders. | Live scope after T-0067, latency and filters unmeasured. [ADR-0048](0048-niri-launcher-vscode-project-workflows.md) may replace the launcher. | Test first. |
| [FSearch](https://github.com/cboxdoerfer/fsearch) | Indexed names/paths, filters and regex; Everything-like workflow. | Index size, privacy, refresh and local latency unmeasured. | Trial only if Vicinae falls short. |
| [Catfish](https://docs.xfce.org/apps/catfish/start) | Conventional GTK search. | Backend and indexed-query parity unverified. | Comparator. |
| [Recoll](https://www.recoll.org/) | Document contents and metadata indexing. | Broader parsing and indexing than filename search requires. | Defer unless content search required. |
| [fd](https://github.com/sharkdp/fd) + fzf | Existing CLI; no persistent index. | Not indexed graphical search. | Retain. |

### Archives

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Ouch](https://github.com/ouch-org/ouch) | One interface, many/chained archive formats. | RAR extraction/listing only; encrypted and overwrite behaviour need testing. | Paper leader for interactive use. |
| [7-Zip](https://www.7-zip.org/) | Broad formats and specialised options. | Less uniform command syntax. | Retain compatibility. `linux-niri` has no `p7zip`, because it does not import `dev.nix`. |
| [atool](https://www.nongnu.org/atool/) | Unified archive wrapper. | Several backend dependencies. | Comparator. |
| [libarchive/bsdtar](https://www.libarchive.org/) | Established portable archive tools. | Less convenient varied interactive compression. | Retain script baseline. |

## Scoring

Earlier paper estimates, not measurements, were FSearch 94/100 and Ouch 90/100. They did not include Vicinae. Final scores use the [shared rubric](index.md#shared-rubric-for-tool-comparisons) and are not done.

## Proposed decision

Test Vicinae file search against the criteria below, then trial FSearch only for a named gap. Trial Ouch. Retain the existing command-line tools.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Scope indexing to approved roots; exclude secrets, /nix/store, caches and generated dependencies; no network indexing or automated deletion. Extract dummy archives without traversal, overwrites or uncontrolled expansion.
- [ ] P1: Measure index build/size/RSS/refresh and cold/warm p50/p95 query latency on identical data. Verify that renamed and deleted files update in the results. Compare ZIP, 7z, tar.gz, tar.zst and encrypted fixtures with hashes.

## Consequences and rollback

Restore original defaults and shortcuts through their owners; remove optional declarations only; preserve files and existing archive tools.

Installation, defaults, permissions and removals remain deferred.

## Completion

Unfinished comparison draft of 2026-12-08, not an approval to install or remove anything. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) before a decision.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Is a dedicated file-search app wanted beside Vicinae? | Not unless Vicinae fails the test | It would be a second index of the same folders. |
| Approve a trial of Ouch? | Yes, on disposable archives | It gives one command for common formats and changes no default. |
