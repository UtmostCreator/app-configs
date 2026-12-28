---
documentation:
  schema_version: 1
  id: DOC-0160
  kind: research
  status: recorded
  summary: "Ideas from nine public Nix and chezmoi configurations, ranked, each with the moment it becomes useful"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Ideas from nine public configurations

**Which ideas from other people's setups could help here, and when?** Three are strong enough to propose now, and the owner has chosen one to build. The others wait for the event in their "Right moment" column. Being listed here is not approval.

Read on 2026-12-24 by reading files only. No code from these repositories was run, and large parts of the bigger ones were not read. The [earlier bpavlo review](niri-reference-bpavlo-nix-config.md) covers Niri components in more detail.

## How the ranking works

| Word | Strength of the idea | Usefulness at the right moment |
| --- | --- | --- |
| High | We read the code, and it solves a problem we have today | Prevents a serious fault, or saves work often |
| Medium | We read the code, but the fit here is unproven | Helps with one kind of task |
| Low | Depends on a tool or habit we do not have | Nice to have |

These are judgements, not measurements.

## Propose now

| Rank | Idea | Strength | Usefulness | Cost | Where it goes |
| --- | --- | --- | --- | --- | --- |
| 1 | **The repository owns the whole NixOS system**, WSL included. One small function builds every computer ([mitchellh][m1], nmasur) | High | High | High | [ADR-0092](../architecture/decisions/0092-nixos-system-configuration-owner.md) |
| 2 | **Run the cheapest check that can catch the mistake, and give each test a reason** ([wimpysworld][w1], [addg0][a1]) | High | High | Medium | [ADR-0094](../architecture/decisions/0094-how-much-to-check-and-test.md) |
| 4 | **A few sentences for an ordinary choice, a full record only for a real trade-off** ([natsukium][n3]) | Medium | High | Medium | [ADR-0093](../architecture/decisions/0093-length-of-a-decision-record.md) |

## Chosen

| Rank | Idea | Strength | Usefulness | State |
| --- | --- | --- | --- | --- |
| 3 | **A local file for monitor settings.** Niri reads an optional extra file, so a monitor change needs no rebuild. It must be included first, because the first matching `output` wins ([dc0d32][d1], bpavlo, EdenEast) | High | High | The owner said on 2026-12-24 that it "should be borrowed". Built and checked with Niri's validator; not tested on the laptop ([instructions](../platforms/nixos/niri-first-boot-handoff.md#keep-the-monitor-settings)) |

## Small and ready when the moment comes

| Rank | Idea | Right moment | Strength | Usefulness | Cost | Owner |
| --- | --- | --- | --- | --- | --- | --- |
| 5 | **Lock through the login service**: the shortcut calls `loginctl lock-session`, so manual and automatic locking use one path ([dc0d32][d2]) | The next change to the lock screen, or two lockers at once | High | Medium | One line; then a manual lock needs `swayidle` running, so test that it does | T-0032 |
| 6 | **Warn before a large local build.** A preview lists what would be compiled instead of downloaded ([dc0d32][d3]) | An update compiles a browser or compiler without warning | High | High | A few lines in `sys-update`, plus a list of names to maintain | [ADR-0088](../architecture/decisions/0088-nix-build-and-update-performance.md) |
| 7 | **"Remove after update" notes.** A fixed comment marks each temporary workaround, and the updater lists them after new versions arrive ([addg0][a2]). EdenEast goes further: a check follows the linked upstream issues ([code][e1]) | A workaround outlives its cause. We have five `TEMPORARY` notes today | High | Medium | About ten lines and one test | [ADR-0076](../architecture/decisions/0076-dependency-update-ownership.md) |
| 8 | **Install twice, expect no change.** The setup runs again in a clean container, and the second run must change nothing ([kergoth][k1]). We test this for single scripts, not for the whole setup | The next change to the first installation | Medium | High | Containers and a slow test; run it outside the normal suite | [T-0071](../work/archive/2026/T-0071-reproducible-bootstrap/ticket.md) |

