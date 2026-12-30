---
documentation:
  schema_version: 1
  id: DOC-0044
  kind: guide
  status: active
  summary: "Set up the Linux development environment on WSL2"
  review:
    approval_ref: unknown
    summary_by: agent
---

# WSL2 setup

WSL2 runs NixOS-WSL only (ADR-0001, ADR-0097), installed by the Windows bootstrap (see [`../windows/setup.md`](../windows/setup.md), T-0047).

Runbook for the path verified on a real PC: NixOS-WSL on Windows 11, set up by `ops/windows/bootstrap.ps1` (2026-11-16), then updated, restarted and accepted (2026-12-24). What is still open: [verification status](#verification-status).

- Distro choice: [ADR-0097](../../architecture/decisions/0097-wsl2-runs-nixos-only.md) (NixOS-WSL only).
- Run output and success criteria: [`expected-results.md`](expected-results.md).
- Edition, where to run Claude, Docker, reboots, restore points: [`windows-and-wsl.md`](windows-and-wsl.md).
- Evidence: [first run](../../work/archive/2026/T-0047-nixos-wsl/evidence/final-run-2026-11-16.md), [acceptance](../../work/archive/2026/T-0047-nixos-wsl/evidence/live-acceptance-2026-12-24.md).
- Issues met during the setup, with status and owner: [`findings.md`](../../work/archive/2026/T-0047-nixos-wsl/findings.md).

Profile `wsl`: the shared CLI and dev modules (`nix/modules/common`, `nix/modules/home`); no GUI module, no Windows-side management. macOS and WSL share one `flake.lock` (same tool versions once both pull the same commit). Home Manager output: `wsl-nixos` (`ops/detect-host.sh --hm-attr`).

## Daily use

Run these in Windows PowerShell:

| To | Command |
| --- | --- |
| Open NixOS | `wsl -d NixOS`, then `cd ~` |
| See what is running | `wsl --list --verbose` |
| Stop NixOS only | `wsl --terminate NixOS` |
| Stop every distro and free the memory | `wsl --shutdown` |

Save your work before you stop a distro: open programs in it end at once.

Every `sudo`, `systemctl` and `sys-*` command in these guides runs **inside NixOS**. If the prompt starts with `PS C:\`, or you see "Sudo is disabled on this machine", you are still in Windows. Open NixOS first; leave the Windows `sudo` setting off. Inside NixOS, `sudo` asks for no password (seen on 2026-12-30), so any program you start there can become root.

To update, inside NixOS:

1. `sys-update --dry-run` shows the steps. `sys-update --selection-diff` compares the current declaration with what is installed. These modes skip activation. Checks may use temporary files or update caches.
2. `sys-update` fetches newer versions, builds them, shows the changes and asks before it activates them.
3. `sys-readiness` checks the result.

> **Warning, after a long break.** Overdue weekly jobs run as soon as NixOS starts. On a system set up before 2026-12-23, one of them deletes rollback versions older than 14 days. To fix it, inside NixOS: update the repository, preview with `sudo bash ~/app-configs/ops/system-setup.sh`, then run it again with `--apply`. The next `sys-update` fixes the same timer for your user. Details: [T-0079](../../work/active/T-0079-safe-rollback-generations/ticket.md).

Back up before a risky change: [restore points](windows-and-wsl.md#restore-points).

## Before you start

- Windows 11, Git for Windows and winget. winget stays manual; the bootstrap installs chezmoi, gitleaks, and lefthook (user scope).
- Keep the repo and projects on the Linux filesystem (`~/...`), not under `/mnt/c`. Git, Nix and package managers are many times slower across the Windows drive bridge.
- An SSH key on GitHub. The managed gitconfig sends `https://github.com/` Git URLs over SSH.

## 1. Windows prerequisites

1. Elevated PowerShell, once: `Set-Service ssh-agent -StartupType Automatic; Start-Service ssh-agent`. The only other elevated step is the first bootstrap run on a fresh machine (step 3).
2. Normal PowerShell, interactive: `ssh-add $HOME\.ssh\id_ed25519`. Then `ssh -T git@github.com` should greet you by your GitHub user name without a prompt.
3. WSL itself (WSL 3.0.5 plus VirtualMachinePlatform) is installed by the first, elevated bootstrap run, which ends with a reboot. See runs 1 and 2 in [`expected-results.md`](expected-results.md).

## 2. Bootstrap (normal PowerShell, NOT elevated)

```powershell
git pull --ff-only    # in the Windows clone of app-configs
powershell -NoProfile -ExecutionPolicy Bypass -File ops\windows\bootstrap.ps1 -DryRun
powershell -NoProfile -ExecutionPolicy Bypass -File ops\windows\bootstrap.ps1
```

- Dry run first; it should exit 0.
- The real run imports NixOS-WSL (the distro named `NixOS`; NixOS-WSL 2605.7.2 on the verified PC), re-clones the repo inside WSL at step 6, runs system setup (`ops/system-setup.sh --apply`) and the install, then prints "Install complete (host=wsl, mode=apply)" and exits 0.
- Snapshots: inside WSL under /var/lib/app-configs/host-snapshots/, on Windows under `%LOCALAPPDATA%\app-configs\host-snapshots\`.
- Step C installs the git hooks on Windows (into .git/app-configs-hooks, `core.hooksPath`) and runs `install-git-hooks.sh --check`, which needs 8f6b4eb or later (before it: "_lefthook.sh is not executable" on NTFS). It does not block the WSL steps.
- Re-runs skip finished steps. If an older WSL clone exists, move it aside first (for example to `~/app-configs.old-<timestamp>`) and copy its `home/.chezmoidata/personal.yaml` over with mode 600.

## 3. Personal data

The first install seeds `home/.chezmoidata/personal.yaml` with `hostProfile: wsl` and `gui: false`. Fill in your git name and email there, then run `chezmoi --source="$HOME/app-configs" apply` (on WSL always pass --source: `chezmoi init --source` does not persist the source dir). The file is not committed; never paste its contents into issues or logs.

## 4. Verify (inside WSL)

Check that the login account matches the configured Nix username and that the
checkout is on the Linux filesystem. Verify the configured Git identity, then
run these checks from the checkout inside NixOS-WSL:

```bash
id -un                                    # matches nix/vars/default.nix
bash ops/detect-host.sh                   # wsl
bash ops/detect-host.sh --hm-attr         # wsl-nixos
systemctl --failed                        # no failed units
bash ops/doctor.sh                        # exit 0 (a missing `code` is only a warning)
bash ops/install-git-hooks.sh --check     # exit 0 in WSL
sys-readiness                             # includes the WSL2 section from ops/wsl-check.sh
```

If `sys-readiness` is missing from PATH, run `bash ops/readiness.sh` from the
checkout. Try clipboard and Windows interoperability only if your work needs
them. Confirm access to the [WSL restore points](windows-and-wsl.md#restore-points)
before a risky change.

Latest run (2026-12-24, `df66cec1`, [evidence](../../work/archive/2026/T-0047-nixos-wsl/evidence/live-acceptance-2026-12-24.md)): doctor 31 of 31; 0 pending changes; sys-readiness exit 3 with 45 OK and 1 TODO (no Docker daemon, opt-in). Exit 3 means that only TODO lines are left.

Earlier runs (full table: [evidence](../../work/archive/2026/T-0047-nixos-wsl/evidence/final-run-2026-11-16.md)): At 8f6b4eb: doctor exit 0; selection diff IN SYNC; Europe/London; clone clean. At 46c4ec7 after `update-all.sh --apply`: sys-readiness exit 0, ALL SET (45 OK, 1 TODO: no Docker daemon, opt-in; exit 3 since 2026-11-21); repo-audit.service PASS 8 / WARN 0 / FAIL 0. On Windows, `install-git-hooks.sh --check` from Git Bash exits 0 with 8f6b4eb, and 4 real commits from the Windows clone passed the pre-commit hooks (no-personal-yaml; ops/hooks/pre-commit.sh: gitleaks, doctor.sh, validate-config.sh).

Known false positive: on WSL the readiness TODO "chezmoi pending" appears because no chezmoi source dir is persisted. Fixed on origin/main (ca3b67b, 70bb32b) and verified on WSL at 46c4ec7 (the TODO is gone); a clone from before them still shows it. Check with `chezmoi --source="$HOME/app-configs" verify`.

On clones older than `d03a095`, `codebase-memory-mcp-ui` can restart repeatedly
until `~/Projects` exists. Pull the fix and apply the Home Manager profile, or
use the [workaround below](#5-after-the-bootstrap-wsl-git-over-ssh-and-projects).
At `46c4ec7` the updated unit was healthy with zero restarts. The fresh-home
path was untested on that PC. If you rerun `sys-install`, review the diff. The
installer snapshots managed dotfiles and stops on conflicting files of yours
unless you approve them individually. [Installer behaviour](../../getting-started/install.md#1-install)

Known issue (clones from before adedbb2): `sys-update --apply`, `ops/audit.sh` and the old `bootstrap.sh` called chezmoi without `--source`, so on WSL they could not apply dotfiles and the whole apply stopped, including the Home Manager switch. origin/main now passes `--source` automatically in sys-update, readiness, audit and bootstrap (adedbb2, 5617787, 70bb32b). Verified on WSL at 46c4ec7 for sys-update (`update-all.sh` report and `--apply --yes` exit 0), readiness and audit (repo-audit.service PASS); `bootstrap.sh` not re-run: unknown. Plain `chezmoi` commands still need it on WSL: `chezmoi --source="$HOME/app-configs" apply` for dotfiles; `sys-install` for a Home Manager switch.

Known issue (clones from before the fix, cb81798 and 249b073): interactive fish prints "Unsupported use of '='" from ssh-agent.fish until you pull origin/main and run `chezmoi --source="$HOME/app-configs" apply`. Verified fixed at 46c4ec7: `fish -ic true` exit 0, no error.

## 5. After the bootstrap: WSL git over SSH and ~/Projects

Run wsl commands from PowerShell as `wsl -d NixOS --exec bash -lc '...'`: the default login shell is fish and it rejects `$?`.

1. WSL has no SSH key of its own; your key is in the Windows ssh-agent (section 1). The dotfiles point Git at the Windows ssh.exe for every clone (since 2026-12-30, not seen on a WSL computer). Before the dotfiles are applied, set it for this clone:
   ```powershell
   wsl -d NixOS --exec bash -lc 'git -C ~/app-configs config --local core.sshCommand /mnt/c/Windows/System32/OpenSSH/ssh.exe'
   wsl -d NixOS --exec bash -lc '/mnt/c/Windows/System32/OpenSSH/ssh.exe -o BatchMode=yes -T git@github.com'
   ```
   The second command should greet you by your GitHub user name. On a first connection, check that GitHub's ED25519 fingerprint is `SHA256:+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU` before accepting. Then `git fetch origin && git merge --ff-only origin/main` works over SSH (verified: 8316e94..8f6b4eb; lefthook's post-merge drift-hints hook ran).
2. Only for a clone from before d03a095 (see the known issue above): until a pull and a Home Manager switch bring the fix, create the directory the codebase-memory-mcp-ui wrapper needs and restart the unit:
   ```bash
   mkdir -p ~/Projects && systemctl --user restart codebase-memory-mcp-ui
   ```
   Verified: active (running), NRestarts=0.

The WSL2 section of sys-readiness checks:

| Check | Fix |
| --- | --- |
| systemd is PID 1 | Set `systemd=true` under `[boot]` in `/etc/wsl.conf`, then `wsl --shutdown` (install refuses WSL2 without systemd) |
| repo on the Linux filesystem | re-clone under `~` |
| `node`/`npm`/`npx`/`pnpm` not resolving to Windows copies | run `sys-update`; or uninstall Windows Node |
| WSL2, not WSL1 (`ops/detect-host.sh --wsl-version`) | `wsl --set-version <distro> 2` (install refuses WSL1) |
| Docker daemon reachable | Off by default. Enable the one engine: `sudo ENABLE_DOCKER=1 sys-setup --apply` (unverified on WSL; see [`windows-and-wsl.md`](windows-and-wsl.md#docker) for `DOCKER_GROUP=1` and `DOCKER_ROOTLESS=1`; export first: `bootstrap.ps1 -Export before-docker`). Docker Desktop's WSL integration is a second daemon and is not supported |
| `clip.exe` reachable | `[interop] appendWindowsPath=true` |

User timers run only while the WSL VM is up. A missed run catches up at the next WSL start (`Persistent=true`).

## What matches macOS

Shared: fish (default) and zsh configs, starship, atuin, fzf, zoxide, tmux, git config and aliases, neovim, yazi, every tool in `nix/modules/home/{cli,dev}.nix`, same versions from one `flake.lock`. CLIs that macOS gets from Homebrew come from Nix on WSL2: 1Password `op` (so `NPM_TOKEN`, the composer token wrapper and `op-refresh` work), GitHub Copilot `copilot` (`work` profile only), `mysql` (MariaDB client), `docker compose`.

## What differs from macOS

| Area | macOS | WSL2 |
| --- | --- | --- |
| Clipboard (tmux copy) | `pbcopy` | `clip.exe` via `clipcopy` |
| SSH key passphrase | Keychain (`ssh-add --apple-use-keychain`) | one agent per boot via `keychain` (Nix), passphrase asked about once per 8 hours (`APP_CONFIGS_SSH_KEY_LIFETIME`) |
| Docker daemon | Colima VM | One engine: NixOS `virtualisation.docker`, enabled with `sudo ENABLE_DOCKER=1 sys-setup --apply` (unverified on WSL; [`windows-and-wsl.md`](windows-and-wsl.md#docker)). Docker Desktop's WSL integration is a second daemon: not supported. |
| Opening URLs and files (`gh auth login`, `open .`) | `open` | `wsl-open` (Windows `explorer.exe`); fish sets `BROWSER=wsl-open` and `open` on WSL2. Replaces `wslview`, which nixpkgs dropped |
| VS Code | macOS app | Windows app + Remote WSL; `code .` from the WSL shell. User settings live on the Windows side (`%APPDATA%\Code\User`) and sync via Settings Sync; the installer does not install extensions from WSL; chezmoi does not write `~/.config/Code` on WSL because nothing reads it |
| PHP / Composer | Nix, but Laravel Herd may shadow them | Nix |
| Laravel Herd (`.test` sites, Valet CA) | Herd app | no equivalent; `ws` launchers skip Herd. Use `php artisan serve` or Sail |
| AI login-expiry alert | desktop notification | Windows toast via `powershell.exe`, and logged to the journal |
| Nix store optimisation | user `nix.conf` | not set per user (WSL2 user is not a trusted Nix user); add `auto-optimise-store = true` to `/etc/nix/nix.conf` if wanted |

Do not run Colima inside WSL (a VM inside the WSL VM). Use the engine above (take a `bootstrap.ps1 -Export before-docker` restore point first).

## Verification status

- NixOS-WSL: accepted by the owner on 2026-12-24 (evidence above). A `.vhdx` export was restored the day before.
- Not tried on WSL: Docker, the tailnet, sign-in to Claude and Codex, and copy, links and login notices through Windows. What is left: [T-0093](../../work/active/T-0093-wsl-follow-ups/ticket.md).
- Other open items: `docs/plans/migration/followups.md` ("WSL validation").

## Install selection

Optional tool groups (media, security, Go) can be left out; see "Choose what to install" in `docs/getting-started/install.md`.
The selection file is under `$HOME/.config` by default; an `XDG_CONFIG_HOME` elsewhere on the Linux filesystem is honoured, and one on a Windows drive (`/mnt/<letter>`) is ignored.
