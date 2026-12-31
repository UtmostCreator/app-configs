---
documentation:
  schema_version: 1
  id: T-0083
  kind: ticket
  status: closed
  summary: "Fix unreachable pages and weak documentation checks"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0083: Fix unreachable pages and weak documentation checks

Status: closed on 2026-12-31. The documentation checks and required ADR-0047 moves are complete. The remaining editorial moves follow the owning records when they next change.

[ADR-0047](../../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) points to the [portal research](../../../../research/niri-screencast-portals.md), [Secret Service comparison](../../../../architecture/decisions/0080-linux-secret-service.md) and [GNOME retirement gates](../../../../plans/niri-migration.md#gates-before-gnome-is-removed). The hardware gates remain open in T-0032.

## Problem

Some guides cannot be reached by links, one checker hides its own error, and several files wait for another session. On 2026-12-22 a single wrong field made `ops/check-docs-frontmatter.py` print about 79 KB.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| D06 | P0 | **Done, checked 2026-12-30.** The [README](../../../../../README.md#platforms) says per platform what was really run, and [systems and profiles](../../../../reference/profiles.md#by-system) has a row "Used on a real computer". A third page would repeat them. Was: No page shows what is evaluated, built, booted and proven on each platform | One support page exists and is kept current | [ADR-0019](../../../../architecture/decisions/0019-platform-scope-linux-macos-wsl2-first.md), [ADR-0021](../../../../architecture/decisions/0021-cross-platform-parity-and-profiles.md) |
| C13 | P0 | Required moves complete. Optional moves for 0038, 0041, 0048, 0049 and 0071 remain with their next relevant edit | Research and retirement gates have owning pages | [Remaining editorial notes](../../../active/T-0078-adr-review/ticket.md#considered-not-changed) |
| C15 | P0 | **Done 2026-12-22:** all pages in the lasting documentation folders are linked, and `path-contract.bats` now fails on an unreachable page or a missing heading. Was: Readers cannot reach some pages by links. Two agents counted 17 and 20 outside `docs/work`, under different rules; 13 of them are lasting guides or references. No check covers this, or links to a missing heading (none is broken today) | The lasting pages are linked, and a test covers headings and those pages. Recommended: leave out archived tickets and evidence | None |
| C16 | P0 | **Done 2026-12-23.** Was: `.claude/rules/project.md` tells agents to run `bats tests/bash`, which skips the scratch `HOME` and guards in `ops/run-bats.sh` | It names `mise run test:bash` in both places | None |
| C17 | P0 | **Done 2026-12-22:** one line per problem, and unknown output is still shown in full. Covered by `docs-frontmatter.bats`. Was: One wrong field makes `ops/check-docs-frontmatter.py` print about 79 KB, which hides the problem | It prints one line per problem and still fails; tests cover unknown errors too | None |
| C18 | P0 | **Done with B03.** the test compares title, date and platforms. The current checks are adr-index and adr-layout. Was: No test compares an ADR's date, platforms and title with its index row. Today only the ADR-0066 heading breaks the format | `adr-contract.bats` compares all three. ADR-0014, 0033 and 0066 follow the template, and their numbers are removed from `WAITING` in `ops/check-adr-layout.py` | None |
| B01 | P0 | **Done, checked 2026-12-30:** ADR-0060 is only named as replaced by ADR-0065, and `linux-niri` is named. The title stays: it already says "one owner per concern". Was: ADR-0014 needs an edit, but another session holds it | Plainer title "Configuration ownership: one tool per concern"; remove the pointer to superseded ADR-0060; name `linux-niri` in the system-services row | [ADR-0014](../../../../architecture/decisions/0014-tool-stack-recap.md) |
| B03 | P0 | **Done, checked 2026-12-30.** Was: ADR-0066 needs an edit, but another session holds it | Standard title line, a "Decision" heading and a plainer title | [ADR-0066](../../../../architecture/decisions/0066-immutable-nix-verification.md) |
| B04 | P0 | **Done 2026-12-23.** Was: `docs/work/index.md` left out T-0078 to T-0090 | Every active ticket is listed once, under its status. `doc-contracts.bats` checks it | None |
| B05 | P0 | **Done 2026-12-23.** Was: `AGENTS.md` does not name the rules | Point every agent to the rules, by task and not only by file. Text to add: "Before you plan, edit or check something, read `.claude/rules/index.md` and every rule in it that fits the task. Do not rely on rules that load by themselves." | None |
| B06 | P0 | **Done, checked 2026-12-30:** the guide is there and the link works. Was: The session re-entry guide is deleted in the worktree, but the context economy guide still links to it | The guide is restored, or the link is removed | None |

## Order of work

1. Done: checker output, unreachable pages, heading links, and the ADR index comparison.
2. Done: the support overview (README and profiles page) and the B edits.
3. Done: ADR-0047 links to the research and migration plan.

## Not included

A generated ADR index, an index in every folder, and new tools. Archived tickets and evidence stay outside the reachability test, unless the owner wants them in.

## Verification on this host

The full front matter check needs RestSift (res). Its availability on Niri is tracked in [T-0078](../../../active/T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0). A missing prerequisite leaves that check blocked.
