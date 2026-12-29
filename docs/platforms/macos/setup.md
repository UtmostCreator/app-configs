---
documentation:
  schema_version: 1
  id: DOC-0028
  kind: guide
  status: active
  summary: "Configure a macOS development host"
  review:
    approval_ref: unknown
    summary_by: agent
---

# macOS setup

macOS uses the `macos` host profile: nix-darwin (system, Homebrew casks) plus
Home Manager (user CLI layer) from `nix/flake.nix`, with chezmoi for dotfiles.
The expected machine is a recent macOS on an Apple Silicon laptop (M4 or
newer). It shares one `flake.lock` with Linux and WSL2.

**Status: nobody has run this on a real Mac yet.** Everything below comes from
static inspection of the repository at commit ed39171 and from evaluating the
darwin outputs on Linux. Steps marked *(unverified)* describe expected
behaviour that is not proven. The blockers and open work are tracked in
`docs/work/active/T-0046-macos-first-run-readiness/ticket.md` (T-0046). Do not
run steps 4, 9 and 10 until the fixes in that ticket have landed. Steps that
change the live Mac are marked **LIVE**.

## Home folders and screenshots

Follow the [shared work-folder convention](../../architecture/decisions/0040-macos-home-layout-and-cleanup-policy.md#shared-work-folder-convention). Preserve the existing development root, scripts symlinks, worktrees, and synced document or vault paths, including `Documents/___sync` where used. Native applications keep their data in `~/Library/Application Support`, `~/Library/Caches`, `~/Library/Logs`, or Keychain as appropriate. Cross-platform CLI tools keep their existing XDG locations. Finder navigation uses sidebar favourites. Home Manager's Linux user-directory declarations are outside the macOS setup.

Check that `~/Pictures/Screenshots` exists and take a test screenshot. [nix-darwin sets that destination](../../../nix/modules/darwin/system-defaults.nix). The Screenshot app's Options menu shows the current save location. Reserve `Scratch/screenshots` for explicitly temporary captures and keep the documented spelling, including on case-insensitive volumes.

In System Settings, check whether iCloud Drive syncs Desktop & Documents and whether Optimize Mac Storage is enabled. If so, verify that files needed for QMD indexing or a local backup have been downloaded. Verify recovery from the independent backup separately. [Apple's iCloud Drive guide](https://support.apple.com/guide/mac-help/store-files-in-icloud-drive-mchle5a61431/mac)

ADR-0040 is proposed. Its shared thresholds describe report-only inspection. A future scheduled report would use a user LaunchAgent on macOS or a systemd user timer on Linux.

## 1. Prerequisites

Install these by hand. The repo does not (yet) check for them.

```bash
xcode-select --install                 # provides git, needed to clone
# Homebrew: follow https://brew.sh (hard prerequisite, see below)
brew --prefix                          # expect /opt/homebrew
brew info --cask nikitabobko/tap/aerospace   # optional tap/cask availability check
git clone https://github.com/UtmostCreator/app-configs.git ~/app-configs
cd ~/app-configs
/bin/bash --version                    # expect 3.2.x
```

- Log in as the `username` from `nix/vars/default.nix`. `ops/install.sh`
  stops early if the login user differs (`ops/lib/preflight.sh:76-91`).
- Brew may auto-tap a qualified name such as `nikitabobko/tap/aerospace`,
  which is a small change to your Homebrew install (unverified).
- Homebrew is a hard prerequisite. nix-darwin's Homebrew module does not
  install brew. Without it activation prints "Homebrew is not installed,
  skipping..." and continues, no cask is installed, and the default-browser
  step then fails (see "Known gaps").
- The first install seeds `home/.chezmoidata/personal.yaml` with `gui: true`.
  Fill in your name and email there. Do not commit it.
- Rosetta, Full Disk Access and the App Store are not needed.

## 2. Procedure, in this order

Each step lists the expected output and the rollback. Stop at the first
surprise and record it in the ticket.

1. **Prerequisites** (above). Rollback: none needed.

2. **Dry run under bash 3.2, no TTY.**
   ```bash
   APP_CONFIGS_SELECTION_DIR=$(mktemp -d) /bin/bash ops/install.sh --dry-run --profile work </dev/null   # the temp directory is a fixture, not a change to your system; delete it afterwards
   ```
   Expect: no `unbound variable`, `mapfile` or `bad substitution` errors, a
   `dry run: would write ...` line, and the run ends with "Dry run finished;
   nothing was changed." Rollback: none (writes nothing). Before step 4 this
   run is partial: Nix is not installed yet, so it warns "nix is not
   installed (dry-run)" and the selection preview prints "preview unavailable:
   nix not installed" (`ops/install.sh:254`, `ops/lib/selection-preview.sh:317`).
   It only proves the script parses and runs under bash 3.2. Repeat steps 2
   and 3 after step 4 to close T-0042 human check 2.

3. **Dry run on a TTY.** In a terminal, with `APP_CONFIGS_SELECTION_DIR` set to
   an empty scratch directory:
   ```bash
   /bin/bash ops/install.sh --dry-run
   ```
   Answer Enter six times (profile, dualPane, go, macInput, media, security), then `a`.
   Expect a `dry run: would write ...` line and the final "Dry run finished;
   nothing was changed." Rollback: none. As in step 2 this is partial before
   Nix exists; repeat it after step 4 to close T-0042 human check 2. Check 3
   (brew preview) needs the casks installed first (step 6).

4. **Real install (LIVE).** Review the remaining first-run gaps below before applying.
   ```bash
   bash ops/install.sh --profile work
   ```
   It runs, in order: preflight (`sudo -v` on a TTY), the Determinate Nix
   installer if Nix is missing, `nix profile install` of chezmoi, mise,
   home-manager and lefthook, `nix flake check`, the Selection step, chezmoi
   init/snapshot/apply, `sudo nix run ...#darwin-rebuild -- switch --flake
   ...#macos`, then mise, VS Code extensions, lefthook, ssh-agent setup and
   doctor. Expect it to finish with the doctor report. Then repeat steps 2
   and 3, now with Nix present.

   Rollback for a first install. `sudo darwin-rebuild --rollback` does not
   work here: there is only one generation, and darwin-rebuild's rollback runs
   `nix-env --rollback` on the system profile. Removing Nix first would leave
   the `/etc` symlinks into `/etc/static` dangling. Use this order *(all
   unverified)*:
   1. Restore the `$HOME` snapshot. `ops/snapshot-home.sh` copies the files
      chezmoi is about to overwrite to
      `~/.local/state/dotfiles-snapshots/<UTC timestamp>/` (override with
      `DOTFILES_SNAPSHOT_ROOT`), with a `MANIFEST.txt` there. Home Manager's
      symlinks in `$HOME` and `~/.nix-profile` dangle once Nix is gone; the
      restore covers the dotfiles, and `find ~ -maxdepth 3 -type l ! -exec
      test -e {} \; -print` lists leftovers to remove by hand.
   2. Run nix-darwin's uninstaller at the locked revision, for example
      `sudo nix run github:LnL7/nix-darwin/<locked rev>#darwin-uninstaller`
      (the package is `pkgs/darwin-uninstaller`; read the rev from
      `nix/flake.lock`, whose owner is LnL7, rather than relying on the
      rename redirect; the exact command form is unverified).
   3. Only then remove Nix with the Determinate uninstaller,
      `sudo /nix/nix-installer uninstall`.
   Homebrew casks stay installed through all of this; remove them by hand
   (`brew uninstall --cask <name>`) if wanted.

   The Determinate install, native closure build and root switch from a
   user-owned checkout still need a live test. If the switch reports Git
   ownership errors or unexpected files under `/etc`, stop and preserve the
   original files before recording the failure in [T-0046](../../work/active/T-0046-macos-first-run-readiness/ticket.md).
   Keep the normal `./nix` flake reference. A `path:` reference can copy ignored
   files to the store. Avoid changing the managed Git configuration through sudo.

5. **AC14: a switch with a selection override (LIVE).** Use the recipe in
   `docs/work/archive/2026/T-0042-install-selection/evidence/t6-t8-results.md`
   ("Human checks", item 1), but write `shasum -a 256 nix/flake.lock` where it
   says `sha256sum` (stock macOS has no `sha256sum`). The recipe is stale in
   two more places: use a clean checkout of main (the feat/install-selection
   branch no longer exists), and compare the lock hash before and after the
   switch instead of against the pinned 44847d... value, because main's lock
   has changed. Expect: the switch
   succeeds, `git status --short` is empty, the lock hash is unchanged, and
   karabiner-elements and linearmouse are still installed. Rollback: re-run
   the switch without `--override-input`, or `sudo darwin-rebuild --rollback`.
   Closes AC14.

6. **Brew preview.** With the casks installed, repeat step 3, answering
   macInput `n` as the T-0042 evidence describes. Closes T-0042 human check 3.

7. **Health checks.**
   ```bash
   bash ops/doctor.sh
   bash ops/readiness.sh
   ```
   Expect `[TODO]` lines for GUI apps without a CLI and no `[MISS]` lines.
   (The macOS GUI sample reports only `[TODO]`, never a failure
   (`ops/readiness.sh:32`).) Rollback: none.

8. **sys-update, report mode.** Run `/bin/bash ops/update-all.sh` to exercise
   the preview with the macOS system Bash. The `sys-update` wrapper adds
   `--apply` on macOS, so use the script for this check. Bash from Nix can
   mask compatibility problems and does not replace the native check.

9. **`sys-update --apply` (LIVE).** Use the supervised acceptance procedure in
   T-0046. The updater checks sudo before activation and uses it for the
   switch. There is no macOS runtime verification gate. `sys-update rollback`
   restores eligible recorded pins and prints the previous system activation command
   when a usable rollback target exists. Review the
   [rollback limits](../../reference/glossary.md#which-undo-do-i-need).

10. **Rollback drill (LIVE).** `sudo darwin-rebuild --rollback`, then switch
    forward with
    `sudo darwin-rebuild switch --flake "$PWD/nix#macos"`, adding
    `--override-input selection path:<dir>` after the flake when a local
    selection exists. The default selection directory is
    `~/.config/app-configs/selection` (a selection exists only when
    `selection.toml` is in it), so the literal flag is
    `--override-input selection path:$HOME/.config/app-configs/selection`; or
    print it with
    `bash -c '. ops/lib/selection.sh; selection_args; selection_args_text'`
    (prints nothing when there is no selection), or
    `mise run sync:apply` once fix 1 has landed. Casks stay installed because Homebrew `cleanup` is `"none"`
    (`nix/modules/darwin/homebrew.nix:35`).

## 3. Manual approvals

These first-login checks have yet to run on a physical Mac. Apply only the
approvals relevant to the tools you installed.

- Open the cask apps you use and review any Gatekeeper prompt. With `macInput`
  enabled, check Karabiner-Elements and approve the driver and Input Monitoring
  if prompted. Try the shortcuts before relying on them.
- Confirm that Brave opens a local HTML file and Preview opens a PDF. The
  default-app activation fails if `duti` fails or either file handler is
  incorrect. Record any browser approval dialog in
  [the first-run ticket](../../work/active/T-0046-macos-first-run-readiness/ticket.md).
- Review your Git identity and sign in to the services you use. If you want
  1Password biometric unlock, install its desktop app separately. The setup
  declares the CLI.
- Run `sys-readiness`. At the next login, check that any required LaunchAgent
  starts. Verify access to an independent backup and its recovery credentials
  before relying on this Mac.

## 4. What differs from Linux and WSL2

| Area | macOS | Linux / WSL2 |
| --- | --- | --- |
| Clipboard (tmux copy) | `pbcopy` | `clipcopy` (`home/dot_local/bin/executable_clipcopy`): `wl-copy`, `xclip` or `xsel` on Linux, `clip.exe` on WSL2 |
| SSH key passphrase | Keychain via `home/dot_config/app-configs/ssh-agent.sh` (`UseKeychain`) | `keychain` (Nix), about once per 8 hours (`APP_CONFIGS_SSH_KEY_LIFETIME`; does not apply on macOS, where the Keychain keeps the passphrase) |
| GUI apps | Homebrew casks from `nix/modules/darwin/homebrew.nix`, `cleanup = "none"` (removing a cask from the list never uninstalls it) | Nix packages (`gui.nix`) on linux-desktop; none on WSL2 |
| Login shell | zsh (macOS default). Fish is installed but never the login shell: there is no `chsh`, no `/etc/shells` entry and no `users.users.<name>.shell`, and zsh does not exec fish | fish on NixOS via `sys-setup`; bash `exec`s into fish |
| Docker daemon | Colima VM. `nix/modules/darwin/homebrew.nix:92-97` says `docker compose` needs a manual `~/.docker/config.json` `cliPluginsExtraDirs`; that is probably wrong or unnecessary *(unverified)*: the darwin Home Manager `docker` appears to wrap the CLI with `DOCKER_CLI_PLUGIN_DIRS` including docker-compose's cli-plugins (derivation read, not run), and brew installs no docker CLI. Check `docker compose version` | Docker Engine |
| Nix installer | Determinate; `nix.enable = false` in nix-darwin avoids the conflict | Determinate (non-NixOS) or the OS |
| Launch agents | `home/Library/LaunchAgents` plists, loaded at the next login only | systemd user timers |

`system.stateVersion = 5` (`nix/hosts/macos/darwin.nix:5`) is valid; the
current maximum is 7. Going from 5 to 7 changes tmux defaults and also crosses
the 6-or-later default for `environment.darwinConfig`, which is harmless here
with `nix.enable = false` and flakes. Keeping 5 is fine.
`docs/guides/shell-setup.md` describes the Linux behaviour (fish via bash
`exec`); it does not apply to macOS.

## 5. Known gaps

Fixes are specified in the ticket. Numbers match its fix tasks.

1. **Activation privileges.** `ops/update-all.sh` checks sudo and invokes
   `sudo darwin-rebuild switch`. The `sync:apply` task still invokes
   `darwin-rebuild switch` without sudo after applying dotfiles. Keep that
   path out of the first-run procedure pending a fix and verification.
2. **BLOCKER, Homebrew absent is not detected.** See Prerequisites. The
   default-browser script then exits 1 if Brave is missing.
3. **AeroSpace tap now declared.** The Homebrew manifest uses
   `nikitabobko/tap/aerospace`; verify installation on the first real switch.
4. **Bash 3.2 on a Mac remains unverified.** The old `mapfile` calls are gone
   from `ops/update-all.sh`. Use the system Bash in step 8 to check the full
   path on macOS.
5. **Default browser step is fatal on failure.** The script exits 1 on a
   `duti` failure or if the HTML or PDF handler does not match; that a declined dialog aborts
   the activation is an inference *(unverified)*.
6. **LaunchAgents.** The LiteLLM plist expects a local start script outside
   the repository. The Codebase Memory MCP plist resolves the executable
   during chezmoi rendering and falls back to `~/.local/bin` if it cannot
   find it. Verify the resolved executable, log directories and service
   status after login. The project has not verified this activation on a
   physical Mac.
7. T-0038 (Colima darwin-only) can wait until after a first successful run.

Other gaps: the header of `nix/modules/home/gui.nix` says only linux-desktop
imports it, but macOS imports it too (a no-op through the `isLinux` guard).

## Not yet verified on a real Mac

The initial read-only Mac audit did not exercise activation. On a
Nix-enabled host, `nix flake check --all-systems --no-build ./nix` can
evaluate the darwin output; a native build and switch require a Mac. Check:
`brew bundle`, Gatekeeper, the /etc conflicts, `duti` dialogs, launchd loading,
the Determinate install, `sudo nix run` on a user-owned repo, `update-all.sh`
under bash 3.2, the real darwin closure build, and macOS 27 behaviour.

## Cross-platform checks

The [settings inventory ticket](../../work/active/T-0048-cross-os-settings/ticket.md)
records which settings are shared and which remain per-platform. Before and
after a switch, run these read-only checks and keep the output locally:

```bash
bash ops/doctor.sh --preflight
readlink /etc/localtime                   # expect a path ending in Europe/London
defaults read -g AppleICUForce24HourTime  # 1
duti -d public.html                       # com.brave.Browser
duti -d com.adobe.pdf                     # com.apple.Preview
brew list --cask --full-name              # expect nikitabobko/tap/aerospace
fish --version
test -r "$HOME/.config/fish/config.fish"
docker compose version
```

Fish is already installed by Home Manager and configured by chezmoi; macOS
keeps zsh as the login shell. App data, Dock layouts, launcher shortcuts,
and optional work apps are not copied from another host.

## Development workload safety

Run the aggregate memory report before a heavy build and again while it is
running. It prints to stdout, does not capture process arguments, and neither
writes settings nor generates memory pressure.

```bash
bash ops/macos-memory-report.sh
```

In Activity Monitor, compare Memory Pressure and Swap Used over time. Do not
judge memory pressure from a single free-memory percentage or from swap usage
that is high but stable. Lower project test/build parallelism first; start with
one heavy job when diagnosing a slowdown. Keep limits scoped to the workload:

```bash
node --max-old-space-size=2048 script.js
php -d memory_limit=1G path/to/script.php
nix build --max-jobs 2 --cores 2 ./nix#homeConfigurations.macos.activationPackage
```

These are examples, not global defaults. The Node flag limits V8 old space,
not total RSS; PHP's limit does not cover other workers. Nix's flags limit
local build concurrency and advise builders how many cores to use; they do
not enforce a memory or CPU quota. Keep the existing 2 GiB Colima VM allocation
unless a workload needs more and pressure measurements show headroom. The
Linux Ghostty cgroup limits do not apply on macOS; do not substitute
`ulimit -m` or `launchctl limit rss` as hard memory ceilings.

### Ghostty tab memory limits (soft and hard, percent of RAM)

macOS has no cgroups, so `~/.local/bin/terminal-memory-guard` (source
`home/dot_local/bin/executable_terminal-memory-guard`) polls resident memory
every 30 seconds through the `com.local.terminal-memory-guard` LaunchAgent and
applies the same percentages as Linux (`nix/modules/home/gui.nix`):

| Scope | Soft | Hard |
|---|---|---|
| One Ghostty tab (login, shell and its children) | 40% of RAM | 50% of RAM |
| All Ghostty tabs together | 60% of RAM | 70% of RAM |

At the soft limit it posts a notification (at most once per 10 minutes). At the
hard limit it sends SIGTERM to the largest non-shell process in that tab, or in
any tab for the group limit. A PID gets at most one signal attempt per poll.
The guard rechecks the process identity and its ancestry under Ghostty before
signalling. A process can still exit or be replaced between the check and the
signal. The shell and the tab stay open. Differences from Linux: RSS is not
the kernel's accounting (compressed memory is not counted, shared pages are),
the check is polled rather than instant, and there is no swap limit because
macOS has no per-process swap figure. Run `terminal-memory-guard --check` to
see current usage against the limits without any action. The agent loads at
the next login (`launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.local.terminal-memory-guard.plist`
loads it sooner); logs go to `~/Library/Logs/terminal-memory-guard.log`.

For a local power inventory, `pmset -g custom` shows separate AC and battery
policies, and `pmset -g assertions` shows current sleep blockers. Keep the
assertion output local because it can identify running apps. Review FileVault,
firewall, automatic security updates, screen locking, sharing and app
permissions in System Settings rather than overriding managed policy. Time
Machine and Kopia are the intended backup tools
([ADR-0033](../../architecture/decisions/0033-communication-sync-notes-and-backup.md));
the repo does not provision backup destinations or schedules. Verify recovery
by restoring a test file to a separate location.

Open work and the verification checklist:
[T-0046](../../work/active/T-0046-macos-first-run-readiness/ticket.md).
