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

Status: open (C1 to C4 are done and C7 is approved; the other rows wait for the owner)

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
| C6 | `sys-install` | It does not take the lock that `sys-update` uses, so both can switch at the same time | Refuse while an update runs | Run |
| C7 | `sys-setup` | It reads and edits Nix files as text. Most of its faults come from that | Approved: see "A simpler sys-setup" | Code |
| C8 | `sys-update --force` | A dotfile that is edited while the update builds is overwritten, and no copy is kept | Copy such files again just before they are written | Run |

## Other choices

| ID | Command | Problem | Choice | How known |
| --- | --- | --- | --- | --- |
| C10 | `sys-setup`, `sys-install` | A linked `configuration.nix`, `selection.toml` or host file becomes a normal file (see T-0095 R5) | Refuse, or follow the link | Run |
| C11 | `sys-setup` | `true` for a switch that takes 0 or 1 is recorded, then ignored or fatal in the next run | Refuse other values | Run |
| C12 | `sys-setup` | `USER_NAME` is not kept by a later run | Record it, or say so in the help | Run |
| C13 | `sys-setup` | An own `app-configs-docker.nix` that `configuration.nix` imports is overwritten | Leave it alone | Run |
| C14 | `sys-setup` | An import that an older version put into the wrong list is not repaired | Stop and name the line | Run |
| C15 | `sys-setup` | Docker comes back where an older version recorded no "off" | Keep, and document it | Run |
| C16 | `sys-setup` | Docker or stability turned off while `configuration.nix` still names one of its options | Keep the import without the switch | Code |
| C17 | `sys-setup` | On a first run, fish or any `nix.gc` line in `configuration.nix` means no login shell or no weekly clean-up | Keep ADR-0017, or add the missing part | Run, Code |
| C18 | `sys-setup` | Started from a root login, without `sudo` and `USER_NAME`, it sets up root as the user | Refuse without `USER_NAME`, as `tailscale-setup.sh` does | Run |
| C20 | `sys-update` | `mise upgrade` depends on the folder where it is started | Always run it from the home folder | Run |
| C21 | Niri `sys-update` | After an unfinished update that renamed the boot entry, a retry waits for a restart | Say so in the message | Run |
| C22 | Niri `sys-update` | After a rollback, a corrected version cannot be staged | Name the command that clears the staged one | Code |
| C30 | `sys-install` | A `selection.toml` that links to a missing file counts as "no selection" | Stop, as for the host file | Run |
| C31 | `sys-install` | It says "will be replaced" for a file that is deleted | "replaced or removed" | Run |
| C32 | `sys-install` | Files from the person's own chezmoi repository are replaced without being named; a copy is kept | Name them | Run |
| C33 | `sys-install` | Another time zone than Europe/London always ends as "degraded" (see T-0094 N12) | Compare with the recorded zone | Run |
| C34 | `bootstrap.sh` | It does not refuse when chezmoi belongs to another checkout | Refuse, as `sys-update` does | Run |
| C35 | `bootstrap.sh` | The check of the switch comes after the dotfiles are written | Check first | Run |
| C36 | `bootstrap.sh` | "No" to the second question leaves the declined computer type in a new `personal.yaml` | Remove a file that this run created | Run |
| C37 | `sys-install` | The check for colliding packages comes after the dotfiles are written (as C35) | Check first | Code |
| C40 | `sys-uninstall` | After the checkout was moved, the old hook setting stays | Unset it | Run |
| C41 | `sys-uninstall` | It says "done" while Home Manager is still installed | End with an error code | Run |
| C50 | `sys-backup` | A search folder that cannot be read gives OK | Warn | Run |
| C51 | `sys-backup` | Edited files marked `skip-worktree` or `assume-unchanged` give OK | Count them as changed | Run |
| C52 | `sys-backup` | Commits left in a removed submodule, Git notes, and commits rewritten by `filter-branch` give OK | Document the limit | Run |
| C53 | `sys-backup` | A server that is a folder on the same computer counts as a server | Own message | Run |
| C54 | `sys-backup` | Files covered by the global ignore file count as new | Read that one setting | Run |
| C55 | `sys-backup` | `search-depth` counts the `.git` folder; linked projects are not followed | Say so in the help | Run |
| C56 | `sys-backup` | `safe.directory` is not read; the bare folder of worktrees is always "new" | Document it | Run |
| C57 | `sys-backup` | With several servers, the newest date is shown | Show the oldest | Run |
| C60 | Snapshot | A managed folder that is a link is not recorded as a link | Add a line to the manifest | Run |
| C61 | Snapshot | The printed restore command also copies `MANIFEST.txt`, and cannot replace a folder by a link | Move the manifest out of the copied folder | Run |

## A simpler sys-setup

`sys-setup` searches `configuration.nix` and `flake.nix` as text, to see what they set and where its import belongs. Each round found another way to write the same Nix that it misread. The owner agreed to replace this, and no more text searches are added. Two changes remove the cause:

- Write our settings with a lower priority (`lib.mkOverride 900`). A value in `configuration.nix` then wins, whatever its form, and nothing has to be left out.
- After the wiring and before the switch, ask Nix whether the system that is built loads `app-configs-extra.nix`. If not, restore and stop.

Tried on 2026-12-25 with the NixOS modules of the pinned nixpkgs, evaluated and not built:

| Question | Result |
| --- | --- |
| Does a value in `configuration.nix` win over ours, without a conflict? | Yes: as a literal, in block form, with `mkIf`, from another option, and when it is the same value |
| Does ours win over a `lib.mkDefault`? | Yes |
| Can Nix tell whether the module is loaded? | Yes, with a marker option in our module. It answers "no" for an import inside `/* */` on the same line and for an import in another host, where a plain text search finds the name. It works with and without a flake |

Three settings need more than the lower priority:

- `nix.settings.trusted-users` is a list. It stays at the normal priority, so that Nix joins both lists. With a lower one, a list in `configuration.nix` would remove the user from it.
- The login shell needs `lib.mkIf config.programs.fish.enable`. Otherwise fish turned off in `configuration.nix` leaves fish as the login shell.
- `time.timeZone` keeps `lib.mkForce`. The stock installer writes a zone, and that one would win.

Still open: the change itself, and a run on a real NixOS machine with `--apply`, a rebuild and a rollback.

### Disk settings

The owner approved this on 2026-12-25. The system's Nix configuration becomes the only owner of `fsync-store-paths`. It makes damage by a power cut less likely; it is no full protection. Done when, in a virtual machine:

- `fsync-store-paths` and `fsync-metadata` are on, shown by what the Nix daemon does and not only by its configuration file
- a user who is not trusted updates with the protection on
- the extra time is measured against the settings of today
- only then the setting for each command in `ops/lib/to-disk.sh` goes, for computers that have the new one

## Not verified

- Every fix was tested with made-up data and stubs. No real install, switch, rollback, NixOS rebuild or uninstall was run.
- macOS, WSL2 and the Niri virtual machines.
