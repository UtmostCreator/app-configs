---
documentation:
  schema_version: 1
  id: DOC-0011
  kind: guide
  status: active
  summary: "Set up fish, zsh, Bash and the shared shell prompt"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Shell setup

## Stack

Primary interactive shell is **fish**; zsh and bash configs are still shipped.

- **fish** — primary interactive shell. Uses fish's **built-in**
  autosuggestions + syntax highlighting, plus the `autopair` plugin. **Tab**
  opens an fzf fuzzy-searchable list of fish's completions (`cd <Tab>`,
  `git ch<Tab>`; the same `fzf_complete` as Shift-Tab; a single candidate is
  inserted directly). Right, End or Ctrl-F accept the grey autosuggestion.
  Without fzf, Tab falls back to fish's plain completion list.
  Config: `home/dot_config/fish/config.fish.tmpl`.
- **Starship** prompt ([starship.rs](https://starship.rs/)) — initialised in
  every shell.
- **Atuin** — searchable shell history (owns Ctrl-R).
- **bash** — `~/.bashrc` auto-`exec`s into fish for interactive terminals
  (escape hatch: `NO_FISH=1 bash`); also the fallback when fish is absent.
- **zsh** — still managed (`~/.zshrc`, with the zsh-autosuggestions /
  zsh-syntax-highlighting plugins from `nix/modules/home/shell-packages.nix`; on macOS the
  template sources zsh-syntax-highlighting from Homebrew; Oh My Zsh is optional)
  for hosts/users who prefer it. On macOS zsh stays the login shell and does not
  start fish; type `fish` to use it. On Linux and WSL2 it is not the default.

On **NixOS**, making fish the *login* shell is a system-level change — see
"Login shell on NixOS" below.

The prompt keeps Starship's untracked `[U:n]` indicator and adds
`[UT:nF/mL]` for untracked files and UTF-8 text lines. A `≥` marks a lower
bound when entries or lines could not be counted, including binary or
non-UTF-8 files, symlinks, nested repositories, errors, or scan limits.
Ignored files are excluded. The scan inspects at most 200 entries and reads
at most 512 KiB per file and 4 MiB total; Git's initial enumeration is not
bounded by those limits. If the custom command fails or times out, the
existing `[U:n]` remains available.

## Files (chezmoi-managed)

Source files live in `home/` under the chezmoi tree.

| Source | Deploys to |
| --- | --- |
| `home/dot_config/fish/config.fish.tmpl` | `~/.config/fish/config.fish` (primary) |
| `home/dot_config/fish/conf.d/ssh-agent.fish` | `~/.config/fish/conf.d/ssh-agent.fish` |
| `home/dot_config/fish/conf.d/dotfiles.fish.tmpl` | `~/.config/fish/conf.d/dotfiles.fish` (`syscd`; the `sys-*` commands are in `~/.local/bin`) |
| `home/dot_bashrc.tmpl` | `~/.bashrc` (exec-into-fish + fallback) |
| `home/dot_zshrc.tmpl` | `~/.zshrc` (zsh, still supported) |
| `home/dot_zprofile.tmpl` | `~/.zprofile` |
| `home/dot_gitconfig.tmpl` | `~/.gitconfig` (templated identity + git aliases; see `docs/reference/cli-shortcuts.md`) |
| `home/dot_gitignore_global` | `~/.gitignore_global` |
| `home/dot_config/starship/starship.toml` | `~/.config/starship/starship.toml` |
| `home/dot_config/atuin/config.toml` | `~/.config/atuin/config.toml` |
| `home/dot_local/bin/executable_*` | `~/.local/bin/*` (sys-update/cleanup/install/readiness/setup, git-branch-origin) |

Global Git excludes cover workstation and personal tool state. Put shared
project rules in `.gitignore` and checkout-specific rules in `.git/info/exclude`.
Before deploying the managed global file, move any live checkout-specific rules
there. The global `.env` rule is root-only; projects must separately exclude
any nested secrets. Ignoring a file neither protects it nor makes it disposable.

## Deploy

```bash
# Cold start (first time on this host); --yes does not ask:
bash ops/install.sh            # or: sys-install

# Ongoing:
sys-update                         # update apps + CLI + dotfiles (brewup)
chezmoi apply                      # dotfiles only
mise run sync                      # preview full sync
mise run sync:apply                # apply full sync
```

## Login shell on NixOS

fish is installed and is the interactive shell via the `.bashrc` exec, but the
persistent *login* shell is set at the system level:

```bash
sudo sys-setup --apply             # adds fish login shell + GC + Europe/London time zone, then nixos-rebuild
```

See `docs/platforms/nixos/rebuild.md` for what this does and `docs/platforms/nixos/install.md` for
NixOS specifics.

## Prerequisites

`fish`, `starship`, `atuin`, `zsh-autosuggestions` and
`zsh-syntax-highlighting` all come from Home Manager. Oh My Zsh is optional (zsh users only), installed
once per host outside the dotfiles tree:

```bash
sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
```

## Secrets

Real `home/.chezmoidata/personal.yaml` (name, email, signing key, host profile)
is gitignored; only `personal.yaml.example` is committed. The macOS-only NPM
token is loaded from 1Password in `config.fish` when signed in (no startup
prompt); see the `darwin`-gated block in `home/dot_config/fish/config.fish.tmpl`.
