---
adr: 55
title: "Linux file-name search and archive tools"
status: partly-decided
date: 2026-12-08
platforms: [linux, nixos]
domain: applications
areas: [search, archives, productivity, local-file-indexing]
permits: [on-demand-archive-tools]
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
  summary: "No additional archive tool; test the launcher's file search first"
  review:
    approval_ref: "#owner-decision"
    summary_by: agent
---

# ADR-0055: Linux file-name search and archive tools
Status: partly-decided (archives are owner-decided, 2026-12-22; file-name search is proposed) · Date: 2026-12-08

**Decision:** install no additional archive tool. When a format is unfamiliar, Ouch can be run once with `nix run nixpkgs#ouch`.

**Limits of Ouch:** a ZIP filled the disposable filesystem and left partial files. Use a separate size-limited destination for untrusted archives. A bad zip can unpack nothing without saying so. 7z loses symlinks and the executable bit, so use a tar format for programs and projects. Do not use it to encrypt.

**Proposal:** test the file search that Vicinae already provides. Trial FSearch only if it falls short.

**Why:** a second file indexer costs disk space and exposes file names twice. Ouch passed its test, but there is no weekly need for it, as asked by [ADR-0085](0085-tool-selection-and-retirement.md).

**Still open:** Vicinae found all 1,000 test files but also indexed a nested build folder. Check the laptop’s project exclusions before deciding.

Amends ADR-0028 (Linux archive tools). Amended by ADR-0079, which took over file managers on 2026-12-22. Duplicate finders moved to [ADR-0028](0028-files.md#linux-duplicate-finders-compared).

## Context and evidence

fd, ripgrep and fzf are in the shared CLI profile. A uniform archive interface is a gap.

Indexed graphical file search already exists: `nix/modules/home/vicinae.nix` sets Vicinae's file provider to index Desktop, Documents, Downloads, Pictures and Projects. [T-0067](../../work/archive/2026/T-0067-vicinae-file-index/ticket.md) bounded those folders because the index had grown to several gigabytes. On the Niri laptop the whole Vicinae data folder was 33 MB on 2026-12-30. The check on the main PC is still pending.

Source baseline: [Niri home](../../../nix/hosts/linux-niri/home.nix), [CLI profile](../../../nix/modules/home/cli.nix), [staged apps](../../../nix/hosts/linux-niri/workflow-apps.nix), [tool ownership](../tool-ownership.md), [ADR-0028](0028-files.md). These are configuration sources, not live host evidence. Upstream links are starting evidence; exact release and runtime verification remain open.

## Candidate comparison (paper assessment)

### Indexed filename search

| Candidate | Strength / fit | Limitation / why not selected | Verdict |
| --- | --- | --- | --- |
| [Vicinae](https://github.com/vicinaehq/vicinae) files provider | Already installed and indexing five home folders. | Nested build files appeared in guest results. Laptop latency is unknown. [ADR-0048](0048-niri-launcher-vscode-project-workflows.md) may replace the launcher. | Tested in an offline guest. Check nested build folders. |
| [FSearch](https://github.com/cboxdoerfer/fsearch) | Indexed names/paths, filters and regex; Everything-like workflow. | Index size, privacy, refresh and local latency unmeasured. | Trial only if Vicinae falls short. |
| [Catfish](https://docs.xfce.org/apps/catfish/start) | Conventional GTK search. | Backend and indexed-query parity unverified. | Comparator. |
| [Recoll](https://www.recoll.org/) | Document contents and metadata indexing. | Broader parsing and indexing than filename search requires. | Defer unless content search required. |
| [fd](https://github.com/sharkdp/fd) + fzf | Existing CLI; no persistent index. | Not indexed graphical search. | Retain. |

FSearch has only an earlier paper estimate, which did not include Vicinae.

### Archives

Ouch 0.8.3 packed and unpacked tar.gz, tar.zst, tar.xz and zip without a difference on 2026-12-22, wrote nothing outside the folder and did not overwrite without an answer. The candidates and all results are in the [archive tool comparison](../../research/linux-archive-tools.md).

## Owner decision

On 2026-12-22 the owner was asked, and sent this answer: "Do not install additional disk or archive tools. Use them on demand when necessary."

## Decision: archives

Declare no additional archive tool, Ouch included. Run one on demand. Keep the archive tools that are already installed. The owner's words do not name Ouch; it is the suggestion that passed the test.

## Proposed decision: file-name search

Test Vicinae file search against the criteria below, then trial FSearch only for a named gap. Keep fd, ripgrep and fzf.

## Vicinae in an offline Niri guest on 2026-12-31

With Vicinae 0.31.2 running, create 1,000 empty files named `plum1000.txt` through `plum1999.txt` in `Documents/samples` and five marker files. Poll `vicinae fs query -n 1500 -j plum` until every expected name appears. All 1,000 appeared within 5.309 seconds of the last write.

| Measure | Before adding files | After all names appeared and two more seconds elapsed |
| --- | ---: | ---: |
| File index directory including the write-ahead log, KiB | 624 | 1,712 |
| File indexer resident memory, KiB | 19,364 | 29,064 |

A separate query found the markers in `Documents` and `Projects/test/build`. It omitted those in `Documents/build`, `Projects/test/node_modules` and `Music`. The exact exclusion for `Documents/build` cannot cover every nested build directory. Check each project’s generated folders before relying on the index.

Rename the first file to `tangerinefresh.txt`. The new name appeared within 5.179 seconds. The next query found no old name. Delete the renamed file and the next query found no new name either. These times include polling and process startup.

In a fresh guest with the 1,000 sample files present before login, all names were searchable within 4.948 seconds of the Vicinae service starting. Restart that service 20 times. After each successful ping and a 2.5 second wait, query one name twice, using a different name for each pair. All 40 queries found the intended file.

| CLI query, including process startup | p50 | p95 |
| --- | ---: | ---: |
| First after service restart | 15.78 ms | 21.00 ms |
| Immediate repeat | 10.79 ms | 16.06 ms |

Percentiles use nearest ranks 10 and 19. The first query starts with a fresh server process and an existing index. The OS cache stayed warm. Laptop and graphical search latency remain unmeasured.

## Acceptance criteria and trial plan

- [ ] P0: Scope indexing to approved roots; exclude secrets, /nix/store, caches and generated dependencies; no network indexing or automated deletion.
- [x] P0: Unpack dummy archives without writing outside the folder and without overwriting.
- [x] P0: Stop excessive expansion. A [1 MiB filesystem limit](../../research/linux-archive-tools.md#zip-expansion-limit-on-2026-12-31) stopped both ZIP tests. Ouch left partial files. Ordinary folders have no such protection by default.
- [x] P1: Measure index build, size, resident memory, refresh and cold (fresh service) and warm p50/p95 query latency on identical data. Verify rename and deletion. See the [guest measurements](#vicinae-in-an-offline-niri-guest-on-2026-12-31).
- [x] P1: Compare zip, 7z, tar.gz, tar.zst and tar.xz with the original files.
- [ ] P1: Compare encrypted archives with the original files. Not proven.

## Consequences and rollback

Restore original defaults and shortcuts through their owners; remove optional declarations only; preserve files and existing archive tools.

Installation, defaults, permissions and removals remain deferred.

## Completion

The archive part is decided and measured; search has guest measurements and awaits a decision. This is not an approval to install or remove anything. Complete the [shared checklist](index.md#checklist-before-a-comparison-draft-is-decided) before a decision on search.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Is a dedicated file-search app wanted beside Vicinae? | Not unless Vicinae fails the test | It would be a second index of the same folders. |
