---
documentation:
  schema_version: 1
  id: T-0072
  kind: ticket
  status: closed
  summary: "Fix pre-push scan coverage and reporting (bug)"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0072: Fix pre-push scan coverage and reporting (bug)

Status: closed (2026-12-26)
Priority: P0 confirmed local security coverage defect
Relates to: T-0051, T-0058

## Why this is closed

The scan covers every pushed commit, and the job on GitHub passed for five pushes in a row since 2026-12-24.

Still open, and tracked elsewhere: macOS: [T-0046](../../../active/T-0046-macos-first-run-readiness/ticket.md#checks-from-closed-tickets).

Everything below is the ticket as it was. Its last status: hosted Linux CI regression reproduced locally without Lefthook. Native macOS verification pending.

## Evidence

- On 2026-12-15, disposable repositories with two remotes reproduced two omissions. When only the other remote had the tip, and when only a stale tracking ref for the destination pointed to the tip, the destination was missing one relevant commit. The hook selected zero commits and never called the scanner in both cases.
- Lefthook 2.1.5 skipped the pre-push job when its push-file list was empty. Forced execution ran the job and preserved a binary stdin frame byte for byte. A job-level fixed files selector referenced through its template also reached the compatibility check when invoked without force.
- Six existing focused tests passed before changes, covering scanner success and timeout, workflow findings, advisory missing tools, committed snapshots, and stdin forwarding.

## Implementation and acceptance

1. **Coverage and dispatcher fix.** Use forced execution and a versioned private stdin frame containing the destination, ref rows and an end marker. Reject missing, malformed, truncated and unsupported frames. Verify that the previous installed dispatcher reaches the rejection even with no matching files and that the refreshed dispatcher runs the job once. Reinstall from committed HEAD with `bash ops/install-git-hooks.sh` and verify with `--check`.
2. **Destination-aware ranges.** Keep existing-ref ranges and make no lookup for existing-ref-only pushes. Query the actual push destination at most once per push with new refs. Validate complete advertised-ref output and exclude only locally resolvable commit tips. If the destination is uncertain, scan full reachable history under the existing budget and reject a timeout. Verify exact sets for both reproductions, multiple refs and destinations, different fetch and push URLs, missing objects, empty destinations and tag handling. Peel commit tags and reject non-commit tags.
3. **Confidentiality and portability.** Keep destination credentials out of Lefthook arguments and hook-generated output, even with shell tracing at entry and a lookup echoing the URL on stderr. Verify the five-second deadline without GNU timeout on Linux and macOS, including cleanup of the lookup process, child and grandchild. Require fallback within six seconds. Native macOS evidence is currently **MISSING**.
4. **Separate reporting commit.** Disable the spinner, label each ref and workflow snapshot, preserve diagnostic detail and suppression counts, and distinguish checks that passed, failed, did not run, did not apply, were skipped under explicit policy, or used fallback. Compact the validator only during pre-push. Keep local missing workflow tools advisory and keep the independent CI policy.
5. **Release evidence.** Verify the coverage commit before applying the logging commit. Run real Lefthook under a PTY and with redirected output, focused hook and validator tests, and the full default-profiled Bats suite. Warm up and alternate 20 benchmark runs per version using the same existing-ref fixture. Require the candidate median to stay within the larger of 10% or 25 ms of baseline, with zero additional lookup requests.

## Verification status

- The coverage commit passed the hook regressions before reporting changes. The installed dispatcher was refreshed from that commit and passed `--check`.
- The combined changes passed 177 focused hook and validator tests and the full 2,322-case Bats run with the default timing gate enabled (four workers).
- Linux lookup fallback completed in 5.06 seconds without GNU timeout. The fixture child and grandchild were no longer running and the synthetic credential did not appear in output. A malformed advertisement with a valid-looking prefix was discarded in full.
- Real Lefthook gave the same pass and fail outcomes under a PTY and with redirected output. Captured output showed no spinner fragments or synthetic credential marker.
- Existing-ref hook benchmark, 20 alternating samples per version after warmup, recorded medians of 46.44 ms before and 63.64 ms after. The 17.20 ms increase was within the 25 ms tolerance.
- Native macOS verification remains **MISSING**.

## P0 hosted Linux CI regression (2026-12-22)

[Run 50574560485](https://github.com/UtmostCreator/app-configs/actions/runs/50574560485)
tested `1d6e4b0d65527f7e0214ca7125ede6316b56b16e` on 20 December. The
Windows job passed. The Linux `checks` job failed at
“Run CI checks (clean env, pinned tools)”. The only failing Bats case was
`tests/bash/githooks.bats` case 1072, “real Lefthook rejects an outdated
pre-push dispatcher and runs the new one once on a fileless push”. The
assertion expected `invalid frame`. Repository validation, shell lint,
both Nix flake checks, the Linux activation build and the unchanged-lock
check passed in that job.
[Linux job](https://github.com/UtmostCreator/app-configs/actions/runs/50574560485/job/156053918437)
· [Windows job](https://github.com/UtmostCreator/app-configs/actions/runs/50574560485/job/156053918238)

Two earlier push runs failed the same Lefthook assertion on Linux and
passed the Windows job.
[Run 50566996215](https://github.com/UtmostCreator/app-configs/actions/runs/50566996215)
· [Run 50562025647](https://github.com/UtmostCreator/app-configs/actions/runs/50562025647)

On Linux at local `8133300d`, the focused case passed with Lefthook
2.3.3. The same filter with Lefthook absent from the original PATH failed
the hosted assertion and printed `lefthook: command not found` (127).
The test probes for Lefthook while its fixture stub is on PATH, then
restores `REAL_PATH` before invocation. `ops/ci-packages.txt` does
not select Lefthook. That explains how a clean environment can reach this
failure. The hosted log omitted captured subprocess output, so confirm
the runner's resolved executable as part of the fix. Local
`bash ops/ci-local.sh bash ops/run-bats.sh --filter 'real Lefthook rejects an outdated pre-push dispatcher'`
was blocked here by Nix daemon access after redirecting the cache to
scratch.

- [ ] Reproduce in the pinned toolchain with subprocess output shown.
  Record Git and Lefthook versions, the selected executable, and the
  first failing assertion.
- [x] Include real Lefthook in the pinned CI tools and resolve it from the
  original PATH before looking at the fixture stub. Keep the compatibility
  assertions and verify the required CI case actually runs. A local
  environment without the optional binary should report an explicit skip.
- [ ] Run focused real and stub hook tests and the full pinned gate.
  Record a successful hosted run for the repaired SHA, retaining Windows
  bootstrap checks and the security backstop under
  [T-0058](../T-0058-push-secret-scan-and-workflow-lint-in-ci/ticket.md).

### Follow-up on 2026-12-23

Lefthook is in `ops/ci-packages.txt` since `813ec4d8`, and its test passed in
[run 51224179134](https://github.com/UtmostCreator/app-configs/actions/runs/51224179134).
Two more causes kept the Linux job red:

| Cause | Fix |
| --- | --- |
| The weekly gc test read the computer's time zone: London here, UTC on GitHub | `20bc4bb2` |
| The limit of 1,000 ms per test, added in `1a28ebf6`, starts to count once every test passes. On GitHub 52 tests without an exception were slower | `ops/ci.sh` leaves the limit out; `mise run test:bash` keeps it |

`mise run ci:local` now hides this computer's time zone, services and home
folders (`ops/ci-box.sh`), so a test that depends on them fails before the push.
It cannot copy the Windows job, GitHub's processor and kernel, or a network fault.
