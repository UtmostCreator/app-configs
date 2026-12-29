---
documentation:
  schema_version: 1
  id: DOC-0016
  kind: index
  status: active
  summary: "Setup guides, platform references and project decisions for app-configs"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Repo Docs

Guides for setting up, updating and repairing the computers managed by
app-configs: NixOS, Linux, macOS and WSL2. Setting up or repairing one? Start
with [Install and maintain](getting-started/install.md). Otherwise pick a topic.

## Where to start

| When | Read |
|------|------|
| Install, update, clean up or remove | [Install and maintain](getting-started/install.md) |
| Change this repository: where to edit, what to check, how to apply | [Make a change](shared/overview/conventions.md) |
| What the project is, its computers and entry points | [Project context](shared/overview/project-context.md) and [stack](shared/overview/project-stack.md) |
| Undoing an update, or looking up a word | [Which undo do I need?](reference/glossary.md#which-undo-do-i-need) and the [glossary](reference/glossary.md) |
| Why something was chosen, and what is still open | [Decision records](architecture/decisions/index.md) and the [gap index](work/active/T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) |
| Understanding who owns what tool | [`architecture/tool-ownership.md`](architecture/tool-ownership.md) |
| Listing every dev CLI tool | [`software-and-cli-tools.md`](../repo-docs/software-and-cli-tools.md) |
| Search books and verify semantic indexing | [QMD library](guides/qmd-library.md) |
| Find code symbols and callers or refresh the repository graph | [Codebase Memory MCP](guides/codebase-memory-mcp.md) |
| Shell prompt / zsh / starship | [`shell-setup.md`](guides/shell-setup.md) |
| 1Password vault secrets: `op` references and the composer wrapper | [`1password-vault-secrets.md`](guides/1password-vault-secrets.md) |
| Neovim | [`nvim-setup.md`](reference/nvim/setup.md), [PhpStorm shortcuts in Neovim](reference/nvim/phpstorm-to-neovim.md), [VS Code comparison](reference/nvim/keymap.md) and [cheat sheet](reference/nvim/cheatsheet.md) |
| Karabiner / keyboard remapping (macOS) | [`keyboard.md`](reference/keyboard.md) |
| Terminal scrollback: Ghostty, tmux, VS Code, Windows Terminal limits | [`terminal-scrollback.md`](reference/terminal-scrollback.md) |
| Microsoft Teams not sending or reactions reverting (macOS) | [`teams-troubleshooting.md`](guides/teams-troubleshooting.md) |
| Backup: what to include, what to leave out, and how to check the list | [`backup-list.md`](guides/backup-list.md) |
| macOS disk cleanup: how to inspect and what to review before clearing anything | [`macos-cleanup.md`](guides/macos-cleanup.md) |
| OpenClaw Telegram bot: secrets, pairing, service (Linux desktop) | [`openclaw-telegram.md`](guides/openclaw-telegram.md) |
| Reach local services from another device over Tailscale (NixOS desktop): rules, audit, safe sharing | [`tailscale-local-services.md`](guides/tailscale-local-services.md) |
| Kanto ORA4 / USB audio validation | [`ora4-audio.md`](reference/ora4-audio.md) |
| Which apps are installed on which system | [App catalogue](reference/app-catalog.md) |
| Find a desktop tool for a task across platforms | [Desktop tools by task](reference/desktop-apps.md) |
| Packages that are different or missing on NixOS, and what replaces them | [Nix package replacements](reference/nix-package-replacements.md) |
| Which app opens a file or link | [Default apps](reference/default-apps.md) |
| What differs between the systems, and between work and personal | [Systems and profiles](reference/profiles.md) |
| Clock or time zone is wrong | [System time zone](guides/system-timezone.md) |
| Windows clean-up with WinUtil | [WinUtil](platforms/windows/winutil.md) |
| VS Code extensions | [`vscode-extensions.md`](../repo-docs/vscode-extensions.md) |
| The main maintenance commands, and whether they change something | [Maintenance commands](reference/commands.md) |
| CLI shortcuts: abbreviations, git aliases, ports/logs/process helpers | [`cli-shortcuts.md`](reference/cli-shortcuts.md) |
| How to write what a command prints: rules by priority, with examples and sources | [Rules for writing command output](reference/output-writing-rules.md) |
| How bugs are found: every check, the bug types it catches, where it runs (`mise run audit`) | [`bug-detection.md`](reference/bug-detection.md) |
| Setup index: base requirements, then your platform | [`platforms/index.md`](platforms/index.md) |
| Look up machine-specific checks or automation contracts | [Platform guides and contracts](shared/platform/README.md) |
| Maintain a system, recover from machine loss, or handle a security incident | [Operations](shared/operations/README.md) |
| Investigate Niri memory pressure, workload limits, OOM or GPU usage | [Niri resource diagnostics](platforms/nixos/niri-resource-diagnostics.md) |
| Find Nix packages and run temporary tools | [Nix package discovery](platforms/nixos/nix-package-discovery.md) |
| Windows 11 fresh setup: local account, Brave, Git, SSH key, Claude Code | [`windows/setup.md`](platforms/windows/setup.md) |
| WSL2 setup: wsl.conf, install, readiness checks, macOS differences | [`wsl/setup.md`](platforms/wsl/setup.md) |
| Windows vs WSL2 choices: edition, where to run Claude, Docker, reboots, restore points | [`wsl/windows-and-wsl.md`](platforms/wsl/windows-and-wsl.md) |
| Persistent SSH agent (Linux / macOS / WSL) | [`unix/QUICKSTART.md`](getting-started/unix-quickstart.md) and [`unix/ssh-agent-setup.md`](guides/ssh-agent-setup.md); short [snippets](reference/ssh-agent-snippets.md) |
| Per-project VS Code workspace template | [`templates/vscode/`](../repo-docs/templates/vscode) |

## Convention

Setup docs assume `bash ops/install.sh` has finished on the computer. Day to
day, use `sys-update`; see [maintenance commands](reference/commands.md).

## Rules for every script and agent

- Feedback before waiting: any operation that makes the user wait says what it is doing before it waits, and reports progress on long waits (T-0050). See T-0050 in docs/work/active.
