---
documentation:
  schema_version: 1
  id: DOC-0004
  kind: guide
  status: active
  summary: "Bootstrap the app-configs development environment on a new host"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Bootstrap

Cold-start procedure for the chezmoi + mise + Nix/Home Manager + nix-darwin
+ Lefthook stack.

> **Prefer the automated path.** `bash ops/install.sh` (alias `sys-install`)
> is the fully-unattended, NixOS-aware installer; `docs/getting-started/install.md` is the
> canonical install + maintenance guide (with the `sys-readiness` /
> `sys-update` / `sys-cleanup` / `sys-setup` commands). This file documents the
> lower-level `bootstrap.sh` flow it builds on. On NixOS also read
> `docs/platforms/nixos/install.md` and `docs/platforms/nixos/rebuild.md`.

See `docs/architecture/tool-ownership.md` for why each tool owns what.

## Supported targets

- macOS (Apple Silicon by default; Intel via `nix/vars/default.nix`)
- Linux desktop
- Linux CLI / headless
- WSL2 (NixOS-WSL default, Ubuntu supported; Linux-flavoured CLI/dev only, ADR-0001 and ADR-0015)

Native Windows: only a bounded WSL bootstrap, see [project scope](../architecture/project-scope.md).

## Cold start (any target)

```bash
git clone <your-fork-of-this-repo> ~/dotfiles && cd ~/dotfiles

# 1. Create your private identity file (gitignored)
cp home/personal.yaml.example home/.chezmoidata/personal.yaml
$EDITOR home/.chezmoidata/personal.yaml   # name, email, signingKey, hostProfile, gui

# 2. Preview what bootstrap would do (strictly read-only: prints "would:" lines)
bash ops/bootstrap.sh                 # equivalent to: --dry-run

# 3. Actually apply, after reviewing the preview
bash ops/bootstrap.sh --apply         # asks up front, shows chezmoi diff, asks again
bash ops/bootstrap.sh --yes           # no bootstrap prompt (the only way without a TTY)
```

Dry-run only inspects (host detection, `ops/doctor.sh --preflight`, tools on
`PATH`) and prints the commands it would run; it does not run `chezmoi diff`.
The diff is shown during `--apply`, before the second confirmation that gates
`chezmoi apply`; declining there exits 1 with nothing applied (Nix and the
bootstrap tools stay installed).

Only the command line enables apply: the `MODE` and `CI` environment
variables are ignored, `--apply` without a TTY fails unless `--yes` is given,
and `--dry-run` cannot be combined with `--apply`/`--yes`. Unknown arguments
exit 1. Apply previews the switch (`home-manager switch --dry-run`, or
`nix build` of the nix-darwin system on macOS) and aborts if the preview
fails. A failed optional step (for example ssh-agent setup) is listed as
degraded in the summary instead of "bootstrap complete".

On macOS the switch needs `sudo`. Bootstrap checks it before changing
anything (`sudo -v` on a TTY, `sudo -n true` without one), so `--yes` without
a TTY needs passwordless sudo; otherwise run it on a TTY.

## Per-host override

`ops/detect-host.sh` returns one of `macos`, `linux-desktop`,
`linux-cli`, `wsl`. Override the linux fallback or pin a host:

```bash
HOST_PROFILE=linux-cli bash ops/bootstrap.sh
HOST_PROFILE_DEFAULT=linux-cli bash ops/bootstrap.sh
HOST_PROFILE=wsl bash ops/bootstrap.sh
```

On plain Linux the answer can also come from the remembered host file
(`bash ops/detect-host.sh --host-file` prints its path), written by
`sys-install --host linux-cli` or the first-run question. Order: `HOST_PROFILE`,
macOS or WSL2 detection, the host file, `HOST_PROFILE_DEFAULT`, `linux-desktop`.
Bootstrap never asks and never writes it. When the host comes from the file and
`home/.chezmoidata/personal.yaml` disagrees, it warns before `chezmoi apply` with
the detected host, the configured `hostProfile` and `gui`, and the fix. See
"Remember linux-desktop or linux-cli" in `docs/getting-started/install.md`.

## After bootstrap (day-to-day)

```bash
# Preview pending changes
mise run sync               # alias for sync:dry-run

# Apply (interactive confirm; snapshots $HOME first)
mise run sync:apply

# Apply chezmoi-only (no Nix/mise/lefthook side effects)
mise run apply
```

