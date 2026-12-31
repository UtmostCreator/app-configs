---
documentation:
  schema_version: 1
  id: T-0097
  kind: ticket
  status: in_progress
  summary: "Install, update, power cut, rollback and clean-up tested in virtual machines, and what they promise"
  relations:
    related: [T-0032, T-0080, T-0090, T-0096, T-0101]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0097: Does it safely set up, update and repair a real computer?

Status: in_progress (checked on 2026-12-30, was open). [Generation 6](../T-0082-niri-laptop-missing-tools/evidence/niri-boot-2026-12-31.md#generation-6-after-restart) booted successfully. The supervised update and rollback sequence, independent restore and 14 days of normal use remain open.

The Bash tests use stubs. They cannot show what is on the disk after a power cut. `mise run test:guests` runs the real scripts in five virtual machines without a network. A sixth part, `backup`, tests the Kopia commands and is described in [T-0090](../T-0090-sys-backup/ticket.md#tried-with-the-kopia-commands-2026-12-25).

## Finish line

The owner, 2026-12-26: "we have to find a stopping point", "cut down on development and focus on actual system use".
Until these are done, new work follows [Finish and use it before you build more](../../../../.claude/rules/project.md#finish-and-use-it-before-you-build-more).
The order comes from outside reviews that the owner asked to follow. The owner, 2026-12-26: "Freeze feature development for 14 days".

| Step | Done when | Who |
| --- | --- | --- |
| 1. Finish the current repairs | The last review has no fault that holds up a release, every check passed on one exact commit, and that commit is on local `main`. **Passed for the earlier revision only** on 2026-12-26 at `045aaf97`: 2,721 tests and six virtual machines passed. Speed was not judged, because the computer was busy | Agent |
| 2. Real backup | Two folders from the first copy were compared on 2026-12-26. Still required before installation per [T-0101](../T-0101-replace-gnome-with-niri/ticket.md#order) are the full scope, second copy and independent recovery in [T-0080](../T-0080-backup-and-restore-proof/ticket.md) | Owner: other folders and a lasting disk |
| 3. Real Linux computer | With the owner present: update, restart, normal work, rollback, update again. Results are written here | Owner and agent |
| 4. Use it | 14 days of normal use without new features, and all five results below are met | Owner |
| 5. Maintenance | Security updates, repairs and removals only. Each new idea needs the three answers | Everyone |

The owner, 2026-12-26: "Create an off-device backup before further major restructuring" and "Do not add new features to either repository yet."

**On which computer?** The owner chose Niri on 2026-12-30 ([T-0105, answer 21](../../archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). Its updater is the one that needs to pass steps 3 and 4.

**When they start (owner, 2026-12-31):** "i need quite days for this and when system if fully running and setup not mid way while it is not setup p;ointless to test sth that is not ready". So the 14 days have not started. They start on a day the owner names, when the Niri system is fully set up and no set-up work is under way. This replaces "running" for answer 21 in [T-0105](../../archive/2026/T-0105-owner-questions/ticket.md).

The 14 days count when all of these are true:

- [ ] No file of yours was replaced unexpectedly.
- [ ] Every update worked, and one rollback.
- [ ] One backup and one restore worked in this time. Record the recovery point and the time to usable data. Open the restored application state and check access privately. Keep only the result here.
- [ ] No command said that it worked when it had not.
- [ ] No new critical fault. If one is found, repair it and start the 14 days again. A small or cosmetic fault does not restart them.

macOS and WSL2 are not needed for this line. Until they are checked, say "not checked", never "works".

### Publication hold (2026-12-29)

The owner requested that all publication wait for [T-0090](../T-0090-sys-backup/ticket.md) P0 repairs, independent recovery and this finish line. Keep the audit and Git guard local. A separate branch at the audit commit would publish its ancestors too.

Before publication, review the entire unpublished range against the current remote tip, scan its history for secrets and private backup settings, and run the required checks on the exact clean commit to publish. Stop on divergence, a finding, a changed revision or an incomplete check. A local installer can use the reviewed revision from an offline bundle under [T-0101](../T-0101-replace-gnome-with-niri/ticket.md#order).

### Why there were so many repairs

Measured on 2026-12-26 over the 1,355 commits of `main`: 348 are repairs, which is 26%. The 67% that a review named was one 36-hour sprint of repairs and test work, not the whole history. But the repairs are not spread evenly, and that shows what went wrong.

| Finding | Number |
| --- | --- |
| Repairs made in only two weeks (9 to 15 November, 21 to 27 December), when old scripts were searched for faults | 239 of 348 |
| Repairs on one day, 14 November | 112 |
| Shell lines in May, with no Bats test at all | 7,700 |
| Shell lines now, and lines of Bats tests | 22,300 and 41,400 |
| Repaired code that was more than 30 days old | 151 of 289 |
| Repaired code that was itself written by a repair | 82 of 289 |
| Repaired code that was less than one day old | 71 of 289 |

289 is the number of repairs that changed an existing line of code. The older change is the one that wrote most of the replaced lines, so it is a good guess and no proof.

The causes, sorted by the titles of the repairs. A title fits one group only, so the numbers are rough:

| Pattern | About | Why it kept coming back | What stops it |
| --- | --- | --- | --- |
| Works here, not on another system | 63 | One script for Linux, NixOS, WSL2 and macOS, tried on one of them | Let Nix choose per system. Say "not checked" for the others |
| Says "done" or "nothing found" after a failed command | 61 | Bash goes on after an error, and an empty answer looks like a good one | The check for it in `test-hygiene.bats`. Less Bash |
| Replaces, deletes or cannot undo something of yours | 54 | Whose file it is was not decided first. Then each review found the next gap | Write down the limits before the code |
| Another program changed, or was set up twice | 43 | Many tools, and two owners for one file | One owner for each file, fewer tools |
| Unclear or wrong message | 33 | Wording was judged only afterwards | The [output rule](../../../../.claude/rules/output.md) |
| The tests or CI themselves | 24 | The test runner grew into a program of its own | It is finished: change it only for a real failure |
| Stops or finds the wrong session or program | 21 | Looked for by a part of the name | Exact name or process id |
| Options and special characters | 12 | Written by hand in each script | `arg-contract.bats` |
| Not clear from the title | 37 | | |

In one sentence: a lot of Bash was written quickly and without tests, it did work that Nix, Home Manager and chezmoi can do, and it was searched for faults only months later, all at once. Each search ended when nobody found more, not at a limit that was set before. Only about 16 of the 348 texts name a fault that was met in use. So most repairs prevented a fault that nobody had seen yet, some of them serious.

### What happens to each piece of advice

"Later" means after step 4, one at a time, and with a new yes from the owner. No ticket is opened for it before that.

| Advice | Result |
| --- | --- |
| Finish the ownership and test box reviews, check one exact commit, land it | **Now**, step 1 |
| Keep an independent copy of the candidate | **Now**: a bundle exists, but on the same disk. Step 2 solves it |
| Real encrypted backup, restore, second copy | **Now**, step 2 |
| Supervised update, restart and rollback | **Now**, step 3 |
| Note wrongly labelled commits, do not rewrite history | **Done** in [T-0096](../T-0096-critical-script-faults/ticket.md#commits-with-a-wrong-or-missing-label) |
| Stop open-ended searches, new tools, more test framework, and treating each small fault or slow test as a blocker | **Done**: now a rule |
| Decide the limits of risky code before writing it | **Done**: now a rule |
| Move the project scripts out | **Done**: published as [multi-repo-setup](https://github.com/utmostcreator/multi-repo-setup) after its whole history was searched for private data. Nix installs a fixed version, so nobody has to clone it |
| Remove `repo-stats.sh` | **Done**: nothing called it. RestSift and scc cover what was used |
| Separate the temporary Niri parts from those in daily use, with a condition for removal | **Done** in [T-0032](../T-0032-niri-trial-session/ticket.md#everything-that-belongs-to-the-trial) |
| Free the Kopia check and `install-claude` from the Niri host | **Done** |
| Describe each whole NixOS system in this repository | **Later**, first in line: [ADR-0092](../../../architecture/decisions/0092-nixos-system-configuration-owner.md), approved on 2026-12-30: WSL first, on an exported copy |
| Replace the text parser in `validate-config.sh` by checks in Nix | **Later**: removes 500 to 600 lines (estimate). Keep the check for files that both chezmoi and Home Manager write. See [T-0096](../T-0096-critical-script-faults/ticket.md#left-for-later-does-not-hold-up-a-release) |
| Remove tests that only repeat a setting | **Later**, one by one, each with the owner's yes ([ADR-0094](../../../architecture/decisions/0094-how-much-to-check-and-test.md), proposed) |
| Simplify the package comparison | **Later**: 500 to 1,000 lines (estimate). Trying `nh` is part of it, not a task of its own |
| Check macOS and WSL2 on real systems | **Later**. The [Mac build](https://github.com/UtmostCreator/app-configs/actions/runs/52901045762/job/163775645971) passed. Real Mac activation and a NixOS-WSL trial are open. |
| A ready-made WSL image from Nix | **Later**, only if it replaces code in `bootstrap.ps1`. Needs a new decision record |
| One list of computers that also makes the test list | **Later**, together with ADR-0092: extend `nix/vars/default.nix`, no second list |
| Package commands with `writeShellApplication` | **Later**, only for a command that failed because a program was missing |
| Stable base with some newer tools | **Later**, only after an update of the base breaks something |
| Report known vulnerabilities in packages | **Later**, one report on demand |
| Fast, selective CI checks | **Later**, only if waiting for CI is a real problem |
| More planted-fault tests, dashboards and reports, ARM64 | **Not doing** without a real event |
| Rewrite all Bash, own package manager or Nix parser, flake-parts for its own sake, automatic system upgrades, Terraform, Kubernetes, more small repositories, a framework for every system | **Not doing** |

## What must hold after a power cut

These are the promises. A disk step that keeps none of them does not belong in the scripts.

| ID | Promise | How it is kept |
| --- | --- | --- |
| G1 | Before the first change, the way back is on the disk: the copies of your files, the old pins and the record of the run | `sys-update` waits for the disk before it writes the new pins |
| G2 | The version from before the update can always be started again | It stays pinned. During the switch, Nix waits for the disk with each new store path (`fsync-store-paths`), so its list of programs cannot be left empty |
| G3 | The Git repository stays whole. The last commit is there or not there, never half | `core.fsync=added,reference` (new objects, the index and branches) for the pull and the commits that `sys-update` makes |
| G3b | Git's own lock files from before a power cut never stop an update halfway | `sys-update` refuses before any change, names them and prints the command. It never removes them: a Git that is running may need them |
| G4 | A commit of new pins says that they are active | Wait for the disk before the commit |
| G5 | "Updated" is still true after a restart | Wait for the disk before the last message |
| G6 | One update at a time, but no lock for ever | A lock is taken over only when it has the id of an earlier start of the computer. Its date is never used, because a clock can jump. In every other case `sys-update` refuses and prints the command |
| G7 | A repair that was interrupted can be repeated | The record says "started" until the rollback has ended |
| G8 | Your own files keep their content and permissions | Checked in every scenario |

Order of an update: build, copy and record (G1), new pins and dotfiles, switch (G2), commit (G3, G4), other tools, "updated" (G5).

## Not promised

- A disk that says "written" when it is not.
- A user that Nix does not trust, on a computer where the system does not set `fsync-store-paths`: Nix ignores it from that user, so G2 has a gap of some seconds in the switch. `sys-update` then names the damaged list and prints the commands that repair it. On NixOS `sys-setup --apply` sets it for the whole system.
- A file that `git pull` was writing. The next update sees a change and refuses.
- That every moment is safe. The power is cut at the points below and nowhere else.

## Scenarios

| Machine | Scenario |
| --- | --- |
| all | The machine itself: files are on a real disk, the host cannot be written, there is no network, and a file that was not written to the disk is lost in the power cut |
| all | A first install, with a copy of a file it replaces |
| update | Update, rollback, update again |
| update | An activation that fails, at two points, then a rollback |
| update | Clean-up of old versions, with a power cut before the store files go; protected versions stay, and a rollback works after it |
| interruption | An update that is stopped by a signal, at two points, while a second one is refused; the next one finishes the work |
| interruption | A power cut right after "updated" |
| interruption | A power cut at two points of the switch, then a rollback, then an update |
| recovery | A power cut right after the commit; if the commit is not there, `sys-update` says that the change is from an update that did not finish, and names the rollback |
| recovery | A power cut in a rollback, and again in the next one; the third finishes |
| recovery | A full disk before the update, and in the switch |
| recovery | A damaged list of programs, repaired with the printed commands |
| system | `sys-setup`: the report changes nothing. A configuration that does not build, or an import in the wrong place, puts every file back |
| system | `sudo sys-setup --apply`: the settings are active, and a second run changes no file and no system |
| system | Trust on request: a download without a known signature is refused, works with `TRUST_USER=1`, and `TRUST_USER=0` takes the right back |
| system | A desktop flake that loads the file of the version before: upgraded, your values stay, later choices count, `flake.nix` unchanged. The rebuild is left out |
| system | Three other shapes of `flake.nix`: unchanged, and Nix shows that our module is loaded. A system that does not use `configuration.nix`: stop, and change nothing |
| system | The Nix daemon waits for the disk, also for a user who is not trusted |
| system-recovery | Your own values win and are named. A rollback brings the earlier system back |
| system-recovery | A power cut right after the new system was recorded, while `sys-setup` still runs; the next run finishes the work |

After each one the test compares the active program, the managed file, the pins, the Git repository, every file of the installed programs with what Nix recorded, and the user's own files.

Result on 2026-12-25: all scenarios passed. `system` and `system-recovery` ran on the final files. `update`, `interruption` and `recovery` ran before the last changes to `sys-setup`, which they do not use; the updater did not change after them. A power cut can hit another moment the next time, so one pass is evidence and no proof.

On 2026-12-31 all ten `update` scenarios passed after the guest saved its verification records to disk before the simulated power loss. [T-0079](../T-0079-safe-rollback-generations/ticket.md#interrupted-home-manager-cleanup-on-2026-12-31) records the first failure, retained versions and successful rollback. This run did not repeat the other guest groups.

## What is not the real thing

- The machine has its own small `nix/flake.nix` with a few packages. The flake check proves that the real profiles build.
- `nix store optimise` is left out, and the clean-up deletes only store files that the machine made itself. Nix still decides what is unused. The reason: the machine sees the store of the host, read-only.
- After a commit, a small wrapper around the real Git waits, so that the power can be cut at that moment.
- The `system` machines have no boot loader: QEMU starts the kernel. After a power cut they start with their first system again, and not with the newest one.
- The virtual disk keeps what the guest was told is written. A power cut stops the machine at once; it is no shutdown.

## Found so far, 2026-12-24

| Fault | Before | Now |
| --- | --- | --- |
| Power cut in or shortly after an update | The copies of your files, the run record and the last commit were empty files, and the lock refused every later update | G1, G3, G5, G6 |
| Power cut within seconds of the switch | Nix's list of programs was empty. Neither a rollback nor an update could repair it | G2 |
| Power cut in a Git commit | Git's lock files stayed. The next update switched the programs and could then not commit the pins | G3b |

## Still open

Isolated tests on 2026-12-31 found three issues that affect Niri installation.

- Use a version with the [project report repairs](../T-0090-sys-backup/ticket.md#git-check-rules). An older copy can report a clean project after a failed Git query.
- The [USB identity check](../T-0102-usb-write-summary/ticket.md#failed-identity-query-on-2026-12-31) now rejects failed queries and partial disk listings. Verify the summary at the next approved write.
- Use a kit with the [corrected partition check](../T-0032-niri-trial-session/ticket.md#failed-partition-scan-on-2026-12-31). Older bundles still contain the unsafe second scan.

The [standalone updater](../T-0098-most-repaired-scripts-review/ticket.md#rollback-without-jq-on-2026-12-31) now refuses to restore unvalidated JSON files. [Niri rollback](../../../../nix/hosts/linux-niri/maintenance.sh) selects a boot entry for the next start and does not restore those files.

The owner accepted the `sys-setup` rewrite and the protection against power cuts on 2026-12-25 as implemented and tested on this kind of computer, **not** as proven in daily use. Before anything is switched on for real:

- Measure how much longer a whole, usual update takes with `fsync-store-paths` (P1).
- Have a backup that was restored and compared ([T-0080](../T-0080-backup-and-restore-proof/ticket.md)). NixOS and WSL2 come after it, macOS later.

Reopened on 2026-12-25: a full disk while `sys-setup` puts files back, and settings that the caller exported, were never part of these scenarios. See [T-0096](../T-0096-critical-script-faults/ticket.md#reopened-on-2026-12-25-safety).

Also open:

- `sys-setup --apply` on NixOS-WSL, and a real rebuild of a flake in `/etc/nixos`.
- macOS and WSL2.
- Uninstall, and restoring the copies of your files.
- A second install in the same machine: it must change nothing that it does not name.
- `sys-readiness` does not say which version is running, which one was started, which one is configured and which one was last verified. These are four facts, and each can be "not known".

**Compatibility versions, 2026-12-31.** The [Linux flake check](../../../../nix/tests/linux-config.nix)
now checks the evaluated system and Home Manager versions for both Niri
layouts (26.11 for each) and WSL (26.05 and 24.11 respectively). These
versions protect existing data across updates. Review any migration before
changing them. In an isolated fixture the original values passed and changing
each of the six values separately to 25.05 failed the corresponding assertion.

## Checks from closed tickets

Moved here on 2026-12-26, so that one ticket holds everything that needs a real Linux computer.

- [ ] Before step 3: record the host profile with `sys-install --host linux-desktop`. Today `bash ops/detect-host.sh --source` prints `default` on the main PC (H17, [T-0044](../../archive/2026/T-0044-remember-linux-host/ticket.md), [T-0057](../../archive/2026/T-0057-tailscale-desktop-only/ticket.md)).
- [ ] Step 3: a watched `sys-update --apply`, then its rollback ([T-0010](../../archive/2026/T-0010-update-lifecycle/ticket.md)).
- [ ] After step 3: the record of what was applied exists, and `sys-update --selection-diff` reads it ([T-0043](../../archive/2026/T-0043-selection-diff/ticket.md)).
- [ ] Later: one install on an empty, throw-away machine (H10, [T-0071](../../archive/2026/T-0071-reproducible-bootstrap/ticket.md)).
- [ ] Only on a work computer that once had Tailscale from this repository: the owner steps in [T-0057](../../archive/2026/T-0057-tailscale-desktop-only/ticket.md).
