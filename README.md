<div align="center">

# app-configs

**Personal dotfiles and system configuration for NixOS, other Linux distributions, WSL2 and macOS.**

<p>
  <a href="https://github.com/UtmostCreator/app-configs/stargazers"><img alt="Stars" src="https://img.shields.io/github/stars/UtmostCreator/app-configs?style=for-the-badge&amp;labelColor=363a4f&amp;logoColor=cad3f5&amp;logo=github&amp;label=Stars&amp;color=eed49f"></a>
  <a href="https://github.com/UtmostCreator/app-configs/commits/main"><img alt="Last commit" src="https://img.shields.io/github/last-commit/UtmostCreator/app-configs/main?style=for-the-badge&amp;labelColor=363a4f&amp;logoColor=cad3f5&amp;logo=git&amp;color=a6da95"></a>
  <a href="https://github.com/UtmostCreator/app-configs/actions/workflows/ci.yml?query=branch%3Amain+event%3Apush"><img alt="CI status for pushes to main" src="https://img.shields.io/github/actions/workflow/status/UtmostCreator/app-configs/ci.yml?branch=main&amp;event=push&amp;style=for-the-badge&amp;labelColor=363a4f&amp;logoColor=cad3f5&amp;logo=githubactions&amp;label=CI"></a>
  <a href="docs/index.md"><img alt="Read the documentation" src="https://img.shields.io/badge/Docs-Read-c6a0f6?style=for-the-badge&amp;labelColor=363a4f&amp;logoColor=cad3f5&amp;logo=readthedocs"></a>
</p>

