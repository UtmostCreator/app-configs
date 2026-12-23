---
documentation:
  schema_version: 1
  id: DOC-0092
  kind: index
  status: active
  summary: "Install and maintain app-configs on supported hosts"
  review:
    approval_ref: unknown
    summary_by: agent
---

<div align="center">

# app-configs

**One repository to set up, update and recover my development computers: NixOS, Linux, macOS and WSL2.**

Built with Nix, Home Manager, nix-darwin, chezmoi and mise.

[Quick start](#quick-start) · [Platforms](#platforms) · [Commands](#daily-use) ·
[Recovery](#safety-and-recovery) · [Documentation](#documentation)

</div>

## Why

A new computer should not depend on remembering every package, setting and tool
of the old one. Here those decisions are in Git, and each change can be looked
at before it happens.

- **See it first.** `sys-update` builds the new version, lists what will be added, changed and removed, and then asks once. The Niri laptop has its own update command, which does not list packages yet.
- **Choose what you install.** Work and personal profiles, with optional groups of tools.
- **Go back.** Dotfiles are copied before they are replaced, and the previous version of your programs stays available.
- **One owner for each thing.** Every package and file belongs to exactly one tool.
- **The same commands everywhere.** Shell, editor, Git and maintenance work alike on each platform.
- **Checked.** Automated tests, configuration checks, a secret scan before each push, and written [decisions](docs/architecture/decisions/index.md).

What `sys-update` shows before it asks (from a test repository):

```text
Plan
  INFO  package changes      Will change: 1 upgraded, 1 downgraded, 1 added, 2 removed
  INFO  will add             fd
  INFO  will downgrade       fzf 2.0 → 1.9
  INFO  will remove          docker-buildx, navi
  INFO  managed files        1 to write
  INFO  not listed           new versions from mise and nix profile; they come after this step
Install this version? 2 package entries will be removed. [y/N]
```

## Platforms

| Platform | Set up by | Proven so far | Guide |
| --- | --- | --- | --- |
| NixOS with GNOME | Home Manager, plus `sys-setup` for the system | In daily use | [NixOS](docs/platforms/nixos/install.md) |
| NixOS with Niri | One NixOS system that includes the home | Installed; [acceptance still open](docs/work/active/T-0032-niri-trial-session/ticket.md) | [Niri](docs/platforms/nixos/niri-install.md) |
| Other Linux, desktop or CLI | Home Manager | Automated checks only | [Install](docs/getting-started/install.md) |
| WSL2 | Home Manager, CLI only | NixOS-WSL on a real PC; Ubuntu not yet | [WSL2](docs/platforms/wsl/setup.md) |
| macOS (Apple Silicon) | nix-darwin, Home Manager, Homebrew | **Never run on a real Mac.** [Open work](docs/work/active/T-0046-macos-first-run-readiness/ticket.md) | [macOS](docs/platforms/macos/setup.md) |

On Windows itself, only [a small WSL setup](docs/architecture/project-scope.md) is automated.

## Quick start

> [!WARNING]
> This is a personal configuration. The installer replaces existing dotfiles,
> after copying the ones it manages. Read the preview first.

These steps are for Linux, WSL2 and an existing NixOS. For a new Niri laptop use
the [USB walkthrough](docs/platforms/nixos/kingston-install-walkthrough.md); once it
is installed, the [first-login guide](docs/platforms/nixos/niri-first-boot-handoff.md). On a
Mac, read the [macOS guide](docs/platforms/macos/setup.md) first.

You need Git, Bash and internet access.

1. Get the repository and look at the preview. It can use temporary files and caches, but applies nothing.

   ```bash
   git clone https://github.com/UtmostCreator/app-configs.git ~/app-configs
   cd ~/app-configs
   bash ops/install.sh --dry-run
   ```

2. Install. The first run in a terminal asks which kind of computer this is and what you want.

   ```bash
   bash ops/install.sh
   ```

3. On NixOS only, once: set up the system part.

   ```bash
   sudo bash ops/system-setup.sh --apply
   ```

4. Open a new terminal and check the result. It names what is still open.

   ```bash
   sys-readiness
   ```

Then put your name and email for Git in `home/.chezmoidata/personal.yaml` and run
`mise run apply`. Git ignores that file; never commit it.

**When `sudo` is needed:** for step 3, for the macOS switch, and perhaps when Nix
is installed for the first time.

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
`--apply`. [All commands](docs/reference/commands.md)

## Safety and recovery

| Something broke | Start here |
| --- | --- |
| Programs, after an update | `sys-update rollback`; the effect differs on Niri and macOS |
| A dotfile | [Restore it from a snapshot](docs/getting-started/install.md#restore-dotfiles-from-a-snapshot), one file at a time |
| The system, or you are not sure | [Which undo do I need?](docs/reference/glossary.md#which-undo-do-i-need) |

What this does **not** protect:

- Snapshots hold only the dotfiles managed here, not your whole home folder.
- An older version brings back programs and settings, not deleted documents.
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

The programs from the Nix flake are locked to exact versions. Homebrew apps, and
the base tools the installer adds with `nix profile`, are not, so two computers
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
| Fix a common problem | [Common problems](docs/getting-started/install.md#common-problems) |
| See which apps are installed | [App catalogue](docs/reference/app-catalog.md) |
| Look up a shortcut | [CLI shortcuts](docs/reference/cli-shortcuts.md) |
| Know why something was chosen | [Decisions](docs/architecture/decisions/index.md) |
| Report a security problem | [Security](SECURITY.md) |
| Find anything else | [All documentation](docs/index.md) |
