---
documentation:
  schema_version: 1
  id: DOC-0048
  kind: reference
  status: active
  summary: "Repository checks and the defects each check detects"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Bug detection

Every way this repo finds bugs, what each one catches, and where it runs. The
bug types are the twelve found on 2026-11-14 (about 40 fixes in 70 commits);
the table at the end maps each type to the checks that now guard it.

Run the CI, RestSift and live checks with `mise run audit`. The parts:
`bash ops/audit.sh --ci`, `mise run audit:deep`,
`mise run audit:live`. Findings use PASS, WARN or FAIL. The live report
shows failures and warnings first and keeps the supporting paths and
commands in the report. An audit with a FAIL exits 1. An audit with only
passes and warnings exits 0.

## Bug types

| # | Type |
|---|------|
| 1 | Gate passes without checking (skipped work counted as success) |
| 2 | Arguments silently ignored (`--help` or a typo ran the real job) |
| 3 | Tests touching or depending on real state (HOME, host tools) |
| 4 | Writes to chezmoi-managed files, double ownership |
| 5 | Platform assumption leaks (macOS paths on Linux, WSL1) |
| 6 | Wrong or missing input, silent default |
| 7 | Stale references (docs, config, comments naming removed things) |
| 8 | Unsafe defaults, missing confirmation |
| 9 | Missing tool, or a crash after success |
| 10 | Orchestration ordering, irreversibility, twin drift between scripts |
| 11 | Nondeterminism (hash seed, ordering) |
| 12 | Output-channel mixing (stderr merged into parsed stdout) |

## What a passed check proves

Record the revision, command, host or fixture, and observed result. Name the
limits that matter to the claim, including any skipped or blocked check.