[Installation](#quick-start) · [Platforms and validation](#platforms) ·
[Maintenance commands](#daily-use) · [Recovery](#safety-and-recovery) ·
[Documentation index](docs/index.md)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset=".github/assets/brand/hero-dark.svg">
  <source media="(prefers-color-scheme: light)" srcset=".github/assets/brand/hero-light.svg">
  <img src=".github/assets/brand/hero-light.svg" alt="One Git repository with configurations for NixOS, other Linux distributions, NixOS-WSL and Apple Silicon Macs" width="960">
</picture>

</div>

## Why

- **Preview updates.** The standalone updater shows candidate package changes before asking to activate. Niri reports the booted system and checkout.
- **Recover after an update.** The installer saves managed dotfiles before replacing them. Nix rollback uses a retained generation. macOS rollback requires manual activation and is untested on hardware.
- **Choose tools by machine.** Use work or personal profiles with optional tool groups.
- **Find the right place to edit.** Each managed package or file has one owner. Checks look for conflicts.

## Platforms

| Platform | Configuration tools | Validation status | Installation guide |
| --- | --- | --- | --- |
| NixOS with GNOME | Home Manager, plus `sys-setup` for the system | In daily use | [NixOS](docs/platforms/nixos/install.md) |
| NixOS with Niri | One NixOS system that includes the home | Installed; [acceptance still open](docs/work/active/T-0032-niri-trial-session/ticket.md) | [Niri](docs/platforms/nixos/niri-install.md) |
| Other Linux, desktop or CLI | Home Manager | Automated checks only | [Install](docs/getting-started/install.md) |
| WSL2 (NixOS-WSL) | Windows bootstrap and Home Manager; command line only | Tested on a real PC; WSL export restored (December 2026) | [WSL2](docs/platforms/wsl/setup.md) |
| macOS (Apple Silicon) | nix-darwin, Home Manager, Homebrew | **Never run on a real Mac.** [Open work](docs/work/active/T-0046-macos-first-run-readiness/ticket.md) | [macOS](docs/platforms/macos/setup.md) |

On Windows itself, automation is limited to the [WSL bootstrap](docs/architecture/project-scope.md).
See [systems and profiles](docs/reference/profiles.md) for the package and setting differences.

## Quick start

> [!WARNING]
> Back up your data separately before installing. The installer snapshots managed
> dotfiles before writing them. A conflicting file of yours requires its own
> `--replace` approval. Read the diff before answering `y` to write dotfiles.

Follow the steps below on an existing GNOME-based NixOS system or another Linux
distribution. These setups use standalone Home Manager, which manages your
user environment separately from the operating system. Niri includes Home
Manager in the system itself.

- **Niri:** Use the [USB walkthrough](docs/platforms/nixos/kingston-install-walkthrough.md) for a fresh install or the [first-boot and upgrade guide](docs/platforms/nixos/niri-first-boot-handoff.md) for an installed system.
- **NixOS-WSL:** Use the [WSL2 guide](docs/platforms/wsl/setup.md) for Windows bootstrap, updating an existing setup, and readiness checks.
- **macOS:** Use the [macOS setup guide](docs/platforms/macos/setup.md).

**Before you start**

- You need Git, Bash, curl and internet access.
- The installer requires your login name to match the configured username. Step 2 shows where to set it.
- You may need `sudo` to install Nix. Applying NixOS system settings also requires it.
- Allow several gigabytes and time to download or build the packages for your profile.

**Steps**

1. Clone the repository and enter the checkout. If you maintain a fork, clone your fork instead.

   ```bash
   git clone https://github.com/UtmostCreator/app-configs.git ~/app-configs
   cd ~/app-configs
   ```

2. Set `username` in [nix/vars/default.nix](nix/vars/default.nix) and the matching username default in [nix/modules/nixos/docker.nix](nix/modules/nixos/docker.nix) to your login name.

   On an unfamiliar machine, check the selected profile against the
   [platform guide](docs/platforms/index.md) first. Use that machine’s disk
   layout, graphics settings, and local identity. Keep private settings and
   credentials out of Git. Make sure you can open an independent backup before
   replacing an existing system.

3. Preview the install. It may ask for a host or profile choice and use temporary files or caches. Without Nix it cannot list package changes. It may also be unable to identify existing file conflicts on a fresh checkout.

   ```bash
   bash ops/install.sh --dry-run
   ```

4. Install once the preview matches the intended host and profile.

   ```bash
   bash ops/install.sh
   ```

   This is the same command on macOS, Linux and WSL2. Later, inside the checkout, `mise run setup` does the same. A new NixOS laptop is different: it is [installed from a USB stick](docs/platforms/nixos/niri-install-media.md#the-short-route-three-commands), always with Niri, and afterwards needs only `niri-setup`.

   It asks before installing tools and again before writing dotfiles and switching. If you decline the second question, tools installed earlier stay in place.

5. On the GNOME-based NixOS system, [review and apply any needed system settings](docs/getting-started/install.md#do-i-need-nixos-rebuild-switch).

6. Open a new terminal in `~/app-configs`. Replace the example name and email in `home/.chezmoidata/personal.yaml`, then apply them. Git ignores this file. Never commit it.

   ```bash
   mise run apply
   ```

7. Check the result. `ALL SET` means the readiness checks passed and no TODOs remain.

   ```bash
   sys-readiness
   ```

To change your choice later, run `bash ops/install.sh --reconfigure`.
[Profiles and groups](docs/getting-started/install.md#choose-what-to-install-install-selection)

## Daily use

| Command | What it does | Side effects |
| --- | --- | --- |
| `sys-readiness` | Checks tools, configuration and remaining setup work | Report only |
| `sys-update --dry-run` | Shows the update steps | Skips pull, activation and the update log. Git or tool checks may refresh local metadata |
| `sys-update` | Prepares an update and asks before activation on standalone hosts | May pull commits and save snapshots before the question |
| `sys-update-log` | Shows the last standalone update | Opens its saved log in `less` |
| `sys-cleanup` | Clears caches; keeps every version | After a yes |
| `sys-backup projects` | Lists Git projects with work that may exist only here | Uses temporary files. Creates no backup |
| `sys-setup` | Previews system changes on standalone NixOS | Uses temporary files. Writing configuration and rebuilding require `sudo` and `--apply` |

On Niri, `sys-update --apply` stages the system for the next boot. `sys-update`
and `sys-cleanup` report by default. [Example update plan from a test repository](docs/reference/commands.md#example-update-preview)

## Safety and recovery

| Something broke | Start here |
| --- | --- |
| Programs or the operating system | [Choose the rollback for your platform](docs/reference/glossary.md#which-undo-do-i-need) |
| A dotfile | [Restore it from a snapshot](docs/getting-started/install.md#restore-dotfiles-from-a-snapshot), one file at a time |
| A lost disk or computer | [Recover on a replacement machine](docs/shared/operations/README.md#machine-loss-recovery) |

Dotfile snapshots cover managed files only. A rollback restores the recorded
Nix programs and settings. It cannot recover deleted documents or undo
Homebrew and `mise` upgrades. Keep a separate backup. A sample Kopia restore
succeeded, and [full independent recovery](docs/work/active/T-0080-backup-and-restore-proof/ticket.md)
is still open.

## How it works

| Tool | Role |
| --- | --- |
| Nix and Home Manager | Pinned packages and user services |
| nix-darwin and Homebrew | macOS system settings and apps |
| chezmoi | Managed dotfiles |
| mise | Repository tasks and language runtimes |

Homebrew apps and tools installed separately can differ between machines.
[Tool ownership by platform](docs/architecture/tool-ownership.md)

## Checks

`mise run ci:local` runs the Linux CI checks, including shell tests, configuration
rules and Nix checks. GitHub also tests the Windows setup scripts. See
[what each check proves](docs/reference/bug-detection.md#what-a-passed-check-proves).
The [platform table](#platforms) records where the setup has run on hardware.

## Documentation

| I want to | Read |
| --- | --- |
| Install, update, clean up or remove | [Install and maintain](docs/getting-started/install.md) |
| Change something in this repository | [Make a change](docs/shared/overview/conventions.md) and [project principles](docs/shared/overview/conventions.md#what-we-hold-to) |
| Fix a common problem | [Common problems](docs/getting-started/install.md#common-problems) |
| See which apps are installed | [App catalogue](docs/reference/app-catalog.md) |
| Look up a shortcut | [CLI shortcuts](docs/reference/cli-shortcuts.md) |
| Know why something was chosen | [Decisions](docs/architecture/decisions/index.md) |
| Report a security problem | [Security](SECURITY.md) |
| Find anything else | [All documentation](docs/index.md) |

## Licence

No licence has been chosen. Ask the owner before reusing or redistributing the repository’s own material.

---

<div align="center">

**Built with**

<p>
  <a href="https://nixos.org/"><img alt="Nix" src="https://img.shields.io/badge/Nix-5277C3?style=for-the-badge&amp;logo=nixos&amp;logoColor=white"></a>
  <a href="https://github.com/nix-community/home-manager"><img alt="Home Manager" src="https://img.shields.io/badge/Home_Manager-41439A?style=for-the-badge&amp;logo=nixos&amp;logoColor=white"></a>
  <a href="https://github.com/nix-darwin/nix-darwin"><img alt="nix-darwin" src="https://img.shields.io/badge/nix--darwin-333333?style=for-the-badge&amp;logo=apple&amp;logoColor=white"></a>
  <a href="https://www.chezmoi.io/"><img alt="chezmoi" src="https://img.shields.io/badge/chezmoi-2B7A78?style=for-the-badge&amp;logo=gnubash&amp;logoColor=white"></a>
  <a href="https://mise.jdx.dev/"><img alt="mise" src="https://img.shields.io/badge/mise-8B5CF6?style=for-the-badge&amp;logo=gnometerminal&amp;logoColor=white"></a>
</p>

<a href="#app-configs">Back to top</a>

</div>
