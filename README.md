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

**Reproducible dotfiles and development environment for NixOS, Linux, macOS and WSL2.**

Packages, runtimes, Homebrew apps and system maintenance, built on Nix flakes,
Home Manager, nix-darwin, chezmoi and mise. Configures bash, zsh, fish, tmux,
Neovim, VS Code, Git and SSH.

[Quick start](#quick-start) · [Install from USB](docs/platforms/nixos/kingston-install-walkthrough.md) · [Systems](#supported-systems) ·
[Architecture](#how-it-fits-together) · [Commands](#commands) ·
[Recovery](#recovery) · [Docs](#documentation)

</div>

> [!WARNING]
> This is a personal configuration. The automated installer applies changes by
> default and overwrites existing dotfiles with `chezmoi apply --force`, after
> snapshotting the files it is about to replace. Preview first with `DRY_RUN=1`.

## What it provides

- **Standalone home setup.** `ops/install.sh` bootstraps Nix,
  Home Manager, chezmoi and mise, applies everything, and is safe to re-run.
- **One owner per concern.** Dotfiles, CLI packages, runtimes, macOS apps,
  the NixOS system layer and Git hooks each belong to exactly one tool.
- **Separate preview and apply paths.** Install, update, system setup, cleanup
  and uninstall each have a mode that only reports what would change.
- **Standalone recovery points.** Managed files are snapshotted before every apply, and
  `sys-update rollback` switches back to the previous Home Manager generation
  and restores `flake.lock`.
- **Checks that say where you stand.** `sys-readiness`, `ops/doctor.sh`,
  `ops/validate-config.sh`, Bats tests and Git hooks (secret scan, identity
  guard, config validation). GitHub Actions runs the same gate as
  `mise run ci:local` on every push to `main` and every pull request.

## Quick start

**Fresh NixOS laptop:** [Write the project ISO to a flash drive and boot it](docs/platforms/nixos/kingston-install-walkthrough.md). The guide covers carrying this repository offline and installing onto an external Kingston while protecting the Windows SSD. Start with Claude on the working PC. The [installation and recovery runbook](docs/platforms/nixos/niri-install.md) and [media guide](docs/platforms/nixos/niri-install-media.md) cover the underlying procedure.

**Installed Niri laptop:** unlock the disk, sign in and open `~/Documents/app-configs-setup/Latest/Summary.txt`. The [first-login guide](docs/platforms/nixos/niri-first-boot-handoff.md) covers automatic offline setup, SSH enrolment and upgrading an earlier installation. On the integrated profile, `sys-update` reports status and `sys-update --apply` stages the next system generation.

**Standalone home:** choose your platform in the [setup guide](docs/platforms/index.md), then follow the standalone instructions below.

Requires Git, Bash and internet access. `sudo` is needed only for the NixOS
system layer. The installer bootstraps or verifies everything else.

```bash
git clone https://github.com/UtmostCreator/app-configs.git ~/app-configs
cd ~/app-configs
DRY_RUN=1 bash ops/install.sh   # preview: prints the plan, changes nothing
bash ops/install.sh             # install + apply (unattended, no sudo, idempotent)
sudo sys-setup --apply          # NixOS only, once: login shell, trusted-users, GC, rebuild
exec fish                       # start a new shell so the login shell applies
sys-readiness                   # done when it prints ALL SET
```

`sys-readiness` reports `ALL SET` (exit 0, done), `system rebuild pending`
(exit 2, run `sudo sys-setup --apply`), `N TODO item(s) left` (exit 3, fix the
`[TODO]` lines) or `NOT READY` (exit 1, re-run the installer). The `sys-*`
commands exist in `~/.local/bin` only after the first install.

If `home/.chezmoidata/personal.yaml` is missing, the installer seeds it from
the example and leaves Git identity unset until you edit it.

<details>
<summary><strong>Manual mode: step by step, dry-run by default</strong></summary>

```bash
mkdir -p home/.chezmoidata
cp home/personal.yaml.example home/.chezmoidata/personal.yaml
$EDITOR home/.chezmoidata/personal.yaml
bash ops/bootstrap.sh           # dry-run, no mutations
bash ops/bootstrap.sh --yes     # install + apply
```

```yaml
name: "Your Full Name"
email: "you@example.com"
signingKey: ""                  # optional git signing key
minimal: false                  # true = minimal VS Code settings
useGitDelta: true               # git-delta in .gitconfig
hostProfile: "linux-desktop"    # see Supported systems
gui: true                       # GUI configs (ghostty, etc.)
```

`personal.yaml` is gitignored and must never be committed; a pre-commit hook
rejects it. Full runbook: [`bootstrap.md`](docs/getting-started/bootstrap.md).

</details>

## Supported systems

| System | `hostProfile` | Nix layer | GUI default |
|--------|---------------|-----------|:-----------:|
| NixOS + Niri laptop | system output `linux-niri` | Disko + NixOS with integrated Home Manager; [acceptance status](docs/work/active/T-0032-niri-trial-session/ticket.md) | yes |
| NixOS (existing GNOME desktop) | `linux-desktop` | Home Manager standalone + `sys-setup` system layer | yes |
| Other Linux desktop | `linux-desktop` | Home Manager standalone | yes |
| Linux CLI / headless | `linux-cli` | Home Manager standalone | no |
| macOS (Apple Silicon) | `macos` | nix-darwin + Home Manager + Homebrew casks | yes |
| WSL2 | `wsl` | Home Manager standalone, no Windows-side management | no |

Native Windows: only a bounded WSL bootstrap, see
`docs/architecture/project-scope.md`. Override `gui` in `personal.yaml`
when a machine differs from its profile's default.

## How it fits together

The tools own parallel concerns; they are not a pipeline.

```mermaid
flowchart TB
  ops["ops/*.sh · sys-* commands<br/>install · update · cleanup · readiness"]
  ops --> chezmoi["chezmoi<br/>dotfiles and templates"]
  ops --> hm["Nix flake + Home Manager<br/>CLI packages, user services"]
  ops --> mise["mise<br/>runtimes and repo tasks"]
  ops --> darwin["nix-darwin + Homebrew<br/>macOS system and GUI apps"]
  ops --> nixos["sys-setup<br/>NixOS system layer"]
  lefthook["Lefthook<br/>secret scan, identity guard, validation"] -. guards commits .-> ops
```

Rationale and boundaries: [`tool-ownership.md`](docs/architecture/tool-ownership.md).

## Commands

| Command | Changes things? | What it does |
|---------|:---------------:|--------------|
| `sys-readiness` | no | Is this host fully configured? |
| `bash ops/update-all.sh` | no | Report the full update plan |
| `sys-update` | **yes** | Update apps, CLI packages, dotfiles and hooks |
| `sys-update rollback` | **yes** | Undo an update. The effect differs on the Niri laptop and the Mac: [which undo do I need?](docs/reference/glossary.md#which-undo-do-i-need) |
| `sys-update-log` | no | Show the last update run's log |
| `sys-setup` / `sudo sys-setup --apply` | no / **yes** | Preview / apply the NixOS system layer and rebuild |
| `sys-backup projects` | no | List Git projects with work that may exist only on this computer; uses no network, so it cannot see what a server has now. Backups are not built yet |
| `sys-cleanup` | **yes** | De-dup the Nix store and prune caches; keeps all rollbacks |
| `sys-cleanup --gc` | **yes** | Also remove old Home Manager versions, by count. Keeps the current, verified, protected and newest 3 |
| `mise run sync` / `sync:apply` | no / **yes** | Preview / snapshot + apply chezmoi, HM/darwin, mise, VS Code extensions, Lefthook |
| `mise run apply` | **yes** | chezmoi only, no Nix or mise side effects |
| `mise run doctor` / `repo:check` | no | Health check / doctor + validator + optional flake check |
| `mise run ci` / `ci:local` | no | Full gate: validator, `lint:shell`, all tests, flake check, host evaluation / the same in a clean, CI-identical environment |
| `mise run test:bash` / `lint:shell` | no | All test suites (bats, PHP, Python; scratch `HOME`) / `bash -n` on every script + ShellCheck |
| `mise run arch:check` / `history:report` | no | restsift directory-structure check / sanitised report of your shell history |
| `mise run audit` | no | CI gate + restsift checks + live machine checks; PASS/WARN/FAIL, exit 1 on FAIL. See [`bug-detection.md`](docs/reference/bug-detection.md) |
| `bash ops/audit.sh --ci` / `mise run audit:deep` / `audit:live` | no | Only the deterministic gate / restsift arch, refactor, dupes, shell, history (needs `res`) / read-only checks of this machine (also a weekly user timer) |
| `bash ops/uninstall.sh [--apply]` | no / **yes** | Report / remove; never removes Nix or snapshots |

Add `--dry-run` to `sys-update` or `sys-cleanup` to preview on any computer. On the
installed Niri laptop both only report until you add `--apply`, and
`sys-cleanup --gc` is refused, because it could delete the only working system.

Each `sys-*` command wraps an `ops/*.sh` script. Before `sys-*` is on your PATH
(first install), run the script: `bash ops/install.sh`. Optional extras
(dive, fx, gum): `mise run tools:optional:install`.

`mise run test:bash` and CI time every Bats test and fail if any test takes
more than 1,000 ms. If a test still needs longer after optimisation, add its
suite filename, exact test title and reason to the tab-separated
[`tests/bash-timing-exceptions.tsv`](tests/bash-timing-exceptions.tsv).
Repeat the test on an idle machine before adding an exception. Remove the
exception when the test reliably runs within budget.

Use `RUN_BATS_PROFILE=0 mise run test:bash` when timing gets in the way of
debugging. For a CSV and the suite wall time, run
`python3 ops/profile-bats.py --jobs 8 --output /tmp/bats-timings.csv`.
To resume at a particular test, pass `--start-from 1640` with the same job
count and checkout. A resumed CSV keeps the full suite's test numbers. The
terminal numbers the selected tests from 1.

Shell shortcuts (abbreviations, git aliases, port/log helpers):
[`docs/reference/cli-shortcuts.md`](docs/reference/cli-shortcuts.md). WSL2
setup and checks: [`docs/platforms/wsl/setup.md`](docs/platforms/wsl/setup.md).

`sys-readiness` is opinionated: on NixOS it also expects fish as the login
shell, a system GC timer, the `Europe/London` time zone and, on a linux-desktop host, Tailscale.

## Recovery

What the safety net covers, and what it does not:

- **Snapshots cover chezmoi-managed files only**, copied to
  `~/.local/state/dotfiles-snapshots/<UTC timestamp>/` with a `MANIFEST.txt`.
  They are not a backup of `$HOME`. Restore by hand:
  `cp -a <snapshot>/. ~/`.
- **`sys-update` refuses to start** on a dirty worktree (`--allow-dirty`
  overrides) or when a managed file was edited by hand: port the edit into
  `home/`, or let the repo win with `--force`.
- **`sys-update rollback`** switches Home Manager back to the previous
  generation (checking that the profile really moved) and restores `flake.lock`
  unless it was edited since the update. It takes the same lock as an update,
  so it cannot run next to one. It prints the snapshot path for dotfiles, which
  you restore manually. On macOS the files are restored and the system switch
  is manual.
- **`--dry-run` previews.** `sys-update --dry-run` and `sys-cleanup --dry-run`
  change nothing, wherever the flag is. With `rollback` it only shows what
  would be restored. A `sys-cleanup` preview also lists the largest caches as
  rebuildable, for review or unknown. Only a rebuildable one comes with a
  clean-up command, and the preview deletes nothing.
- **Cleanup keeps rollbacks.** `sys-cleanup` never removes generations;
  `--gc` removes old Home Manager versions by number, never by age, and none
  until you recorded two earlier ones as verified in
  `~/.config/app-configs/keep-generations`. It only shows system versions. The
  cleanup that `sys-update` runs also protects the version it just replaced, and
  pins it with a GC root under `~/.local/state/sys-update/gcroots` (these extra
  roots expire after `KEEP_DAYS`, default 14; the version itself stays).

## Repository layout

<details>
<summary><strong>Directories and root config files</strong></summary>

| Path | Purpose |
|------|---------|
| `home/` | chezmoi source tree. `personal.yaml.example` is tracked; the real `.chezmoidata/personal.yaml` is gitignored. |
| `nix/` | Flake and Home Manager modules. Exposes `homeConfigurations.{linux-desktop,linux-cli,wsl,macos}` and `darwinConfigurations.macos`. |
| `ops/` | Install, setup, update, cleanup and validation scripts, Git hooks (`ops/hooks/`), project helpers. |
| `tests/bash/` | Bats suites for the `ops/` scripts. |
| `docs/` | Canonical documentation. Start at [`docs/index.md`](docs/index.md). |
| `repo-docs/` | Legacy docs still read by `ops/` scripts; moves once those are updated. |
| `mise.toml` / `.lefthook.yml` | Repo tasks / Git hooks. Per-user tool versions live in `home/dot_config/mise/config.toml.tmpl`. |

`.editorconfig`, `.prettierrc` and `.gitattributes` are style references for
downstream projects, not runtime behaviour.

</details>

## Troubleshooting

<details>
<summary><strong>Common problems</strong></summary>

| Problem | Fix |
|---------|-----|
| `sys-*` command not found | Run `bash ops/install.sh`, then open a new shell |
| Shell did not change to fish | `exec fish`, or reopen the terminal; on NixOS run `sudo sys-setup --apply` |
| Readiness says `system rebuild pending` | `sudo sys-setup --apply` (NixOS) |
| Readiness says `NOT READY` | Re-run `sys-install`, then `sys-readiness` |
| `sys-update` stops on hand-edited files | Port the edit into `home/`, or `sys-update --force` to discard it |
| macOS GUI apps missing | Check the Homebrew / nix-darwin setup |
| WSL2 GUI missing | Expected; WSL2 is CLI only |

</details>

## Documentation

| Read | For |
|------|-----|
| [`docs/index.md`](docs/index.md) | The documentation map, by task |
| [`install.md`](docs/getting-started/install.md) | Install and maintenance guide |
| [`bootstrap.md`](docs/getting-started/bootstrap.md) | Cold-start runbook |
| [Install NixOS from the project ISO](docs/platforms/nixos/kingston-install-walkthrough.md) | Flash and verify the installer USB, open app-configs offline, then install on the external Kingston with the Windows disk disconnected |
| [`nixos/install.md`](docs/platforms/nixos/install.md) · [`rebuild.md`](docs/platforms/nixos/rebuild.md) | NixOS specifics; when and how to run `nixos-rebuild` |
| [`nix-package-replacements.md`](docs/reference/nix-package-replacements.md) | Nix-specific packages and cross-distro replacements |
| [`SECURITY.md`](SECURITY.md) | Reporting a security issue |
