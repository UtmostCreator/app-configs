<div align="center">

# app-configs

**My dotfiles and system configuration for NixOS, Linux and WSL2.**
macOS is written, but was never run on a real Mac.

Built with Nix, Home Manager, nix-darwin, chezmoi and mise.

[Something broke?](#safety-and-recovery) · [Quick start](#quick-start) · [Platforms](#platforms) ·
[Commands](#daily-use) · [Documentation](#documentation)

</div>

## Why

A new computer should not depend on remembering every package, setting and tool
of the old one. Here those decisions are in Git.

- **See package changes first.** `sys-update` builds the new version, lists what will be added, changed and removed, and then asks once. On the Niri laptop it does not list packages yet.
- **A way back.** Dotfiles are copied before they are replaced, and the previous version of your programs stays available. This is not a backup of your files.
- **Choose what you install.** Work and personal profiles, with optional groups of tools.
- **One owner for each thing.** On each computer, one tool is responsible for a package or file, and checks look for conflicts.

This is a personal setup, not a general installer. Read it for ideas, or try the
preview before you use it.

## Platforms

| Platform | Set up by | Proven so far | Guide |
| --- | --- | --- | --- |
| NixOS with GNOME | Home Manager, plus `sys-setup` for the system | In daily use | [NixOS](docs/platforms/nixos/install.md) |
| NixOS with Niri | One NixOS system that includes the home | Installed; [acceptance still open](docs/work/active/T-0032-niri-trial-session/ticket.md) | [Niri](docs/platforms/nixos/niri-install.md) |
| Other Linux, desktop or CLI | Home Manager | Automated checks only | [Install](docs/getting-started/install.md) |
| WSL2 | A Windows script, then Home Manager; command line only | NixOS-WSL installed, updated and restarted on a real PC, restore tested (December 2026). Ubuntu not yet | [WSL2](docs/platforms/wsl/setup.md) |
| macOS (Apple Silicon) | nix-darwin, Home Manager, Homebrew | **Never run on a real Mac.** [Open work](docs/work/active/T-0046-macos-first-run-readiness/ticket.md) | [macOS](docs/platforms/macos/setup.md) |

On Windows itself, only [a small WSL setup](docs/architecture/project-scope.md) is automated.
What differs between the systems, and between work and personal: [comparison](docs/reference/profiles.md).

## Quick start

> [!WARNING]
> The installer replaces existing dotfiles, after copying the ones it manages.
> Read the preview before you answer `a` for apply.

These steps are for Linux, an existing NixOS, and a WSL2 that already runs. On a
Windows PC without it, start with the [WSL2 guide](docs/platforms/wsl/setup.md): its
script installs NixOS for you. For a new Niri laptop use
the [USB walkthrough](docs/platforms/nixos/kingston-install-walkthrough.md); once it
is installed, the [first-login guide](docs/platforms/nixos/niri-first-boot-handoff.md). On a
Mac, read the [macOS guide](docs/platforms/macos/setup.md) first.

**Before you start**

- You need Git, Bash and internet access.
- Your login name must be the `username` in `nix/vars/default.nix`. Otherwise the installer stops. For your own copy, change it there first; the comment names a second file to change.
- `sudo` is needed for step 3, for the macOS switch, and perhaps to install Nix.
- A first install downloads about 8 GB and usually takes 15 to 35 minutes.

**Steps**

1. Get the repository and try a dry run. It asks the same questions as the installer, but applies nothing. It can use temporary files and caches.

   ```bash
   git clone https://github.com/UtmostCreator/app-configs.git ~/app-configs
   cd ~/app-configs
   bash ops/install.sh --dry-run
   ```

   Without Nix it cannot list packages yet. Step 2 shows that list and waits for your answer.

2. Install.

   ```bash
   bash ops/install.sh
   ```

   It asks before its first change, and again, with the changes shown, before it replaces your dotfiles.

3. On NixOS only, once: look at the system changes, then apply them. They include fish as the login shell and the London time zone, and on a desktop Docker and Tailscale.

   ```bash
   bash ops/system-setup.sh
   sudo bash ops/system-setup.sh --apply
   ```

4. Open a new terminal in `~/app-configs`. Replace the example name and email in `home/.chezmoidata/personal.yaml`, then apply them. Git ignores this file; never commit it.

   ```bash
   mise run apply
   ```

5. Check the result. It names what is still open.

   ```bash
   sys-readiness
   ```

To change your choice later, run `bash ops/install.sh --reconfigure`.
[Profiles and groups](docs/getting-started/install.md#choose-what-to-install-install-selection)

## Daily use

| Command | What it does | Changes something? |
| --- | --- | --- |
| `sys-readiness` | Checks whether this computer is set up | No |
| `sys-update --dry-run` | Shows the update steps | No |
| `sys-update` | Updates programs, tools and dotfiles | After a yes |
| `sys-update-log` | Shows the last update | No |
| `sys-cleanup` | Clears caches; keeps every version | After a yes |
| `sys-backup projects` | Lists Git projects with work that may exist only here. It makes no backup | No |
| `sys-setup` | Shows the NixOS system changes | Only with `sudo` and `--apply` |

On the Niri laptop, `sys-update` and `sys-cleanup` only report until you add
`--apply`. [All maintenance commands](docs/reference/commands.md)

What `sys-update` shows before it asks (from a test repository):

```text
Plan
  INFO  package changes      Will change: 1 upgraded, 1 downgraded, 1 added, 2 removed
  INFO  will add             fd
  INFO  will downgrade       fzf 2.0 → 1.9
  INFO  will remove          docker-buildx, navi
  INFO  managed files        1 to write
  INFO  not listed           new versions from mise and nix profile; they come after this step
Install this version on linux-desktop? 2 package entries will be removed. [y/N]
```

## Safety and recovery

| Something broke | Start here |
| --- | --- |
| Programs, after an update | `sys-update rollback`. On Niri add a version number and restart. On macOS also run the command it prints. [Details](docs/reference/glossary.md#which-undo-do-i-need) |
| A dotfile | [Restore it from a snapshot](docs/getting-started/install.md#restore-dotfiles-from-a-snapshot), one file at a time |
| The system, or you are not sure | [Which undo do I need?](docs/reference/glossary.md#which-undo-do-i-need) |

What this does **not** protect:

- Snapshots hold only the dotfiles managed here, not your whole home folder.
- An older version brings back programs and settings, not deleted documents. It does not undo upgrades by Homebrew or `mise`.
- Backups are not built yet. Keep your own.

## How it works

Each tool owns its own part. They are not steps of one pipeline.

```mermaid
flowchart TB
  ops["sys-* commands<br/>install · update · clean · check"]
  ops --> hm["Nix + Home Manager<br/>programs, user services"]
  ops --> chezmoi["chezmoi<br/>dotfiles"]
  ops --> mise["mise<br/>language versions, repository tasks"]
  ops --> darwin["nix-darwin + Homebrew<br/>macOS system and apps"]
  ops --> nixos["sys-setup<br/>NixOS system"]
```

The programs from the Nix flake are locked to exact versions. Homebrew apps,
and tools you add yourself with `mise` or `nix profile`, are not, so two computers
can differ there.
[Who owns what](docs/architecture/tool-ownership.md)

## Checks

`mise run ci:local` runs the same checks as GitHub on every push to `main`: shell
tests, configuration rules and Nix. GitHub also tests the Windows setup scripts.
These checks do not prove that an installation works on a real computer; the
[platform table](#platforms) says where that was done.
[How bugs are found](docs/reference/bug-detection.md)

## Documentation

| I want to | Read |
| --- | --- |
| Install, update, clean up or remove | [Install and maintain](docs/getting-started/install.md) |
| Change something in this repository | [Make a change](docs/shared/overview/conventions.md) |
| Know the rules behind it | [What we hold to](docs/shared/overview/conventions.md#what-we-hold-to) |
| Fix a common problem | [Common problems](docs/getting-started/install.md#common-problems) |
| See which apps are installed | [App catalogue](docs/reference/app-catalog.md) |
| Look up a shortcut | [CLI shortcuts](docs/reference/cli-shortcuts.md) |
| Know why something was chosen | [Decisions](docs/architecture/decisions/index.md) |
| Report a security problem | [Security](SECURITY.md) |
| Find anything else | [All documentation](docs/index.md) |

No licence has been chosen yet.
