---
paths:
  - "ops/windows/**"
  - "tests/windows/**"
---

# Windows scripts

Scope is in [project scope](../../docs/architecture/project-scope.md). Anything
new that the repo installs, writes or automates on Windows needs its own ADR and
the owner's decision first.

- Target Windows PowerShell 5.1. Keep the bootstrap script and its tests ASCII only (test `S2`).
- In `ops/windows/bootstrap.ps1`, put each outside command in a seam function, so that tests can stub it (test `S1`).
- `-DryRun` writes nothing on Windows. It may start the WSL distro for read-only probes, and must say so.
- Exit codes: 0 done, 1 failed, 2 bad arguments, 3 stopped for a human step.
- winget runs without `--accept-source-agreements`. If it needs them, stop with 3 and print the command.
- When a settings table changes, change `ops/windows/windows-settings.psd1` and the `W1` constants in `tests/windows/bootstrap.tests.ps1` in the same commit. The contract is the [T-0055 specification](../../docs/work/active/T-0055-windows-safe-settings/spec.md).

- Never run the tests on a computer that somebody uses. Only stand-ins and temporary folders keep them apart from it. GitHub runs them on a computer that it throws away.

## Check

The tests are plain PowerShell, not Pester. The `windows` job in
`.github/workflows/ci.yml` runs them. On Linux or macOS, report them as
`DEFERRED`. Also report tests that the job skipped, because skips only warn.
