---
adr: 5
title: "Git hooks and secret scanning: installed before the first commit"
status: decided
date: 2026-11-15
platforms: [cross, windows]
domain: security
areas: [hooks, secrets]
permits: [lefthook, gitleaks, chezmoi-before-first-commit]
forbids: [no-verify, hook-bypass, fail-open-scanner]
amends: []
supersedes: []
superseded_by: []
related: [T-0047]
documentation:
  schema_version: 1
  id: ADR-0005
  kind: adr
  status: decided
  summary: "gitleaks scans at push; CI scans committed history as a backstop"
  review:
    approval_ref: "#decision"
    summary_by: agent
---

# ADR-0005: Git hooks and secret scanning: installed before the first commit
Status: decided (Windows commit-tooling step built in ops/windows/bootstrap.ps1 and observed 2026-11-15, expected-results.md row 2) · Date: 2026-11-15 · Sources: docs/platforms/base.md, `.lefthook.yml`, `ops/hooks/pre-commit.sh`, `ops/install.sh` (steps 3, 9), T-0047 plan (task T2), the migration source of truth record (removed; in Git history) (`.husky/` line)

**Decision:** Every machine gets lefthook, gitleaks and chezmoi before its first commit. A push is blocked when the secret scan finds something, runs too long or cannot run.

**Why:** A secret or broken config must be stopped before it leaves the machine.

**Approval:** The two changes marked "(owner)" below record the owner's answers of 2026-11-20 in summary. The owner's words for the rest, including the first choice of tools, were not kept.

**Still open:** The push-time scan has not been checked on Windows: check H03 in [T-0040](../../work/active/T-0040-wsl-real-host-pass/ticket.md).

## Decision
- lefthook runs the hooks, gitleaks scans for secrets, chezmoi is needed by `ops/validate-config.sh`. All three are installed before the first commit on every machine.
- Linux and macOS: automatic in `ops/install.sh` (chezmoi and lefthook in step 3, the guarded hook dispatchers through `ops/install-git-hooks.sh` in the later git hooks step; gitleaks comes from `nix/modules/home/dev.nix`). Windows: the bootstrap's commit-tooling step (step C, built).
- Rules: never bypass a failing hook (no `--no-verify`); commit only where the hooks are installed and pass.
- Amended 2026-11-20 (owner): the secret scan runs when commits are pushed, not at commit. `ops/hooks/pre-push.sh` scans only the pushed commits with gitleaks, within a time budget (10 s by default, `APP_CONFIGS_SECRET_SCAN_TIMEOUT`); a scan that runs over, a finding, or a missing scanner blocks the push. `ops/hooks/pre-commit.sh` runs no scanner. gitleaks is used in a repository only where a scan stays within 5 to 10 seconds; here the full history takes about 5 s and a typical push well under 1 s.
- Amended 2026-11-20 (owner): the pre-push hook runs actionlint and zizmor when workflows change. The 2026-12-13 amendment in [ADR-0066](0066-immutable-nix-verification.md) adds an independent CI backstop for committed history and workflow snapshots (T-0058). No OpenSSF Scorecard workflow for now.

## Why
- A secret or a broken config must be stopped before it leaves the machine, on every machine, not only the main one. Since the 2026-11-20 amendment a secret can exist in a local commit until the push is attempted; the push is the gate, and the commit stays fast.
- One hook owner: lefthook; the old `.husky/` shims were removed (the migration source of truth record (removed; in Git history)).
- The scan fails closed: no scanner means the push is blocked.

## Strong alternatives
| Option | Why it lost |
|--------|-------------|
| trufflehog as the scanner | Not a loser: `ops/hooks/pre-push.sh` uses it when gitleaks is missing. gitleaks is the default; why gitleaks first: reason not recorded. |
| Other hook runners (husky, the pre-commit framework) | husky was replaced by lefthook; why lefthook: reason not recorded. The pre-commit framework: not mentioned in the repo. |

## Discarded
`APP_CONFIGS_ALLOW_MISSING_SCANNER=1` exists as a loud bootstrap-only escape hatch; it is not a standing option.

`SKIP_HOOKS=1` skips the checks only when `ops/hooks/pre-push.sh` is run directly. The installed hook refuses it. Whether to keep it is an open owner decision: O3 in [T-0093](../../work/active/T-0093-wsl-follow-ups/ticket.md).

## Consequences
- On Windows the hooks come from step C of the bootstrap (observed installing chezmoi, gitleaks and lefthook, then the hooks, on a real PC 2026-11-15). Before step C has run, docs-only commits are allowed with `ops/validate-config.sh` and gitleaks run by hand, code commits only where hooks run.
- The `secretstaged` git alias checks staged changes by hand. The change from the deprecated `gitleaks protect` is in [T-0051](../../work/archive/2026/T-0051-windows-git-hooks/ticket.md), F4.

## Open decisions
| Question | Recommended | Why |
|---|---|---|
| Move the hook installation right after step 3 of `ops/install.sh`? | Yes | The tools exist after step 3, so an install that stops later would still leave the hooks in place. |
