---
adr: 95
format: 2
status: proposed
date: 2026-12-26
platforms: [windows]
domain: governance
tags: [windows, bootstrap, wsl, replace, overwrite, user-files]
related: [19, 74, T-0096]
documentation:
  schema_version: 1
  id: ADR-0095
  kind: adr
  summary: "Proposed: the Windows setup passes on the files that you name for replacement, and approves none by itself"
---

# ADR-0095: Replacing your files from the Windows setup

## Decision

Proposed: we will give `ops/windows/bootstrap.ps1` an option `-Replace <file>[,<file>...]` that passes exactly the named files to the scripts it already starts inside NixOS, because those scripts now stop at a file of yours until you name it ([ADR-0074](0074-command-names-and-safe-defaults.md)).

- A name like `app-configs-docker.nix` goes to `ops/system-setup.sh`, a path like `~/.profile` to `ops/install.sh`.
- Without the option, nothing of yours is replaced and the setup stops and names the file.
- It holds for one run. Nothing is saved, and no pattern such as `*` is accepted.

It does **not** allow the setup to replace anything on Windows itself, to choose files by itself, or to add another automation. [ADR-0019](0019-platform-scope-linux-macos-wsl2-first.md) stays as it is.

On 2026-12-26 the owner wrote: "Approve preparing the decision record and implementation. The Windows wrapper must forward explicitly authorised replacement paths rather than automatically approve all replacements." The option's name and form are the agent's proposal.

## Context and decision drivers

- An older WSL2 install has files in `/etc/nixos` that the new `system-setup.sh` cannot recognise as its own. The Windows setup then stops at step 9 and has no way to go on.
- Must have: no replacement without a named file, and nothing in a name that Bash could run.

## Options and rationale

| Option | Relevant benefit | Limitation / cost / risk | Disposition |
| --- | --- | --- | --- |
| Keep what we have | No change on Windows | You must run the setup by hand inside NixOS with `--replace`, then start the Windows setup again | rejected by the owner's request |
| Pass on the files that you name | Same rule and word as on Linux | One more option to test on Windows | recommended |
| Replace all of them, and keep copies | No question | Your work is replaced without your yes | rejected by the owner |

## Consequences

- An older install can be updated from Windows. The two scripts stop separately, so it can take two rounds.
- Names may hold only letters, digits and `. _ - /`. A file with another name needs `ops/install.sh --replace=...` inside NixOS.
- To undo a replacement, use the copy that the script inside NixOS makes and names.

## Confirmation

- Tests `10a2` and `10a3` in `tests/windows/bootstrap.tests.ps1`.
- Both tests ran on Windows PowerShell 5.1 in the Windows job of CI on 2026-12-30 (commit `9579c8e3`), and that job passed.
- On 2026-12-30 the owner chose to replace `bootstrap.ps1` with a short guide and the least automation that recovers WSL ([answer 6](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). That is not done yet.
- Still to confirm: a run on a real older WSL2 install ([T-0096](../../work/active/T-0096-critical-script-faults/ticket.md)).
