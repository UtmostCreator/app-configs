---
paths:
  - "docs/work/active/**"
  - "docs/architecture/decisions/**"
  - "nix/**"
  - "mise.toml"
  - "ops/windows/**"
---

# New tools and tickets

Use this before you add a tool or open a ticket. The reasons are in
[ADR-0082](../../docs/architecture/decisions/0082-new-tool-and-ticket-intake.md).
Version updates and edits to existing entries do not need it.
The owner asked for a check that stays simple. The exact questions, risk signs and
levels are proposed: use them, and do not call them approved.

## New tool

First check that the tool is worth having: [choosing, keeping and dropping tools](tools.md).
Then check that it is safe:

Find the record for that **job** in the
[ADR index](../../docs/architecture/decisions/index.md). Add a row to that record if it
exists. Write a new ADR only when it does not. A tool shared by several
platforms gets one record with a row for each platform.

Answer these in one line each, with the version and a dated link for facts you
looked up. Write "unknown" rather than guess.

1. **Job:** what does it do that an installed tool cannot?
2. **Platforms and profile:** where is it needed, personal or work?
3. **Source:** official project, and which single installer owns it?
4. **Licence:** is it allowed for that profile, and what does it cost?
5. **Access:** which files, permissions and accounts does it need?
6. **Data:** what leaves the machine, and where does it go?
7. **Running:** only on demand (the default), or at login? Why?
8. **Upkeep:** is it maintained, does it have open security advisories, and how do you remove it with its data and tokens? Finding no advisory does not prove it is safe.

### Risk signs

Any "yes" needs the full check:

- Runs as root, or adds a kernel driver or system service.
- Reads passwords, keys, the clipboard, the screen, the microphone or keystrokes.
- Sends files, code or usage data to a cloud or AI service.
- Listens on the network.
- Starts by itself.
- Installs or updates itself, or its plugins, outside the package manager.
- Is closed source, unmaintained, an unofficial client, or limited to personal use.

**Full check:** for each sign, write the risk, what limits it, and the risk that
remains: low, medium or high. Try the tool in a disposable guest or with dummy
data. Then ask the owner. A high remaining risk means `reject` until it is lower.

**Result:** `accept`, `accept with limits` (name them), `trial` (with an end
date) or `reject`, plus one reason.
An agent recommends; the owner decides.

**Check again** when a serious vulnerability appears, it stops being maintained,
its owner, licence, permissions or data use changes, or it moves to more
sensitive work.

## New ticket

Search active tickets first, and extend one if it covers the same result.
A small fix that fits in one commit needs no ticket.

1. **Problem:** what is wrong or missing, with evidence?
2. **Done when:** which results can someone check?
3. **Not included:** what is left out?
4. **Where:** which platforms, and which ADR does it follow?
5. **Next step:** who acts first: agent, owner or hardware?

If the ticket adds a tool, include the tool answers above.

Add its row to the [work index](../../docs/work/index.md), under the heading for its
status. Move the row when the status changes. `tests/bash/doc-contracts.bats` checks this.
