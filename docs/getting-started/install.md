---
documentation:
  schema_version: 1
  id: DOC-0005
  kind: guide
  status: active
  summary: "Install & maintenance guide"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Installation and maintenance

Use this guide for the standalone installer and daily maintenance.
Start with the [README quick start](../../README.md#quick-start) for a checkout
and the required account settings. For a fresh integrated system or a new
platform, start with the [Niri](../platforms/nixos/niri-install.md),
[NixOS-WSL](../platforms/wsl/setup.md) or [macOS](../platforms/macos/setup.md) guide.

<a id="0-am-i-all-set--check-in-one-command"></a>

## Check system readiness

```bash
sys-readiness
```

On standalone hosts, `ALL SET` means required checks passed and no TODOs
remain. Follow any `[MISS]` or `[TODO]` entries.
[Readiness results by exit code](../reference/commands.md#readiness-results)

<a id="do-i-need-nixos-rebuild-switch"></a>

### Apply NixOS system settings

On standalone NixOS, review changes to the login shell, store maintenance and
time zone before applying the system layer.

```bash
sys-setup
```

If the plan matches your machine, apply it. This needs root, backs up affected
configuration and rebuilds the system.

```bash
sudo sys-setup --apply
```

If the command reports `boot` on NixOS-WSL, the rebuild takes effect after
restarting the distribution. Use the [NixOS rebuild guide](../platforms/nixos/rebuild.md)
for conflicting settings, build failures or rollback. Niri has an
[integrated update procedure](../platforms/nixos/niri-first-boot-handoff.md#adopt-this-profile-on-an-existing-niri-installation).

<a id="1-install"></a>

## Install

Back up personal data before installing. From a terminal in the checkout,
preview the host and profile choices.

```bash
bash ops/install.sh --dry-run
```

A fresh machine may lack Nix or chezmoi, which limits package and file checks.
If the target matches your intent, run the installer.

```bash
bash ops/install.sh
```

Answer `y` to add missing tools. The installer builds the selected
configuration, snapshots managed dotfiles and shows changes before the second
`y` writes dotfiles and switches. Declining then leaves the tools already added.
On a rerun it reuses existing tools where possible. Review each proposed change.

A conflicting file of yours needs its own `--replace=PATH` approval and a copy.
A directory in the way of a managed file blocks the install. `--yes` answers
the two installation confirmations. It requires no terminal for those two
questions and leaves all conflict checks in place.

<a id="remember-linux-desktop-or-linux-cli"></a>

### Select the Linux host type

On plain Linux choose `linux-desktop` or `linux-cli` at the host prompt.
Use `bash ops/install.sh --host linux-cli --dry-run` to preview a different
host choice. `--host` sets the type explicitly. `--reconfigure` reopens the choice
on plain Linux. A saved choice lives in
`${XDG_CONFIG_HOME:-$HOME/.config}/app-configs/host`.

An explicit `HOST_PROFILE` takes precedence. Use `bash ops/detect-host.sh --source`
to diagnose the effective choice or an invalid host file. If the installer
reports that the saved host disagrees with the machine-local chezmoi settings,
correct the reported `hostProfile` and `gui` values before applying dotfiles.

<a id="choose-what-to-install-install-selection"></a>

### Choose packages and profiles

An interactive standalone install without a saved selection can prompt for a
profile and optional groups. Review the preview before answering `a` to save
the selection, `c` to change it or `q` to stop. Quitting keeps earlier work such
as installed tools. An existing selection is reused unless you choose another.

`--profile NAME` skips the selection questions and replaces saved group
overrides with the named profile. Installation confirmations still apply.
`bash ops/install.sh --reconfigure` opens the selection again in a terminal.
Preview the effect with `--dry-run` before changing a selection.

An invalid selection prevents activation. Earlier steps may have left tools,
local state or cached builds behind. The
[command reference](../reference/commands.md#selection-errors-and-earlier-changes)
explains which steps can run first. Removing a group can remove Nix packages
from PATH at activation. Homebrew casks can remain installed, and existing
application data stays. [Profiles and optional groups](../reference/profiles.md#optional-groups-and-local-selection)

### Check the install result

`Install complete` means the installer reported no degraded steps.
`finished with degraded steps` exits 0 and lists the remaining actions. A
required failure exits non-zero and prints an `[install:error]` line. Open a new
terminal and [check system readiness](#check-system-readiness).

<a id="keep-it-updated--the-brewup-equivalent"></a>

## Update your system

<a id="see-what-the-next-update-would-change---selection-diff"></a>

### Preview pending changes

On standalone hosts, `sys-update --selection-diff` compares the declared
configuration with the installed state without activating changes.
Wait for any active update to finish before relying on the comparison.
It reports additions, removals, conflicts and checks it could not complete.

```bash
sys-update --selection-diff
```

The usual results are exit 0 (in sync), 10 (changes pending) and 11 (action
required). Use `--json` for automation. See the
[selection diff reference](../reference/commands.md#selection-diff) for flags,
failure exits and the JSON contract.

### Apply an update

On standalone hosts, start with the planned steps. For the declared package
and dotfile changes against the installed state, use
[Preview pending changes](#preview-pending-changes).

```bash
sys-update --dry-run
```

Run the update from a clean checkout. It may fast-forward the checkout,
write logs and save snapshots before it asks. Check the package and file
changes at the confirmation. Declining leaves the pulled commits and
snapshots in place and skips activation.

```bash
sys-update
```

The runtime browser gate applies to `linux-desktop`. Each host still checks
that activation reached the built target. Changed pins are committed only
after activation and any required runtime gate. Hook and commit failures
can leave an active update with uncommitted pins. If activation fails,
the updater attempts to recover pins, but the profile or dotfiles may have
changed. Read `sys-update-log` and follow [Undo an update](#undo-an-update).
Leave `--gc` off while [real generation pruning is on hold](../work/active/T-0079-safe-rollback-generations/ticket.md#owner-decision-2026-12-23).

On Niri, `sys-update` reports the booted system, generation and checkout.
`sys-update --apply` stages the clean checkout for the next boot using the
existing pins. Use the [Niri maintenance procedure](../platforms/nixos/niri-first-boot-handoff.md#adopt-this-profile-on-an-existing-niri-installation).

### Undo an update

Choose the route in [Which undo do I need?](../reference/glossary.md#which-undo-do-i-need).
On standalone hosts, preview the rollback from the checkout used for the update.

```bash
sys-update rollback --dry-run
```

Check the recorded generation and pins before proceeding. Rollback preserves
later edits where it can detect them. Dotfiles from the snapshot need separate
recovery. On macOS, run the activation command printed by rollback to switch
systems. On Niri, select a known-good generation for the next boot instead.

```bash
sys-update rollback
```

Review `sys-update-log` if the update failed. After recovery, run
`sys-readiness` and check the application or service that failed.

## Restore dotfiles from a snapshot

Use the snapshot path printed by the installer or rollback. The snapshot covers
managed dotfiles. Check its `MANIFEST.txt` before selecting a file.

1. Set the directory name and the path relative to your home. Use absolute paths
   through these variables so the commands work from any directory. The example
   uses `.bashrc`. Stop if the expected snapshot or file is missing.

   ```bash
   snapshot="$HOME/.local/state/dotfiles-snapshots/REPLACE_WITH_UTC_DIRECTORY"
   file='.bashrc'
   test -f "$snapshot/MANIFEST.txt" && test -f "$snapshot/$file" && test ! -L "$snapshot/$file" &&
     diff -- "$snapshot/$file" "$HOME/$file"
   ```

   A `diff` exit of 1 means the files differ. If the destination is missing,
   inspect the snapshot copy directly. Stop on other comparison errors. These
   steps cover regular files. For a symbolic link, inspect the link and its
   target separately.

2. Save your current file somewhere safe if it exists, then restore the single
   file you reviewed. Stop if the destination is a directory or you cannot verify
   that the path is the one you intend to replace.

   ```bash
   test -f "$snapshot/MANIFEST.txt" && test -f "$snapshot/$file" && test ! -L "$snapshot/$file" &&
     test ! -L "$HOME/$file" && test ! -d "$HOME/$file" &&
     cp -a -- "$snapshot/$file" "$HOME/$file"
   ```

3. Check the restored file before using it. If the edit should survive future
   updates, make the corresponding change in the repository source under `home/`.

<a id="3-clean-up-safely-non-destructive-by-default"></a>

## Cache cleanup and generation retention

Routine cache maintenance preserves existing generations. Generation pruning is
[on hold until S01 closes](../work/active/T-0079-safe-rollback-generations/ticket.md#owner-decision-2026-12-23).

```bash
sys-cleanup --dry-run
```

Review the cache actions and generation count. For cache maintenance, run
`sys-cleanup` on standalone hosts or `sys-cleanup --apply` on Niri.
Rebuildable caches can be removed at the cost of future downloads or builds.

### Preview generation pruning while it is on hold

On standalone hosts, use `sys-cleanup --gc --dry-run` for inspection only.
Generation pruning requires two earlier verified generations. Do not apply
pruning, including through `sys-update --gc`, while the hold is open.
See the [retention policy](../architecture/decisions/0063-nixos-recovery-retention.md)
and [how to record a verified version](../reference/commands.md#record-a-generation).
Niri refuses `--gc`.

### Clear other caches by hand

Some caches can also be deleted to free space. Close apps and running builds first,
and make sure the files can be made again. Later builds can be slower and need the
network.

| Cache | Command |
| --- | --- |
| Go builds | `go clean -cache` |
| npm downloads | `npm cache clean --force` |
| `uv` and pnpm, unused entries only | `uv cache prune`, `pnpm store prune` |
| Gradle builds | `gradle --stop`, then delete the files in `~/.gradle/caches/build-cache-1` |
| Nix store paths that nothing uses | `nix-collect-garbage` |

- **Never add `-d` to `nix-collect-garbage`.** It deletes the versions you can go back to. See [ADR-0063](../architecture/decisions/0063-nixos-recovery-retention.md).
- **Do not empty `~/.cache` as a whole.** It can hold review logs, search indexes and downloaded models.
- **Do not delete `~/.npm/_npx` while an AI session runs.** It can hold a running tool.
- `uv cache clean` can free much less than the size of its folder: `uv` can share those files with your project environments.

<a id="6-uninstall--handoff"></a>

## Uninstall

```bash
bash ops/uninstall.sh
```

Review what it would remove before applying.

```bash
bash ops/uninstall.sh --apply
```

`--apply` unsets `core.hooksPath` (only when it is the installed hooks
directory), deletes `<git-common-dir>/app-configs-hooks`, and removes
lefthook-generated hooks. It never runs `lefthook uninstall`.

It asks for confirmation and reports what remains. A failed removal exits 1.

Never removes Nix itself and never deletes snapshots under
`~/.local/state/dotfiles-snapshots/`.

<a id="partial-commits-and-the-git-hooks"></a>

See [Git hooks and partial commits](../shared/overview/conventions.md#git-hooks-and-partial-commits) for contributor procedures.

## Common problems

| Problem | What to do |
| --- | --- |
| A standalone `sys-*` command is not found | Open a new terminal after installation and check that the user bin directory is on PATH |
| The shell is not fish | Open a new terminal. If the NixOS login shell needs a change, preview it with `sys-setup` |
| `sys-readiness` says NixOS system settings need attention | Review `sys-setup` before deciding whether to apply its changes |
| `sys-readiness` says `NOT READY` | Resolve the `[MISS]` items, then rerun `sys-readiness` |
| `sys-install` or `sys-update` stops at a file of yours | Make the same change in `home/`. Then allow that file: `--replace=~/.bashrc`. A copy is kept |
| Mac apps are missing | Check Homebrew and nix-darwin: [macOS guide](../platforms/macos/setup.md) |
| No windows or desktop apps on WSL2 | Expected: WSL2 is command line only here |

For failed commits or pushes, see [Git hooks and partial commits](../shared/overview/conventions.md#git-hooks-and-partial-commits).
