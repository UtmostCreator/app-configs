# Agent rules for app-configs

Before you add or remove a tool, script, test or page, read
[What we hold to](../../docs/shared/overview/conventions.md#what-we-hold-to).

## Finish and use it before you build more

The owner decided on 2026-12-26 to cut down on development and to prove what exists in
real use. This holds until the [finish line](../../docs/work/active/T-0097-real-computer-acceptance/ticket.md#finish-line)
is reached, and it applies to Claude and Codex.

**Go ahead with:** what the finish line needs, removing what is not used, security updates,
and a fault that loses data, breaks a safety boundary, reports a false success or was met in real use.

**GNOME will be replaced by Niri** (the owner, 2026-12-29; [order and questions](../../docs/work/active/T-0101-replace-gnome-with-niri/ticket.md)).
Do not add, move or refactor what only GNOME uses. Repair it only for lost data, safety or a session that does not start.
Do not delete it, or erase a disk, before the owner says so at that step.

**For anything else that adds something** (script, option, guard, test helper, tool, package,
ticket, page, record or rule), first tell the owner in one line each:

1. **Need:** what shows it? A fault that happened, a weakness somebody can demonstrate, a system that is not supported, an experiment others can repeat, or a documented limit. "It could happen" alone is not enough, but nobody has to lose data first.
2. **Existing tools:** why can Nix, Home Manager, chezmoi or a command we have not do it?
3. **Replaces:** what goes away in return?

Without good answers, do not build it. When the owner asks for something new, give the
answers and the smallest version, then follow the owner's choice.

- **Risky code first gets its limits.** For a security boundary, or code that deletes, overwrites, restores, installs or updates, write down before you write it:
  - what it needs, what it may change, and what must stay true;
  - what counts as success, and what a failure leaves behind;
  - what it must stop, and how that is checked.

  Work out the plan without changing anything, then apply that plan. A second run is safe or is refused. A failed or interrupted run never reports success.
- **A search or review has an end.** Say what it covers and when it stops. Optional findings do not extend the agreed scope. Failed, blocked or incomplete required verification prevents declaring a change fully verified or release-ready. Record other findings in an existing ticket. After a repair, check the repair; do not start a new round.
- **Bash connects tools.** Do not let it keep new state, own files or parse Nix. Do not rewrite it all either.
- **The test runner is done** once it is isolated, honest about results and repeatable. Change it only for a real failure.
- **New code or infrastructure.** Identify what it removes or simplifies, whether an existing tool can do the job, the added maintenance and how safety is preserved.
- **Substantial refactors.** Compare equivalent workloads on identifiable revisions: operational code, test and helper lines, dependencies, verification time and critical-defect detection. Report unstable, incomplete or incomparable measurements separately. Skipping required behaviour or checks is not a reduction.
- **Testing in every language.** Apply [test necessity and scope](tests.md#test-necessity-and-scope): reuse equivalent checks and preserve safety, recovery and regression coverage.
- **Slow is not broken.** A missed time limit on a busy computer is `not judged`. Never cut a useful test to meet it.
- **Tests that pass are not proof of use.** Say what was seen working on a real computer.

## Build-affecting changes: validate, then commit when safe

`sys-update` (`ops/update-all.sh`) refuses to run on a dirty worktree or on
hand-edited managed files. A change left uncommitted blocks the next system
update. If that update is needed to test unfinished work, say so and ask before
making a checkpoint commit.

**Build-affecting** means anything that changes what gets built or applied:

- `nix/**`: modules, packages, `flake.nix`, release locks
- `home/**`: chezmoi sources, templates, `modify_` scripts
- Operational code, shared libraries, entry points and their dependencies under `ops/`, regardless of language, when they affect what gets built, installed, updated or applied
- `.lefthook.yml`, `mise.toml`, `.vscode/mcp.json`, and other configs that
  tooling installs or reads

### Platform-aware validation

This repository supports Linux, NixOS, macOS and WSL2.

Determine the current host, affected platforms and applicable checks before
validation. Do not assume the current host is NixOS.

- Run all applicable checks supported by the current host.
- Do not require Linux-only commands, services, builds or runtime checks on
  macOS, or macOS-only checks on Linux.
- Validate shared code on the current host and identify additional verification
  required on other affected platforms.
- Do not skip a check merely because it is slow, inconvenient, or requires an
  available dependency to be installed.
- A missing dependency does not automatically make a check platform-inapplicable.
- Do not install system dependencies or modify host configuration without
  appropriate authorisation.

Classify verification results consistently:

- `PASS`: the check completed successfully.
- `FAIL`: the check completed unsuccessfully.
- `NOT_APPLICABLE`: the check does not apply to the change or platform.
- `DEFERRED`: required verification must run on another host or supported CI
  environment.
- `BLOCKED`: an applicable check could not run because of a missing dependency,
  permission restriction, timeout, resource limit or other blocker.

Never represent `NOT_APPLICABLE`, `DEFERRED` or `BLOCKED` as `PASS`.

A genuinely platform-inapplicable check must not prevent a local commit.
A deferred cross-platform check is not a local failure, but remains outstanding.

### Validate first

Run every check that applies to the change and is supported by the current host:

On desktop hosts with `heavy-run`, queue agent-run `nix build`, `nix flake check` and large `nix eval` jobs with `heavy-run -- nix …` unless the command already queues itself.

```bash
nix flake check ./nix

mise run test:bash

chezmoi diff

bash ops/update-all.sh
```

Apply these commands according to their scope:

| Check                         | When required                                               |
| ----------------------------- | ----------------------------------------------------------- |
| `nix flake check ./nix`       | Relevant Nix changes on a supported host                    |
| Host activation package build | Relevant changes affecting the current supported Nix host   |
| Bats tests                    | Changed scripts, shared dependencies and affected behaviour |
| `chezmoi diff`                | Relevant managed-file changes                               |
| `ops/update-all.sh`           | Relevant update-system changes on supported hosts           |
| Pre-commit hooks              | Every commit                                                |

Additional requirements:

- Build the current host output: macOS uses `./nix#darwinConfigurations.macos.system`; integrated linux-niri uses its applicable `nixosConfigurations` system output. Other hosts use `./nix#homeConfigurations.$(bash ops/detect-host.sh --hm-attr).activationPackage`. The resolver maps NixOS-WSL to `wsl-nixos`.
- Do not require a NixOS system build on macOS.
- Do not assume Nix checks are inapplicable on macOS: run them when the
  affected outputs and tools support Darwin.
- Run appropriate syntax, linting and configuration checks when runtime
  verification requires another platform.
- Record the exact commands, exit status and reason for any deferred,
  blocked or inapplicable check.
- `git add` new `*.nix` files before evaluating.
  Flakes ignore untracked files, and the pre-commit hook rejects them.
- Name the flake `./nix`, not `path:…/nix`, and never keep a private file under
  `nix/`. The `path:` form also copies files that Git ignores into the Nix store,
  where every user of the computer can read them (shown with a dummy file on 2026-12-28).
- If a live managed file (for example `~/.claude/settings.json`) drifted,
  port the edit into its repository source rather than discarding it,
  unless the user says the repository version should win.

Do not modify unrelated configuration merely to make a validation command pass.

### Commit when safe

Authorisation to implement a change includes permission to create a safe local
commit for that change, subject to these rules and stricter host permissions.

Reviews, explanations, diagnoses, audits and plans remain read-only unless
implementation or committing has been authorised.

Commit without being asked only a finished feature or fix, never each step,
and only when every condition below holds. If the user asks for the commit or a
handover, the first three do not apply; say what is unfinished.

- An independent reviewer passed the diff, later fixes included.
- No confirmed bug is open, whoever found it.
- Problems the user reported are accepted as fixed, or the user moved on.
- All applicable checks supported by the current host have passed.
- Required verification on other platforms, if any, is explicitly recorded
  as deferred with its reason and affected platforms.
- No known relevant verification failure remains unresolved.
- The pre-commit hooks pass (`ops/validate-config.sh`).
  Gitleaks runs at push, in the pre-push hook.
  Never use `--no-verify`.
- No secrets, no `home/.chezmoidata/personal.yaml`, no machine-local state.
- The staged diff only contains work you made or verified.
- The commit belongs to the current authorised task and branch.
- Use conventional commits (`feat(scope): …`, `fix(scope): …`),
  one logical change per commit, with its tests, docs, ticket update and review
  fixes.
- Omit all `Co-authored-by` trailers while the repository uses single-author
  commits.

Other sessions may be editing this repository concurrently
(see `.claude/worktrees/`).

Leave unrelated or in-progress work unstaged and mention it.

Before committing:

- Inspect the staged diff and confirm its scope.
- Ensure previously staged changes belonging to another session will not
  be accidentally included.
- Do not alter another session's staging state.
- Stop if the intended commit cannot be safely isolated.

A safe local commit may be created on the currently authorised branch,
including local `main` when the task permits working directly on `main`.

Do not create a branch or worktree solely to satisfy the commit workflow
unless its creation has been authorised.

A local commit containing deferred cross-platform verification is not fully
verified or release-ready. Required deferred checks must pass before
integrating that change into another branch or publishing it to shared `main`.

If a condition is unmet or a change is otherwise unsafe to commit, leave it
uncommitted and report exactly what prevented the commit. This overrides any
wider commit permission in `AGENTS.md`, `CLAUDE.md`, an agent or a skill.

Do not commit a known broken build.

Do not push unless explicitly asked.

### Nix lockfile ownership

Do **not** hand-commit an `nix/flake.lock` input bump.

`sys-update` runs `nix flake update` itself and only commits the lock when
it matches HEAD, so a dirty lock blocks that.

If a stale lockfile edit exists:

- Determine whether it belongs to the current task or another session.
- Preserve a recoverable backup before any authorised restoration.
- Never discard another session's changes.
- Let `sys-update` own and perform the lockfile update.

Do not bypass the normal lockfile ownership workflow without explicit
owner authorisation.

## Agent safety

These rules add to the existing instructions and to stricter host permissions;
they never relax them.

Where a rule above permits an action (for example "Commit when safe"),
the stricter host permissions still apply.

Do not bypass a denied permission; request authorisation through the normal
permission mechanism.

### Isolation

Concurrent sessions share this repository; each agent owns only its own
worktree and temporary files.

- Never save, pop or apply changes with `git stash`: the stash is shared
  across worktrees. Save work as a patch file in your private scratch
  directory instead (`git stash list` to inspect is fine).
  (Incident: a shared stash was popped by the wrong agent.)
- Keep scratch files in a private per-agent subdirectory, never a shared
  fixed path.
  (Incident: shared scratch file collisions overwrote another agent's drafts.)
- When a worktree is authorised, base it on a recorded local `main` SHA.
- Never stage, overwrite, commit or clean another ticket's or session's files.
- Never assume pre-existing uncommitted changes belong to the current task.
- Never use broad staging commands when unrelated changes are present.

### Landing permissions

Authorisation is scoped to the current task.

- Implementation requires an authorised implementation task.
- Safe local commits are permitted under the "Commit when safe" rules
  without separate authorisation.
- Working directly on an existing authorised branch does not require
  creating another branch.
- Integration (merge, cherry-pick or rebase onto `main`) requires explicit
  authorisation for the current task.
- Rewriting history requires separate explicit authorisation.
- Pushing and tagging require explicit authorisation.
- Branch creation, worktree creation and destructive cleanup require
  explicit authorisation.
- Never open pull requests unless explicitly requested and permitted by
  applicable instructions.
- Force-push only when explicitly asked and permitted by applicable
  instructions, even when history rewriting is authorised.

Authorising one action does not implicitly authorise another, except for
safe local commits expressly permitted above.

An authorised local commit never implies authorisation to integrate, push,
tag, rewrite history or perform destructive operations.

### Worktree lifecycle and safe integration

- Before integrating into `main`, confirm that every required check has
  finished successfully against the candidate revision.
- Required cross-platform checks must be completed on their applicable
  platforms or supported CI environments.
- A running, interrupted, timed-out, deferred, blocked or resource-killed
  check is not a pass: read its exit status before the integration step,
  not after.
  (Incident: `main` was fast-forwarded locally before a flake check killed
  at its memory limit was read.)
- Do not use verification results from an earlier revision if subsequent
  changes could invalidate them.
- Complete and integrate useful work before removing its worktree.
- Never remove an active, locked or dirty worktree, or one that contains
  changes nobody has accounted for.
- Verify that an obsolete implementation and its unique regression coverage
  have been superseded.
- Archive unique commits (for example in a verified Git bundle) before
  deleting an unmerged branch.
- Once removal is authorised, remove completed worktrees and merged branches
  after their owning sessions finish; an agent removes only its own unless
  the owner names others.
- Preserve intentional backup branches and recovery artifacts unless their
  deletion is separately authorised.
- Report the final branch and worktree inventory after worktree lifecycle
  or integration operations, with the reason for every retained branch.
- The authorisation requirements for integration, pushing and destructive
  operations remain unchanged.

When cross-platform validation requires remote CI, an explicitly authorised
push to a non-integrated task branch may be used to obtain the required
verification evidence.

Do not publish unverified changes to shared `main`.

### Regression scope

- Reproduce a defect before fixing it.
- Before you finish a fix, look for the same fault in similar places: other callers, other modes of the
  command, the other platform. Say which ones you checked. (In four of the owner's repositories,
  267 of 786 fixes were a further fix of the same topic.)
- For every changed script that other scripts source or call, find its direct
  and indirect callers, related tests and shared dependencies; check the
  `source`/`bash` call sites and the Bats files that load it, not one name
  grep.
- A change to `ops/update-all.sh` or `ops/lib/*` requires the full
  Bash suite (`mise run test:bash`) on applicable supported platforms.
- Platform-specific tests must use existing explicit skip mechanisms when
  their required platform is unavailable.
- Never introduce artificial skips or weaken assertions merely to pass
  validation on the current host.
- Where a suite cannot run on the current platform, document the reason
  and the required verification environment.
- Test both platform-specific and shared behaviour when a change affects
  multiple operating systems.
- Report every relevant suite you did not run.
- Never weaken assertions.
- A reviewer must not PASS a change based only on tests that exercise the
  modified script directly.
  (Incident: a review that ran only the changed script's suites missed
  a cross-suite failure.)

### Cross-platform implementation

Shared scripts and configuration must not introduce accidental
platform-specific dependencies.

When changing shared functionality:

- Respect the repository's existing platform detection and abstractions.
- Reuse existing portability helpers instead of duplicating them.
- Account for differences between GNU and BSD utilities where relevant.
- Do not assume GNU-specific command options are available on macOS.
- Do not assume Linux-specific paths or services exist on macOS or WSL2.
- Do not assume Homebrew, systemd or NixOS tools are available on every host.
- Keep explicitly platform-specific functionality behind appropriate
  platform checks.
- Preserve existing platform-specific behaviour.
- Verify the supported shell interpreter and its required version.
- Add regression coverage for materially different platform behaviour.

Do not introduce new compatibility layers or dependencies unless existing
repository functionality cannot adequately solve the problem.

### When something goes wrong

For lost data, a leaked secret, a system that does not work, or a change that stopped halfway:

1. **Stop.** Do not retry or clean up. Say what happened and what may already have changed.
2. **Look without changing anything.** Keep the logs and the affected files: a repair can destroy what shows the cause. Keep what you saw apart from what you suspect.
3. **Limit the damage.** Undo only your own change, and only if that cannot lose more. Ask the owner before you touch a live system, an account or someone else's files.
4. **Recover** with the written steps, starting at [Which undo do I need?](../../docs/reference/glossary.md#which-undo-do-i-need) Then check that it works.
5. **Write down** the cause, or `cause not known`, in the ticket. Never put private details there.

**Leaked secret:** name only the place, never the value. Tell the owner to replace it
at once. Deleting it from a file or from Git does not make it safe again.

### Process cleanup

- Signal only processes you started, tracked by PID, and their descendants.
- Use bounded waits.
- Run foreground work under `timeout`, `gtimeout`, or an equivalent bounded
  execution mechanism supported by the current platform.
- Poll a background PID with a deadline (for example `kill -0 "$pid"` in
  a counted loop) or wait for a file using a bounded mechanism.
- A plain `wait $pid` has no timeout and only works in the shell that
  started the job.
- Never use `pkill`, `killall`, `pgrep -f` or any other process-name pattern,
  for killing or for waiting.
  (Incidents: a broad `pkill -f` touched another session; two `pgrep -f`
  wait loops matched their own command line and stalled for 64 minutes.)
- Clean up background jobs before finishing.
- Do not leave untracked background processes running across tasks.

## Project scope

This repo targets Linux (NixOS and other Linux), macOS and WSL2.

The Windows 11 host gets only the bounded WSL bootstrap already decided;
see `docs/architecture/project-scope.md` and ADR-0019.

Anything the repo installs, writes or automates on the Windows host
(a bootstrap step, a winget id, a key or file) needs a new ADR tagged
`windows` that cites ADR-0019, plus an explicit owner decision.

Manual docs and the manual app list stay under ADR-0011.

WSL must not run winget or PowerShell to change Windows.

Before writing any ADR, follow the "Before writing a new ADR" rule in
`docs/architecture/decisions/index.md`: search the frontmatter tags
`permits`, `forbids` and `platforms`, then add frontmatter and rebuild the index
(`python3 ops/adr-index.py --write`).

`ops/check-adr-layout.py` checks the frontmatter and `ops/adr-index.py` the index.