Snapshots live under `~/.local/state/dotfiles-snapshots/<UTC-timestamp>/`.
To restore, copy back single files: [restore dotfiles from a snapshot](install.md#restore-dotfiles-from-a-snapshot).

## WSL2 caveats

- **Windows VS Code (Remote-WSL)** reads settings from the Windows side.
  This repo does not manage Windows-side VS Code settings.
- **Windows SSH agent bridge**: set up `wsl2-ssh-agent` manually if you
  want Windows-side keys. Out of scope.
- **Windows Terminal config**: out of scope. Manage on the Windows side
  if you use it.
- **Windows package managers**: out of scope. Do not run them from inside
  WSL.
- **Clipboard**: use `clip.exe` from the shell or rely on terminal
  integration. No automation here.
- **Filesystem performance**: keep repos under `~/`, not `/mnt/c/`.
- **WSL detection**: `ops/detect-host.sh` checks `/proc/version` for
  `microsoft|wsl`. Override with `HOST_PROFILE=wsl` if detection fails.

## Linux-cli / headless notes

- `hostProfile: linux-cli` in `personal.yaml` plus `gui: false` excludes
  ghostty, karabiner, and Linux-desktop GUI bits.
- Phase 6 `nix/hosts/linux-cli/home.nix` skips the GUI module.

## macOS notes

- Edit `nix/vars/default.nix` if your Mac is Intel (`x86_64-darwin`).
- nix-darwin owns system defaults (`darwin-rebuild switch --flake ./nix#macos`).
- macOS GUI apps come from `nix/modules/darwin/homebrew.nix` via the
  Homebrew cask bridge — never `home.packages`.

## Secrets handling

`home/.chezmoidata/personal.yaml` is gitignored and must never be
committed. Lefthook `pre-commit` blocks accidental commits of it. The
example file `home/personal.yaml.example` documents the required keys
with fake values. The example lives **outside** `home/.chezmoidata/`
on purpose — chezmoi autoloads every `*.yaml|*.toml|*.json` inside the
data dir and would fail to parse the `.example` suffix.

For real per-host secrets (SSH keys, API tokens), pick one of chezmoi's
secret backends (age, 1Password, Bitwarden) and add it as a separate
reviewed slice. Until then, do not bolt on a secrets layer.

### Incomplete vs verified environment

The verification gates fail closed: the `pre-push` hook scans the pushed
commits and blocks the push when neither `gitleaks` nor `trufflehog` is
installed (ADR-0005, amended 2026-11-20: the scan runs at push, not at
commit), and `mise run test:bash` fails when `bats` is missing. A fresh
machine before the first `sys-update` is therefore an *incomplete*
environment; while bootstrapping you may push with
`APP_CONFIGS_ALLOW_MISSING_SCANNER=1 git push ...`, which prints a loud
warning because the push was not scanned. A *verified* environment has the
tools from `nix/modules/home/dev.nix` installed, so an ordinary push with
the hooks enabled is scanned and the test task really runs. The local hooks
can be bypassed (`SKIP_HOOKS=1`, `--no-verify`). The independent GitHub
security workflow checks committed history after a push or PR. Its first
hosted run is pending under T-0058.

## Bootstrap reproducibility

The Linux and Apple Silicon macOS entry points download a pinned Determinate
installer asset when Nix is missing, check its SHA-256, then verify the installed
client and daemon before continuing. Missing base tools are resolved from the
repository lock. Existing Nix installations follow the usual preflight.

## Dependency updates

```bash
# Refresh Nix inputs (typically quarterly)
nix flake update --flake ./nix              # all inputs
# nix flake update nixpkgs --flake ./nix  # or selected inputs only
nix flake check ./nix

# Preview
mise run sync

# Apply
mise run sync:apply
```

`mise outdated` lists tool-version drift; bump with `mise upgrade <tool>`.

## Uninstall / handoff

```bash
bash ops/uninstall.sh             # report only
bash ops/uninstall.sh --apply     # actually run
```

The report mode is safe to run any time and shows what would happen.
Nix itself is not removed; use the official Nix uninstaller for that.

## Verification

After bootstrap completes:

```bash
bash ops/doctor.sh
bash ops/validate-config.sh
mise run repo:check
```

If anything is missing or red, re-read `ops/bootstrap.sh` output for
the failed step, fix the host issue, and re-run.
