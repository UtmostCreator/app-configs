---
documentation:
  schema_version: 1
  id: T-0051
  kind: ticket
  status: closed
  summary: "Git hooks must work on Windows end to end (bug)"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0051: Git hooks must work on Windows end to end (bug)

Status: closed (2026-12-26)
Relates to: T-0047 (task T2), T-0050
Note: T-0049 is reserved by another session.

Verified on this PC 2026-11-15: Windows 11, Git for Windows, lefthook 2.2.2, gitleaks 8.30.1, chezmoi 2.74.1.

## Why this is closed

Built, and in use on Linux.

Still open, and tracked elsewhere: One commit and one push from Windows (H03): [T-0040](../../../active/T-0040-wsl-real-host-pass/ticket.md#checks-from-closed-tickets).

Everything below is the ticket as it was. Its last status: done, pending human (F1/F3/F4 fixed on main e9549bf, db6caaf, 7c9a002, 3dada49; Windows checks AC-1,3,4,5 open; AC-3 now applies at push).

## Findings
- F1 (blocks commits on Windows): the inline `no-personal-yaml` command in `.lefthook.yml` fails under lefthook on Windows. Lefthook runs it as `"C:\Program Files\Git\bin\sh.exe" -c "<multi-line script>"` and the embedded double quotes break the command (`unexpected EOF while looking for matching ')'`, exit 2). `lefthook run pre-commit` therefore exits 1 although `ops/hooks/pre-commit.sh` itself passes. Fix direction: move the inline script into a file under ops/hooks and call it with `bash`, like the other hooks; keep the same check and add a bats test. **Done 2026-11-15 (desktop session):** the guard moved to `ops/hooks/no-personal-yaml.sh`, fails closed when git is missing or fails, and was verified on Linux (full bats suite, real `lefthook run pre-commit`). Not yet re-verified on Windows.
- F2: once WSL is installed, `bash` on the Windows PATH resolves to the WindowsApps WSL launcher, not Git Bash. Lefthook used Git's own sh.exe here, and the hook commands call `bash ops/hooks/...`. Which bash they get when a commit starts from PowerShell versus Git Bash is unknown. A hook must never run inside a WSL distro by accident.
- F3 (policy conflict): on a commit with partially staged files lefthook creates and drops a temporary `git stash` ("lefthook auto backup"). `AGENTS.md` forbids saving, popping or applying stashes (the stash is shared across worktrees). Observed once during a manual `lefthook run pre-commit`; the user's existing stash and the worktree were verified intact afterwards. Decide: configure lefthook to skip that behaviour if possible, document the exception, or avoid partially staged commits.
- F4: `ops/hooks/pre-commit.sh` uses `gitleaks protect --staged`, deprecated since gitleaks v8.19.0 (still works in 8.30.1). Maintained form: `gitleaks git --staged`. Fixed 2026-11-20: the scan moved to the pre-push hook (`gitleaks git --log-opts=<pushed range>`, ADR-0005 amendment) and the `secretstaged` git alias uses `gitleaks git --pre-commit --staged`; `tests/bash/git-hooks.bats` checks both the pushed-range scan and that pre-commit runs no scanner.

## Verified OK
- `bash ops/doctor.sh` exit 0 and `bash ops/validate-config.sh` exit 0 under Git Bash with chezmoi installed.
- `ops/hooks/pre-commit.sh` passes via lefthook ("[hook] pre-commit passed").

## Acceptance criteria
| AC | Check |
|----|-------|
| AC-1 | `lefthook run pre-commit` exits 0 on Windows with a clean staged docs file. |
| AC-2 | A planted personal.yaml path is refused on Windows and Linux. |
| AC-3 | A planted fake token is caught by the secret scan in a real `git commit` on Windows. |
| AC-4 | commit-msg good and bad cases behave. |
| AC-5 | A commit started from PowerShell and from Git Bash runs the hooks with Git's bash, never WSL. Probe: a temporary hook line printing `uname -s` and `$BASH` shows MINGW/Git bash, not Linux. |
| AC-6 | The stash question (F3) is decided and recorded. |
| AC-7 | The full `bats tests/bash` passes on Linux after the `.lefthook.yml` change. |

## Owned files
- `.lefthook.yml`, `ops/hooks/pre-commit.sh`, a new hook script under ops/hooks, tests.
- Shared files: coordinate with the NixOS session; Linux verification happens there.

## Until fixed
- Commits on this Windows PC are blocked by the hook. Never bypass it.
- Commit on the NixOS machine or in WSL.
- This supersedes the T-0047 hand-run commit path on Windows.

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../../../active/T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| H03 | P0 | Git hooks at push on Windows | One push from the Windows clone runs them | [ADR-0005](../../../../architecture/decisions/0005-commit-tooling-first-hooks-everywhere.md) |
