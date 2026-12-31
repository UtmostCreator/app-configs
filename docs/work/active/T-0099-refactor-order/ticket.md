---
documentation:
  schema_version: 1
  id: T-0099
  kind: ticket
  status: blocked
  summary: "How to make this repository smaller: the order of the work, the first piece, and how progress and speed are measured"
  relations:
    related: [T-0029, T-0095, T-0096, T-0097, T-0098, T-0100, T-0101]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0099: In which order do we refactor this repository?

Status: blocked (checked on 2026-12-30, was open). Left first: Waits until the finish line in T-0097 is reached. Earlier note: open. The owner, 2026-12-28: "all is approved and we have to meet our ticket goal". Keep one piece active. Until the [finish line](../T-0097-real-computer-acceptance/ticket.md#finish-line), prioritise the backup and recovery blockers. Broader refactoring waits. That yes covers no push, no activation and no accepted decision record.

The owner, 2026-12-28: "document into ticket or new or adrs how to refactor a project now". The languages and tools are decided in [ADR-0096](../../../architecture/decisions/0096-operational-command-implementation-language.md), still proposed.

## What the plan for Niri changes (2026-12-29)

GNOME will be deleted after Niri is accepted ([T-0101](../T-0101-replace-gnome-with-niri/ticket.md)). So:

- **Do not refactor what only GNOME uses.** It goes with step 8 there.
- **`ops/system-setup.sh` is no longer needed for a desktop** after that, only for WSL. Its row below becomes "describe WSL in this repository", not "move GNOME".
- **`ops/update-all.sh` does not run on Niri.** Before a large rewrite, count which computers still use it.

**Proof for a change in Nix that should change nothing:** compare the derivation paths (`drvPath`) of every affected NixOS, Darwin and Home Manager output before and after with identical inputs and evaluation options. Equal paths show unchanged derivations. They say nothing about files and services that change while the computer runs. Commit the change before you compare: a dirty tree or a new revision can alter an id that contains the revision. [kclejeune](../../../research/ideas-from-public-configs.md#all-53-again-2026-12-29) does this with one `nix eval`; a script for it is not needed yet.

**Which code costs the most repairs?** Counted from Git, 1 October to 29 December 2026, 1,191 commits:

| File | Commits | Of these repairs | Lines | Meaning |
| --- | ---: | ---: | ---: | --- |
| `ops/update-all.sh` | 69 | 44 | 2,203 | The most expensive file |
| `ops/install.sh` | 54 | 35 | 964 | As many repairs for each change |
| `do_rollback` in `ops/update-all.sh` | 16 | 13 | 229 | The one large function that is often repaired |
| `ops/windows/bootstrap.ps1` | 11 | 2 | 2,262 | Large, but quiet: leave it alone |

About 910 of the 1,590 lines of code in `ops/update-all.sh`, and 505 of 640 in `ops/install.sh`, are in no function. A test can only reach them by running the whole script, which makes the tests long: `update-all-apply.bats` changed in half of the commits that changed the script. So when this file is due, first move **decisions** (what to do, from facts already read) into functions or Python, and leave the commands in Bash. Do not cut the file into more files only to make it shorter. See the [change history and test review](../../../research/ideas-from-public-configs.md#from-the-owners-books-2026-12-29). It does not change the order: after the 14 days.

**P1 after recovery and acceptance.** In the last 200 commits touching `ops/` or `tests/bash/` through `fbb60581`, 23 changed `ops/update-all.sh` and 11 of those also changed `update-all-rollback.bats`. Inspect the rollback boundary before splitting files. Frequent joint edits alone do not justify deletion. Apply [ADR-0094](../../../architecture/decisions/0094-how-much-to-check-and-test.md) and [T-0100](../../archive/2026/T-0100-test-necessity-review/ticket.md) to any candidate replacement.

**Do not count success in lines alone.** Also note: how many places own one setting, how long a usual change takes to check, how long a new computer takes, and whether the last rollback and restore worked. The share of Nix in all lines says nothing.

## Priorities around the Niri installation

1. **Before erasing anything**, resolve outstanding backup failures in [T-0090](../T-0090-sys-backup/ticket.md)
   and prove recovery from independent copies in [T-0080](../T-0080-backup-and-restore-proof/ticket.md).
   Follow [T-0101](../T-0101-replace-gnome-with-niri/ticket.md#order) for the layout decision, kit verification and separate USB and installation approvals.
2. **First boots**, check login, storage, network, suspend, workload isolation and
   the previous generation. Follow [T-0097](../T-0097-real-computer-acceptance/ticket.md)
   through a real update, rollback and repeat update. Retain the recovery media.
3. **After the trial**, confirm Niri acceptance and explicit permission to retire GNOME. Remove trial-only code and tests
   together only after checking surviving hosts. Keep Btrfs experimental. Test the
   native Mac build and activation on a Mac before claiming cross-platform acceptance.
4. **After acceptance**, revisit the NixOS-WSL copy under [ADR-0092](../../../architecture/decisions/0092-nixos-system-configuration-owner.md). Consolidate
   feature options only where they replace repeated policy. Defer host discovery.

The [ADR-0096 comparison](../../../architecture/decisions/0096-operational-command-implementation-language.md)
has several leaders within its tie margin. Borrow typed host metadata from
[Wimpy](https://github.com/wimpysworld/nix-config/blob/d8851b7/README.md)
if the host inventory grows. Use the upstream feature checks below for validation.
Neither a keyword count nor a repository score proves that a machine will recover.

## The rule

Every refactoring piece must make the repository cheaper to understand, change, test or recover, without weakening what it does or what it protects. Moving complexity between files, languages, tests or tools is not an improvement.

- Count all maintained code, in every language, helpers and test data code included.
- Compare equal work. Skipping a behaviour or a check is not a speed gain.
- Keep the protection against faults that were repaired before.
- The measuring itself must be worth its upkeep and its waiting time.
- Missing evidence is never success.

## The order for every piece

First find the callers, the duties, the known faults and the tests that exist. Then ask these in order, and go round again until nothing worth doing is left.

| Step | Question | Then |
| --- | --- | --- |
| 1. Remove | Is it unused? Also check debugging, recovery, automation and outside readers | Delete it with its tests and settings |
| 2. Hand over | Can Nix, Home Manager or chezmoi do it? | Let them, and delete ours |
| 3. Join | Is one rule or decision written in two places? | Give it one owner. That need not mean one file |
| 4. Simplify | Has it more branches, state or side effects than its job needs? | Make it smaller in Bash |
| 5. Move | Would Python make it clearly simpler? | Python, one part at a time |
| 6. Cheaper checks | Does a cheaper check catch the same fault? | Replace, with proof ([ADR-0094](../../../architecture/decisions/0094-how-much-to-check-and-test.md)) |

**Never weaken a test to make a change pass.** New tests for the new behaviour may come first. The old tests judge the new code before they move.

## Which script, in which order

Lines on 2026-12-28. The savings are estimates from [T-0097](../T-0097-real-computer-acceptance/ticket.md#what-happens-to-each-piece-of-advice); nobody has tried them. Before the first piece, write down what each command promises and take the line counts.

| Order | Part | Lines | Step | What can go wrong |
| --- | --- | ---: | --- | --- |
| 1 | `ops/validate-config.sh`: its own parser for Nix text | 922 | Hand over to Nix: 500 to 600 fewer | Changes nothing, but can report success wrongly |
| 2 | `ops/lib/update-facts.sh`: compare package lists | 261 | Move one function | Only reads, but the update plan uses its answer |
| 3 | `ops/lib/selection*.sh` | 2,002 | Remove details nobody needs, then simplify | Medium |
| 4 | `ops/system-setup.sh` | 757 | Hand over to Nix ([ADR-0092](../../../architecture/decisions/0092-nixos-system-configuration-owner.md)) | High |
| 5 | `ops/update-all.sh` | 2,206 | Join update and rollback rules, simplify, then judge Python | Highest |
| 6 | `ops/install.sh` | 964 | Its start must stay in Bash: a new computer has no Python | Highest |
| 7 | Tests, helpers and programs that nothing needs any more | | Remove with proof | Medium |

The first Python trial stays the missing part of `sys-backup` ([ADR-0096](../../../architecture/decisions/0096-operational-command-implementation-language.md), [T-0090](../T-0090-sys-backup/ticket.md)). There is one plan for moving to Python, not two.

Once per piece, look at the five to ten files that are repaired most often, with their size, `scc` complexity and the files changed together with them. A file that is often repaired comes before a large quiet one. Do not compare complexity numbers between Bash and Python, and set no limit on them.

## First piece: one rule from the validator, in Nix

**Why this one.** The validator reads Nix files as text with its own parser. Nix knows the real answer. Its Bats file is also slow: 31 seconds alone, measured twice on 2026-12-28.

**Take one rule only:** programs that setup installs itself, and `direnv`, may not be in the package list of Home Manager. Write it as an assertion beside the ones in `nix/modules/home/profile.nix`. Try both versions in a copy:

| Case | Must |
| --- | --- |
| A correct configuration | Pass |
| The program is named directly | Fail |
| The program comes in through a variable | Fail |
| The program comes in through another module | Fail |
| The program is behind a condition that is true | Fail |
| The program is behind a condition that is false | As decided below |
| The program is on one computer only | Fail for that computer |
| The program comes in under another name or through an overlay | Fail |
| The assertion is removed or turned round | Another check notices |
| Another setting stops with an error | Fail, never pass. The validator with `--eval` misses this today ([T-0096](../T-0096-critical-script-faults/ticket.md#left-for-later-does-not-hold-up-a-release)) |
| The name is only in a comment | Pass |

**Decide first:** the text check also finds a program in a part that no computer uses. Nix looks only at what is really built. Is that enough? If not, this rule stays.

**The check must really evaluate the assertion.** Reading one setting with `nix eval` does not; building a home's activation package does. Run it for every host that the old check covers.

**Keep** the checks that Nix cannot do: files that both chezmoi and Home Manager write, private files in Git, and new `*.nix` files that are not staged.

**Stop** when Nix misses a case, or when a commit has to wait for a Nix evaluation of many seconds.

### Tried on 2026-12-28: the rule stays in the validator

The owner set the goal to complete this ticket, so the piece was tried before the finish line, in a copy. The assertion compared both the package name and the program name of every entry in `home.packages`.

| Case | Result |
| --- | --- |
| Correct configuration, each of the five homes unchanged | Passes. `home-manager` adds its own package, which the assertion had to allow |
| Named directly, through a variable, through another module, behind a true condition, on one computer only | Fails, as wanted |
| Renamed, under another name through an overlay, `home-manager` added by hand | Fails, as wanted |
| Name only in a comment | Passes, as wanted |
| Behind a false condition | Passes. The text check reports it |
| **Wrapped in another package** (`symlinkJoin` with `mise` inside) | **Passes: a miss** |

By the stop rule above, the rule does not move. It also would not have made the repository smaller: the parser stays for the `programs` and `services` rules, so only about 20 lines would go.

Not tried: `linux-niri`, a removed or reversed assertion, an unrelated evaluation error, and macOS builds (the macOS home was evaluated from Linux).

**The next candidate, `programs.<x>.enable` and `services.<x>.enable`, was tried the same day.** An assertion over the built configuration passed all five homes unchanged and the allowed service. It failed for a switch set directly, through a variable or another module, behind `mkDefault` or a true `mkIf`, for a service and on one computer only. A comment passed. A switch behind a false `mkIf` passed too, where the text check reports it.

Not tried: the `linux-niri` system, a setting that fails with `throw`, and a removed or reversed check. So the trial did not settle the rule.

**The text check stays.** It also covers the NixOS and darwin modules. NixOS turns on `bash`, `dconf`, `fuse`, `info`, `less`, `man` and `nano` itself (seen in `linux-niri`). An evaluated check would need that list, which changes with nixpkgs, and would miss a repeat of one of them. Replacing only the Home Manager part removes no script.

So for homes it is enough if only what is really built matters. **Owner:** is that enough? Even then the parser stays, because the tool, `xdg` and `home.file` rules use it, and the NixOS and nix-darwin modules would need their own rule. Not tried: `linux-niri`.

## Second piece: `package_delta`

One function of `ops/lib/update-facts.sh`, moved to Python after the `sys-backup` trial. The callers in Bash do not change. Done when its Bats tests pass on both versions, the planted faults are found as before, and code and tests together are shorter. Otherwise undo it and stay in Bash.

### Closed on 2026-12-28: it stays in Bash

`ops/install.sh` reaches `package_delta` through the selection preview, and a new computer has no Python yet. So the piece is not tried.

## Third piece: the selection scripts

### Looked at on 2026-12-28: no change

No unused function, and nothing more to hand to Nix. Some rules are written twice: the keep, add and remove tally, the JSON list printers and the entry counts. Joining them was tried in a throwaway copy without tests: about 60 of 2,002 lines. That is too little for code that the installer and the update preview both use. A larger cut needs the owner to drop output or behaviour.

## What must hold for each piece

- A piece may take several commits. Each one can be undone alone.
- Names, options, exit codes and files stay as they are.
- Old repairs still hold: plant their faults again in a copy (`ops/plant-faults.py` for shell).
- Tests that protect against lost data, wrong deletion, a broken way back, false success or leaving the test box stay.
- Over the whole piece, code and tests together get smaller.

## What a commit is checked for

The owner asked for this on 2026-12-28. `python3 -I ops/refactor.py gate` runs in the pre-commit hook. It checks the staged files, never unstaged work.

| Check | Blocks when | Does not judge |
| --- | --- | --- |
| Ruff lint and format, BasedPyright, Python tests in the test box | Python is staged and one of them fails | Format and types only for the files listed in `pyproject.toml` |
| Length | A Python file passes 500 lines (tests 600), or one already longer grows. These limits are proposed | Other languages |
| Structure (`res arch check`) | A folder with 40 or more files (`.directory-size.env`) gets more, such as `ops/`. Put new scripts in a subfolder | Folders that were full already and did not grow |
| Complexity (`res refactor scan`) | A staged Python file, tests included, reaches priority 70, or one at 70 or more gets higher | Shell and Bats: RestSift cannot rank them |

A tool that is not installed prints `NOT RUN` and the commit passes. Make that a failure once `sys-update` has installed them everywhere. CI runs Ruff and BasedPyright, not the two RestSift checks. ShellCheck is not in the commit hook: `mise run lint:shell`. Gitleaks runs at push.

For length and complexity, do not squeeze lines together or split code that belongs together: write the reason in the commit and change the limit in its own commit.

At a refactoring milestone, also use `res refactor audit` (responsibilities, dependencies, tests) and `res git review` (weakened tests, missing companion changes). They advise; they block nothing.

## Settings of the Python tools

All three are in [pyproject.toml](../../../../pyproject.toml), with their reasons: Ruff (complexity 10, 12 branches, 50 statements; old files keep a list of exemptions that may only shrink), BasedPyright (`strict` for the listed files) and pytest (`tests/python/`; unknown marks or settings and warnings fail).

## Well-known Python mistakes

Read on 2026-12-28 for their lists of mistakes, not every page: [The Little Book of Python Anti-Patterns](https://github.com/quantifiedcode/python-anti-patterns) (not updated since 2021), [clean-code-python](https://github.com/zedr/clean-code-python), [flake8-bugbear](https://github.com/PyCQA/flake8-bugbear) and the [Ruff rule list](https://docs.astral.sh/ruff/rules/). The mistakes that a tool can find are rules in `pyproject.toml`; naming and design advice stays a matter for review.

Old files are exempt from the rules they already break; `pyproject.toml` lists them by path, so move the entry together with a moved file.

## A first checkpoint

The measuring tool added 259 lines of operational code and 131 lines of tests (390 together). The commit checks added on 2026-12-28 made it 489 lines of script and 254 of tests (743 together). The first finished pieces, taken together, should remove at least that much without weakening any safety guarantee. This is a checkpoint, not a reason to remove a useful test or to hold back a good piece.

Until the tool has proved useful in a piece, add no more measuring tools, metrics, rules or test frameworks for this work.

## How we measure it

`mise run refactor:report` counts line ends in the files that Git tracks, comments included, at the start commit, at HEAD and staged. It changes nothing and is run by hand, at the start and end of a piece.

| Lines at `fe5e9d7d` | Start | Goal, proposed |
| --- | ---: | ---: |
| Shell outside the tests | 22,312 | 10,000 |
| Python outside the tests | 3,255 | none |
| PowerShell outside the tests | 2,798 | none |
| All operational code | 28,365 | 20,000 (proposed) |
| All tests, in every language | 52,915 | 15,000 |
| of which Bats | 39,731 | 5,000 |

The goals show a direction. They never stop a change, and never justify removing a test. 15,000 comes from outside reviews; the other two are the agent's first guess. Nix configuration is not counted.

Also note at the end of each piece, from Git and the existing test runner: repaired faults that are still caught, checks passed, failed and skipped, which platforms were checked, new programs we depend on, and how long the full check takes (`mise run test:overview` also names the slowest tests).

**Speed trial (retired on 2026-12-28).** The trial timed the baseline, HEAD and the staged files on the same computer. It used one warm-up and the middle of three measured runs. It warned about slowdowns over 15% and at least 50 ms, and returned `UNSURE` with exit code 2 when runs of the same version differed by more than 15%.

| Tried on 2026-12-28, 38 tests of `update-facts` | Result |
| --- | --- |
| Same code, without a warm-up | 44% apart between runs: not judged |
| Same code, with a warm-up, on a busy computer, three times | -4% to +4% |
| A pause planted in the script | Warned: +38% |

The trial did not measure `sys-update` itself and other commands (`mise run test:speed` covers five), Nix evaluation and builds with an empty or a filled cache, macOS and WSL2.

## Trial: two Bats files in pytest

On 2026-12-28 `adr-index.bats` and `docs-frontmatter.bats`, which test Python scripts, were ported to pytest in a copy. 16 faults planted in the two scripts were all caught by both versions. The pytest version has 162 lines against 121, so the Bats files stay: moving a test is worth it when the new one is shorter or catches more. Run alone, pytest took 0.7 to 2.0 s and Bats 2.0 to 3.9 s; in the full suite the Python tests run inside one Bats test, so this changes little.

The same day `adr-layout.bats` was tried too: 15 planted faults were caught by both versions, and pytest had 250 lines against 227, so the Bats file stays.



The owner's goal of 2026-12-28 is to be able to match or beat [khanelivim](https://github.com/khaneliman/khanelivim/tree/b3e5ed5). It is a packaged editor, not a computer setup, so only the way it is built compares. [ADR-0096](../../../architecture/decisions/0096-operational-command-implementation-language.md) does not plan this; its ratings cover the same author's `khanelinix`. Read at commit `b3e5ed5`; nothing was run.

| Its strength | Here now | What closes the gap |
| --- | --- | --- |
| Tests start the built program with an empty environment, and one without the computer's programs on `PATH` | Bats runs commands in a test box with stand-ins; NixOS virtual machines run a built system | Run installed commands with only their declared programs ([test rules](../../../../.claude/rules/tests.md)); no ticket yet |
| CI builds on Linux and macOS | Linux and Windows CI passed at `6f6af90f`. The Mac build passed at `4e130e52` | Check the activation revision ([T-0097](../T-0097-real-computer-acceptance/ticket.md#what-happens-to-each-piece-of-advice)) |
| Flake split with flake-parts, one folder for each part | One plain flake | Not wanted: no need shown ([ADR-0096](../../../architecture/decisions/0096-operational-command-implementation-language.md)) |
| Separate checks for unused Nix code, format and lint | deadnix and format required; Ruff for Python in CI | Done |

Where this repository already has more: a tested way back from a failed update, and virtual machine tests. Proven recovery on a real computer is still open, so none of this is a claim to be better.

## Removing what nothing needs (2026-12-28)

43 Bats checks went in three commits (`e0f226fd`, `bd8c8415`, `1e45cd70`). For each one a planted fault was caught by a check that stays, or the check only fixed a preference. Without that proof the check stayed. The commit messages list the faults that no check catches.

The full suite on a clean copy then had one failure: `shell-os-parity.bats` lost all seven tests where `zsh` could not be built. Repaired in `55872df9`.

Against `fe5e9d7d`, before this refactor began, the tests are smaller and the code and configuration are bigger, mostly the checks on each commit. `mise run refactor:report` shows the numbers.

## Linux configuration checks (2026-12-29)

Eight Bats cases at `d0ab8545` moved to [three Linux flake checks](../../../../nix/tests/linux-config.nix).
Run them with `nix flake check ./nix`. To run one, use
`nix build --no-link ./nix#checks.x86_64-linux.app-slice-memory-limit` with the name below.
The old suites passed before removal. All three new checks built. In a disposable copy,
the controls passed and 32 altered inputs or modules failed as expected.

| Check | What it protects | Faults caught |
| --- | --- | ---: |
| `app-slice-memory-limit` | The rendered slice header, unique RAM and swap limits, 90% RAM, swap below 100%, matching CLI, WSL, desktop and integrated Niri output | 9 |
| `nixos-wsl-module` | The configured user wins over the stock user, two plain definitions conflict, and the mount guard gets the coreutils `true` executable | 5 |
| `niri-smart-monitoring` | Persistent journal, default monitoring off, whole-disk identity validation, single-device settings, state permissions and desktop autodetection | 18 |

The three files had 183 lines at migration time. The replacement has 104 lines plus
7 lines in the flake, saving 72 lines. No dependency was added. Guest checks still
cover runtime behaviour. The fault trial measured detection, not speed.

### Cross-platform checks

The [public CI workflow](https://github.com/natsukium/dotfiles/blob/95f359a8ae67a31653f2858cc560b79d7b65194f/.github/workflows/test.yml)
evaluates all systems and runs native builds. Its [host checks](https://github.com/natsukium/dotfiles/blob/95f359a8ae67a31653f2858cc560b79d7b65194f/modules/hosts.nix)
build matching system outputs. Its [CLI package](https://github.com/natsukium/dotfiles/blob/95f359a8ae67a31653f2858cc560b79d7b65194f/modules/features/dotcli/default.nix)
runs pytest during the build. Consider this pattern for packaged Python tools with isolated fixtures.

Our [CI](../../../../ops/ci.sh) already evaluates all systems and builds Linux CLI and WSL
activation packages. The [macOS job](https://github.com/UtmostCreator/app-configs/actions/runs/52901045762/job/163775645971) built `darwinConfigurations.macos.system` at `4e130e52`. Measure the cost of adding the Linux desktop activation build. Keep full host builds
separate from routine local checks until their cost is known.

WSL shares the Linux app slice. Verify enforcement inside the [running guest](../../../platforms/wsl/windows-and-wsl.md)
with systemd and cgroup v2. The terminal slice and pressure monitor are absent on WSL.
Both standalone and integrated macOS configurations omit these systemd limits.
Keep Linux assertions scoped to Linux and test any future macOS policy independently.

### Audit, desktop and Python checks (2026-12-29)

The old audit test accepted a missing script and fictitious directories containing
`systemd` and `libnotify`. The [unit](../../../../nix/modules/home/audit.nix) now supplies
chezmoi directly. The [repo-audit check](../../../../nix/tests/linux-config.nix) reads the
weekly timer and service from Linux desktop, Linux CLI and WSL. It checks the script
is executable and resolves chezmoi, nix, systemctl and notify-send on the service PATH.
The 12 [Bats cases](../../../../tests/bash/repo-audit-timer.bats) still cover discovery,
notifications and failures. They use stubs. A real scheduled run remains a host check.

The [Niri host](../../../../nix/hosts/linux-niri/system.nix) rejects GNOME, GDM and
Niri's Nautilus integration on both disk layouts. The default `niri-config` check
still requires Niri and greetd. Recovery guests deliberately disable greetd.

The independent [Python check](../../../../nix/tests/python-refactor.nix) runs the refactor
suite with Git, pytest and the repository's pytest settings on each supported system.
It uses only the script, test and settings as project inputs. Keep the full Python
suite in the test box so Kopia's Linux fixtures and recovery tests still run.

Run the checks from the repository root. They build without activating a host.

```sh
nix build --no-link ./nix#checks.x86_64-linux.{repo-audit,niri-config,python-refactor}
# On Apple Silicon
nix build --no-link ./nix#checks.aarch64-darwin.python-refactor
```

In a disposable trial the original audit suite passed 14 cases. The new check
rejected a daily schedule, disabled persistence, missing timer target, wrong service
type, executable outside the store, missing PATH, missing script and each of four
missing commands. Three conflicting desktop settings triggered the intended host
assertions. Disabling greetd alone triggered neither.

On Linux, 25 refactor tests passed in Nix. Classifying shell files as Python in
a temporary copy caused three failures. The Linux desktop, CLI and WSL activation
packages built without activation. The Darwin Python derivation evaluated. A native
macOS build was unverified in this run. See [the later hosted result](#cross-platform-checks). The live WSL audit remains open.

The original CI shell supplied pytest and Python separately. BasedPyright
could not import pytest on the original file or the revised file. CI now uses
one pinned Python environment with pytest. Running `bash ops/ci-local.sh basedpyright`
on Linux checked all strict targets with zero errors and warnings.

Native Linux flake checks and all-system evaluation passed. The isolated audit,
unit-suite and Niri configuration files passed together (20 cases). The full Bats
rerun reported 2,542 cases including six skips, with no assertion failures. The
runner failed because the repository status changed and the three-signal rollback
case in `system-setup.bats` took 1,084 ms alone against a 1,000 ms limit. Keep the
rollback assertions and timing limit. That run did not pass the full gate.

On December 31 the Niri laptop ran `mise run test:bash` at `77ec419f` with local changes. Two Home Manager assertions could not run because the sandbox Nix database was busy. With `RUN_BATS_JOBS=8` the suite took 216 seconds before retiming. It passed 2,604 cases and skipped one macOS probe. The command exited 1 on timing alone. In isolation the Python suite took 95.706 seconds against 30. Six installer, setup and update tests took 1.060 to 1.532 seconds against one second each. The limits and assertions are unchanged.

The next eight-worker run before `eb9c1c66` took 194 seconds before retiming. It passed 2,609 cases and skipped one macOS probe. The same command exited 1 on four of the earlier timing failures. The Python suite took 88.136 seconds alone, two WSL cases took 1.518 and 1.273 seconds, and the installer preview took 1.119 seconds.

The 30-second Python suite budget is provisional. On 2026-12-29 the 73 tests took 29.6 seconds, then 29.786, 29.180 and 30.140 seconds in repeated isolated runs. The third passed alone in 28.991 seconds. The same cases crossed the threshold without a code change. Profile repeated interpreter and subprocess startup under comparable load before making the budget permanent. Preserve the real CLI, rollback limits and recovery assertions.

On December 31, `pytest -q -p no:cacheprovider tests/python --durations=20 --tb=no` in the repository’s Linux test sandbox passed 207 tests in 96.28 seconds while an installation guest ran. The real Kopia restore case took 23.24 seconds. The next slowest took 2.96 seconds. Across 20 warm launches, the median was 12.36 ms for an empty Python process and 61.95 ms for the backup CLI’s help, both with `-IS`. The suite now has 134 more cases than the provisional measurement. Repeat on an idle machine before drawing conclusions about regressions.

### Linux test timings on December 31

With the laptop idle, the 207 Python tests took 85.435 seconds and 85.557 seconds on retry. The test box now uses GNU Parallel when available. Pytest discovers the whole suite in each worker. Three workers take one slow module each and the fourth runs the remaining tests, including new modules. The trial passed 49, 37, 1 and 120 cases respectively in 24.394 seconds overall. A planted failure in a new module and both exit-only stubs failed the check. Without GNU Parallel the serial run still covers all tests and can exceed 30 seconds.

Four WSL rollback cases now copy one successful update using the existing fixture. Each rollback still runs on its own copy. The setup suite checks invalid environment settings separately from recovery of an invalid saved choice. The recovery test also checks that the corrected default disappears from the file.

On `cd2c281b` with local changes, `RUN_BATS_JOBS=8 mise run test:bash` exited 0. The first pass took 150 seconds. Of 2,612 cases, 2,611 passed and one macOS memory probe was skipped. All seven slow cases met their limits on isolated retry, including Python at 24.988 seconds against 30. No timing limit changed. This run covers Linux with WSL stand-ins. Native Windows, WSL and macOS were not run here.

On `d4fd5454` with local changes, the combined interruption test took 1,081 ms alone. With a fresh fixture for each signal, TERM, INT and HUP took 331, 320 and 372 ms. Each checks the exit code, restored files, recovery message and absence of a switch. The same eight-worker command passed in 150 seconds before retiming. All six slow cases passed alone. Of 2,615 cases, 2,614 passed and the macOS memory probe was skipped.

The [flake timeout test](../../../../tests/bash/flake-check.bats) failed when the parent started just before the clock ticked and the child waited for the next tick. The fixture now shares the starting second and launches midway through it. All 19 checks passed. In a disposable copy, changing the timeout comparison from `>` to `>=` still failed the boundary test. The production timeout is unchanged.

### Which folders to borrow

**P2 after acceptance, root review at fbb60581.** Git tracked 11 root dotfiles.
Keep the discovery paths for Git, Chezmoi, editors, hooks, scanning and MCP.
Keep `.directory-size.env` with its consumers in `ops/refactor.py` and the audit.
Keep `.repomixignore` while the context exporter is in use. Moving ignore files
can silently change the set of files processed.

**December 31.** Removed `.prettierignore`. Its only pattern, `**/*.blade.php`, matched no tracked, local or ignored file in this checkout. No installer, test or Nix generator referenced that suffix. The editor still discovers `.prettierrc`. If this repository starts generating Blade templates, review their formatting before adding them.

If consolidating documentation, move the two `repo-docs/` guides to
`docs/reference/` with their links and `ops/doctor.sh` checks in one change.
Keep operational templates in place. The Syncthing script reads its template
directly from `reference/`. The GTK file chooser settings moved to `default-apps.nix`.
Only the GNOME host sets the Nautilus preference.
Neovim is still packaged. Check actual plugin use before pruning its configuration.

Upstream groups [feature code and tests](https://github.com/natsukium/dotfiles/tree/95f359a8ae67a31653f2858cc560b79d7b65194f/modules/features/renovate)
and keeps [host selection](https://github.com/natsukium/dotfiles/blob/95f359a8ae67a31653f2858cc560b79d7b65194f/modules/hosts.nix)
separate. Keep our platform directories. Put a feature's invariants in its owning
module, use `nix/hosts/<host>/` for host policy, and keep checks that compare profiles
in `nix/tests/`. Keep pytest discovery in `tests/python/`. Moving those files would
also require changing discovery and the report that counts tests. No bulk move or
generated source tree is needed.

The [profile helper](https://github.com/natsukium/dotfiles/blob/95f359a8ae67a31653f2858cc560b79d7b65194f/lib/mkProfile.nix)
forwards a system profile to Home Manager. Reuse that idea only where both are
built together. For standalone profiles, keep one selection in `nix/vars` and
separate activation. Introduce a feature switch when multiple hosts need different
defaults for the same feature. Move a group of related checks out of `flake.nix`
when it has its own inputs, as with the Python check.

The [module loader](https://github.com/natsukium/dotfiles/blob/95f359a8ae67a31653f2858cc560b79d7b65194f/lib/collectFlakeModules.nix)
stops at `default.nix` to keep helpers private. A useful convention for a growing
feature is `<feature>/default.nix` plus its scripts. Keep imports explicit here.
Our host folders mix standalone homes, complete systems and a desktop pilot.
The two Niri disk layouts share one folder. Directory names alone cannot choose
the correct outputs. No demonstrated gap requires flake-parts or a new secrets owner.

In 83 tracked Nix files on the working tree based on `d0ab8545`, all 45 TODOs mark
the Niri trial, including 21 in the flake. Counting occurrences before line comments,
24 of 30 `mkForce` uses are in `nix/tests/`. The WSL override resolves a competing
login user. Review these by purpose. The six production activation hooks cover
Niri directories, remote services, mutable application preferences and the macOS
browser. Check each platform's behaviour before replacing a hook with a declaration.

Full WSL ownership is approved in [ADR-0092](../../../architecture/decisions/0092-nixos-system-configuration-owner.md).
A trial on a copy may start before the real restore and update rollback, with newer packages.
The real WSL waits for both and moves with its existing lock first.
Prove boot and rollback before retiring any `sys-setup` reconciliation.

### Remaining candidates

These are follow-ups to the completed review in [T-0100](../../archive/2026/T-0100-test-necessity-review/ticket.md). Compare total
maintained lines, run time and detected faults for each trial before moving more tests.

| Area | Next comparison |
| --- | --- |
| Nix | Evaluate the declarations in `terminal-memory-limits`, `memory-pressure-monitor` and `selection` directly. Keep runtime, process and filesystem checks in Bats. |
| CI | The local five-profile evaluation passed after the Niri ownership correction below. Compare it inside the full CI run before changing commit checks. |
| Generated files | Follow the [upstream schema check](https://github.com/natsukium/dotfiles/blob/95f359a8ae67a31653f2858cc560b79d7b65194f/modules/features/git/lazygit.nix) where the installed package supplies a schema. Niri already validates the rendered file. Measure repeated build cost before adding cache infrastructure. |
| Python | Trial `history-report` and `test-runs` first. Then examine pressure calculations and embedded scanners in `rules-index` and `test-hygiene`. Revisit `selection-diff` with its comparison logic. |
| Bash | Consolidate repeated selection ownership scans and fixtures. Keep the seeded failures, update rollback, installation, cleanup and recovery tests. |
| Windows | Review repeated bootstrap fixtures separately with a Windows runner. |
| Desktop trial | Retire tests only with the features that leave after the desktop decision. |

Use the supplied complexity ranking to choose reviews. The two reports omit Bats
and score different languages. Compare the same revision, workload, detected faults
and maintained lines before removing code. Review the validator and selection logic
for duplicate work first. Preserve update rollback, installation, Windows bootstrap
and backup behaviour until replacements pass the same failure and recovery trials.

Before installing Niri, complete the [backup and restore checks](../T-0090-sys-backup/ticket.md#done-when).
Before wiping a disk, verify and restore from both independent copies as required by the
[recovery guide](../../../guides/backup-list.md#8-prepare-for-recovery).

### Dependency updates

The three workflows contain 11 uses of three distinct actions. For this set,
start with a manual review or GitHub's [Actions-only Dependabot updates](https://docs.github.com/en/code-security/dependabot/working-with-dependabot/keeping-your-actions-up-to-date-with-dependabot)
if automated proposals are wanted. Retain full commit pins and review each change.
The [upstream Renovate configuration](https://github.com/natsukium/dotfiles/blob/95f359a8ae67a31653f2858cc560b79d7b65194f/.github/renovate.json5)
groups coupled dependencies, updates hashes on a self-hosted runner and disables
automatic merging where hardware verification is needed. Its [module](https://github.com/natsukium/dotfiles/blob/95f359a8ae67a31653f2858cc560b79d7b65194f/modules/features/renovate/default.nix)
validates settings before the timer runs. Reconsider Renovate if manual package
hash updates become frequent. Keep lock maintenance with `sys-update` under
[ADR-0076](../../../architecture/decisions/0076-dependency-update-ownership.md).
No bot, new credentials, automatic merges or post-upgrade commands are enabled.

## Looked at and not taken now

| Idea | Why not |
| --- | --- |
| A speed comparison (`refactor:speed`, removed on 2026-12-28) and a history in a YAML file | No piece used it. The test runner already reports slow tests, and Git keeps the history |
| Python or other rewrites of everything, a new folder layout or task runner | Out of scope |
| ShellCheck's `check-extra-masked-returns` and `check-set-e-suppressed` | 531 and 144 reports in `ops/`. Too many to read before the scripts get smaller |
| ast-grep rules, a shared module that starts programs | After a fault or a second command that needs it |
| A maximum number of tests | A reason to look, not to remove a useful one |
| Mutmut, new analysis tools | `ops/plant-faults.py`, Git and `scc` do this |

## Next step

The owner approved starting before the finish line. `update-all.sh`, `install.sh` and the selection scripts they use are free to start; no refactoring of them has been done. What waits, and for what:

| Piece | Waits for |
| --- | --- |
| `system-setup.sh` | ADR-0092, and a real NixOS run |
| Any claim for macOS or WSL2 | A run on those systems |

## Local evaluation on December 31

`heavy-run -- bash ops/validate-config.sh --eval` found three unregistered Niri files that the text check missed in imported modules. The two Dux settings files and the personal shortcut file have [one owner](../../../architecture/tool-ownership.md#enforced-allowlist-the-contract-for-t-0014). No matching chezmoi source was tracked. The validator accepts those exact paths on Niri and keeps the collision check.

The regression case failed on the previous validator and both exit-only stubs. It passes with the correction, rejects the three paths on the GNOME profile and rejects an unrelated Dux path on Niri. All five evaluated profiles passed with concurrent Niri edits present. The [evaluation error case](../T-0096-critical-script-faults/ticket.md) now fails as expected for programs and services. All five profiles passed again. Integration into the full CI run remains open.

`mise run arch:check` reported 45 production files directly under `ops/` against an error threshold of 40. Review their responsibilities after T-0097 before moving entry points. The check and its threshold are unchanged.
