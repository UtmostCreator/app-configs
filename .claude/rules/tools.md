---
paths:
  - "docs/architecture/decisions/**"
  - "docs/work/active/**"
  - "nix/**"
  - "mise.toml"
  - "ops/windows/**"
---

# Choosing, keeping and dropping tools

For Claude, Codex and people. Use it when someone asks for a tool, compares
tools, or reviews what is installed. The reasons are in
[ADR-0085](../../docs/architecture/decisions/0085-tool-selection-and-retirement.md).

An agent recommends. The owner decides what is installed or removed.
The owner asked for everyday value and regular review. All numbers and gates here are
proposed: use them, and do not call them approved. They do not overrule a tool the
owner already approved, such as the winget files without a pinned version.

## 1. Before you suggest a tool

Stop at the first answer that solves the problem:

1. **Is there a real job?** Name the last time it was needed. No example means no tool.
2. **Can something installed do it?** Check the [ADR index](../../docs/architecture/decisions/index.md), the current tools and their settings.
3. **How often is the job done?**

| Job | Do this |
| --- | --- |
| Every day or week | Compare tools (step 2) |
| About once a month | Run it without installing: `nix run nixpkgs#NAME` |
| Less often | Write down the command; install nothing |
| Rare, but you are stuck without it: recovery, backup, security | Install it, and test it once a year |

## 2. Pick one

A candidate must pass **every** gate. One "no" ends it, however good the rest is.

- Does the whole job on the platforms that need it. Prefer one tool for all of them.
- Has one installer that this repository controls, with a pinned version.
- Keeps its settings in a file, so another computer gets the same result.
- Passes the [safety questions](intake.md#new-tool).
- Is maintained, and its data can be exported.
- Runs only when opened, unless its job needs it to run always.
- Shows little by default, or can be made quiet. The owner has seen its [output](output.md).

If several pass, choose in this order: fewest steps for the daily job, then
least upkeep, then least memory and disk. Compare at most three, and name the
runner-up. Use the scoring rubric only when two are still equal.

**One in, one out:** say which tool it replaces. If it replaces nothing, say why
both are needed.

## 3. Try it for 14 days

- At most two trials at once.
- Write down first: the job, the end date, and what counts as success.
- Use it for the real job, with test data if a risk sign applies.
- The 14 days start at the first real use. A trial that has not started after 30 days ends.
- On day 14, a clear yes means keep. Anything else means remove. Do not extend it.

## Temporary workarounds

A pin, patch or setting that waits for somebody else's repair gets a row in the
[list](../../docs/work/active/T-0081-nix-trust-caches-and-pins/ticket.md#temporary-workarounds)
in the same commit: where, since when, remove when, how to try. Mark the code with `TEMPORARY`.
Delete the row with the workaround. Where the version decides, let the code switch the workaround off **and** say so (`lib.warnIf`).

## 4. Review

| When | What to do |
| --- | --- |
| Every three months | Steps below, 30 minutes, drop at most five |
| Once a year | Ask of each tool: "If I did not have it, would I install it today?" |
| At once | Serious vulnerability, no more maintenance, or a new owner, licence or data use |

1. Count use: `mise run tools:usage NAME NAME`. For desktop apps, ask the owner.
2. Search the repository for scripts, shortcuts and services that call the tool.
   Look first for: a shortcut that was never set up, a tool that another package already contains, and two names for one command.
3. Give each tool one result:

| Result | When |
| --- | --- |
| **Keep** | Used for its job in the last three months, or a tested safety tool |
| **Change** | Useful, but set up badly or installed twice |
| **Drop** | Not used, replaced, unmaintained, or its upkeep costs more than it saves |

A count of zero is a question, not a reason. It misses aliases, desktop apps,
shortcuts, other computers, scripts and agents. Time already spent on a tool is
never a reason to keep it.

## 5. Drop it safely

1. Show the owner the list with one reason each. Wait for a yes.
2. Export its data and check that the export opens.
3. Remove the declaration, settings, shortcuts, startup entry and documentation together.
4. Keep its data for 30 days. If nobody misses the tool, ask before deleting the data, and remove its tokens.
5. Remove managed files only through a verified ownership and removal procedure. Repair the protections in [T-0096](../../docs/work/active/T-0096-critical-script-faults/ticket.md) before introducing `.chezmoiremove`, `exact_` or `remove_` sources. Removing a source alone does not remove the live file. Homebrew apps and VS Code extensions must be uninstalled by hand.
6. In its decision record, write `Removed: DATE, because REASON. Data kept until: DATE. Left on disk: PATHS.` Nobody should suggest it again without something new.

The same review covers this repository's own commands, rules and tickets: drop second
names, text that repeats another page, and tickets that are finished or never started.

Do not keep a wish list. A tool that matters will come up again.

## Example recommendation

Use a short answer for a simple choice. Use the structure below when it makes
the recommendation easier to compare or act on.

```text
Job:      open large log files (weekly)
Now:      less; cannot filter by time
Pick:     lnav, trial until 2027-01-05
Replaces: nothing; less stays for quick looks
Runner-up: lazyjournal, if browsing matters more than analysis
Remove:   delete one line and ~/.config/lnav
```
