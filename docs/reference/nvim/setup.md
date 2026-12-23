---
documentation:
  schema_version: 1
  id: DOC-0055
  kind: reference
  status: active
  summary: "Neovim setup and editor prerequisites"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Neovim setup

## Stack

- **Neovim** (0.13.0 on 2026-12-23) — installed by Home Manager (`nix/modules/home/dev.nix`)
- Plugin manager: [lazy.nvim](https://github.com/folke/lazy.nvim) (configured in `init.lua`)
- **vim-tmux-navigator** for seamless pane switching between Neovim and tmux

## Files (chezmoi-managed)

| Source                     | Deploys to        |
| -------------------------- | ----------------- |
| `home/dot_config/nvim/`    | `~/.config/nvim/` |

## Deploy

```bash
mise run sync             # preview
mise run sync:apply       # apply (snapshots ~ first)
```

On first run, lazy.nvim downloads the plugins when you open Neovim. It also writes `lazy-lock.json` in `~/.config/nvim`; this repository does not manage that file.

The set-up has no `Space` keys and no language servers yet. See [what works today](phpstorm-to-neovim.md#what-works-today).

## Prerequisites

`neovim`, `tmux`, and friends come from Home Manager; nothing to install by
hand. See `repo-docs/migration-package-ownership.md` for the per-tool owner.
