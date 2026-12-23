---
adr: 55
title: "Linux file-name search and archive tools"
status: partly-decided
date: 2026-12-08
platforms: [linux, nixos]
domain: applications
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
  status: partly-decided
  summary: "No archive tool is installed; test the launcher search first"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0055: Linux file-name search and archive tools
Status: partly-decided · Date: 2026-12-08

**Decision:** install no archive tool. Run Ouch once with `nix run nixpkgs#ouch` when a format is unfamiliar.

**Proposal:** test the file search that Vicinae already provides. Trial FSearch only if it falls short.

**Why:** a second file indexer costs disk space and exposes file names twice. Ouch passed its test, but there is no weekly need for it, as asked by [ADR-0085](0085-tool-selection-and-retirement.md).

**Still open:** file search is not measured or decided.

Amends ADR-0028 (Linux archive tools). Amended by ADR-0079, which took over file managers on 2026-12-22. Duplicate finders moved to [ADR-0028](0028-files.md#linux-duplicate-finders-compared).

## Context and evidence

fd, ripgrep and fzf are in the shared CLI profile. A uniform archive interface is a gap.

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
| [Ouch](https://github.com/ouch-org/ouch) | One interface, many/chained archive formats. | RAR extraction/listing only. 7z archives lose symlinks and the executable bit. | Run on demand. |
| [7-Zip](https://www.7-zip.org/) | Broad formats and specialised options. | Less uniform command syntax. | Retain compatibility. `linux-niri` has no `p7zip`, because it does not import `dev.nix`. |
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

FSearch has only an earlier paper estimate, which did not include Vicinae.

## Owner decision

On 2026-12-22 the owner was asked, and sent this answer: "Do not install additional disk or archive tools. Use them on demand when necessary."

## Proposed decision

Test Vicinae file search against the criteria below, then trial FSearch only for a named gap. Run Ouch on demand and do not declare it. Retain the existing command-line tools.

Existing accepted owner decisions remain in force; this is a proposed refinement.

## Acceptance criteria and trial plan

- [ ] P0: Scope indexing to approved roots; exclude secrets, /nix/store, caches and generated dependencies; no network indexing or automated deletion.
- [x] P0: Unpack dummy archives without writing outside the folder and without overwriting.
- [ ] P0: Stop an archive that expands to a huge size. Not tested.
- [ ] P1: Measure index build/size/RSS/refresh and cold/warm p50/p95 query latency on identical data. Verify that renamed and deleted files update in the results.
- [x] P1: Compare zip, 7z, tar.gz, tar.zst and tar.xz with the original files.
- [ ] P1: Compare encrypted archives with the original files. Not proven.

## Consequences and rollback

Restore original defaults and shortcuts through their owners; remove optional declarations only; preserve files and existing archive tools.

Installation, defaults, permissions and removals remain deferred.

## Completion

The archive part is measured and the search part is not. This is not an approval to install or remove anything. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) before a decision.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Is a dedicated file-search app wanted beside Vicinae? | Not unless Vicinae fails the test | It would be a second index of the same folders. |
