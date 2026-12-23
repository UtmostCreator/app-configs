# Test index

| ID | Decision in one line | Status | State | Date | Platforms |
|----|----|----|----|----|----|
| [0019](0019-platform-scope-linux-macos-wsl2-first.md) | **Platform scope: Linux, macOS and WSL2 first; Windows stays bounded.** The Windows host gets only a bounded bootstrap and named exceptions | decided | Policy | 2026-11-16 | cross, windows |
| [0014](0014-tool-stack-recap.md) | **Tool stack recap: one owner per concern.** chezmoi, mise, Nix with Home Manager, nix-darwin and lefthook each own one job | decided | Policy | unknown | cross |
| [0009](0009-two-machines-one-history.md) | **Git sync between machines: fast-forward only, desktop first.** The desktop is prepared first; each machine owns its files | decided | Policy | 2026-11-15 | cross |
| [0018](0018-interactive-config-manager-frontend.md) | **Setup wizard: an optional frontend for choosing profile and groups.** It would sit on the existing selection and never install anything itself | proposed | Needs owner | 2026-11-16 | linux, macos |
| [0001](0001-wsl2-base-nixos-wsl.md) | **WSL2 system setup: NixOS-WSL with sys-setup and Home Manager.** NixOS settings and user settings are applied separately | decided-unverified | Built, checks open | 2026-11-15 | wsl, nixos |
| [0015](0015-wsl-distro-selection-nixos-or-ubuntu.md) | **WSL distro: NixOS-WSL by default, Ubuntu supported; one profile.** Ubuntu is installed by hand and never uses `sys-setup` | decided-unverified | Built, checks open | 2026-11-15 | wsl, nixos |
| [0003](0003-docker-on-wsl-one-engine-in-nixos.md) | **Docker on WSL is one declarative engine inside NixOS-WSL.** One Docker engine inside NixOS-WSL; no automatic `docker` group | decided-unverified | Built, checks open | 2026-11-15 | wsl, nixos |
| [0004](0004-tailscale-on-windows-only.md) | **Tailscale on a WSL PC: Windows host only.** WSL reaches the tailnet through Windows; other hosts are in ADR-0029 | decided-unverified | Built, checks open | 2026-11-15 | windows, wsl |
| [0016](0016-native-windows-claude-status-line.md) | **Claude Code status line on native Windows.** Opt-in bootstrap step runs the repo script through Git Bash | decided-unverified | Built, checks open | 2026-11-15 | windows |
| [0013](0013-desktop-shell-bar-notifications-trial.md) | **Desktop shell for Niri: bar, notifications and tray.** Trial Dux first, then Noctalia; nothing selected | trial | In trial | 2026-11-15 | linux, nixos |
| [0038](0038-disko-nixos-anywhere-fresh-hosts.md) | **Disk layout for new NixOS installs (Disko, LUKS2).** Pinned Disko with a separate boot partition, LUKS2 and ext4 | decided-unverified | Partly built | 2026-11-22 | nixos |
| [0074](0074-command-names-and-safe-defaults.md) | **Command names, previews and safe defaults.** One name each, `--dry-run` everywhere, no `just`; eight naming rules for new ones | partly-decided | Partly built | 2026-12-22 | cross |

## Layers
