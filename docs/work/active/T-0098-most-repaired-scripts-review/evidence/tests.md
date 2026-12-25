---
documentation:
  schema_version: 1
  id: DOC-0162
  kind: evidence
  status: recorded
  summary: "The 157 of 832 tests that need work, with the fault that was tried and the repair"
  relations:
    related: [T-0098]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Tests that need work

State before the repairs of 2026-12-25; what was done and what was left is in [the ticket](../ticket.md#repairs-to-the-tests). Lines are those of commit `e8170cd7`. "Planted" means the fault was put in a copy of the script and the test was run.

| Word | Meaning |
| --- | --- |
| weak | A fault it should notice gets past it |
| misleading | The title promises more than the test checks |
| fragile | It can fail, or do harm, for a reason outside the script |
| duplicate | Another test notices the same faults |

## Settings of the caller: 29 tests, one repair per file

These tests fail or change when the person who starts them has exported one of the settings of the scripts. Repair: clear those settings in the set-up of each file.

| File | Lines |
| --- | --- |
| update-all-recovery.bats | 136, 153, 168 |
| update-all-rollback.bats | 563, 571, 581, 590, 599, 764 |
| system-setup.bats | 145, 158, 269, 279, 696, 761, 778, 798, 858, 870, 917, 937, 969, 987, 998, 1330, 1392, 1408, 1420, 1503 |

## update-all-state.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 161 | weak | Fault: removed the `exit 1` in meta_failed (line 310). Test still passes: the same unwritable folder makes the flake.lock backup fail, and that stops the run after 9 ignored record errors and a GC root. Repair (tried: fails with the fault, passes without): also check that the log holds no `^nix-store` call. |
| 204 | misleading | Title says atomic. Fault: last-run is written directly, without temporary file and rename: passes. Only a leftover temporary file is checked. Repair: hard-link last-run before a second update and check that the link keeps the old text (not tried), or drop the word. |
| 304 | misleading | Title says no started record; only last-run is checked. Fault: status=started is written at the beginning of the snapshot: passes. Low harm. Repair: check the .meta for ^status=started, or say 'no last-run pointer' in the title. |
| 453 | misleading | Title says then checked. Fault: the updater no longer runs --check: passes, because the test runs --check itself. S46b (line 478) does catch it. Repair: drop 'then checked' from the title. |
| 478 | misleading | Title says how to repair it. Fault: '(run: bash ops/install-git-hooks.sh)' removed from the warning: passes. Repair (tried, passes on the good script): include that text in the assertion. |
| 486 | fragile | Fails when the caller has GIT_CONFIG_PARAMETERS or GIT_CONFIG_COUNT with core.hooksPath (for example a run below `git -c core.hooksPath=...`): the refusing hook is skipped and the update commits. Repair: unset both in ops/run-bats.sh:92 and in the script, see row 5 of the ticket. Either one makes it pass (tried). |
| 508 | duplicate | Same update, same status line as reexec S26 (line 85), which also checks exit 0; also in line 626. Fault: status verify-skipped not recorded: all three fail. Costs 10 ms, so no hurry; a person decides. |
| 645 | weak | Passes when the script is only `exit 0`. Repair (tried, passes on the good script): first check that the output contains 'Report only'. |
| 659 | weak | Two faults pass. (1) The write to the disk before the first change (line 1626) removed: the sync of snapshot-home.sh, made before last-run exists, satisfies the pattern. (2) Only $HOME is written, not the state folder, repository and /nix/store: the sync stub ignores its arguments. Repair (tried, both faults now fail): the stub also logs whether last-run exists and the number of paths. |
| 719 | fragile | Fails when the caller has GIT_CONFIG_PARAMETERS or GIT_CONFIG_COUNT with core.hooksPath: its post-commit hook never runs. Same cause and repair as line 486 (tried). |
| 801 | weak | Passes with `exit 0`, and with the whole Git lock check switched off (line 1037): the sleep stub also answers the 1-second sleep of the progress line and removes index.lock there. Repair (tried: fails without the check and without the wait): remove the lock only for `sleep 0.1`, and check that there are 2 commits. |

## update-all-reexec.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 96 | weak | The systemctl stub gives the failed-unit line to every question, also to is-system-running. So the script says 'user manager not running (state: broken.service ...)' and never lists failed units. Faults: list of failed units always empty, and `exit 1` in that branch: both pass. Repair (tried, empty list now fails): the stub answers degraded to is-system-running; check 'failed: broken.service'. |
| 140 | weak | Fault: the lock is released just before the restart, and the new updater takes a new one: passes, so a gap between the two is not seen (line 117 does fail). Repair (tried): exactly one run log, and it holds '[OK] git pull' of the first updater. |
| 159 | weak | Fault: the restarted updater gives its lock away: passes. The second update then runs, starts a third one through the same stub, and the rc=5 found is that of the third. Repair (tried): the only rc line must be rc=5. |
| 178 | weak | Fault: the lock is released before the restart and taken again: passes, and also when the restarted updater gives it away. Only the end state is checked. No other test covers this in mkdir mode (macOS). Repair (tried for the first fault): as line 140. |
| 332 | weak | Passes when the script is only `exit 0`; it does catch a pull that happens. Repair (tried, passes on the good script): also check that there are 2 commits. |

## update-all-recovery.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 109 | fragile | Setup() does not set XDG_STATE_HOME. With it set and plain `bats` (not run-bats.sh, which unsets it) the test fails: the updater looks at the caller's Home Manager profile. setup() also has no sync stub: this test makes 6 real `sync -f` calls to the disk. Repair: set XDG_STATE_HOME and a sync stub, as the shared fixture does. |
| 125 | weak | Fault: the rollback overwrites the edited lock file (line 375): passes, because the content is never checked. The user's edit is lost. Line 153 does fail. It also stops at 'a file was left in place', not at the local-edits rule (switching that off passes too; rollback.bats:441 covers it). Repair (tried): check that flake.lock still holds "mine". |

## update-all-plan.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 57 | weak | Planted a real `read` question in every run: still passes (0.7 s). Input is closed, so a question ends at once; the source search only knows 'read -p' and three names. Repair: assert that the output has no '[y/N]' (or '?') and drop the source search. |
| 184 | misleading | Title says 'or cleanup'. Planted: the clean-up script really runs in a preview (3 of 3 runs): still passes; the clean-up tests of the other four suites pass too. preflight:118 does catch it (its nix stub sees the store call), but only without --apply. The helper never looks for it. Repair: replace ops/cleanup.sh in the test by a script that writes a marker file, assert no marker. |
| 286 | misleading | Title says 'before the switch'. Planted: on macOS the list is printed only after darwin-rebuild: still passes. Line 265 checks the order for Linux only. Repair: compare the line of 'Will change:' with '$ sudo darwin-rebuild' in the run log, as line 274 does. |
| 342 | fragile | Safe only while the 'no' works. Planted: the answer is ignored: the REAL ops/cleanup.sh runs and this computer's nix-collect-garbage would be called (my marker caught it; its effect was not tested). The test fails only afterwards. Repair: a nix-collect-garbage stub in the shared fixture. |
| 437 | misleading | Title says 'before the yes ... --yes too', but only --yes is run. Planted: the check is skipped when a person answers y: still passes, and no lock test in the other four suites fails. Repair: run it also with 'ask_update y' (tried: passes now, fails with the fault). |

## update-all-preflight.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 103 | misleading | Title says 'recorded warning', but it runs the report mode, which records nothing. Planted: the note 'updated from a dirty worktree' removed from apply: still passes; no test in the repository looks for that text except as absent (plan:526). Repair: assert it in apply-steps:43, which applies with --allow-dirty. |
| 118 | misleading | Title says 'mutates nothing'. Planted: report mode really calls 'chezmoi apply': still passes, because the chezmoi stub of this file logs no call. plan:184 and plan:214 do catch it. Repair: log the calls in that stub and assert there is no apply. |
| 135 | weak | Planted: the stop is only a warning: still passes. The run goes on, takes a snapshot and ends with 1 because the nix stub fails at 'nix flake update'. Only line 408 (report mode) catches it. Repair: add 'stopped before' and nothing_called. |

## update-all-apply.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 35 | misleading | Title says 'before anything is applied'. Planted: the pointer last-run, without which rollback finds nothing, is written only at the very end: still passes. state 'S08: a failed last-run pointer write' catches it. Repair: have the chezmoi stub note whether last-run exists at 'apply'. |
| 172 | weak | Planted: the final note 'overwrote local edits to: <file>' removed: still passes, because the word 'overwritten' comes from the announcement in Preflight. No test checks that note. Repair: assert 'overwrote local edits to: .gitconfig'. |
| 195 | misleading | Title says 'not dumped'. Planted: the changed inputs are printed as raw rows before the count: still passes. Repair: assert that the old and new revision rows ('upgraded<TAB>nixpkgs') are not in the output. |
| 263 | fragile | Skipped when brew is on PATH (seen with a dummy brew): so on most Macs, the only platform it is about. Repair, tried and passing: replace the skip by 'export SYS_UPDATE_BREW=""', which gives the same search. |
| 277 | misleading | Title says 'not available', but sudo is there and refuses. Planted: the check for a missing sudo removed: still passes, and no test looks for its message. Repair: rename, and add a case in which 'command -v sudo' fails (BASH_ENV function, tried: works). |

## update-all-apply-steps.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 194 | duplicate | Plan:35 checks the whole command line, with -b hm-bak, on the same shared run. Planted another backup ending: both fail. It costs 8 ms. A person decides (ADR-0059). |

## update-all-rollback.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 138 | weak | "Stopped by a file in the way with the profile unmoved" is right only when the new build equals the active version. The fixture builds another one, and there the installed home-manager moves the profile first (nix-env --set), then runs activate, which finds the file. Planted: that order (STUB_FAIL_HM_RELINK=1) -> the rollback exits 1, so this test fails. Repair (run, passes, and fails when "unchanged" is not recorded): build the same version, STUB_HM_OUT="$GEN_DIR", as line 118 does. |
| 315 | weak | Planted: SYS_UPDATE_FORCE_MKDIR_LOCK ignored (state-lock.sh) -> still passes, because the flock path refuses this owner too. So "in mkdir mode" is not proven. Repair (run, good code passes, plant fails): make the owner a finished process with the word flock; only mkdir mode refuses that one. |
| 456 | weak | The only way back on macOS is the printed command, and it is not checked. Planted: "sudo $hm_path/activate" instead of "$darwin_path/activate" -> all three macOS tests in this file pass. Repair (run, plant then fails): also expect "sudo $(readlink -f "$STUB_HM_OUT")/activate". |
| 678 | weak | Planted: update-all.sh only "exit 0" -> passes: an empty folder is no proof of an update. Repair (run, plant then fails): also expect meta_value status = done. It does catch a private copy that is not removed. T3, true for every update test of this fixture: with DOTFILES_SNAPSHOT_ROOT exported (documented in snapshot-home.sh) three snapshots were written to that folder outside the test; unset it in fixture(). |
| 791 | weak | The sync stub ignores its arguments. Planted: files_to_disk /nix/store only, without repository, home and state -> passes, so "written to the disk" is not proven. Repair (run, plant then fails): log $* in the stub and expect the state folder and $FAKE. Also not covered: syncing before status=rolled-back is written passes. |

## update-facts.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 313 | weak | The lock has the same date as the version. Planted: the date in the version is ignored -> passes with 207 from the lock; line 320 fails. Repair: another lock date makes it the same test as 320, so give this one a system without a usable lock date (the version alone must give 207). |

## update-ui.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 17 | weak | The log also holds the command line "$ echo noisy build output", and grep finds that. Planted: the output is never written to the log -> passes. Repair (run, plant then fails): grep -qx. Line 200 does catch it. |
| 79 | duplicate | Line 39 checks the same result (status=3). Planted: status always 0 -> both fail; found no plant that only this one catches. May go, or change it to the --verbose path, which no test checks. |
| 87 | misleading | Title: "every severity for the final summary". It reads four counters, leaves out INFO and never prints the summary. Planted: ui_counts_line always says 0 ok, 0 warning(s), 0 error(s) -> passes, and no other test looks for that line. Repair: call ui_counts_line and compare its text. |
| 176 | weak | The last line looks for the two characters backslash and t ('\t' in single quotes), never for a tab. Planted: source and message printed joined by a real tab -> passes. Repair (run, plant then fails): $'\t'. |
| 190 | misleading | Title says "with the error glyph"; the test expects WARN and no FAIL, on purpose. It does catch a FAIL there. Repair the title: "an error in a step that passed is shown as WARN, not FAIL". |
| 273 | misleading | "leaves nothing running" is not checked. Planted: the heartbeat is neither stopped nor waited for -> passes. Repair (run, plant then fails): after ui_run, jobs -rp must be empty. |
| 285 | weak | No longer finds the fault it was written for. Planted: ticker stopped with TERM instead of KILL (the fault of df40b6f7) -> passed 5 of 5 times. Since 5e967998, one day later, each step runs in a subshell, and in those 5 runs of 200 steps the trap never ran in a ticker; with that change undone the test fails again (trap ran 26 times). It is also the slowest one here (2.4 s). Repair (run, plant fails at once): one step with a kill function that records any signal but KILL and 0. |

## update-ui-tmpfiles.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 17 | duplicate | Update-ui.bats:200 fails for each plant this one catches (earlier capture stays, ui_cleanup removes nothing, capture gone after the step) and is stricter (exactly 1, not at most 1). |
| 26 | duplicate | Update-ui.bats:200 fails for each plant this one catches. "the run log keeps everything" is not proven here: planted "output never written to the log" passes, as grep finds the logged command line "$ echo first"; line 200 uses -x and fails. |
| 35 | duplicate | Update-ui.bats:39 fails for the same plants (status lost, capture gone after a failed step). With 17 and 26 the whole file could go, if a person agrees. |

## install-host.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 175 | weak | Passes with a script that is only exit 1. Planted: q is no longer an answer, only end of input stops -> still passes, because the input ends right after q. Repair: send 'q\nlinux-cli\n' and require 'cancelled at the host question' (tried: passes now, fails with the fault). |
| 454 | misleading | 'never writes' is only tried with --dry-run, which never writes. Planted: the detected host wsl is saved in the host file -> all 49 tests pass. Repair: a second run without --dry-run and without --reconfigure, then no_host_file. |
| 498 | weak | Same as line 175: passes with exit 1 and with the q fault. Repair: send more answers after q and require the cancel text. |
| 602 | weak | No exit code and no text that must be there. Planted: the function prints nothing -> passes (four other drift tests fail). Repair: require status 1 and 'detected host' first. |

## install-preflight.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 109 | fragile | Only the guard under test keeps this safe. With the guard gone the real chezmoi, home-manager, mise and lefthook of this computer are first on PATH, against the real repository (listed, not started). Repair: a scratch copy (make_repo), whose tools are stubs. |
| 253 | weak | The folder '...-evil' does not exist, so the guard looks at its parent and refuses for that reason. Planted: compare only the start of the path -> passes. Repair: mkdir the folder first (tried: fails with the fault). |
| 317 | fragile | DOTFILES_SNAPSHOT_ROOT of the caller is not unset: exported -> this test fails and the copies land in that real folder. Lines 348 and 387 use the same path. Repair: unset it in setup. |
| 417 | misleading | Says every call, but chezmoi status is only counted. Planted: status without --source -> passes (six other tests fail). Repair: also grep '--source=$FAKE status'. |
| 442 | weak | Checks the text --source="$1", not the value of $1. Planted: the diff gets $HOME instead of the repository -> passes, nothing else fails. Repair: require 'sh $FAKE' at the end of that line. |
| 677 | fragile | Started with plain bats and an exported XDG_STATE_HOME that has a Home Manager profile, it wrote a false install record (host=linux-cli) into that folder. Any real install in this file can do so. Repair: unset XDG_STATE_HOME and APP_CONFIGS_STATE_DIR in setup, as install-host does. |
| 717 | duplicate | Same case as 623 and 633. Planted: the step is not listed as degraded -> 633 fails; the GC timer does not count -> 623 fails; 'complete' although degraded -> 633 fails too. The title also promises an order that is not checked. A person decides. |
| 728 | duplicate | Planted: features switched on only after the username eval -> 505 fails as well, because the stub refuses eval without them. 505 also checks the switch. A person decides. |
| 737 | weak | Never requires that the seeding appears. Planted: seeding removed from install.sh -> passes. Repair: [[ $output == *best-effort*seed-personal-yaml* ]] (tried: fails with the fault). |
| 751 | fragile | A darwin-rebuild on PATH (every Mac after its first install) makes this fail. Repair: PATH=$RPATH from restricted_path. |
| 772 | fragile | Like 751: fails when the computer has darwin-rebuild. Repair: restricted_path. |
| 788 | weak | Searches '^nix profile' and 'args=nix flake', but the log line is 'nix cwd=... args=profile ...'. Planted: nix profile install and nix flake check before the sudo check -> passes. Repair: search '^nix .*args=(profile\|flake)'. |
| 798 | fragile | Like 751: fails when the computer has darwin-rebuild. Repair: restricted_path. |
| 847 | weak | The path climbs out of a folder that exists, which is refused without the '..' rule. Planted: '..' rule removed -> passes. Repair: HOME=$BATS_TEST_TMPDIR/home/missing/../../../outside (tried: fails with the fault). |

## install-hm-first-run.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 64 | weak | The header says the stub switch fails on a collision like the real one; it only logs and exits 0. Planted: remove home-manager after the switch, which the real one refuses -> all 40 tests of both files pass. Repair: require the remove line before the hm-bin line (tried: fails with the fault), or let the stub fail while the manifest holds home-manager. |

## install-vscode-extensions.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 55 | fragile | Sync is not stubbed: the test waits for the real disk (called with the scratch folders and /nix/store). install-preflight stubs it for this reason. Repair: stub sync. |
| 73 | fragile | The host is not pinned. With HOST_PROFILE=wsl, or a WSL2 kernel, the script stops earlier with exit 0 and the test fails. Repair: HOST_PROFILE=linux-desktop. |

## hm-switch.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 156 | misleading | Promises every script and switch doc, but reads only some folders. docs/guides/openclaw-telegram.md:67 has a bare switch today. Planted in ops/unix and in docs/getting-started/install.md -> passes. For scripts single-owner.bats already finds it. Repair: search all of docs/getting-started, docs/guides, docs/platforms, docs/reference and leave scripts to single-owner. |
| 267 | misleading | 'older bash' is never run, and only the printed text is asked. Planted: bare "${SELECTION_ARGS[@]}" in the switch -> passes, portable-bash and single-owner too. bash 5 accepts it, macOS bash 3.2 stops. Repair: a source rule in portable-bash with a planted fault, and drop 'older bash' here. |
| 330 | misleading | 'for every profile' is tried only with a name that does not exist. Planted: wsl, linux-cli, linux-desktop and macos fall back to the plain name when detect-host fails -> all 273 tests pass. Repair: loop over the four real names with a detect-host that exits 1. |

## install-selection.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 546 | weak | 'No diff' is checked with '^chezmoi .* diff', which cannot match a plain 'chezmoi diff'. Planted 'chezmoi diff' in the chezmoi section: this test passes, only AC7h (line 728) fails. Counts and the limit of 20 are checked well. Repair: search '^chezmoi (.* )?diff'. |
| 574 | misleading | Title: every SELECTED item is an add. It only finds '19 added' in 'pending changes', which compares with the committed personal set, not with the chosen work set. Planted: on a first install new items are counted as 'stays off'; this test and all other preview tests pass. Repair: also check 'media ... add 4' in 'Outcome by group'. |
| 711 | weak | The stub's Linux answer never holds macInput, so the prompt cannot offer it. Two planted faults pass: the filter 'mac \|\| g != macInput' removed from both Nix expressions, and the group questions skipped completely. By reading, only selection.bats:354 (real Nix) would find the first. Also a real fault nearby: without nix the Linux prompt DOES offer macInput (see gaps). Repair: require 'Install group media' in the output and add the run without nix. |
| 754 | misleading | The 'no result link' part cannot fail: the stub nix never makes a link, and the search looks in the repository copy and test folder, not in the current folder where nix puts it. Planted 'nix build' plus a 'result' link in the current folder: passes. AC7h (line 728) catches the build call. The other two parts are good (temp folder left: fails). Repair: drop that part, or start the script in an empty folder and search there. |
| 832 | fragile | A repository rule, worth keeping. It finds the call in $(...) and as a full name in a variable. It misses names built from a variable ("selection_$step") and the internal _sel_ask_groups/_sel_outcome_section. A harmless comment that names selection_preview fails it (planted in audit.sh). Repair: remove comments before the search, as portable-bash.bats does. |
| 838 | weak | Rule worth keeping, search too narrow and too strict. Missed in planted code: a loop 'source .../selection-$lib.sh', the path in a variable, and '(($# == 0)) \|\| source ...' (any # earlier on the line). A comment in audit.sh and '.' instead of 'source' in install.sh fail it. Repair: replace the library in a copy by one that reports its own loading, then start the scripts; that sees every spelling (tried with update-all.sh). |
| 849 | misleading | Title names bootstrap; the body plants a call only in update-all.sh, hm-switch.sh and selection.sh. Planted: prompt_callers skips bootstrap; the test passes. Repair: copy bootstrap and plant a call there too, as the facts version (line 911) does. |
| 882 | fragile | Same as line 832, for the facts. A comment that names selection_facts fails it (planted in audit.sh). The internal _sel_read_installed and _sel_members_of are not in the list and pass. Repair: remove comments before the search; one shared helper with a list per library. |
| 888 | weak | Only lines that BEGIN with 'source' are found. Planted near the top of update-all.sh, outside the branch: '. selection-facts.sh' and '[[ ... ]] \|\| source selection-diff.sh'. This test and all 10 other rule tests pass, so every sys-update would load that code. Repair: start 'update-all.sh --help' in a copy with reporting libraries; only install-record may report (tried: it sees the plant). |
| 900 | weak | Same gaps as line 838: loop variable, path in a variable, '$#' earlier on the line all pass; a comment in audit.sh fails. A loop in hm-switch.sh that loads the facts passes all eight rule tests, also line 997. Repair: as line 838, and add selection_facts to the second list of line 997. |
| 937 | weak | Planted in cleanup.sh: a loop variable, and '$#' earlier on the source line: both pass. A comment in install.sh that names selection-diff.sh fails it. Harm is small: this library only reads. Repair: one table for the four libraries with the reporting-library check. |
| 952 | weak | Planted '(($# == 0)) \|\| source .../install-record.sh' in cleanup.sh: passes. It also checks only who loads the library, not who calls install_record_write. Repair: with the same table as line 838. |
| 1008 | misleading | Title: through a temp file and mv. Only the end result is checked. Planted: write straight into selection.toml, no mv; this test and all --profile tests pass. A full disk or a stop in the middle would then leave half a selection. Repair: a failing mv on PATH must return 1 and leave the old file as it was, like install-record.bats:112. |
| 1037 | misleading | Never looks at update-all.sh, which has its own copy of this rule. Planted another folder in update-all.sh:187: passes. The first part also reads the real /nix/var/nix/profiles/per-user/<user>: with a user whose folder exists (id -> root) the test fails. Repair: run the lines of update-all.sh against the same folders, or let it call the function; set NIX_STATE_DIR to an empty folder. |
| 1112 | weak | Planted mapfile where the prompt fills its groups: with mapfile off no group is asked at all, and the test still passes, because set -e is off there and only 'would write' and 'macOS casks' are checked. portable-bash.bats finds the word mapfile, so the harm is small. Repair: check 'Install group media' and '"media = false"' in a run that writes the file. |
| 1122 | weak | Same planted fault as line 1112 passes: all answers are defaults, so 'no question asked' and 'asked' give the same file. Repair: answer n for media and expect it in the file. |

## install-record.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 89 | misleading | Title: nix or home. Only nix/a.nix is changed. Planted 'git status -- nix' without home: passes, so changed dotfiles would be recorded as clean. (Without nix it fails, good.) Repair: the same check after a change in home/b. |
| 187 | misleading | Title: EACH way. Not covered: a bad host value, a bad run_id value, 'absent' with a hash, an extra line at the end. Planted all three value checks away, then the check for extra lines: both pass. Repair: four more lines in the list, for example 's/^host=.*/host=a b/' and '$a extra=1'. |
| 222 | misleading | '--time-style=+' hides the time in the listing. Planted a touch, and a rewrite through a temporary file and mv, in the reader: both pass. Repair: --time-style=full-iso and ls -i. |
| 240 | duplicate | Each planted fault was also caught elsewhere: mapfile and ${x,,} by portable-bash.bats, read by hm-switch.bats:274, an unset variable in the writer by install-selection.bats:767 and in the reader by selection-diff.bats. The three source searches may go; keep or drop the run is the owner's choice. |

## selection.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 391 | misleading | Title: on every host. The list has linux-cli, linux-desktop, macos and darwin; wsl and wsl-nixos, which are real outputs, are not compared. Not run (Nix). Repair: name the four outputs in the title, or add wsl:empty. |
| 418 | misleading | Title: no Linux package set. Only linux-cli is compared, not linux-desktop, the one with the most conditional packages. Not run (Nix). Repair: say linux-cli in the title, or compare linux-desktop as well. |

## run-bats.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 43 | weak | The stub PATH has no `timeout`, so this runs the spare branch for computers without it, not the normal one. Planted a lost exit code in the normal branch (`wait ... \|\| true`): still ok; only the tests at lines 365 and 673 fail. Repair, tried: add `timeout` to the tool list in setup. All tests stay ok, and with the fault 16 fail |
| 365 | weak | The end of the child is not proven: if it never started, `cat` fails, `kill -0 ''` fails, and the test passes. Run with the limit lowered to 0.01 s (no child file): still ok. 0.5 s can be too short on a busy computer. Repair: `[ -s "$CHILD" ]` before the kill -0 |
| 472 | misleading | Only counts: 326 old rows are allowed, the file has 285. Planted 41 new rows without a limit: still ok. Repair: lower the number to 285, or compare the names with a fixed list |
| 566 | weak | Passes when the runner is only `exit 0`, so bats may never have run. Repair: also require the line `bats-output` of the fake bats |
| 573 | weak | `exit code kept` holds only for the branch without `timeout`, see line 43: with the exit code lost in the normal branch still ok. Repair: the one in line 43 |
| 683 | weak | With `exit 0` nothing is saved either. The guard itself is protected (without BATS_TEST_TMPDIR in `nested` it fails at line 691). Repair: require that the inner bats ran, for example `[[ "$output" == *"ok 1 one"* ]]` |

## test-isolation.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 11 | misleading | Tests its own list of six names, not ISOLATION_GUARDED_COMMANDS. With only `brew` left in the library, still ok. Repair: loop over "${ISOLATION_GUARDED_COMMANDS[@]}" and compare that list with the six names once |
| 44 | weak | Only checks that nothing is made for an unknown command. With the detection removed (no guard is ever made by default) it still passes. Repair: add one real name, such as `sh`, to the list and require exactly that one file |
| 49 | misleading | `read-only` is not checked. Planted a fingerprint that writes a file into the repository: still ok. Repair: compare `git status --porcelain` before and after, or drop the word from the title |

## readiness.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 274 | weak | Shell, clean-up timer, time zone and Tailscale are all missing here, so any one of them gives exit 2. With `rebuild_needed=1` removed from Tailscale, from the timer or from the zone (one at a time): all 27 tests still ok. Repair: a computer where everything is applied (exit 0), then one missing setting at a time |

## system-setup.bats

| Line | Problem | What was seen, and the repair |
| --- | --- | --- |
| 90 | misleading | Searches only for `delete-older-than`. Planted `nix.gc.options = ours "-d"`, which deletes every old generation: still ok. The Nix check (gcOptions = "") would catch it, only read. Repair: here only claim the replaced old limit, or also refuse any `gc.options` |
| 240 | weak | The Nix stub finds `wsl.enable = true` in the text and skips comments by itself, so the comment case tests the stub. Planted `c.wsl.enabel` in the question to Nix, which refuses every real NixOS-WSL computer: all WSL tests still ok, and no guest test uses the wsl profile. Repair: one test that gives the real expression of ask_nix to the real nix-instantiate with a small attribute set for `c` |
| 254 | misleading | Git and curl are not checked: with both removed from system-setup.nix still ok. `dual-boot` and `browser` can never appear in the printed file. Repair: drop them from the title and the two dead lines, or compare the tools in the module |
| 303 | weak | Only the exit code 0 is checked. Repair: also `[ "$(shown docker enable)" = true ]` |
| 418 | weak | Exit 1 and unchanged files, but no reason. Planted a stop for another reason before the check: still ok. The test at line 240 does check a message. Repair: require `not a NixOS-WSL system` |
| 476 | weak | Planted a stop before the first change: still ok, so the restore may never have run. Repair: require `stub: dry-build failed` and `restored every touched file` |
| 499 | weak | Compares only line 1 of configuration.nix, which never changes. Planted a backup with line 5 deleted: still ok. Repair: `cmp` the whole file, app-configs-extra.nix and the link target with the originals |
| 543 | misleading | The title says it restores, the test looks only at the printed hint. Planted no restore after a failed boot: still ok (the test at line 664 fails). Repair: compare `state`, then line 664 can stay small |
| 558 | misleading | Only `wsl = true` is checked, not the tools. Planted app-configs-system.nix with the content of docker.nix: all 104 tests of this file ok, although no setting would exist. Repair: `same_module system "$REPO_ROOT/nix/modules/nixos/system-setup.nix"` here and in the desktop apply at line 428 |
| 664 | weak | Exit 1 and unchanged files, but no proof that boot was reached. Planted an early stop: still ok. Catches a missing restore after boot. Repair: require `boot` as line 2 of REBUILD_LOG |
| 823 | weak | Planted a stop before the first change: still ok. Catches a missing restore. Repair: require `switch` in REBUILD_LOG, or `restored every touched file` |
| 885 | misleading | The module no longer uses lib.mkDefault but `ours = lib.mkOverride 1100`; the first grep now matches only a comment. Planted `ours = lib.mkForce`, so your configuration.nix would lose or fail: still ok. Repair: the case `turned off` in nix/tests/system-setup-module.nix holds this promise; replace this test by a check that `ours` is mkOverride 1100, or let the owner remove it |
| 894 | misleading | `named once` is not checked: planted a second message, still ok. No awk reads the module any more, so the `awk` line is dead. Repair: count the message |
| 907 | duplicate | Planted mode 0600: this test and the one at line 1193 fail. Without any chmod only 1193 fails. It checks the same file and more. May go, owner decides |
| 950 | misleading | No version wrote this file: it is the new form with its record deleted. A real old module from the script before 2701616d has other lines (`myConfig.docker.user = ...`). Planted: the old form of DOCKER_GROUP, then of DOCKER_ROOTLESS, no longer read: every upgrade test still ok. Repair: one WSL module written by the old script (docker, group, rootless, no record) as test data |
| 1010 | weak | The file exists before the run and must only still exist. The script no longer removes modules. Repair: `same_module docker`, or let the owner remove it |
| 1099 | weak | Planted an early stop, still ok, because nothing shows that the signal was sent. It does fail when the `trap ''` in fail() is removed. HUP and TERM are not tried: removing those two from the trap goes unnoticed. Repair: let the cp stub write a mark and require it; loop over INT, TERM, HUP |
| 1167 | duplicate | The script no longer reads settings in configuration.nix, and the detect-timezone stub is unused. Planted ENABLE_DOCKER=0 not recorded: this test and the one at line 969 both fail. May go, owner decides |
| 1217 | duplicate | The script no longer edits flake.nix. Planted an edit of its modules list: this test and the one at line 1052 both fail. Four whole runs for a removed feature; the guest test has the same shapes with real Nix. May go, owner decides |
| 1236 | duplicate | Configuration.nix is no longer read for Docker. Planted a docker copy that is never renewed: this test, the one at line 998 and the one at line 521 fail. May go, owner decides |
| 1246 | duplicate | Planted docker user null with DOCKER_ROOTLESS=1 on a desktop: this test and the one at line 229 both fail. The extra line in configuration.nix is no longer read. May go, owner decides |
| 1255 | misleading | `both stay` is checked only for Tailscale: ./app-configs-stability.nix is now always in the imports. Planted an empty ENABLE_DESKTOP_STABILITY that counts as given: still ok. Repair: `[ "$(value desktopStability enable)" = true ]` |
| 1308 | duplicate | Configuration.nix is no longer read for the zone. Planted the zone of a module without a record not read: this test and the one at line 950 both fail. May go, owner decides |
| 1440 | weak | Checks exit 1 and unchanged files, not the reason. Planted a stop with `disk full` before the check: still ok. It does fail when one --replace allows every file. Repair: for the first two cases require `you did not allow it to replace: app-configs-stability.nix` |