| Level | What a pass establishes | What still needs evidence | Where it runs |
| --- | --- | --- | --- |
| Static | Syntax, lint rules and checked document contracts | Runtime results and whether prose matches behaviour | Fast CI and local checks |
| Isolated behaviour | The tested command paths handle supplied inputs and simulated failures | Real services and system effects outside the test box | Fast Linux CI runs the Bash suite, including Python and OpenCode tests through it. Windows CI tests PowerShell scripts with stubbed native calls and some real Git Bash and Git processes |
| Nix evaluation | The selected configuration and assertions evaluate | Build, activation and boot | Fast CI evaluates all systems with `nix flake check ./nix --all-systems --no-build`. Home profile checks are derived from the profile definitions. Additional checks name particular configurations, such as `niri-config` for `linux-niri` |
| Build | The named output can be realised with the pinned inputs | Activation and boot on the target | Fast Linux CI builds the `linux-cli` and `wsl-nixos` Home Manager activation packages and native flake checks. Evaluation sentinel builds do not realise the full host. Build other affected targets using the [project rules](../../.claude/rules/project.md#validate-first) |
| VM integration | The tested system or operation works in its virtual environment | Physical hardware, real accounts and host-specific recovery | The [manual Nix workflow](../../.github/workflows/nix-verification.yml) runs the GDM pilot, Niri session and workload isolation checks on x86_64 Linux. `mise run test:guests` separately exercises install, update, interruption, recovery, cleanup and Kopia with test data. Fast CI does not run either set |
| Physical acceptance | Tested boot, devices and daily workflows work on the recorded machine | Other machines and untested services or workflows | Run on the target hardware. Where applicable, use the real external service or account and record only the outcome. [Real-computer acceptance](../work/active/T-0097-real-computer-acceptance/ticket.md) |
| Recovery rehearsal | The chosen backup or generation restores the checked data or system | Other failure scenarios, untested data and recovery prerequisites | Use a representative restore target. For independent Kopia recovery, open a separate copy, recover with the original disk unavailable, and compare the restored data. [Recovery acceptance](../work/active/T-0080-backup-and-restore-proof/ticket.md) |

A new Home Manager profile can inherit evaluation coverage without entering the
fast build list or any VM test. A physical or service-dependent check needs its
own result. [ADR-0066](../architecture/decisions/0066-immutable-nix-verification.md)
defines the required release checks.

This table and the test rules use ideas from Winters, Manshreck and Wright,
[*Software Engineering at Google*](https://abseil.io/resources/swe-book/html/toc.html),
chapters 11 to 14, read on 2026-12-23.

## Methods

Where: **CI** = `mise run ci` / `ci:local` and GitHub CI on every push to
`main`; **deep** = `mise run audit:deep`; **live** = `mise run audit:live`;
**weekly** = the `repo-audit` user timer (`audit:live`, notifies on FAIL);
**manual** = by hand, when you suspect the type.

### Automated, deterministic

| Method | Catches | Types | Where |
|--------|---------|-------|-------|
| Bats behaviour tests (`tests/bash/*.bats`, run by `ops/run-bats.sh`) with real-shaped input, PATH stubs and `--separate-stderr` | Wrong behaviour of a script; silent defaults; unsafe confirmations; crashes after success; mixed output channels | 2, 5, 6, 8, 9, 10, 12 | CI |
| Test-hygiene scanner (`tests/lib/find-dead-bang-asserts.py`, `tests/bash/test-hygiene.bats`) | `! cmd` and `[ ] && ...` assertions in the middle of a test, which can never fail | 1 | CI |
| Scratch HOME and leak check (`ops/run-bats.sh`) | A test that writes to the real `~/.config`, `~/.local/state`, tmux server | 3 | CI |
| Bats apply guards (`preflight_bats_guard` in `ops/lib/preflight.sh`, `tests/bash/apply-guards.bats`) | An apply run from a test that reaches the real HOME or repo | 3, 10 | CI |
| `mise run lint:shell` (`ops/lint-shell.sh`): `bash -n` per file, rendered chezmoi shell templates, ShellCheck on every script (the curated list at every level, the rest for warnings and errors); fails when a tool is missing | Syntax errors, `bash -n a b` parsing only `a`, a lint that skips | 1, 9 | CI |
| `mise run lint:python` (Ruff, settings in `pyproject.toml`) on every Python script outside `nix/tests`; fails when Ruff is missing | A misspelt or unused name; a started program whose failure nobody decided on | 1, 9 | CI |
| `ops/refactor.py gate` (RestSift `arch check` and `refactor scan`) on each commit; says `NOT RUN` without `res` | A full folder that grows; staged Python that gets too complex | structure | pre-commit |
| CI-identical clean environment (`ops/ci-local.sh`) and GitHub CI (`.github/workflows/ci.yml`) | Tests that silently use `~/.nix-profile`, `/run/current-system`, your HOME or login shell | 3, 5, 12 | CI |
| Doc contracts (`tests/bash/doc-contracts.bats`) | Docs or workflows naming a `mise run` task that does not exist; private data files not gitignored | 7 | CI |
| `arg-contract.bats` | Every script reachable from mise, `~/.local/bin`, fish functions and zsh aliases: `--help` exits 0 with usage, an unknown flag exits non-zero, neither calls a mutating tool (sandbox of recording stubs) | 2 | CI |
| `path-contract.bats` | Missing repository paths and Markdown anchors, and maintained pages unreachable from an entry point | 7 | CI |
| `managed-writers.bats` | A script writing to a chezmoi-managed path without a `chezmoi_managed` check; Home Manager `xdg.configFile` / `home.file` on a chezmoi path | 4 | CI |
| `single-owner.bats` | `home-manager switch` outside `ops/lib/hm-switch.sh`; WSL1, username and bats guards copied out of `ops/lib/preflight.sh`; an apply mode without the bats guard; fish and zsh `ws-*` twins running different scripts | 10 | CI |
| `stable-order.bats` | The history report changing with Python's hash seed | 11 | CI |
| `audit.bats`, `repo-audit-timer.bats` | The audit and its timer themselves | all | CI |

Each contract test carries a commented allowlist (the exceptions that are
justified, and findings not yet fixed), proves it catches a bug seeded into a
copy of the repo, and fails when an allowlist entry stops being needed.

#### Test time limit

`mise run test:bash` times every Bats test and fails when one takes more than
1,000 ms. It times a slower test once more, alone, and shows both times; the test passes only
if that second run finishes and stays within the limit. If a test still needs longer after you made it faster, repeat it
on an idle computer. Then add its file name, exact title, reason, limit in ms and measurement to
[`tests/bash-timing-exceptions.tsv`](../../tests/bash-timing-exceptions.tsv),
separated by tabs. Remove the line when the test is fast enough.

- Without the time limit, for debugging: `RUN_BATS_PROFILE=0 mise run test:bash`. GitHub and `mise run ci:local` leave the limit out too: a slower or busy computer would fail it without any fault in the code
- Times as a CSV: `python3 ops/profile-bats.py --jobs 8 --output /tmp/bats-timings.csv`
- Continue at one test: add `--start-from 1640`, with the same job count and checkout. The CSV keeps the numbers of the full suite; the terminal counts from 1.

#### Naming a test

Follow the [test readability rules](../../.claude/rules/tests.md#test-readability).
For example, `failed backup preserves previous snapshots` works as a Bats title
and `test_cleanup_preserves_protected_generation` works in Python. Include the
component if the name would otherwise be ambiguous in test output. Put ticket IDs
in a comment above the test. Rename tests only when working on them.

The Windows PowerShell suite (`tests/windows/bootstrap.tests.ps1`) runs in the
`windows` job of `.github/workflows/ci.yml`.

### Automated, local (restsift `res`, `mise run audit:deep`)

| Method | Catches | Types | Where |
|--------|---------|-------|-------|
| `res arch check` (policy `.directory-size.env`), also `mise run arch:check` | Directory sprawl: file counts, depth, fragmentation; gated at error | structure | deep |
| `res refactor scan` | Files and functions with high complexity, size and nesting; FAIL at priority 90 or more | change risk | deep |
| `res refactor-scan dupes` | Copy-pasted blocks, the usual source of twin drift; WARN above 3% | 10 | deep |
| `res refactor-scan comments` | Comment inventory with history, to find comments that name removed files or flags | 7 | manual (`res refactor-scan comments`) |
| `res verify shell` over all tracked shell scripts | Syntax and ShellCheck errors (FAIL), warnings (advisory). SC2148 in `nix/modules/home/scripts/*.sh` is expected: Nix wraps them | 1, 9 | deep |
| `res git history missing-companions` | A file that nearly always changes with the files on this branch, but did not (a twin or its test left behind) | 10 | deep |
| `res git history rework` | Files changed again within 1, 7 and 30 days: unfinished fixes | all | deep |
| `res git history hotspots` | Live files whose fix ratio is 50% or more: where bugs cluster | all | deep |

### Automated, this machine (read-only, `mise run audit:live`)

| Method | Catches | Types | Where |
|--------|---------|-------|-------|
| `chezmoi status` | Pending changes (WARN) and managed files with local differences that need reconciliation before `sys-update` (FAIL) | 4 | live, weekly |
| `systemctl --user --failed` | Failed user units (FAIL); a confirmed transient scope that failed at least 24 hours ago stays visible with its result as a WARN | 9 | live, weekly |
| nix-profile vs Home Manager collision check (`profile_hm_conflicts`) | A hand-installed package that would make `home-manager switch` fail after removing `home-manager-path` | 10 | live, weekly |
| Last `sys-update` run (`$SYS_UPDATE_STATE_DIR/last-run`) | A failed or unfinished update (FAIL); a held apply lock without an exit record or an old successful run (WARN). An interrupted run shows its last phase and the recorded log path. | 10 | live, weekly |
| Main checkout dirty | Uncommitted files that block the next `sys-update` | 10 | live, weekly |
| codebase-memory index | Projects indexed from `/tmp` or from a deleted directory; prints the `delete_project` command | none (hygiene) | live, weekly |
| `du -x --max-depth=1` of `$TMPDIR` and `/tmp/claude-$UID` (bounded by `timeout`), `df` of the temp filesystem | Temp and agent scratch growing past `APP_CONFIGS_AUDIT_TMP_WARN_GB` (default 20, a policy default) or the filesystem at 90% used; lists the 5 biggest subdirectories; WARN only, never deletes (a timed-out `du` is a WARN with a lower bound) | none (hygiene) | live, weekly |

### Manual

| Method | Catches | Types | How |
|--------|---------|-------|-----|
| Golden byte-for-byte equivalence under several hash seeds | Output that depends on Python's per-process hash seed (`min()` over a set) | 11 | Run the tool with `PYTHONHASHSEED=0 1 2 3 ...` and `diff` the outputs before and after a change |
| Behavioural parity suites | Platform leaks and shell shortcuts: `tests/bash/shell-os-parity.bats`, `cli-abbr.bats` | 5, 10 | Run them after touching a template or alias |
| Stub and shim reproductions | A bug that needs an environment you do not have: a fake tmux server, a `nix` shim that writes a notice to stderr, a `getent` that is missing | 9, 12 | Put the shim first on `PATH`, reproduce, then turn it into a bats test |
| Shell-history analysis, `mise run history:report` | Workflows that fail or repeat often, risky one-word aliases, defaults nobody uses | 6, 8 | Read `~/.local/state/history-report/report.md`; aggregates only |

## Type to check

| # | Type | Caught by |
|---|------|-----------|
| 1 | Gate passes without checking | test-hygiene, `lint:shell`, `res verify shell`, fail-closed tasks |
| 2 | Arguments silently ignored | `arg-contract.bats`, bats behaviour tests |
| 3 | Real state | scratch HOME and leak check, bats apply guards, `ci:local`, GitHub CI |
| 4 | Managed-file writes | `managed-writers.bats`, `audit:live` chezmoi check, `modify_` merge scripts |
| 5 | Platform leaks | parity suites, `ci:local`, per-OS template guards |
| 6 | Silent defaults | bats tests with real-shaped input; manual history analysis |
| 7 | Stale references | `path-contract.bats`, doc contracts; comments by hand |
| 8 | Unsafe defaults | bats behaviour tests (`git-shortcuts.bats`); manual history analysis |
| 9 | Missing tool, crash after success | bats stubs, `res verify shell`, `audit:live` failed units |
| 10 | Ordering and twin drift | `single-owner.bats`, `res refactor-scan dupes`, `res git history missing-companions`, `audit:live` nix-profile and sys-update checks |
| 11 | Nondeterminism | `stable-order.bats` for the history report; other scripts by hand |
| 12 | Output-channel mixing | bats `--separate-stderr`, `ci:local`, GitHub CI |

Known gaps: type 11 is checked only for `ops/history-report.py`; stale comments (type 7) are found
only by reading the `comments` inventory; type 6 depends on writing tests with
input shaped like the real thing.
