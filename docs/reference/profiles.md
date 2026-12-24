---
documentation:
  schema_version: 1
  id: DOC-0057
  kind: reference
  status: active
  summary: "Systems and profiles compared: what each computer gets"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Systems and profiles

**What do I get on which computer, and what does the profile change?** The system decides almost everything. The profile, `personal` or `work`, only adds or leaves out a few apps.

✓ = yes · – = no · a number points to a note below the table.

## By system

| | NixOS, GNOME | NixOS, Niri | Other Linux | macOS | WSL2 | Windows itself |
| --- | :-: | :-: | :-: | :-: | :-: | :-: |
| Shared command-line tools | ✓ | ✓ | ✓ | ✓ | ✓ | – |
| Full developer tools | ✓ | – ¹ | ✓ | ✓ | ✓ | – |
| Desktop apps | ✓ | ✓ ¹ | – ² | ✓ | – | ✓ ³ |
| Dotfiles from this repository | ✓ | shell only | ✓ | ✓ | ✓ | – |
| System settings from this repository | ✓ | ✓ | – | ✓ | ✓ ⁴ | – ³ |
| `sys-update` shows the changes, then asks | ✓ | – ⁵ | ✓ | ✓ | ✓ | – |
| `sys-update rollback` | ✓ | ✓ ⁵ | ✓ | ✓ ⁵ | ✓ | – |
| Docker engine | ✓ | – | – | Colima | off ⁴ | – |
| Tailscale | ✓ | – | – | – | – | by hand, personal |
| Used on a real computer | ✓ | ✓ ⁶ | – | – | ✓ ⁶ | ✓ ⁶ |

1. Niri is one NixOS system with a smaller set: PHP, Node, Python and GitHub CLI, and a few apps.
2. With the host `linux-desktop` it gets the GNOME apps. Not tried outside NixOS.
3. You run one `winget import` file yourself. A small script prepares WSL; see the [project scope](../architecture/project-scope.md).
4. On NixOS-WSL only, not on Ubuntu. Docker is optional there and was not tried yet.
5. Niri only reports until you add `--apply`, and a rollback needs a restart. On macOS a rollback also prints a command that you must run.
6. Niri: acceptance is still open. WSL2: NixOS-WSL yes, Ubuntu no. Windows: the script that prepares WSL.

## By profile

Everything that is not listed here is the same in both.

| | Personal | Work | On |
| --- | :-: | :-: | --- |
| opencode | ✓ | – | Linux, macOS, WSL2 |
| GitHub Copilot CLI | – | ✓ | Linux, macOS, WSL2 |
| Bruno | – | ✓ | Linux desktop, macOS, Windows |
| LocalSend | ✓ | – | Linux desktop, macOS, Windows |
| Telegram | ✓ | – | Linux desktop, Windows |
| Vesktop (Discord), Syncthing, Android Studio, OpenClaw | ✓ | – | Linux desktop |
| Granola | ✓ | – | macOS |
| Tailscale, Paint.NET, WizTree | ✓ | – | Windows |
| [fish as the terminal shell](../platforms/windows/terminal.md), with PowerShell 7 and Starship | ✓ | – | Windows |
| KeePassXC, Flameshot, TrafficMonitor Lite | ✓ | if IT allows it | Windows |

"Linux desktop" is the host `linux-desktop`. On Niri the profile changes nothing.

## Which profile does this computer have?

The GNOME desktop is `personal`. All others are `work`, unless you chose another one during the install.

`sys-update --selection-diff` shows your choice. To change it, run `bash ops/install.sh --reconfigure`; it shows the result before it applies it. [Profiles and groups](../getting-started/install.md#choose-what-to-install-install-selection)

On Windows you choose by file: `home.json` is personal, `work.json` is work. [Windows apps](../platforms/windows/apps.md)

## Where it is decided

- Profile and default: `nix/modules/home/profile.nix`, `nix/hosts/<host>/home.nix`
- Apps: `nix/modules/home/{dev,gui,openclaw}.nix`, `nix/modules/darwin/homebrew.nix`, `ops/windows/winget/*.json`

When you change one of these, change this page too. Every app, not only the differences: [app catalogue](app-catalog.md).