## Good ideas that need a trigger

| Rank | Idea | Right moment | Strength | Usefulness | Cost |
| --- | --- | --- | --- | --- | --- |
| 9 | **A test that finds tests nobody runs.** A misplaced test file stops the check ([addg0][a3]) | A Nix test turns out never to have run | Medium | Medium | Small |
| 10 | **Test a script while it is being packaged.** A broken script cannot be installed ([wimpysworld][w2]) | A script that Nix already installs breaks. Not for `sys-update`, which runs from the checkout | Medium | Medium | Small per script |
| 11 | **Activate exactly the build you compared.** Build, show the differences, then switch to that same result ([addg0][a4]) | The NixOS system moves into this repository (rank 1) | High | Medium | Small, part of that work |
| 12 | **Show package differences on a proposed change**, per computer ([natsukium][n1]) | Changes start to arrive as pull requests. Today they do not | Medium | Medium | A hosted build for each computer |
| 13 | **A weekly, checked lock update** made by the hosting service (nmasur, [dc0d32][d4]) | Updates here are often late, or often broken | Medium | Medium | The hosted run must really build; `sys-update` would give up the lock |
| 14 | **Skip what a cache already has** when building many outputs, with `nix-fast-build` ([natsukium][n2]) | Hosted builds become slow | Medium | Medium | One more tool |
| 15 | **Power mode follows the battery level**, not only the cable ([dc0d32][d5]) | The laptop is used on battery every day | Medium | Medium | A small service to maintain |
| 16 | **Mac shortcuts inside Linux.** The terminal maps `Super+C` and `Super+V` as on a Mac, so both systems feel the same ([mitchellh][m2]) | The Mac and Linux are used side by side, or Linux runs in a virtual machine | High | Medium | A few lines; check for clashes with `Super` shortcuts here |
| 17 | **A ready-made WSL image.** One command builds the file that Windows imports ([mitchellh][m3]) | WSL must be set up on several computers | Medium | Medium | Needs rank 1 first |
| 18 | **Type the target address before erasing a remote disk**, after its contents were shown ([dc0d32][d6]) | The first installation over the network | High | High | Small. Local installation has its own checks |
| 19 | **Agent notes beside the code they explain**, loaded only there ([addg0][a5]) | One folder needs many special instructions | Medium | Low | Small; our path rules already do most of this |
| 20 | **A checked list of computers.** One data file names each computer and its properties, and a schema refuses mistakes ([wimpysworld][w3]) | More than about eight computers | Medium | Low | Replaces `nix/vars` |

## Less code for the same result, 2026-12-25

From five more configurations, the tools they use, and the books on NixOS in production and on running services. Nothing here is approved. "Lines" are scripts, then tests; the numbers are what could go, before the new code that replaces them.

| Idea | Lines | What we lose | State |
| --- | --- | --- | --- |
| Take `codebase-memory-mcp` from nixpkgs. The version was the same as ours | 345 + 541 | Weekly updates outside `sys-update`. That timer could also apply other unfinished edits, so losing it removes a risk | Done |
| Take `comby` from nixpkgs. Ours contained a library without security support | 59 | The program as built by its author. It needs about 350 MB more disk space | Done |
| Delete the old installer of the migration, its report script and its test | 794 | A possible macOS fallback | Done |
| Run `validate-config.sh --eval` in the full check. Later, drop the reader of Nix text that we wrote ourselves | 0, later about 320 | Later: these mistakes are no longer found at commit, only in the full check | First part recommended |
| One installer: retire `bootstrap.sh` | 362 + 969 | The step-by-step alternative that T-0063 kept | Done |
| Drop `sys-update --selection-diff` | 1,090 + 1,220 | An answer without building anything, that the owner asked for (T-0043) | Only if nobody uses it |

No tool replaces `sys-update`, `sys-setup` or `sys-cleanup`: `nh`, for example, deletes old versions by age and number, and does not know which one was verified.

Missing, and small to add:

- **No check runs on macOS.** Three of these configurations run theirs there. It needs a job of its own.
- **The weekly audit looks only at your own services.** A failed system service, such as the weekly clean-up, is not reported.
- **The Niri laptop does not wait for the disk** when Nix stores files ([S07](../work/active/T-0066-btrfs-niri-storage/findings.md)). Measure the cost first.

## Languages and tests, 2026-12-28

**Does another setup show a better language or test tool for our commands?** Not a reason to rewrite: the ones below mix languages, and none shows our lock, preview and rollback together. The choice is proposed in [ADR-0096](../architecture/decisions/0096-operational-command-implementation-language.md).

This is a shortened review that the owner supplied. It read selected files of 18 repositories and ran nothing. We checked only the Mic92 and yadm files again for this table. Languages and tools of all 18 were counted later the same day: see the [comparison in ADR-0096](../architecture/decisions/0096-operational-command-implementation-language.md#comparison-with-18-public-setups).

| Idea | Seen in | Use here |
| --- | --- | --- |
| Test a shell command from Python by starting it as a program | [yadm][y1]. It redirects two settings folders, not the whole home folder | Only if Bats cannot do the job. Our test box is stricter |
| Python for tasks | [Mic92][i1]. It uses the Invoke task runner, and still builds many shell commands as text | Python for logic, yes. No second task runner |
| Offline tests apart from tests on a real system; one linter and one type checker | [ahmedelgabri][g1] | When there is more Python to check |
| Check the macOS setup on a real Mac runner | [dustinlyons][l1], [caillou][c1] | Same gap as above: no check runs on macOS |
| Install into a throw-away home folder as a check | [anishathalye][s1] | Fits idea 8 |
| Start the built program without the computer's own programs, so that a missing one shows | [khanelivim](https://github.com/khaneliman/khanelivim/blob/b3e5ed5/tests/run.sh) | Now in the [test rules](../../.claude/rules/tests.md) |
| Keep chezmoi and Bats, and add Python where data is complex | [caillou][c1] | Closest to our own mix |

The other repositories in that review (Misterio77, ryan4yin, hlissner, fufexan, khaneliman, mathiasbynens, thoughtbot, holman, bashdot, rverst) gave no further idea that we need. Another dotfile manager, task runner or flake framework would give one job two owners.

## Do not copy

| Practice | Seen in | Why not here |
| --- | --- | --- |
| Switch to new versions without a person | nmasur, dc0d32 | No tested way back before the change is active |
| Delete old versions by age | several | Can remove the last version that is known to work ([ADR-0063](../architecture/decisions/0063-nixos-recovery-retention.md)) |
| Stage every file before a build | addg0 | Would commit another session's work, or a secret |
| Accept SSH password logins, turn the firewall off, no `sudo` password | mitchellh | He does it inside a virtual machine; on a real computer it is unsafe |
| Password hashes in a public repository | EdenEast, mitchellh | They can be attacked offline |
| Long session logs as decision records | dc0d32 | They contradict each other over time |
| Generate the whole configuration from one long document | natsukium | A rewrite, and one more step for every change |

## What we did not find in the nine

An update that takes a lock, protection for versions that were tested, and one rollback for both programs and settings. Search covered file names and text, so something may have been missed. Before replacing that code with a smaller tool such as `nh`, check that these three stay.

## Keep this page short

Proposed: look at it again on 24 June 2027. Delete each idea whose moment has not come and is no longer likely. An idea that is taken up moves to its ticket or decision record, and its row then only links there.

[m1]: https://github.com/mitchellh/nixos-config/blob/baee99049d86d1b4ceb634b6d26d7c1bd8f4b9dc/lib/mksystem.nix
[m2]: https://github.com/mitchellh/nixos-config/blob/baee99049d86d1b4ceb634b6d26d7c1bd8f4b9dc/users/mitchellh/ghostty.linux
[m3]: https://github.com/mitchellh/nixos-config/blob/baee99049d86d1b4ceb634b6d26d7c1bd8f4b9dc/Makefile
[w1]: https://github.com/wimpysworld/nix-config/blob/8856e5d157cc772107278b4b7eda35b02ee03efa/AGENTS.md
[w2]: https://github.com/wimpysworld/nix-config/blob/8856e5d157cc772107278b4b7eda35b02ee03efa/home-manager/_mixins/development/github/gh-bot-merge/default.nix
[w3]: https://github.com/wimpysworld/nix-config/blob/8856e5d157cc772107278b4b7eda35b02ee03efa/lib/registry-systems.toml
[a1]: https://github.com/addg0/nix-config/blob/482e943d2ad95607ba619c94a4b150abc9f60c02/docs/conventions.md#tests
[a2]: https://github.com/addg0/nix-config/blob/482e943d2ad95607ba619c94a4b150abc9f60c02/docs/conventions.md
[a3]: https://github.com/addg0/nix-config/blob/482e943d2ad95607ba619c94a4b150abc9f60c02/checks/discovery.nix
[a4]: https://github.com/addg0/nix-config/blob/482e943d2ad95607ba619c94a4b150abc9f60c02/scripts/rebuild.sh
[a5]: https://github.com/addg0/nix-config/blob/482e943d2ad95607ba619c94a4b150abc9f60c02/CLAUDE.md
[d1]: https://github.com/dc0d32/nixos/blob/45daa22823bfcaa94a47c8390042b0048982b893/flake-modules/niri.nix
[d2]: https://github.com/dc0d32/nixos/blob/45daa22823bfcaa94a47c8390042b0048982b893/flake-modules/niri/binds.nix
[d3]: https://github.com/dc0d32/nixos/blob/45daa22823bfcaa94a47c8390042b0048982b893/scripts/check-builds.sh
[d4]: https://github.com/dc0d32/nixos/blob/45daa22823bfcaa94a47c8390042b0048982b893/.github/workflows/update-flake-lock.yml
[d5]: https://github.com/dc0d32/nixos/blob/45daa22823bfcaa94a47c8390042b0048982b893/flake-modules/power-profile-auto.nix
[d6]: https://github.com/dc0d32/nixos/blob/45daa22823bfcaa94a47c8390042b0048982b893/scripts/install.sh
[e1]: https://github.com/EdenEast/nyx/blob/07e1d1cf46e690a1a1f1f2ee5af32098bb0cccae/packages/todo-check/default.nix
[k1]: https://github.com/kergoth/dotfiles/blob/aa4333fce85b8a971ae2b3ffefc0da64f05c1d30/test/cram/container/idempotent.t
[n1]: https://github.com/natsukium/dotfiles/blob/5b72bd00b59b652af0c945f1c38780eeac18edeb/.github/workflows/pr-dix-diff.yml
[n3]: https://github.com/natsukium/dotfiles/blob/5b72bd00b59b652af0c945f1c38780eeac18edeb/configuration.org
[n2]: https://github.com/natsukium/dotfiles/blob/5b72bd00b59b652af0c945f1c38780eeac18edeb/Makefile
[y1]: https://github.com/yadm-dev/yadm/blob/bbb58e6625de5d934fd49b4b81c1981e137e3057/test/conftest.py
[i1]: https://github.com/Mic92/dotfiles/blob/d66e6d7faab71ea60dd77894c5515cede7d25d74/tasks.py
[g1]: https://github.com/ahmedelgabri/dotfiles/blob/54f876dd1019bcf8672a539606254a4ca5ca6593/tests/README.md
[l1]: https://github.com/dustinlyons/nixos-config/blob/1b84d120cdbbad698e5ebbeda8921f29a1ce8b98/.github/workflows/ci.yml
[c1]: https://github.com/caillou/dotfiles/blob/6f5d5d5405e37fb2b4ce6feb7f3b0875049a3420/.github/workflows/ci.yml
[s1]: https://github.com/anishathalye/dotfiles/blob/54c0977019e79abe08ed98b2c3a8862ce4523669/.github/workflows/ci.yml
