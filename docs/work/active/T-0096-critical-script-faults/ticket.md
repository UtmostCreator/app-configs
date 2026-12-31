---
documentation:
  schema_version: 1
  id: T-0096
  kind: ticket
  status: open
  summary: "Open choices from the fault search in the install, update, backup and recovery scripts"
  relations:
    related: [T-0095, T-0094]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0096: Choices left over from the fault search

Status: open. The December 30 repairs are marked below. Remaining choices and live checks stay open.

On 2026-12-24, 12 critical scripts were searched for faults. After each round that found one, another agent searched the same script. The fixes are in the commits. `install.sh`, `backup.sh`, `update-all.sh` and `system-setup.sh` reached the limit of six rounds. A second search, limited to serious problems in normal use, found nothing more to fix in them, only C8, C18 and C37. "Run" means that the problem was reproduced on made-up data; "Code" means that it was only read.

## Done on the owner's choice, 2026-12-24

- C1: `sys-cleanup --gc` also keeps the two newest verified versions before the current one, and the version that `sys-update rollback` returns to.
- C2: it refuses when any recorded verified version is missing without this rule having removed it, or when that rollback record cannot be read.
- C3: it refuses as root.
- C4: `sys-update rollback` refuses in another checkout than the one that was updated, and names both.

## Trial: planted faults in sys-update, 2026-12-24

60 faults were planted in `ops/update-all.sh`, one at a time, in a sandbox: a changed exit code, comparison, `&&` or flag, or a removed line. The `update-all` suites ran on each.

| Result | Number |
| --- | --- |
| Noticed by a test | 42 |
| Not noticed, now covered by a new test | 7 |
| Not noticed, no harm: nothing reads the result, or an exit handler does the same | 2 |
| Not noticed, unverified: whether they do harm was not tested | 9 (lines 285, 923, 1169, 1232, 1304, 1328, 1370, 1588 and 1819 of commit `7dc95c82`) |

It cost 20 minutes. Repeating the 29 results without a named test took 23 more: stopping at the first failure hides its name, so a next run should not do that. The faults were a sample: 664 places could be changed. The number says how good the tests are, not that `sys-update` is free of faults.

## Planted faults in the other critical scripts, 2026-12-24

With `python3 ops/plant-faults.py run`, seed 1. It names the failing test for each fault, and it is no release gate.

| Script | Planted | Noticed | Now covered by a new test | Left |
| --- | --- | --- | --- | --- |
| `ops/lib/generations.sh` | 40 of 56 | 38 | 1: no NixOS entry in the boot folder | 1 unverified (line 184) |
| `ops/cleanup.sh` | 40 of 98 | 35 | 2: `--gc` on by itself, exit code of an unknown option | 3 unverified (lines 156, 356 and 405) |
| `ops/backup.sh` | 40 of 94 | 33 | 3: only the first new project was reported (two faults), an empty list counted as success | 4 unverified (lines 68, 71, 79 and 278) |
| `ops/install.sh` | 32 of 194 | 24 | 2: a host file that could not be written | 6 unverified (lines 455, 456, 494, 534, 566 and 605) |

The lines are those of commit `1961ee7a`. The run of `install.sh` was cut off after 32 of 40 faults, so its result was not saved. "Unverified" means that nobody tested whether the fault does harm.

## Decide first

These can lose a version to go back to, or change the wrong thing.

