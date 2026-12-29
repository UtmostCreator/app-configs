---
documentation:
  schema_version: 1
  id: TPL-0020
  kind: reference
  status: active
  summary: "How to make, check, commit and apply a change in app-configs"
  review:
    approval_ref: unknown
    summary_by: agent
---

<!-- glyphbrace: seeded once and yours to edit. Glyphbrace never rewrites or removes it. -->
# Make a change

**How do I change something here without breaking a computer?** Edit the file that
owns it, run its check, commit, then apply it.

**Before you start** you need a computer where the [install](../../getting-started/install.md)
has finished, and a terminal in the clone that chezmoi uses:

```bash
cd "$(git -C "$(chezmoi source-path)" rev-parse --show-toplevel)"
```

Editing, checking and committing change nothing on the computer. Only step 6 does.

## 1. Look before you edit

```bash
git status --short
```

Files you did not change can belong to another session: leave them alone.
`sys-update` refuses to run while changes are uncommitted.

Once per clone, check that the Git hooks are installed. If not, the output says
what to run.

```bash
bash ops/install-git-hooks.sh --check
```

## 2. Find the file that owns it

| I want to change | Edit | Read first |
| --- | --- | --- |
| A terminal program | `nix/modules/home/cli.nix`, or `dev.nix` for developer tools | [Choosing tools](../../../.claude/rules/tools.md) and its [safety questions](../../../.claude/rules/intake.md#new-tool) |
| A desktop app | Linux: `nix/modules/home/gui.nix`. macOS: `nix/modules/darwin/homebrew.nix`. Niri laptop: `nix/hosts/linux-niri/workflow-apps.nix` | The same, and the [app catalogue](../../reference/app-catalog.md), which needs a row |
| One computer’s NixOS hardware or services | Niri: [host configuration](../../../nix/hosts/linux-niri). Standalone NixOS: [system setup](../../../ops/system-setup.sh) and the [shared NixOS modules](../../../nix/modules/nixos) it uses | [System layer](../../architecture/tool-ownership.md#nixos-system-layer) |
| macOS system settings | [Darwin defaults](../../../nix/modules/darwin/system-defaults.nix) or the [macOS host](../../../nix/hosts/macos/darwin.nix) | [macOS setup](../../platforms/macos/setup.md) |
| An application’s managed file in your home folder | [chezmoi source](../../../home). The next apply can overwrite changes to the live file | [Managed home files](../../../.claude/rules/home.md) |
| Default optional tools for a profile | [Profile files](../../../nix/profiles). To change this computer’s selection, use the installer instead | [Systems and profiles](../../reference/profiles.md) |
| Language versions for one project | That project’s mise configuration. This repository’s [mise configuration](../../../mise.toml) owns its own tasks | [Tool ownership](../../architecture/tool-ownership.md) |
| A command | A script in `ops/` with a short task in `mise.toml`, and a row in [maintenance commands](../../reference/commands.md) | [Commands](../../../.claude/rules/commands.md) |
| What a command prints | The script | [Output](../../../.claude/rules/output.md): agree on the text before you build it |
| An automated check | [Test suites](../../../tests) or the [flake’s Nix checks](../../../nix/flake.nix) | [What each check proves](../../reference/bug-detection.md#what-a-passed-check-proves) |
| A page | The page that owns the fact | [Documentation](../../../.claude/rules/documentation.md) |
| Why something was chosen | A [decision record](../../architecture/decisions/index.md) | [Decision records](../../../.claude/rules/adr.md) |

Work that needs more than one commit gets a [ticket](../../work/index.md).

## 3. Make the change

- For a bug, write a test that fails first. Then fix it.
- Change the pages that describe the behaviour in the same commit.
- Run `git add` on a new `.nix` file before you check it. Nix ignores files Git does not know.
- Leave `nix/flake.lock` alone. `sys-update` changes and commits it.
- Never commit secrets, `personal.yaml` or `projects.yaml`.

## 4. Check it

None of these commands changes your settings or programs.

| Changed | Run |
| --- | --- |
| A script | `mise run lint:shell`, then its tests: `bash ops/run-bats.sh -f 'part of the test name'` |
| `ops/update-all.sh` or a file in `ops/lib/` | `mise run test:bash`, which runs every test |
| A Python script | `mise run lint:python`, then the tests of the command that uses it |
| A Nix file | `mise run nix:lint`, then `mise run nix:check` |
| A file in `home/` | `chezmoi diff`, which shows what would change on this computer |
| A page | `python3 ops/check-docs-frontmatter.py`, then `bash ops/run-bats.sh tests/bash/path-contract.bats tests/bash/doc-contracts.bats` |

A passed check does not prove that it works on a real computer. Say which one you
used, and what is still open:
[what each check proves](../../reference/bug-detection.md#what-a-passed-check-proves).

## 5. Commit it

Make one logical change per commit. Name the files, look at what is staged, then
commit. Replace `FILE` and the message.

```bash
git add FILE
git diff --cached
```

```bash
git commit -m "fix(update): keep the old version when the build fails"
```

The form is `type(part): what changed`. The hook lists the allowed types when it
refuses one. If it refuses a file that is only partly staged, follow
[Git hooks and partial commits](#git-hooks-and-partial-commits).

Before a push, run `mise run ci:local` on Linux. It runs the same Linux checks as
GitHub. Then look at the result on GitHub: the Windows tests run only there.

### Git hooks and partial commits

Check the tracked hook installation with `bash ops/install-git-hooks.sh --check`.
Install or refresh it from the main worktree with `bash ops/install-git-hooks.sh`.
It copies the hooks from committed `HEAD` and shares the installed hooks across
worktrees. Commit through Git so the hooks run. The hooks reject local overrides
and files with both staged and unstaged edits so Lefthook cannot stash them.
If a moved clone points to another clone's hook directory, inspect that local
setting before replacing it. See [push scanning](../../../SECURITY.md).

Prefer committing complete paths. If you must split your own changes in one
file, ensure nobody else is editing it. Run each step separately from the
repository root. Stop at any failure and keep the saved patch private.

1. Set `path` to the repo-relative file. Save the unstaged patch and check that
   it applies to the staged version. Continue only if the whole block succeeds.

   ```bash
   path='REPLACE_WITH_REPO_RELATIVE_PATH'
   saved=$(mktemp -d) && patch="$saved/unstaged.patch" &&
     git diff --binary -- "$path" > "$patch" && test -s "$patch" &&
     git apply --cached --check -- "$patch"
   ```

2. Check that the worktree edits still match the saved patch, then use the
   staged file as the working copy for the commit.

   ```bash
   test -n "$patch" && test -s "$patch" &&
     git diff --binary -- "$path" > "$saved/current.patch" &&
     cmp "$saved/current.patch" "$patch" &&
     git apply --cached --check -- "$patch" && git restore --worktree -- "$path"
   ```

3. Check `git diff --cached` and make the intended commit. Whether Git accepts
   or rejects it, check and restore your unstaged edits before doing more work.

   ```bash
   git apply --check -- "$patch" && git apply -- "$patch"
   ```

   If restoring fails, keep the patch and inspect the working file. Keep the
   copy until `git diff -- "$path"` confirms your edits are back.

## 6. Apply it

First see what the next update would change. This applies nothing, and names what it
cannot compare, such as Homebrew and mise tools:

```bash
sys-update --selection-diff
```

| To apply | Run |
| --- | --- |
| Only dotfiles | `mise run apply` |
| Everything, with today's versions | `mise run sync:apply` |
| Everything, and newer versions | `sys-update` |
| NixOS system settings | `sudo sys-setup --apply` |

The first three ask before they change anything. `mise run sync:apply` lists only the
dotfile changes, not the programs. `sudo sys-setup --apply` does not ask; run `sys-setup`
first to see its changes.

**Niri laptop:** the commands above are for the other computers. There, `sys-update`
reports and `sys-update --apply` prepares the committed version for the next restart.

If it went wrong: [Which undo do I need?](../../reference/glossary.md#which-undo-do-i-need)
To take the change out of the repository, run `git revert COMMIT` and apply again.

## What we hold to

Prefer the simplest effective form that preserves correctness, safety, clarity
and necessary information. Make code, tests, documentation and communication
easy to understand, use and maintain. Remove complexity and detail that serve
no useful purpose.

1. **One owner.** One tool owns each file and program on a computer. [Who owns what](../../architecture/tool-ownership.md)
2. **Look first.** A new command only reports, unless its name or `--apply` says that it acts.
3. **Keep a way back.** Before a risky change, know how to undo it. If something fails, say what failed, what may already have changed and what to do next.
4. **Test cheaply, report honestly.** Use the cheapest check that can catch the mistake, but never skip a required one. A passed check is not proof on a real computer.
5. **Everything earns its place.** Tools, scripts, tests and pages stay while they do a real job. A second one needs a reason. The owner decides what goes.
6. **Write down why, briefly.** A few lines for an ordinary choice, a full record for a real trade-off. A workaround also says when it can be removed.
7. **Report disagreements.** If a page and the code differ, the code shows what happens now, not what should happen. Report it, then fix whichever is wrong. If it concerns safety, stop first.
8. **Each fact in one place.** A value, list or rule is written once, and other code reads it from there. Tests keep their own expected values, so they can catch a wrong one. Code that only looks alike may stay separate.
9. **Group by what code knows, not by when it runs.** One part sets the order of the steps. Each other part owns one job, with everything needed to know about it. Length alone is no reason to split.

10. **Reduce responsibilities.** Prefer removing a responsibility, using an existing tool or simplifying an interface before adding an abstraction. Prefer designs that make whole classes of faults impossible and need fewer checks; retain existing protection until the design has demonstrated it is equivalent.
11. **Change in steps.** Refactor in independently verifiable, reversible steps. Preserve observable behaviour unless the owner approves a change.

The owner approved 1 to 7 on 2026-12-24, asked for 8 to 11 on 2026-12-28, and can change any of these when it stops helping.

The full rules, by task, are in the [rules index](../../../.claude/rules/index.md).
