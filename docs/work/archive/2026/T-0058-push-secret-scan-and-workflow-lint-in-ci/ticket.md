---
documentation:
  schema_version: 1
  id: T-0058
  kind: ticket
  status: closed
  summary: "Secret scan and workflow lint must not depend on local hooks alone (bug)"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0058: Secret scan and workflow lint must not depend on local hooks alone (bug)

Status: closed (2026-12-26)
Relates to: ADR-0005, T-0051

Written 2026-11-21 against main 0b09964 from a read-only verification of an external audit.

## Why this is closed

The scan and the workflow check run on GitHub at every push. They passed on `e8170cd7` on 2026-12-25. Pull requests are not used here, so that path was not tried.

Everything below is the ticket as it was. Its last status: in progress (local implementation, hosted CI and independent review pending).

## Findings (verified by reading the code; nothing executed)
- SEC-01: `ops/hooks/pre-commit.sh:45-46` says nothing leaves the machine unscanned, but `ops/hooks/pre-push.sh:20-23` exits on `SKIP_HOOKS=1`, `:58-66` pushes with no scanner when `APP_CONFIGS_ALLOW_MISSING_SCANNER=1`, and `git push --no-verify` skips the hook. `.github/workflows/ci.yml` and `ops/ci.sh` run no gitleaks or trufflehog step, so nothing catches a bypassed push.
- SEC-01b: the trufflehog fallback (`pre-push.sh:52-55`) scans only the tip snapshot, so a secret added and removed inside the pushed range is missed.
- HOOK-01: `pre-push.sh:140-151` runs `actionlint` and `zizmor .github/workflows` on the working tree, not on the pushed commits; CI runs neither.

## Acceptance criteria
- AC1: the pre-commit and pre-push comments state the real guarantee: scanned locally unless an explicit bypass is used.
- AC2: CI scans the pushed commit range for secrets and fails when the scanner is missing, crashes or times out.
- AC3: the trufflehog fallback scans every commit in the pushed range.
- AC4: workflow lint reads the workflow files of each pushed commit (for example from `git archive`), so dirty, staged and untracked files cannot change the result; deletions and merge commits are covered.
- AC5: tests: a local bypass still fails CI on a seeded synthetic secret (no real credential in fixtures); a dirty workflow file does not change the pre-push result.
- AC6: ADR-0005 is amended for the CI backstop.
- Independent review PASS; one conventional commit per logical change; no AI attribution trailers.

## Progress
- 2026-11-21: the old bootstrap page now describes the pre-push scan (it said pre-commit) and names the local bypasses and this ticket. When the CI backstop lands, document it there too.

- 2026-12-13: Added an independent push/PR workflow and shared committed-history checks. The workflow scans the PR merge candidate separately, has no cancellation group, and runs on a GitHub-hosted runner. The pre-push fallback walks each pushed commit and the linters check committed snapshots. [ADR-0066](../../../../architecture/decisions/0066-immutable-nix-verification.md) amends ADR-0005.

The PR job takes its scanner implementation, tool lock and policy from the PR
base revision. The workflow definition still comes from the PR's evaluated
workflow. Review edits to the security workflow explicitly or enforce this
workflow through a protected GitHub ruleset before treating a green PR check as
an independently enforced gate. The first PR run requires these scripts on its
base branch.
