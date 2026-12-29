---
documentation:
  schema_version: 1
  id: DOC-0165
  kind: findings
  status: active
  summary: "Kopia capture checks and terminal diagnostics with disposable data"
  relations:
    related: [T-0090]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Capture checks and terminal diagnostics

**Linked system sources now stop capture.** Personal data recovery and an
independent second copy remain unverified.

## Regression checks after the fixes

The isolated backup changes passed 203 Python tests with Kopia 0.23.1.
Closing the output pipe preserved the command's exit status. When diagnostic
logging failed, individual permission errors remained visible. The recovery
checks compared paths, entry types, sizes and link targets against the
snapshot. These tests used disposable data.

Three injected cases initially failed. A stalled diagnostic writer delayed the
reserve check in full and skip modes, and a system file created during tar
was missing from an accepted archive. The upload monitor now terminates the
writer before reporting a stop. System export compares the approved inventory
with the archive and a second source listing. All three cases passed after the
repairs. Matching names, types, link targets and sizes cannot prove that a
same-size file stayed unchanged.

The disposable Kopia test checks pinned snapshots, byte comparisons and
excluded paths. It injects SIGTERM and a disk-full error at receipt publication.
Both attempts leave verification unsuccessful and the previous run restorable.

Run `python3 -m pytest -q tests/python/test_kopia_capture.py -k 'system_root_link or interrupt_reaps'`.
Three cases failed before the fixes and passed afterwards. They cover a linked
system root and parent and child cleanup after SIGTERM and SIGHUP.

The wrapper no longer exports or checks local database files separately.
A disposable PostgreSQL 18.7 cluster with a Docker command stand-in refused
a closed database. After enabling connections in the fixture, the export
included custom templates and `template1`. Restoring the application dump with
`pg_restore --exit-on-error --create --dbname=postgres` recovered a known row.

With Kopia 0.23.1 and disposable data, setup, list, check, capture, verify
and restore-test passed. An unexpected nested policy blocked capture before
exports. The guide's inspection and removal commands resolved the stale rule.
Manual recovery preserved two files named `config` from different sources
and a single-file snapshot. Earlier results below predate the module split.

## Follow-up verification on 2026-12-29

The working tree on `4897d6bf` changed after the first check. The SHA-256
of `git diff HEAD -- ops/kopia tests/python` stayed at
`60934d93b63b0e7a9ea30ae658222409a1a9ff6454885b6859533395fffbac79`
through the repeat checks.

- `mise run lint:python` exited 0 outside the sandbox. Ruff checked formatting
  for 18 files and BasedPyright reported zero errors. In the sandbox the task
  exited 1 because BasedPyright could not find pytest.
- `mise run test:python` exited 0 in the isolated runner.
  `python3 -m pytest --collect-only -q tests/python` found 151 tests.
  The runner reports an aggregate result without a skip count.
- The terminal simulation and disposable Kopia drill below passed again.

To reproduce BUG-020, use the Python test box with a temporary directory
containing a file named `required`. Make a symlink to that directory. Select
only the link under `system_needs_root` with `type: directory` and
`backup-status: true`. Use a pass-through sudo stub, real GNU find and tar,
and the box's simulated Kopia. Run capture, verify and restore-test. All
three exited 0. The system archive held one link and no `required` file.
The documented physical traversal preserves the link. Passing these checks
cannot establish that the target directory is recoverable.

## Initial verification

The working tree included parallel edits on top of local commit `4897d6bf`
before the backup commits were squashed.
`git diff HEAD -- ops/kopia tests/python | sha256sum` gave
`6ae864a1d5d95a766d1ac907854f6b9300563bd442254200054d3923ca4b5174`
before and after the final isolated suite.

| Check | Observed result |
| --- | --- |
| `mise run test:python` | Exit 0. The isolated Python suite passed. Separate collection found 150 tests. The runner reports one aggregate result without a skip count. |
| `ruff check --no-cache ops/kopia tests/python` and `ruff format --check ops/kopia tests/python` | Exit 0 for both. All 17 files formatted. |
| `basedpyright -p "$config" ops/kopia tests/python ops/refactor.py` | Exit 0. No errors or warnings. The temporary config extended the project settings with the Nix Python site-packages and local module paths. |
| `git diff --check` | Exit 0. |

In an isolated copy, the previous code failed the trailing-slash archive
cases and the compact terminal test.
The existing volume guard already blocked an active invalid name. Plan
validation now checks the name before priority filtering.

With a simulated drive and Kopia process, a terminal run returned 0 on
success. A second run with 73 permission errors returned 1, grouped them
under one failed source, retained all 73 paths in the private log and
showed an unrelated diagnostic. Redirected output retained individual errors.

A separate disposable Kopia 0.23.1 repository used simulated drive discovery.
Setup, list, check, run, verify and restore-test passed. Restored file and
plan bytes matched. Stale exclusions and an unexpected nested policy both
blocked capture. This drill did not exercise a physical drive disconnect.
