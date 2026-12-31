---
documentation:
  schema_version: 1
  id: DOC-0160
  kind: research
  status: recorded
  summary: "Ideas from 53 public configurations, ranked, each with the moment it becomes useful and what not to copy"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Ideas from public configurations

**Which ideas from other people's setups could help here, and when?** Three are strong enough to propose now, and the owner has chosen one to build. The others wait for the event in their "Right moment" column. Being listed here is not approval. The newest review, of all 53 setups that we compare with, is [here](#all-53-again-2026-12-29).

The first nine were read on 2026-12-24 by reading files only. No code from these repositories was run, and large parts of the bigger ones were not read. The [earlier bpavlo review](niri-reference-bpavlo-nix-config.md) covers Niri components in more detail.

Which hotkeys these setups declare is in [public-config-hotkeys.yaml](public-config-hotkeys.yaml), matched by a script on 2026-12-31.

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
| 7 | Since 2026-12-29 there is a [list](../work/active/T-0081-nix-trust-caches-and-pins/ticket.md#temporary-workarounds); a check for it waits. **"Remove after update" notes.** A fixed comment marks each temporary workaround, and the updater lists them after new versions arrive ([addg0][a2]). EdenEast goes further: a check follows the linked upstream issues ([code][e1]) | A workaround outlives its cause. We have five `TEMPORARY` notes today | High | Medium | About ten lines and one test | [ADR-0076](../architecture/decisions/0076-dependency-update-ownership.md) |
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

Small gaps and follow-up status

- **No check runs on macOS.** Three of these configurations run theirs there. It needs a job of its own.
- **Closed locally on 2026-12-29.** The weekly audit checks system and user units independently. The obsolete user timer still needs cleanup ([T-0096, C58](../work/active/T-0096-critical-script-faults/ticket.md)).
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

## All 53 again, 2026-12-29

**What is the best thing to take from each of the 53 setups?** Little: 20 have nothing for us, and 16 have an idea that waits for its moment. The [ratings file](../architecture/decisions/0096-setup-ratings.yaml) has every one of them, with why it is strong or weak, what to borrow, which file to open and what to avoid. This part holds only what matters now.

Files were read, nothing was run, and large parts of the biggest setups were skipped. The scores were not changed.

| Level | Idea | Seen in | What it repairs here | Where it goes |
| --- | --- | --- | --- | --- |
| P0 | The time of the last **good** backup is written last, and a warning comes when it is old or missing | ryan4yin | A failed run can be recorded as complete | [T-0080](../work/active/T-0080-backup-and-restore-proof/ticket.md), S15 |
| P1 | Ask for failed services of the system too | khaneliman, max-baz | Done on 2026-12-29. The audit asked only for those of the user | [T-0096](../work/active/T-0096-critical-script-faults/ticket.md), C58 |
| P1 | Test which Git identity applies | caillou | Done on 2026-12-29. Work commits could carry the personal name without a word | [T-0087](../work/active/T-0087-small-git-and-prompt-defects/ticket.md), C02 |
| P1 | One list of workarounds with "remove when" | colemickens, ryan4yin | They were only comments in the code | [T-0081](../work/active/T-0081-nix-trust-caches-and-pins/ticket.md#temporary-workarounds), list made |
| P1 | A job that builds the Mac system on a Mac runner | dustinlyons, isabelroses, jessfraz, malob | It was only evaluated, on Linux | [T-0046](../work/active/T-0046-macos-first-run-readiness/ticket.md#a-mac-in-ci-2026-12-29) |
| P1 | Compare all affected derivation paths with identical inputs before and after a pure refactor | kclejeune | Detect changed build instructions. Runtime checks remain separate | [T-0099](../work/active/T-0099-refactor-order/ticket.md#what-the-plan-for-niri-changes-2026-12-29) |
| P1 after recovery and acceptance | NixOS-WSL as an ordinary computer of the flake | mitchellh, nmasur | Two owners and two lock files | [ADR-0092](../architecture/decisions/0092-nixos-system-configuration-owner.md) |
| P2 | Before a physical host switch, check the identity of the expected boot disks as well as their presence | dustinlyons | A hardware file of another computer | ADR-0092, only for a physical host with managed boot disks |
| P2 | After three failed starts, start the last good version by itself (`boot.loader.systemd-boot.bootCounting`) | ryan4yin | A version that does not start | [T-0032](../work/active/T-0032-niri-trial-session/ticket.md), only after a test in a virtual machine: it changes the names of the start entries, which `maintenance.sh` matches. His computers unlock the disk without a password; ours do not |
| P2 | A test of memory pressure from the disk | joshsymonds | A computer that only waits, below every limit | [T-0064](../work/active/T-0064-niri-workload-isolation/ticket.md#a-stronger-pressure-test-2026-12-29) |
| P2 | Encrypted secrets with a recovery key kept elsewhere | lovesegfault, rverst, ryan4yin | Nothing today | Only when a system service needs a secret; own decision record |
| P2 | Tests of Nix values in Nix (`lib.runTests`) | hlissner | Slow Bash tests that only read a value | [T-0100](../work/archive/2026/T-0100-test-necessity-review/ticket.md), where it replaces a test |
| P2 | A workaround that says when it is no longer needed (`lib.warnIf`) | gvolpe | Ours for Ghostty ends silently | At its next change |

### What the other reviews said

The owner supplied more reviews of the same setups on 2026-12-29. We compared them with the code here.

| Advice | Result |
| --- | --- |
| Finish the backup and the real restore first; make no broad restructuring | Agreed. It is the [finish line](../work/active/T-0097-real-computer-acceptance/ticket.md#finish-line) |
| Keep the last try and the last good backup apart | Taken over (S15) |
| The missing question for system services is a gap, not a P0 fault | Taken over: P1 |
| Move the whole NixOS system into the repository, WSL first and then the desktop | Only WSL. The owner will delete the GNOME system, so moving it is lost work |
| One function that builds every computer | Only where it removes repeated lines |
| Do not measure quality by the share of Nix; reproducible is not the same as recoverable | Agreed, noted in T-0099 |
| Separate the kind of computer from the personal or work profile, with a checked list of computers | Later, together with ADR-0092. No second list beside `nix/vars` |
| Put a feature's code, scripts and tests in one folder | Only when a feature is changed anyway. No move of the whole tree |
| Package commands with the programs they need | Only for a command that failed because a program was missing (T-0097) |
| Encrypted secrets as part of the basic design | Not now: a key to keep and to recover, and no service that needs it |
| `rasdaemon` for hardware faults, `statix`, `nix-fast-build`, diagrams of the network | No need shown. Nothing installed |
| Ideas for Herdr from wimpysworld | The Herdr trial decides ([ADR-0053](../architecture/decisions/0053-agent-aware-terminal-workspaces-herdr.md)) |

Their scores are not used. They come from other questions and do not say how they were counted.

### Should the idea of this repository change?

Yes, in one point: **from "prepared for every computer" to "small, used and recoverable".** The good setups are not better because they use another language or tool. They have fewer kinds of computers and fewer ways to do one thing. The ideas below are proposals. None is approved.

Numbers were counted on 2026-12-29, without tests unless it says so.

| # | Change | What goes away | Risk | Advice |
| --- | --- | --- | --- | --- |
| 1 | **NixOS with Niri is the main system.** The Linux desktop profile for other systems ends | GNOME code, one profile, one of two desktop updaters | Niri is not complete yet | Do it, in the order of [T-0101](../work/active/T-0101-replace-gnome-with-niri/ticket.md) |
| 2 | **WSL as a computer of the flake** | Most of `ops/system-setup.sh` (757 lines, and 1,797 of tests) and a second lock file | A WSL that does not start | After Niri works ([ADR-0092](../architecture/decisions/0092-nixos-system-configuration-owner.md)) |
| 3 | **No menu for choosing programs.** A profile in Nix says what is installed | Up to 2,000 lines in `ops/lib/selection*.sh`, and their tests | Someone else, or a work computer, may use the choice | Ask the owner first. The largest saving for one person |
| 4 | **One small updater.** Niri needs 253 lines, `ops/update-all.sh` has 2,203 | Much of it, but only after 1 to 3 | It keeps the way back; a careless cut loses that | Later ([T-0099](../work/active/T-0099-refactor-order/ticket.md)). Do not rewrite it before |
| 5 | **Restic in place of our Kopia scripts.** NixOS has a ready module for restic: schedule, a command before, a check after, no sleep during a backup. It has none for Kopia | Perhaps much of the 1,255 lines in `ops/kopia/`. Not the list of folders, the database copies or the restore test | A second tool to learn. On macOS the Home Manager module only gives a command, without a schedule | Not now. [ADR-0033](../architecture/decisions/0033-communication-sync-notes-and-backup.md) chose Kopia. Compare both for one day if our scripts report a false success again, and before the lasting disk is filled |
| 6 | **A Mac only when there is one.** Until then it only has to build | Work on a system that nobody has run | Faults show later | Yes, with the CI job in [T-0046](../work/active/T-0046-macos-first-run-readiness/ticket.md#a-mac-in-ci-2026-12-29) |
| 7 | **Fewer pages.** 34 of 97 decisions still wait for an answer. One that nothing depends on becomes a line in a ticket | Reading time for people and agents | A reason gets lost | Yes, after the 14 days. No new decision record without a real choice |

**Languages: no new one.** Nix says what a computer is, Python decides and handles data, Bash starts programs, and the present languages stay for editor and terminal settings ([ADR-0096](../architecture/decisions/0096-operational-command-implementation-language.md)). Go, Rust, Janet or Nushell would add a language and remove none.

**What must not change:** chezmoi beside Nix with one owner per file, one lock with tested versions, the way back, and asking before something is deleted. Most of the 53 are weaker here.

**Programs and settings worth having.** Most are here already, so the list is short:

| Level | What | Why | State |
| --- | --- | --- | --- |
| P0 | Processor microcode updates on Niri | Security repairs from the maker of the processor | Declared on 2026-12-30, not started yet ([T-0082](../work/active/T-0082-niri-laptop-missing-tools/ticket.md), G45) |
| P1 | `smartd` and `fwupd` on Niri | A warning before a disk fails; firmware repairs, installed by hand | Declared on 2026-12-30 with that module, not started yet (G30) |
| P1 | A list of package changes before a Niri update | You see what changes | Built on 2026-12-30 into `sys-update --upgrade` and `--apply`, not run on the laptop |
| P2 | `nix-diff`, started once with `nix run` | Says **why** two builds differ, when idea 4 or a refactor needs it | Not installed, need not be |
| No | `sops` or agenix, USBGuard, AppArmor, Secure Boot, `rasdaemon`, `comma`, `direnv`, a second Git tool | No need shown, or a way to lock yourself out | Look again when a need appears |

### Tried before, or not as good as it looked

- **The validator's rules as Nix assertions.** Wimpysworld shows the place for it, but our trial of 2026-12-28 missed a program inside another package ([T-0099](../work/active/T-0099-refactor-order/ticket.md#tried-on-2026-12-28-the-rule-stays-in-the-validator)).
- **Home Manager without its manual page** (srid reports 33% less evaluation). Measured here once on the desktop home: 9% less counted work, and no time saved.
- **A fixed start entry for a good version** (EmergentMind). The need is real ([ADR-0063](../architecture/decisions/0063-nixos-recovery-retention.md)), but its script uses a wrong variable, and by our reading the kernel files can still be deleted.

### What none of them has

No setup restores a backup from another computer as an automatic test, and none has a smaller updater that keeps a lock, tested versions and one way back together. Files were searched, not run, so something may have been missed.

## The best documents and files, 2026-12-29

**Which of the 53 should you open first?** These six. The [ratings file](../architecture/decisions/0096-setup-ratings.yaml) names the best files of the others.

| Open | For | Documents | Architecture |
| --- | --- | ---: | ---: |
| ryan4yin/nix-config | Backup, warnings, updates, workarounds | 8 | 77 |
| kclejeune/system | Several computers, safe refactoring | 8 | 70 |
| dustinlyons/nixos-config | A small setup with one check command and Mac checks | 7 | 78 |
| caillou/dotfiles | chezmoi on a Mac, one manual | 8 | 67 |
| natsukium/dotfiles | A new folder is a new computer | 6 | 74 |
| isabelroses/dotfiles | How to write a restore page | 8 | 65 |

Documents are scored from 0 to 10 and architecture from 0 to 100. The order is by use for us, not by points. Six AI readers read all pages, rules and READMEs, and opened only some of the skills for AI tools. The files named here exist. Nothing was run.

**What do the best documents do?** Four things, to use when a page is written or changed anyway:

1. **Show the expected result** below the command. The [restore page of isabelroses](https://github.com/isabelroses/dotfiles/blob/main/docs/src/content/docs/guides/restoring-backups.md) writes `# expect: f`. Our restore page ([T-0080](../work/active/T-0080-backup-and-restore-proof/ticket.md)) should have this form: try, check the free space, restore, compare.
2. **End with what was not tested** (joshsymonds, dc-tec, khaneliman).
3. **Say what looks wrong but is normal** (khaneliman).
4. **Point to one manual** and do not repeat it. The `CLAUDE.md` of caillou has 7 lines.

**What goes wrong in the others?** Pages get old. In about 30 of the 53 the readers found something wrong or out of date, often a file, setting or command that no longer exists. At joshsymonds this is the restore page: a chosen backup cannot be restored with it. Long lists of files kept by hand get old first. This is one more reason for fewer pages here.

## From the owner's books, 2026-12-29

**Do the books show something that the 53 setups did not?** Yes, five things. Most of their other advice is already done here.

The follow-up consulted relevant chapters in 27 indexed texts, including summaries. These are repository findings. The scores do not predict recovery.

| Priority | Finding | Evidence or next step |
| --- | --- | --- |
| P0 | A newer run inherited an earlier scan. Invalid records could pass, even with zero sources. A failed operation could leave a confirmation. | [T-0090](../work/active/T-0090-sys-backup/ticket.md#capture-and-verification) |
| P0 | A weekly audit cannot warn in time for a one-day recovery objective. | [T-0080 S15](../work/active/T-0080-backup-and-restore-proof/ticket.md#capture-evidence-and-monitoring) |
| P1 | Name undecided items before copying. Compare what the plan requires with what Kopia actually saved. | [T-0080 S16 and S17](../work/active/T-0080-backup-and-restore-proof/ticket.md#done-when) |
| P1 | Run the daily tasks on GNOME first, so existing faults can be distinguished from Niri regressions. | [T-0101](../work/active/T-0101-replace-gnome-with-niri/ticket.md#order) |
| P1 after recovery and acceptance | Start with frequently repaired update and rollback decisions. Keep behavioural tests until equivalent fault detection is demonstrated. | [T-0099](../work/active/T-0099-refactor-order/ticket.md) |

**Work in progress, 2026-12-29.** Of the 16 tickets previously marked in progress, only T-0090 was under active implementation. Eleven were blocked, two had a next action ready when capacity allows, and two were deferred. The [work index](../work/index.md#in-progress) keeps separate review and waiting states and names what each ticket needs.

**Evidence still needed.** The private recovery plan, opening the backup independently and measuring the time to usable data belong to [T-0080](../work/active/T-0080-backup-and-restore-proof/ticket.md). A successful test with made-up files cannot close those checks. The [publication hold](../work/active/T-0097-real-computer-acceptance/ticket.md#publication-hold-2026-12-29) applies to the whole unpublished range.

**Already used here.** Reusing the tested build, checking observable behaviour, planting faults, recording existing behaviour before a refactor, measuring memory pressure by group, assigning document owners and keeping a single workaround list.

Keep updates attended so the owner can approve and roll back. Measure workload pressure locally before changing settings. Two indexed texts were third-party summaries and were excluded as primary evidence.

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

More practices to avoid, found on 2026-12-29:

| Practice | Seen in | Why not here |
| --- | --- | --- |
| A backup job that ends well although the backup failed | EmergentMind | It is the fault that S15 repairs |
| Removing every backup lock before each run | budimanjojo | It also removes the lock of a backup that is running |
| "Done" after re-encrypting, although a file failed | rverst | A secret can be lost without a word |
| A backup of keys, not encrypted, inside the repository folder | mitchellh | One wrong `git add` publishes it |
| Merging new versions after a fixed wait, or while ignoring tests | isabelroses, budimanjojo, natsukium | Nobody has seen the new version start |
| A framework of one's own | hlissner, jakehamilton | Everyone who helps must learn it first |

## Keep this page short

Proposed: look at it again on 24 June 2027. Delete each idea whose moment has not come and is no longer likely. An idea that is taken up moves to its ticket or decision record, and its row then only links there.

## Who works as we do, with chezmoi? 2026-12-30

Two of the 53. Both keep fewer jobs beside it than we do.

| | budimanjojo | caillou | Ours |
| --- | --- | --- | --- |
| What chezmoi does | Runs scripts on systems without NixOS | All of a Mac: files and 21 numbered setup scripts | Files on every system |
| What Nix does | NixOS and Home Manager own the files of programs | Nothing | Packages, services, some files |
| How it is applied | One command: Home Manager starts `chezmoi apply` at the end (`modules/.../programs/chezmoi/default.nix`) | One command: `chezmoi apply` runs the scripts in order | Several: system, dotfiles, tools, extensions |
| Tests | None. A bot makes nine of ten commits, and the CI builds | 28 Bats files, 2.7 lines for one line of script | 142 Bats files, 1.26 |
| Lines | 15,000, of them 300 of script | 15,600 | 155,700 |

**What we could take:**

1. **One command, by letting one tool start the other** (budimanjojo). On Niri `sys-update --apply` could apply the dotfiles when nobody changed them. Ours asks before it replaces a file, and that must stay; so only the case without a conflict can run by itself. Not built.
2. **Setup steps as numbered chezmoi scripts** (caillou) instead of steps in our own installers. chezmoi then remembers what ran. Worth a look when `ops/install.sh` gets smaller ([T-0104](../work/active/T-0104-smaller-repository/ticket.md)).
3. **One owner for each file.** On NixOS a program with a Home Manager module can move there, and its chezmoi file goes. We have the rule and the [procedure](../architecture/tool-ownership.md); few files moved.

How the ten best setups do with few tests, and what that costs them, is in [T-0104](../work/active/T-0104-smaller-repository/ticket.md#how-do-the-best-setups-manage-with-few-tests).

## Tools the other setups use, 2026-12-30

**Which tools do they have that we lack, and is any worth adding?** Few. Most of what they share is installed here already. Three are worth a 14-day trial on Niri, and one small pair is worth installing for the day the network fails. Nothing is installed by this page: the owner decides, under the [tool rules](../../.claude/rules/tools.md).

How it was read: three readers searched the Nix files and package lists of all 53 setups, and of dc0d32, which is not one of them. A count means "named in that many setups", not "seen in daily use". Declarations were opened for the ranked rows only. Nothing was run.

| Rank | Job | Tool | Named in | Niri setup among them | Closest here | Advice | Record |
| --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | Play a video file | `mpv` | 14 of 18 desktop setups | Yes | None; files open in Brave | Trial | [ADR-0036](../architecture/decisions/0036-screenshots-media-images-and-pdf.md#open-decisions) |
| 2 | Mount a USB disk when it is plugged in | `udiskie` | 13 of 36 | Yes | `udisks2` and `gvfs` run, and nothing mounts by itself | Trial, if USB disks are used weekly. It runs always, and its notice needs a notification service | [ADR-0047](../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md#open-decisions) |
| 3 | Look at an image | `imv`; runner-up Loupe | 6 and 4 of 18 | Yes | None | Trial, together with `mpv` | ADR-0036 |
| 4 | Find out whether DNS or the route is at fault | `dig`, `mtr` | 11 and 6 of 18 | Does not matter | None: `curl` only says "failed" | Install without a trial: needed rarely, but then `nix run` cannot fetch it | None yet; one row in ADR-0029 if the owner agrees |
| 5 | Notifications, battery warning, power menu | Noctalia shell; small alternative `mako` | 6 of 18 (three on Niri); `mako` about 10 of 36 | Yes | Dux, chosen on 2026-12-30 | Only if Dux fails | [ADR-0013](../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md#open-decisions) |
| 6 | Browse files in a window | Thunar | 9 of 18 | Yes | Double Commander, chosen and not installed on Niri | Install Double Commander first. Thunar only if that is awkward for daily browsing | [ADR-0079](../architecture/decisions/0079-file-managers-by-platform.md#open-decisions) |
| 7 | See what uses the NVIDIA card | `nvtop` | 5 of 18 | Does not matter | `nvidia-smi`, `btop` | Run it once with `nix run`, when the battery time is measured | None needed |
| 8 | See what drains the battery | `powertop` | 4 of 18 | Does not matter | None | The same: `nix run`, and never its automatic tuning | None needed |
| 9 | Record the screen | `wf-recorder` | 16 of 36 | Yes | OBS Studio, chosen and not installed | `nix run` when needed | ADR-0036 |
| 10 | Monitor layout when docking | `kanshi` | 7 of 36 | Yes | The local monitor file of Niri | Only if a dock gives a wrong layout | None needed |
| 11 | Annotate a screenshot | `satty` | 2 of 18 | Yes, both | Flameshot, chosen and not installed | Only if Flameshot fails on Niri | [ADR-0057](../architecture/decisions/0057-wayland-screenshots-and-image-editing.md) |
| 12 | Trusted HTTPS for local sites | `mkcert` | 2 of 18 dotfile setups | Does not matter | None | Only for a real need: it adds a root certificate, so it needs the full safety check | None yet |

### Counted in full, 2026-12-30

Six more readers listed all software of 52 setups: the 53 without yadm and bashdot, which are tools, and with dc0d32. A count is the number of setups whose files name the tool. It is an upper bound: comments count too, and short names are counted too often. Use it to rank, not to prove. [ADR-0098](../architecture/decisions/0098-tools-taken-from-other-public-setups.md) proposes what to take.

| Job | Named in, of 52 | Here |
| --- | --- | --- |
| Video player | `mpv` 28, VLC 17 | None on Niri |
| Image viewer | `feh` 9, `imv` 8, Loupe 6 | None on Niri |
| USB disks | `udiskie` 15 | `udisks2`, by hand |
| Screenshot capture | `slurp` 26, `grim` 25 | Niri's own |
| Screenshot annotation | `swappy` 12, `satty` 7, Flameshot 3 | None on Niri; Flameshot elsewhere |
| Screen recording | OBS Studio 18, `wf-recorder` 15 | None on Niri |
| Clipboard history | `cliphist` 12 | Vicinae |
| Bar and notifications | waybar 21, `dunst` 12, `mako` 10, Noctalia 9, `swaync` 8 | Dux trial |
| Lock | `swaylock` 18, hyprlock 11 | `swaylock` |
| Launcher | rofi 16, fuzzel 14, Vicinae 8 | Vicinae |
| File manager | `yazi` 24, Thunar 10, Nautilus 8, Dolphin 8 | `yazi`; no window on Niri |
| Monitor layout | `kanshi` 6, `wdisplays` 5 | Niri's local file |
| Sound, Bluetooth, network windows | `pavucontrol` 19, blueman 13, `nm-applet` 12 | `pavucontrol` |
| Terminal | kitty 33, Ghostty 21 | Ghostty |
| Browser | Firefox 32, Brave 11 | Brave |
| System monitor | `btop` 27, `bottom` 24 | `btop` |
| Network diagnosis | `nmap` 14, `mtr` 12 | None |
| Virtual machines | virt-manager 22 | None |
| Per-folder environments | `direnv` 37 | Refused before; `mise` does it |
| Notes | Obsidian 20 | Obsidian |
| AI in the terminal | Claude Code 21, Codex 18 | Both |

### Mouse speed, 2026-12-30

Searched in all 53. Touchpad-only settings and commented lines are left out.

| Way | Who | Notes |
| --- | --- | --- |
| No acceleration: profile `flat` for the mouse | About a dozen, among them donovanglover, EmergentMind and khaneliman on Niri | The most common choice. The pointer moves the same distance at any hand speed. The three on Niri set no speed |
| Acceleration: `adaptive` | kclejeune, MatthiasBenaets | This is also what Niri does without a setting, so what we have now |
| Speed on top | nmasur `1.15`, redyf `-0.4`, TheMaxMur `0.3` on Sway | No common value: it depends on the mouse and the screen |
| DPI in the mouse, through `ratbagd` and Piper | donovanglover, EmergentMind, Frost-Phoenix, khaneliman, nmasur | Mostly Logitech. Its device list has no Viper V3 Pro |
| Razer mice, through `openrazer` | donovanglover, EmergentMind, hlissner | Version 3.12.4 in our pin lists the Viper V3 Pro, by cable and wireless. It adds a kernel module |

**For this laptop:** first try `flat` in the local file `~/.config/niri/outputs.local.kdl`; `niri validate` accepts it there. When the owner likes a value, it moves to `config.kdl`. `openrazer` only when the DPI has to be changed on Linux.

### WSL2, 2026-12-30

Searched in all 53. Nine set up WSL; for two more it is only a mention.

| Way | Who | First installation |
| --- | --- | --- |
| NixOS-WSL as a normal computer of the flake | dc-tec, erictossell, fufexan, khaneliman, natsukium, nmasur | natsukium and nmasur write it down: import the official `nixos.wsl`, then one `sudo nixos-rebuild switch --flake github:…#host` |
| The same, and an image of their own | mitchellh | `make wsl` on Linux, then `wsl --import` on Windows. The complete system is in the file. He changes the system outside WSL and imports it again |
| Another distribution with Home Manager only | wimpysworld | Not read |
| Dotfiles only | rverst | Not read |

**For us:** we import the same official image, but then `ops/system-setup.sh` changes the stock `/etc/nixos`, and Home Manager is applied apart from it. None of the seven does that. The gain is in the flake computer, not in an image of our own: an image saves time only at the first installation, gets old, and replacing the distribution deletes what is in it. The owner [chose the flake](../work/active/T-0029-nixos-system-ownership/ticket.md#owner-decision-2026-12-30) on 2026-12-30.

**The strongest four for WSL**, by how much of their code is about it:

| Setup | Worth reading for | Not for us |
| --- | --- | --- |
| khaneliman | A WSL profile that switches off what Windows does already, `wsl-open`, paste from Windows in Neovim | Its Git password helper: we use SSH |
| nmasur | A short WSL profile, and a note to turn off the generated `resolv.conf` when a VPN breaks | `interop.includePath = false`: our copy and link commands need Windows programs on `PATH` |
| mitchellh | One function for every computer, and a check that evaluates the WSL system | His own image, for now |
| natsukium | The installation in writing, and the graphics card in containers | |

dc-tec, erictossell and fufexan only switch WSL on. NixOS-WSL itself offers more than they use: a bridge to the SSH agent of Windows, the Windows graphics driver and USB devices.

Outside the 53, two more were read on 2026-12-30. user3301 applies its full WSL system, plus a clone of its repository, straight from GitHub. Its CI evaluates that system for `master` and for pull requests. tskovlund replaces `dbus-broker`, which made updates hang on WSL. Their two repairs are in [the plan](../work/active/T-0029-nixos-system-ownership/wsl-plan.md#phase-3-trial-on-a-copy).

**Tried here on 2026-12-30**, in a copy of this repository: a `wsl-nixos` system with our existing modules builds with NixOS-WSL `b0fdca8b` and with release 2611.7.3, also with the SSH bridge and the `sudo` password on. With release 2605.7.2 it stops at an assertion about `boot.bootspec.enable`. It was not started: that needs a Windows computer. What follows from it is in [ADR-0092](../architecture/decisions/0092-nixos-system-configuration-owner.md#what-the-wsl-move-must-include).

### Which record owns each kind of tool, 2026-12-30

The owner supplied a second inventory on 2026-12-30, made by another AI reader: 1,350 names in 27 categories across the 53 setups, with a link for each. It searched selected files and ran nothing, and its counts are lower than those above because it counted in another way (`mpv` 23 against 28). It stays outside the repository. Compared with the decision records, two jobs had no owner, and both got a record:

| Category in that inventory | Most named | Record |
| --- | --- | --- |
| Nix, provisioning, packages | Nix, `direnv`, Home Manager, `nh` | ADR-0014, 0065, 0075, 0076 |
| Compositors and desktops | Hyprland 22, Niri 13 | ADR-0012 |
| Shells, bars, launchers | waybar 17, rofi 14, Noctalia 9, Vicinae 7 | ADR-0013, 0048, 0027 |
| Login | greetd 13 | ADR-0041 |
| Locking, idle, display, night light | hypridle 12, `swaylock` 11, `kanshi` 5 | ADR-0047 |
| Portals, keyring, input | wl-clipboard 21, polkit 10 | ADR-0047, 0080, 0027 |
| Files, disks, archives, transfer | `yazi` 19, Syncthing 14, `udiskie` 10, Thunar 8 | ADR-0079, 0028, 0055, 0056, 0061, 0098 |
| Images, screenshots, recording | `grim` 14, `slurp` 14, OBS 13 | ADR-0036, 0057 |
| Audio, video, media | `mpv` 23, VLC 12, `pavucontrol` 9 | ADR-0036, 0047, 0098 |
| Browsers | Firefox 28, Brave 11 | ADR-0022 |
| Communication, documents | Obsidian 16, Discord 15, `zathura` 11 | ADR-0033, 0058, 0071 |
| Terminals, multiplexers, shells | tmux 29, kitty 26, Ghostty 19 | ADR-0025, 0017, 0053 |
| Command-line search and data | ripgrep 30, `bat` 27, `fzf` 25 | ADR-0014, 0055 |
| Editors | Neovim 24, VS Code 16 | ADR-0026 |
| Git | `gh` 18, lazygit 17, `jujutsu` 10 | ADR-0031, 0005, 0009 |
| Languages and runtimes | Python, Node.js, Rust | ADR-0031 |
| Containers and local services | Docker 13, Podman 11 | ADR-0030, 0003 |
| AI assistants | Claude Code 19, Codex 11 | ADR-0032, 0006 |
| Monitoring and diagnostics | `btop` 16, `htop` 12, `fwupd` 9 | ADR-0037, 0064, 0069 |
| **Power and battery** | UPower 8, TLP 7, `power-profiles-daemon` 5 | **New: [ADR-0099](../architecture/decisions/0099-laptop-power-and-battery.md)** |
| Networking and remote access | OpenSSH 37, Tailscale 19 | ADR-0029, 0004, 0098 |
| Backup, encryption, secrets | GnuPG 28, SOPS 15, `restic` 8 | ADR-0086, 0033, 0023, 0038 |
| Testing and CI | GitHub Actions 34, `statix` 9 | ADR-0094, 0066, 0005 |
| macOS utilities | Hammerspoon 5 | ADR-0027, 0021, 0040 |
| **Printing and scanning** | Each tool in one setup | **New: [ADR-0100](../architecture/decisions/0100-printing-and-scanning.md)** |
| Fonts and appearance | Nerd Fonts 6 | ADR-0025 for the font; no record for themes, on purpose |
| Virtual machines | virt-manager 6 | None: no job named; tests use Nix guests |
| Gaming and creative work | Steam 16 | None: no job named |
| Security and network analysis | Each tool in one setup | None: no job named |

The table splits two of the 27 categories: login from locking, and virtual machines from containers.

**How far it was checked:** a script compared the 198 tools that at least 6 setups name with the Nix files, dotfiles and documents here. 33 of them were found in none of these by name. Most are helpers, or have another tool here that does the job. A few have no named job here: Signal, Thunderbird, Spotify, KDE Connect, `git-lfs`, Ollama and `cloudflared`. The rarer tools and the 458 unclassified names were then read by name as well. The linked source files were opened only where a claim here rests on them.

**Rarer tools worth remembering:** `nix-tree` (why is a package in the system), `wev` (what a key sends), `scrcpy` (a phone's screen) and `libva-utils` (is video accelerated), each once with `nix run`. `wl-clip-persist` or `sway-audio-idle-inhibit` only if the clipboard is lost when an app closes, or the screen locks during a video.

**A working setup close to ours:** joshsymonds runs Niri with Dux, there called DankMaterialShell, on a main developer machine with an NVIDIA card. Its [Niri file](https://github.com/joshsymonds/nix-config/blob/09534e1f3927e22a9f4f154fe605864bd9cc6fe6/home-manager/niri/default.nix) is the first place to look when the Dux trial has a problem.

A record is written when a job exists here, not because other setups have a tool. The last three get one when the owner names a job.

**Replacements: none.** No tool of theirs does a job better than the one here by enough to change it. Looked at and kept: `btop` (they use `htop` or `bottom`), `dust` (they use `ncdu`), `xh` (`httpie`), ripgrep (`ag`), Vicinae's clipboard history (`cliphist`), Soteria (other polkit agents), `swaylock` and `swayidle` (hypridle), power-profiles-daemon (TLP, auto-cpufreq: these fight it).

**Not taken:** `nix-index` with a ready database (a second source of packages, and close to `comma`, which was refused), `moreutils` (its `parallel` collides with ours), `trash-cli`, `bandwhich`, `swayosd`, `gammastep`, `blueman` and `nm-applet` (need a tray; Dux and the terminal tools cover them), `zathura` (Brave opens PDFs), and on macOS Hammerspoon, yabai and Alfred (AeroSpace and Raycast cover them).

**Already here, and the most common there:** ripgrep, fd, fzf, bat, eza, zoxide, atuin, yazi, jq, lazygit, delta, difftastic, gh, `nh`, `nvd`, nix-output-monitor, `btop`, upower, pavucontrol, brightnessctl, playerctl, udisks2, gvfs, power-profiles-daemon, `swaylock`, wl-clipboard, fwupd, smartd, zram, Tailscale, Docker.

**Decided before and never installed:** IINA, the macOS video player of ADR-0036.

## First installation, 2026-12-30

**How do the others get from a blank disk to a usable computer, and what shortens ours?** One reader read the installation notes and scripts of 16 of the higher-ranked setups; nothing was run, and four claims were checked by hand. Each setup's steps and best idea are in the `first_install` field of the [ratings file](../architecture/decisions/0096-setup-ratings.yaml).

| Of the 16 | Count |
| --- | ---: |
| Declarative partitions (`disko`) in the written installation | 6 |
| One command from another computer (`nixos-anywhere` or the like) | 5 |
| An installer script or ISO of their own | 9 |
| A second manual stage after the installation | 9 |
| A list of what is still left to do: computed from the computer 2, written or partial 3 | 5 |
| Installation without network | 0 |

**Where we stand.** Ours is the only one that installs without network. Like nine of them we have a second stage, `niri-setup`. Unlike caillou and natsukium, nothing tells us afterwards what is still open.

| Rank | Idea | Who | For us |
| --- | --- | --- | --- |
| 1 | A list of what is left by hand, computed from the computer each time | caillou, natsukium | Take it, small: step 1 of [T-0106](../work/active/T-0106-niri-user-setup-automation/ticket.md). The checks exist |
| 2 | One script that can be run again and does partitions, installation, keys and the user's files | wimpysworld | We have the script. What is left is the second stage; T-0106 names the moment to fold it in |
| 3 | The host key is made before the installation, so secrets open at the first start | srid, EmergentMind, wimpysworld | Not now: we have no secret for a system service (gap G41). It is the way to take when one comes |
| 4 | The installer runs straight from GitHub, nothing is cloned | nmasur, dustinlyons | No: it needs the network, and ours works without |
| 5 | Ready-built packages are fetched and not built | wimpysworld, mitchellh | Our ISO carries them already. For updates this is [ADR-0075](../architecture/decisions/0075-nix-binary-caches-and-trust.md) |

Do not copy: a known root password in between (mitchellh, hlissner), users without a password at the first login (dustinlyons), and a report that always exits with success (caillou).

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