| ID | Command | Problem | Recommended | How known |
| --- | --- | --- | --- | --- |
| C5 | `sys-update rollback` | After a failed update it says "nothing to roll back", although the good update before it could be undone | Offer that earlier update | Run |
| C6 | `sys-install` | [Reproduced with both lock modes](#installer-and-recovery-checks-on-2026-12-31). The installer can switch during an update | Refuse while an update runs | Run |
| C7 | `sys-setup` | It reads and edits Nix files as text. Most of its faults come from that | Approved: see "A simpler sys-setup" | Code |
| C8 | `sys-update --force` | A dotfile that is edited while the update builds is overwritten, and no copy is kept | Copy such files again just before they are written | Run |

## Other choices

| ID | Command | Problem | Choice | How known |
| --- | --- | --- | --- | --- |
| C10 | `sys-setup`, `sys-install` | [Setup preserves the link](#installer-and-recovery-checks-on-2026-12-31). The installer still replaces a linked `selection.toml` or host file | Refuse, or follow the link | Run |
| C11 | `sys-setup` | [Fixed in source](#built-on-2026-12-30). Original fault — `true` for a switch that takes 0 or 1 is recorded, then ignored or fatal in the next run | Refuse other values | Run |
| C12 | `sys-setup` | `USER_NAME` is not kept by a later run | Record it, or say so in the help | Run |
| C13 | `sys-setup` | An own `app-configs-docker.nix` that `configuration.nix` imports is overwritten | Leave it alone | Run |
| C14 | `sys-setup` | An import that an older version put into the wrong list is not repaired | Stop and name the line | Run |
| C15 | `sys-setup` | Docker comes back where an older version recorded no "off" | Keep, and document it | Run |
| C16 | `sys-setup` | Docker or stability turned off while `configuration.nix` still names one of its options | Keep the import without the switch | Code |
| C17 | `sys-setup` | On a first run, fish or any `nix.gc` line in `configuration.nix` means no login shell or no weekly clean-up | Keep ADR-0017, or add the missing part | Run, Code |
| C18 | `sys-setup` | [Fixed in source](#built-on-2026-12-30). Original fault — Started from a root login, without `sudo` and `USER_NAME`, it sets up root as the user | Refuse without `USER_NAME`, as `tailscale-setup.sh` does | Run |
| C20 | `sys-update` | [Fixed on 31 December](#mise-working-directory-on-2026-12-31). Starting in a project selected its tools for upgrade | Check and upgrade tools from home | Run |
| C21 | Niri `sys-update` | After an unfinished update that renamed the boot entry, a retry waits for a restart | Say so in the message | Run |
| C22 | Niri `sys-update` | [A corrected build can replace a failed generation](#installer-and-recovery-checks-on-2026-12-31). A different pending generation still blocks it | Decide how to handle a pending generation after a one-time rollback | Run |
| C30 | `sys-install`, `sys-update` | Done on 2026-12-25: a `selection.toml` that links to a missing file stops every install, update and switch | Done | Run |
| C31 | `sys-install` | It says "will be replaced" for a file that is deleted | "replaced or removed" | Run |
| C32 | `sys-install` | Done on 2026-12-25: before the first install of this repository, files that chezmoi wrote from another repository are named too | Done | Run |
| C33 | `sys-install` | Another time zone than Europe/London always ends as "degraded" (see T-0094 N12) | Compare with the recorded zone | Run |
| C34 | `bootstrap.sh` | It does not refuse when chezmoi belongs to another checkout | Refuse, as `sys-update` does | Run |
| C35 | `bootstrap.sh` | Gone: the script was removed on 2026-12-25. It was: the check of the switch comes after the dotfiles are written | Check first | Run |
| C36 | `sys-install` | Done on 2026-12-25: `personal.yaml` is written only after the yes | Done | Run |
| C37 | `sys-install` | Done on 2026-12-25: the new version is built and checked for colliding packages before a dotfile is written | Done | Run |
| C40 | `sys-uninstall` | [Fixed in source](#built-on-2026-12-30). Original fault — After the checkout was moved, the old hook setting stays | Unset it | Run |
| C41 | `sys-uninstall` | [Fixed in source](#built-on-2026-12-30). Original fault — It says "done" while Home Manager is still installed | End with an error code | Run |
| C50 | `sys-backup` | [Fixed in source](#built-on-2026-12-30). Original fault — A search folder that cannot be read gives OK | Warn | Run |
| C51 | `sys-backup` | [Fixed in source](#built-on-2026-12-30). Original fault — Edited files marked `skip-worktree` or `assume-unchanged` give OK | Count them as changed | Run |
| C52 | `sys-backup` | Commits left in a removed submodule, Git notes, and commits rewritten by `filter-branch` give OK | Document the limit | Run |
| C53 | `sys-backup` | A server that is a folder on the same computer counts as a server | Own message | Run |
| C54 | `sys-backup` | Files covered by the global ignore file count as new | Read that one setting | Run |
| C55 | `sys-backup` | `search-depth` counts the `.git` folder; linked projects are not followed | Say so in the help | Run |
| C56 | `sys-backup` | `safe.directory` is not read; the bare folder of worktrees is always "new" | Document it | Run |
| C57 | `sys-backup` | With several servers, the newest date is shown | Show the oldest | Run |
| C58 | `sys-audit` | A failed system unit was invisible to the user-only check | Fixed 2026-12-29. On systemd hosts, query both managers independently. A failed query warns. Only historical user scopes get the age exception. `audit.bats` covers failures on either side and non-systemd hosts. The reported `codebase-memory-mcp-update.service` failed under the **user** manager and was absent from the system manager. Left untouched | Run |
| C60 | Snapshot | [Fixed in source](#built-on-2026-12-30). Original fault — A managed folder that is a link is not recorded as a link | Add a line to the manifest | Run |
| C61 | Snapshot | [Fixed in source](#built-on-2026-12-30). Original fault — The printed restore command also copies `MANIFEST.txt`, and cannot replace a folder by a link | Move the manifest out of the copied folder | Run |

## A simpler sys-setup

`sys-setup` searches `configuration.nix` and `flake.nix` as text, to see what they set and where its import belongs. Each round found another way to write the same Nix that it misread. The owner agreed to replace this, and no more text searches are added. Two changes remove the cause:

- Write our settings with a lower priority (`lib.mkOverride 1100`, weaker than `lib.mkDefault`). A value in `configuration.nix` then replaces ours. Lists that Nix joins and the time zone are exceptions, see below.
- After the wiring and before the switch, ask Nix whether the system that is built loads `app-configs-extra.nix`. If not, restore and stop.

Tried on 2026-12-25 with the NixOS modules of the pinned nixpkgs, evaluated and not built:

| Question | Result |
| --- | --- |
| Does a value in `configuration.nix` win over ours, without a conflict? | Yes: as a literal, in block form, with `mkIf`, from another option, and when it is the same value |
| And a `lib.mkDefault` in `configuration.nix`? | Also replaces ours. The first draft used 900, which was stronger: a person's `lib.mkDefault false` had no effect, and in the desktop module it stopped the build |
| Can Nix tell whether the module is loaded? | Yes, with a marker option in our module. It answers "no" for an import inside `/* */` on the same line and for an import in another host, where a plain text search finds the name. It works with and without a flake |

Three settings need more than the lower priority:

- `nix.settings.trusted-users` is a list that Nix joins. Our entry is only there with `TRUST_USER=1`.
- The login shell needs `lib.mkIf config.programs.fish.enable`. Otherwise fish turned off in `configuration.nix` leaves fish as the login shell.
- `time.timeZone` is stronger than a plain value (`lib.mkOverride 90`). The stock installer writes a zone, and that one would win. `lib.mkForce` in `configuration.nix` replaces ours.

Built on 2026-12-25. The settings are in `nix/modules/nixos/system-setup.nix`. The script has 606 lines, before 1,026, and searches only its own file as text. It adds its import to `configuration.nix` and never changes `flake.nix`. An import that is already in `flake.nix` keeps working.

Checked:

| Where | What |
| --- | --- |
| `system-setup-module` in the Nix check | 20 combinations of your settings and ours, with real NixOS modules |
| `tests/bash/system-setup.bats` | Files, backup, restore, signals, choices of an earlier run, and what the script does with an answer from Nix |
| `mise run test:guests` (`system`, `system-recovery`) | `sys-setup --apply` in a NixOS machine: see [T-0097](../T-0097-real-computer-acceptance/ticket.md#scenarios) |

With a flake in `/etc/nixos`, one of them for a GNOME desktop, real Nix evaluates the finished settings, but no system is built from it.

Not checked: that build, NixOS-WSL, and a computer with a boot loader.

#### Tests that went away

35 tests checked how the script read your files. It does not read them any more. The owner approved this on 2026-12-25, if the new checks hold what the old tests promised.

**Which value wins (30 tests).** The Nix check now asks NixOS itself. 17 faults were put into the modules one at a time. It named 12 wrong values, and 5 stopped the evaluation with an error.

| What the old tests promised | Held now by |
| --- | --- |
| A value of yours is not replaced: on, off, in block form, forced, from another option, in part | Nix check: "the same values", "turned off", "block form, a condition and another option", "forced, and through config", "only the clean-up or only the tidy-up is yours" |
| Your own date or option leaves the weekly clean-up on; never an age limit | Nix check: "only the date of the clean-up is yours", "forced, and through config" |
| Comments, strings and Home Manager's settings are not your system settings | Nix check: the two cases with these names |
| Trusted users: your list stays | Nix check: two cases. New: nobody is added without `TRUST_USER=1` |
| Docker: the group, rootless, and the normal one turned on | Nix check: three cases, and "options of ours, set by you" |
| WSL: `nix-ld` and the experimental features | Nix check: two cases |
| A copied module that you also import | Nix check: "a copied module imported twice" |
| Your line goes away: our value is back | The generated file always holds every choice, so nothing has to be put back. `system-setup.bats`: repeated runs, changed choices |
| A second run changes nothing | `system-setup.bats`, and the guest `system` |

One result differs. When you turned the clean-up off, the store tidy-up (`nix.optimise`) stayed on a computer that was set up before, but was not set on a new one. Now it goes off with the clean-up on both. Set `nix.optimise.automatic = true;` to keep it.

- `commented-out settings do not count as configured`
- `explicitly disabled settings are user-owned: noticed, never overridden`
- `nix.gc = { automatic = false; } block form is also user-owned`
- `user-defined nix.optimise.automatic is not overridden when gc is emitted`
- `trusted-users naming only another user does not satisfy the target user`
- `wsl report: an experimental-features setting in configuration.nix is user-owned`
- `stability report: options set in configuration.nix are reported as user-owned and still win`
- `wsl apply: nix-ld removed from configuration.nix -> a re-run adds it to our module`
- `apply: a setting of our module now set in configuration.nix -> our module no longer defines it`
- `apply: configuration.nix now sets one part of a setting -> the parts that only our module has stay`
- `apply: nix.gc.automatic set in configuration.nix next to an old age limit in our module -> the limit goes`
- `wsl apply: rootless Docker, and configuration.nix now turns the normal one on -> our module gives Docker up`
- `apply: a setting removed from configuration.nix while it still runs -> our module sets it`
- `report: a setting that configuration.nix turns off or sets in block form -> not defined a second time`
- `apply: an option of a copied module now set in configuration.nix -> our module no longer defines it, and a second run changes nothing`
- `apply: myConfig.docker.user removed from configuration.nix again -> our module adds the user to the docker group again`
- `wsl apply: myConfig.docker.rootless = false now in configuration.nix -> our module gives rootless up, and sets it again without that line`
- `apply: nix.gc = { ... } without automatic now in configuration.nix -> the weekly clean-up stays on`
- `apply: an option of a copied module now set in block form in configuration.nix -> our module no longer defines it`
- `report: fish set for Home Manager in configuration.nix -> the system still gets fish and the login shell`
- `report: a home-manager.users part of configuration.nix -> its fish and clean-up settings do not count for the system`
- `active settings for the target user suppress re-emitting them`
- `a glob, a /* or a # inside a string does not hide the settings after it`
- `nix.optimise.automatic = false does not disable nix.gc detection`
- `trusted-users naming the target user on a line of its own, or @wheel, is recognised`
- `non-literal assignments (mkForce false, config refs) are user-owned`
- `wsl report: a nix-ld assignment in configuration.nix is user-owned`
- `stability report: a configuration.nix that imports the copy itself owns it`
- `apply: fish and the login shell now both set in configuration.nix -> our module defines neither`
- `apply: only nix.gc.dates set in configuration.nix -> a second run changes nothing`

**The right list in `flake.nix` (4 tests).** The script does not edit `flake.nix`. In the guest `system`, four shapes of `flake.nix` stay as they are. For each, Nix evaluates the finished system and shows that our module is loaded and its value counts; where it cannot be loaded, the script stops and puts every file back.

- `wiring: flake.nix with a commented-out entry or list, or a one-line modules list -> the real list is wired`
- `wiring: flake.nix with another modules list first -> the list of the system that is built is wired`
- `wiring: flake.nix with one helper that builds the hosts -> the list in the helper is wired`
- `wiring: flake.nix with a home configuration first -> the list that builds the system is wired, not the home one`

**A file with our name that you wrote (1 test).** The rule changed: an `app-configs-*.nix` belongs to `sys-setup`. New tests: a file of yours stops `--apply` until you name it with `--replace=NAME` (the owner asked for this on 2026-12-25), its backup is compared and written to the disk before it is replaced, and a backup that differs stops the run.

- `stability apply: a copy imported by configuration.nix itself is never removed`

### Disk settings

The owner approved this on 2026-12-25. The system's Nix configuration becomes the only owner of `fsync-store-paths`. It makes damage by a power cut less likely; it is no full protection. Done when, in a virtual machine:

- [x] `fsync-store-paths` and `fsync-metadata` are on, shown by what the Nix daemon does and not only by its configuration file
- [x] a user who is not trusted updates with the protection on
- [x] the extra time is measured against the settings of today
- [x] only then the setting for each command in `ops/lib/to-disk.sh` goes, for computers that have the new one

Results on 2026-12-25:

| Question | Result |
| --- | --- |
| Does the daemon wait for the disk? | A user who is not trusted built one small package. The daemon called `fsync` 0 times before `sys-setup --apply` and 4 times after it |
| Do updates work? | The guests `update` and `interruption` now have a user who is not trusted, and the system setting. Every scenario passed, power cuts included. `recovery` keeps a trusted user without the system setting |
| What does it cost? | Copying 97 store paths (420 MB) to an SSD took 4.4 to 7.0 seconds with it and 0.8 to 1.5 without, 4 runs each. Most of that is work that the disk does later anyway: with a full write to disk at the end it was 4.5 to 7.3 against 3.8 to 4.5 seconds |
| What changes against today? | `sys-update` asked for it only in the switch and the rollback. Now every download and build pays it too. A whole update is not measured yet |

On December 31, the running and booted systems both matched generation 6, specialisation `nvidia-open` at `83db1188`. The session and the following check without user settings both returned `true` for each option.

```bash
for option in fsync-store-paths fsync-metadata; do
  env -i PATH=/run/current-system/sw/bin HOME=/var/empty NIX_USER_CONF_FILES=/dev/null \
    /run/current-system/sw/bin/nix --extra-experimental-features nix-command config show "$option"
done
```

This checks configuration. The daemon measurements above came from a guest. The [S07 guest](../T-0066-btrfs-niri-storage/findings.md#interrupted-build-on-2026-12-31) passed a full store check after a power cut during a build.

`sys-update` asks Nix first. It sets the option itself only where the system does not have it and Nix trusts the user, for example on another Linux.

## Reopened on 2026-12-25: safety

The owner reopened the acceptance of the `sys-setup` rewrite and of the removal of `bootstrap.sh`. The review in [T-0098](../T-0098-most-repaired-scripts-review/ticket.md) found failures that the earlier checks had never tried, so passing them proved nothing about these. "Retirement must not weaken preview, confirmation or destructive-operation safeguards."

A box is ticked when a test failed on the old script and passes on the new one. That is proof with stand-ins, not on a real computer.

`sys-setup`:

- [x] a file cannot be copied back (full disk): no file in `/etc/nixos` disappears, and the failed files and their copies are named
- [x] a failed run is a failure, whatever the caller has exported (`EXIT_CODE`)
- [x] nothing is written through a link of yours (`configuration.nix.tmp`)
- [x] a typing error in `--replace=` is refused
- [x] an upgrade from a module without a record keeps Docker, Tailscale and the desktop module off when they are off now, and says how to turn them on
- [x] a run that was killed is noticed by the next one, which names the copies of your files
- [x] a module of ours with a line of yours in it is not replaced until you name it
- [ ] the question to Nix is tried with real Nix on NixOS-WSL
- [x] a power cut while files are being put back: seen in a virtual machine (`system-recovery`), on ext4 with its default options
- [x] an edit that you make during a build that fails is not lost: nothing is put back over it
- [x] a link of yours stays a link (`configuration.nix`, and a module name)

`sys-install`, compared with `bootstrap.sh`:

- [x] asks before the first change; without a terminal it refuses unless `--yes` is given
- [x] shows the changes in your dotfiles and asks again before it writes them
- [x] checks the computer first (`doctor.sh --preflight`, with curl)
- [x] builds the new version and looks for package conflicts before it writes a dotfile (C35, C37)
- [x] writes `personal.yaml` and the host file only after the yes (C36)
- [x] `--yes` answers the questions and skips no check
- [x] a folder of yours is never replaced by a file. chezmoi does that also without `--force`, so `sys-update` and `mise run sync:apply` did it too
- [x] a saved choice that is a broken link stops it (C30)

Reopened again on 2026-12-25, for `sys-install`, `sys-update`, its rollback, `mise run apply`, `sync:apply` and `hms`. `--yes`, or a `y` at the question, could replace a file you had edited, and Home Manager moved files away without asking. "A backup does not constitute permission to overwrite."

- [x] a file you wrote or changed stops them; every file is named, with the command that allows it
- [x] only the files named with `--replace=PATH` are replaced, and a copy is kept
- [x] a name that fits no such file is refused
- [x] it is checked again right before the change
- [x] a rollback follows the same rule
- [x] a merged settings file (Claude, VS Code) stops them when the merge would change a value in it or drop a line. Nobody can tell who wrote a value, you or an earlier merge, so a setting that the repository changes stops them once too
- [x] `mise run apply` and `sync:apply` check and write the same repository, and check again after the `y`
- [x] a folder that you made private is named; only its rights change when you allow it, not the files in it
- [x] a command that failed halfway can be repeated with the same names
- [x] a `.stignore` of yours, and lines of yours in our block in `~/.ssh/config`, stay

A second agent found the last five, and the two edits during `sys-setup` above. It then checked the repairs three times and found faults in them twice; those are repaired too, each with a test that failed first.

Decided by the owner on 2026-12-26:

- `~/.ssh/config`: "Approve adding one identifiable, idempotent managed block or include. Preserve all existing user-authored content. Verify that include ordering does not unexpectedly change existing SSH behaviour." The block stands at the end, so each value of yours wins; a test compares the answers of the real `ssh` before and after. A file with `Include`, `Match final` or an `IgnoreUnknown` line that would make another `ssh` refuse the block is left alone, with a message.
- `configuration.nix`: "Approve adding a managed import, provided existing configuration is preserved and the effective configuration is checked. Repeated execution must not duplicate imports." This is how `sys-setup` works already: it asks Nix whether the import is loaded, builds before it activates, and a second run changes nothing (test guest `system`).
- `mimeapps.list`: "Preserve existing user preferences. Repository defaults should apply only where no preference exists, unless explicitly authorised to replace one." Our defaults used to win. Now yours do, also after an update.
- Windows setup: "Approve preparing the decision record and implementation. The Windows wrapper must forward explicitly authorised replacement paths rather than automatically approve all replacements." Done as `-Replace`; the record is [ADR-0095](../../../architecture/decisions/0095-windows-setup-named-replacements.md), not accepted yet.
- Test box: "A marker or environment variable alone must never be sufficient proof that execution is isolated." The marker could be forged: a sandbox that anybody can make was taken for the box. The runner now asks the kernel ([test box](../../../shared/overview/test-box.md)).

Open:

- A dotfile in the way counts as yours unless this repository is known to have written it. Each apply now saves the name and checksum (`dotfiles.list` beside the install record). A computer without the list, such as one that was set up before, asks once for each dotfile that the update changes. An earlier version trusted an older record; three reviews in a row found text of a user that could then be lost.
- It can ask without need: after a first apply that stopped halfway, after a `chezmoi apply` by hand, and when only the repository changed a value in a merged file (Claude, VS Code, qmd). Nothing is lost then: name the file with `--replace`.
- `tests/bash/memory-pressure-monitor.bats`, "loaded and kernel slice limits", can fail on an overloaded computer: the monitor waits 0.5 s for a service and then says "unknown", as it should. Seen once on 2026-12-26.
- `github/sync-main.sh` (now in multi-repo-setup) reads a failed `git status` as "no changes". Git itself still refuses a merge that would overwrite one.
- [ ] seen on macOS and on WSL2

## Installer and recovery checks on 2026-12-31

- **C6.** In the [installer fixture](../../../../tests/bash/install-preflight.bats), hold the update lock in a temporary state directory and run the CLI install with `--yes`. With both `flock` and directory-only locking, the installer exited 0 and called the simulated Home Manager switch once. The original process still owned the lock. This affects the standalone installer. The Niri build-only path exits earlier.
- **C10.** In separate fixtures, `--host linux-cli` and `--profile work` each replaced a link with a regular file and left the old target unchanged. In contrast, [three setup checks](../../../../tests/bash/system-setup.bats) passed for links to dotfiles, a file inside a flake and the temporary configuration path. This closes [R5](../T-0095-test-review/ticket.md) for setup only.
- **C22.** [Four staging checks](../../../../tests/bash/niri-maintenance.bats) passed. Retrying an incomplete entry selection resumed the same build. A different pending generation stayed in place. With no boot attempts left, a corrected build replaced the failed one and retrying the same failed build was refused. The [encrypted guest](../T-0103-niri-boot-recovery/ticket.md#btrfs-recovery-on-2026-12-31) also staged a revert after a one-time rollback. That run had exhausted the failed generation's attempts. It does not demonstrate replacement of an untried generation.

## Mise working directory on 2026-12-31

The [standalone updater](../../../../ops/update-all.sh) now runs both version snapshots, the upgrade and the missing-tool check in the user's home directory. A failed change of directory stops that call. Other steps keep their working directory.

The [version report test](../../../../tests/bash/update-all-apply-steps.bats) started the updater in a disposable project. The old script ran all four calls there. The new one ran them in the fixture home and still reported the version change. The failed-check test, shell lint and five speed comparisons passed. The integrated Niri host refused the standalone path with exit 2 as expected. On Linux, `RUN_BATS_JOBS=8 mise run test:bash` passed 2,614 cases with one macOS probe skipped. Native macOS and WSL still need their own hosts.

## Private file guard on 2026-12-31

**P0.** With a synthetic Git response listing a protected filename, [the guard](../../../../ops/hooks/no-personal-yaml.sh) refused the commit with exit 1. When the matcher returned 2 it allowed the same list with exit 0. No real index or private file was used. The guard must refuse protected names even if an external matcher fails. Keep the ordinary clean case silent and retain the existing refusal when Git fails.

### Private first-install files

On 2026-12-31 a disposable terminal test with placeholders and umask 022 showed that [first install](../../../../ops/seed-personal-yaml.sh) overwrote a file created during the prompt. The intermediate file had mode 0644 before the final copy was restricted to 0600.

The script now stages the draft in a private directory ignored by Git. It sets mode 0600 and publishes with `link`, which requires hard-link support on the destination filesystem. The exit trap removes the temporary copies. A competing file wins even if it appears at publication. The [Linux tests](../../../../tests/bash/seed-personal-yaml.bats) checked intermediate and final modes and preservation of a competing file. The original terminal fixture also passed after the fix. Terminating setup at the prompt removed the 0700 staging directory and left no destination file. macOS remains unverified.

The private draft directory is ignored during ordinary staging. A forced add can still put a draft or its rewrite into the index, so the guard refuses both temporary names too. It now matches in Bash, which removes the failing-matcher case above. [Its tests](../../../../tests/bash/hook-no-personal-yaml.bats) use synthetic files.

## Commits with a wrong or missing label

History stays as it is. Read this instead:

| Commit | What its title or text leaves out |
| --- | --- |
| `f2a816d4` | Breaking: `sys-update --force` is gone. Name each file with `--replace=PATH` |
| `1b54dfe7` | Breaking: `bootstrap.sh` is gone. Use `ops/install.sh` |
| `2aeec52b` | Also deletes `install-dev-tools.sh` and `generate-package-matrix.sh`. The next commit, `069cc24d`, says that it does, but only removes mentions |

## Left for later, does not hold up a release

- [ ] C58 follow-up, 2026-12-29. Retire the old **user** updater on the affected host. Commit `2aeec52b` removed the Home Manager definitions, but `codebase-memory-mcp-update.timer` is still enabled and active and its linked service exited 1. At the next approved switch, check who owns both links and remove the obsolete pair through that owner. Keep the UI and health timer. Verify the updater is no longer scheduled and no longer appears in `systemctl --user --failed` or `sys-audit --live`. Investigate other failures separately.
- **Fixed 2026-12-31.** `validate-config.sh --eval` now fails when a program or service throws while evaluating `enable`. The pinned Home Manager marks removed options as hidden with type `unspecified`. The query skips those placeholders. The [fixture](../../../../tests/bash/validate-config.bats) caught the old false success and both exit-only stubs. The five real profiles produced identical JSON before and after. CI still runs the text check.
- From the last ownership review, 2026-12-26. Nothing is lost today in any of these:
  - **Fixed December 31.** A named `--replace` previously let chezmoi delete a directory with a private file inside, without a copy. The [shared check](../../../../ops/lib/yours.sh) refuses a real directory marked for removal. The [final named apply](../../../../ops/lib/chezmoi-source.sh) refuses an unknown destination and checks every named path before forcing any of them. A directory is eligible only for permission changes. This covers conflicts reported by chezmoi. It cannot prevent another process changing a path after the check.
  - When a folder of ours becomes a file, `sys-update` prints a `--replace` command that cannot work. The advice above it, to move the folder away, is right.
  - After a pull, the hook says `chezmoi apply`. `mise run apply` also saves the list, so the next update asks less.
  - File names with a backslash, tab or double quote always ask. A file that another repository wrote and that has a line break in its name is replaced without a question.

## Not verified

- Every fix was tested with made-up data and stubs. No real install, switch, rollback, NixOS rebuild or uninstall was run.
- macOS, WSL2 and the Niri virtual machines.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- C18: sys-setup started as root without USER_NAME is refused, in the report and with --apply. A user recorded by an earlier run still counts, and USER_NAME=root given on purpose still works.
- C11: all seven sys-setup switches accept only 0 or 1, checked in one place (choose). A recorded 'true' is refused until the switch is given again.
- C40: sys-uninstall unsets the core.hooksPath of a checkout that was moved. The hook path of another checkout that still exists is kept and listed.
- C41: sys-uninstall ends with exit 1 and 'not finished' when Home Manager is installed but not on PATH. The hooks are still removed.
- C50: sys-backup reports a search folder, or a folder inside it, that cannot be read. An 'ignore' line silences it.
- C51: sys-backup counts edited files marked skip-worktree or assume-unchanged as changed. A file that a sparse checkout left out does not count, and the project is not written to.
- C60: MANIFEST.txt names each managed folder that is a link once, with its target.
- C61, repaired after the review: the printed restore command uses `cp -a` again and leaves MANIFEST.txt out. A linked folder of the user is no longer replaced: the link stays, cp names it and the command ends with an error. Everything else is restored.
