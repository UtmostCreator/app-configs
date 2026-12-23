---
documentation:
  schema_version: 1
  id: TPL-0021
  kind: reference
  status: active
  summary: "What app-configs is, what it owns, its computers and entry points"
  review:
    approval_ref: unknown
    summary_by: agent
---

<!-- glyphbrace: seeded once and yours to edit. Glyphbrace never rewrites or removes it. -->
# Project context

**What is this repository, and where do I start reading?** It holds one person's
programs, settings and update scripts for several computers, so that a new or
broken computer can be set up from Git. It is a personal setup, not a general
installer.

## What belongs here

| Belongs here | Does not belong here |
| --- | --- |
| Programs and settings for Linux, NixOS, WSL2 and macOS | Passwords, keys and tokens |
| Scripts that install, update, clean up and check | Personal files and backups |
| A small WSL setup for Windows. [Scope](../../architecture/project-scope.md) | General Windows settings |
| Tests, decisions and tickets | Raw reports about a computer: this repository is public |

## Computers

One host name selects one set of programs. What was proven on a real computer is
in the [README](../../../README.md#platforms).

| Host | For | Built as |
| --- | --- | --- |
| `linux-desktop` | A Linux or NixOS desktop with GNOME | Home Manager |
| `linux-cli` | Linux without a desktop | Home Manager |
| `wsl`, `wsl-nixos` | WSL2: Ubuntu and similar, or NixOS-WSL | Home Manager |
| `macos` | Apple Silicon Mac | nix-darwin with Home Manager |
| `linux-niri` | The Niri laptop | One NixOS system that includes the home |

`linux-desktop-pilot` and `linux-niri-btrfs` are for tests only; no computer uses
them. The list comes from `nix/flake.nix`. `bash ops/detect-host.sh` prints the
host name of the computer you are on.

## Entry points

| To follow | Start in |
| --- | --- |
| A first install | `ops/install.sh`; `ops/bootstrap.sh` is the lower-level way |
| An update | `ops/update-all.sh`. On the Niri laptop, `nix/hosts/linux-niri/maintenance.sh` |
| "Is this computer ready?" | `ops/readiness.sh` |
| What a host installs | `nix/flake.nix`, then `nix/hosts/<host>/` |
| Dotfiles | `home/` |
| Repository tasks | `mise.toml` |
| The checks GitHub runs | `.github/workflows/ci.yml`, then `ops/ci.sh` |

All folders are in the [repository layout](../../architecture/tool-ownership.md#repository-layout).

## When two sources disagree

Believe the code and its tests first, then a decision record, then other pages.
Tickets, plans and archived pages say what was true on their date. When a page is
wrong, correct it in the same change.
