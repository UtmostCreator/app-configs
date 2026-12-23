---
adr: 85
title: "Tools: choose by daily value, review every three months, drop what is unused"
status: partly-decided
date: 2026-12-22
platforms: [cross]
domain: governance
areas: [tools, process, maintenance, tool-trial, tool-usage-count]
permits: [tool-review]
forbids: [tool-without-a-job]
amends: []
supersedes: []
superseded_by: []
related: [T-0089, 19, 21, 63, 76, 78, 81, 82, T-0085]
documentation:
  schema_version: 1
  id: ADR-0085
  kind: adr
  status: partly-decided
  summary: "Keep tools of real everyday value and review them; all numbers are proposed"
  review:
    approval_ref: "#owner-decision"
    summary_by: agent
---

# ADR-0085: Tools: choose by daily value, review every three months, drop what is unused
Status: partly-decided (the owner asked for the rule; the numbers are proposed) · Date: 2026-12-22

**Decision:** a tool is installed only for its everyday value, so the system stays uncluttered. Tools are reviewed regularly, and unused ones are dropped with the owner's yes.

**Proposed numbers:** weekly use, or needed when something breaks; a 14-day trial; a review every three months. Claude and Codex follow one page: [choosing, keeping and dropping tools](../../../.claude/rules/tools.md).

**Why:** each extra tool adds updates, settings, shortcuts and risk. The repository had a check for *safe* tools ([ADR-0082](0082-new-tool-and-ticket-intake.md)), but none for *useful* ones, and nothing ever left.

**Still open:** the owner gave no numbers. Every number below was added by an agent and is in use, not confirmed.

## Owner decision

Owner, 2026-12-22: "generate a file for Claude Codex on how we must select a tool to avoid cluttering system and ensuring highest value and everyday use. and review how often tools must be reviewed and how for discarding".

| Covered by these words | Proposed, not confirmed |
| --- | --- |
| One rule file for Claude and Codex | The usage count over 90 days |
| Choose tools for the highest value and everyday use, without clutter | Weekly use as the test; the gates, at most three candidates, and one in, one out |
| Find out how often to review | Three months, one year, six months after two empty reviews |
| A way to discard tools | A 14-day trial, at most two at once, at most five drops, data kept for 30 days |

## Decision

Choose a tool for its everyday value, review the tools regularly and drop what is unused. Removing one needs the owner's yes.

Proposed: a tool stays when it is used every week, or when it is needed for recovery, backup or security. New tools get a 14-day trial. Review all tools every three months.

## How often to review (proposed)

| When | What | Time |
| --- | --- | --- |
| Day 14 of a trial | Keep or remove. No extension | 5 minutes |
| Every three months | Look for unused and duplicate tools; drop at most five | 30 minutes |
| Once a year | Ask of every tool: "If I did not have it, would I install it today?" | 1 hour |
| At once | A serious vulnerability, no more maintenance, or a new owner, licence or data use | As needed |

Three months is a starting point. If two reviews in a row find nothing to drop, review every six months.

## What the project management books add

They were read in the owner's library. They are about projects, so using them for tools is this record's own step.

| Idea | Source | Used here as |
| --- | --- | --- |
| Commit, stop or change; never commit partly | Rothman, *Manage Your Project Portfolio* | Every review ends with keep, change or drop |
| Review at least once a quarter when starting | Rothman | The three-month review |
| Money already spent is no reason to continue | Rothman; McKeown, *Essentialism* | "I spent time setting it up" does not count |
| "If it isn't a clear yes, then it's a clear no" | McKeown | An unclear trial ends in removal |
| Justify everything from zero | McKeown | The yearly question |
| Stop something quietly and see whether anyone misses it | McKeown, "reverse pilot" | Remove the tool, keep its data for 30 days |
| No growing list of ideas; important ones come back | Singer, *Shape Up* | No wish list of tools |
| A fixed limit stops a bad bet | Singer, "circuit breaker" | A trial ends on day 14 |
| Limit work in progress | DeGrandis, *Making Work Visible* | At most two trials at once |

## How use is measured

`mise run tools:usage jq lnav` counts how often you typed each command in the last 90 days. It reads the local shell history and shows only names and counts.

A low count starts a question; it never decides. It misses aliases, desktop apps, shortcuts, other computers, and use by scripts and agents. On 2026-12-22 it showed `lnav` at 0 and `jq` at 11 on the desktop, while scripts call `jq` all the time.

## Options compared

| Option | Use when | Avoid when |
| --- | --- | --- |
| Gates, trial, three-month review (proposed, in use) | One person keeps several computers tidy | A team needs formal approval |
| Points for every tool | Two finalists are close; use the [shared rubric](index.md#shared-rubric-for-tool-comparisons) then | As a first filter: points can hide a failed requirement |
| Automatic removal of unused tools | Never here | The count cannot see recovery tools or scripts |
| Review only when something breaks | Very few tools | Many tools: nothing is ever removed |

## Consequences

- The first review was done on 2026-12-22, see [below](#first-review). The next one is due by 2027-03-22.
- Removing a tool needs the owner's yes. An agent only prepares the list.
- Recovery, backup and security tools are judged by a test, not by how often they run.
- To undo this, delete the rule file and `ops/tool-usage.sh`, and mark this record rejected.

## First review

Done on 2026-12-22 on the Linux desktop. It covered packages, commands, cleanup, rules and tickets. **The review itself removed nothing.** The owner then approved batch R1, and commit `12e8adb7` took ripgrep-all, nix-index, code2prompt, files-to-prompt, navi and the second `docker-buildx` out of the configuration; it was not active on a computer yet. The list and its evidence are in [T-0089](../../work/active/T-0089-discard-review/ticket.md).

| Finding | What the proposed rule says now |
| --- | --- |
| Five packages were never typed and have no caller | They go first; at most five per review |
| Many commands have two or three names | The same review covers this repository's own commands |
| Three trials are open, and one never started | The 14 days start at first real use |
| A tool removed on 2026-11-16 is still on the computer | Write down the removal date and what stays on disk |

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Use all these numbers? Weekly use as the test; a 14-day trial; a review every three months, 30 minutes, at most five drops; every six months after two empty reviews; the yearly question; a yearly test of safety tools; at most three candidates; a usage count over 90 days; data kept 30 days after removal | Yes | Short enough to act on, rare enough to keep doing. You gave no numbers |
| Must a tool have a pinned version, as the rule page says? | Only where its installer can pin | The approved winget files ([ADR-0043](0043-windows-winget-app-manifests.md)) have no version pin |
| At most two trials at once? | Yes | More than two are not really tried |
| Start the 14 days at first real use, and end a trial that has not started after 30 days? | Yes | Otherwise a trial ends before anyone tried the tool |
| Send a reminder every three months? | Yes, as one scheduled task | A review nobody remembers does not happen |

## Sources

- Rothman: "Kill a Project", "Decide How Often to Review the Parking Lot" and "Decide When to Review the Portfolio". McKeown (2014): "The 90 Percent Rule", zero-based budgeting and "reverse pilot". Singer (2019): "Bets, Not Backlogs" and "The circuit breaker". DeGrandis: "Too Much WIP". Read on 2026-12-22.
