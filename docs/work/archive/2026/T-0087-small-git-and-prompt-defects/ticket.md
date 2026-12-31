---
documentation:
  schema_version: 1
  id: T-0087
  kind: ticket
  status: closed
  summary: "Fix the Git pull setting and the failing prompt test"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0087: Fix the Git pull setting and the failing prompt test

Status: closed on 2026-12-31. All three fixes passed, including the installed pull settings on the Niri laptop.

## Problem

Small defects that have no other home:

- `home/dot_gitconfig.tmpl` sets `pull.rebase = true`, and the `git up` alias runs `git pull --rebase`. [ADR-0009](../../../../architecture/decisions/0009-two-machines-one-history.md) requires fast-forward only.
- Test 6 in `tests/bash/starship-untracked.bats` ("full prompt shows both the existing indicator and the line count") fails at line 79, where it expects `U:1`. It failed before the ADR review too. **Fixed:** the test ran with `TERM=dumb`, where Starship prints no prompt.
- In disposable repositories under `~/herd/`, a missing `~/.gitconfig-work` silently selected the personal author and committer. Resetting both fields alone still allowed a name with an empty email.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| C01 | P0 | **Done 2026-12-30**, on the owner's answer: `pull.ff = only`, and `git up` uses `--ff-only`. `git-shortcuts.bats` checks both. Was: `home/dot_gitconfig.tmpl` rebases on pull, while ADR-0009 requires fast-forward | The setting and the ADR agree | [ADR-0009](../../../../architecture/decisions/0009-two-machines-one-history.md) |
| C02 | P1 | **Fixed 2026-12-29.** Work commits inherited personal defaults | `gitconfig-template.bats` checks both identities and real commits in disposable repositories, including missing and partial settings, overrides and linked worktrees | Keep the work folder and the private include |
| C10 | P0 | **Done 2026-12-22:** the prompt was fine. Starship prints nothing when `TERM=dumb`, which agent shells set. The test now sets a terminal type. Was: `tests/bash/starship-untracked.bats` test 6 fails, and failed before this review | The cause is found and the test passes unweakened | None |

## Work identity (C02)

Deploy both chezmoi files together. For Git directories under `~/herd/`, `~/.gitconfig` includes `~/.config/git/work-identity`. It clears the personal name and email before reading the private `~/.gitconfig-work`. Set both `user.name` and `user.email` in that private file or in the repository. Git still honours explicit identity overrides and signing settings. A linked worktree follows the location of its Git directory, even if its checkout is elsewhere.

Git rejects an empty name itself. For a name without an email, `git var` can return `<>`. A [configuration hook](https://git-scm.com/docs/git-hook/2.54.0.html) checks both effective identities before committing. Tested with Git 2.54.0, 2.55.0, 2.56.0 and 2.56.1 on Linux. Older clients that ignore configuration hooks lack the email check. A missing managed include also removes the guard.

[`prepare-commit-msg`](https://git-scm.com/docs/githooks#_prepare_commit_msg) still runs with `git commit --no-verify`. It can be disabled by configuration. Treat this as protection against mistakes in ordinary commits, including amend and merges that invoke the hook. Do not rely on it for rebase, cherry-pick or tools that write commits directly.

## Order of work

1. Done: the prompt test.
2. Done: the pull setting and the alias.

## Not included

Other Git aliases and prompt changes.

## Laptop verification on 2026-12-31

On the Niri laptop with Git 2.56.1, the global `alias.up` matched the template exactly. A fresh local clone inherited that alias and `pull.ff = only`. We used two disposable repositories with local file transport only.

1. Add a commit in the source repository. Run `git up` in the clone. Repeat with a second commit and plain `git pull`. Each fast-forwarded to the source commit and brought in its file.
2. Commit independently in both repositories. Both commands refused the divergence with exit 128. The clone fetched the new source tip, kept its own HEAD and stayed clean. No rebase, merge or stash was left behind.

All 75 tests in `git-shortcuts.bats`, `gitconfig-template.bats` and `starship-untracked.bats` passed without skips.

The [gap index](../../../active/T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
