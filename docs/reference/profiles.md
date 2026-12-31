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
| Full developer tools | ✓ | most ⁷ | ✓ | ✓ | ✓ | – |
| Desktop apps | ✓ | ✓ ¹ | – ² | ✓ | – | ✓ ³ |
| Dotfiles from this repository | ✓ | ✓ | ✓ | ✓ | ✓ | – |
| System settings from this repository | ✓ | ✓ | – | ✓ | ✓ ⁴ | – ³ |
| `sys-update` shows the changes, then asks | ✓ | – ⁵ | ✓ | ✓ | ✓ | – |
| `sys-update rollback` | ✓ | ✓ ⁵ | ✓ | ✓ ⁵ | ✓ | – |
| Docker engine | ✓ | ✓ ⁷ | – | Colima | off ⁴ | – |
| Tailscale | ✓ | ✓ ⁷ | – | – | – | by hand, personal |
| Used on a real computer | ✓ | ✓ ⁶ | – | – | ✓ ⁶ | ✓ ⁶ |

1. Niri is one NixOS system with a smaller set of apps than GNOME.
2. With the host `linux-desktop` it gets the GNOME apps. Not tried outside NixOS.
3. You run one `winget import` file yourself. A small script prepares WSL; see the [project scope](../architecture/project-scope.md).
4. On NixOS-WSL. Docker is optional there and was not tried yet.
5. Niri only reports until you add `--apply`, and a rollback needs a restart. On macOS a rollback also prints a command that you must run.
6. Niri: acceptance is still open. WSL2: yes. Windows: the script that prepares WSL.
7. Declared on 2026-12-30 and built. Not started on the laptop yet ([T-0082](../work/active/T-0082-niri-laptop-missing-tools/ticket.md)).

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

"Linux desktop" is the host `linux-desktop`. The Niri laptop is `personal`: of this table it has opencode, LocalSend, Telegram, Vesktop, Syncthing and Android Studio, and not OpenClaw. It also has `scrcpy`, which no other host has. With `work` it would get Bruno in place of opencode, `scrcpy`, LocalSend and Vesktop; Telegram and Syncthing would stay, Android Studio would not, and Copilot CLI is not declared there yet.

## Which profile does this computer have?

Without a local override, `linux-desktop` defaults to `personal` and the other standalone hosts default to `work`.

`sys-update --selection-diff` shows your choice. To change it, run `bash ops/install.sh --reconfigure`; it shows the result before it applies it. [Selection procedure](../getting-started/install.md#choose-packages-and-profiles)

On Windows you choose by file: `home.json` is personal, `work.json` is work. [Windows apps](../platforms/windows/apps.md)

## Optional groups and local selection

**Groups** (declared in `nix/modules/home/profile.nix`; core tools such as
fish, git, ripgrep and the tools `sys-update` needs are never in a group):

| Group | What it gates |
| --- | --- |
| `media` | ffmpeg, yt-dlp, imagemagick, viu |
| `security` | trivy, osv-scanner |
| `go` | the Go toolchain and Go tooling (go, gopls, golangci-lint, delve and the rest of the Go block in `nix/modules/home/dev.nix`) |
| `macInput` | macOS only: the `karabiner-elements` and `linearmouse` casks and their configs. It has no effect on Linux and WSL2, and the Linux prompt does not offer it. |
| `dualPane` | The dual-pane file manager: Double Commander on `linux-desktop`, the `nimble-commander` cask on macOS. Not offered without a desktop. |

**Profiles** are `work` and `personal` (the values of `myConfig.profile`). Each
is a table of group toggles in `nix/profiles/work.toml` and
`nix/profiles/personal.toml`; both turn every group on. On `linux-desktop`,
`personal` also installs the personal-only apps (Vesktop, Telegram, Syncthing
helpers, OpenClaw, Android Studio, LocalSend) and `work` installs Bruno. On macOS
`personal` adds the Granola and LocalSend casks and `work` adds Bruno; on
`linux-cli` and `wsl` neither adds anything. This selection profile is not the same thing as `HOST_PROFILE`
(`macos`, `linux-desktop`, `linux-cli`, `wsl`), which says what kind of machine
this is. The host default selection profile is `personal` on `linux-desktop`
and `work` everywhere else.

**The selection file** is per machine and never synced or committed:

```text
${XDG_CONFIG_HOME:-$HOME/.config}/app-configs/selection/selection.toml
```

```toml
profile = "work"      # required whenever [groups] is present

[groups]              # only the differences from the profile
media = false
go = false
```

The committed `nix/selection/selection.toml` is empty and means "no selection".
When your file exists the scripts pass it to Nix as
`--override-input selection path:<dir>`; `flake.lock` is not touched. The
directory comes from `XDG_CONFIG_HOME`, else `$HOME/.config`. On WSL2 an
`XDG_CONFIG_HOME` on a Windows drive mount (`/mnt/<letter>/...`) is ignored in
favour of `$HOME/.config`, with a note on stderr; any other location, and
`APP_CONFIGS_SELECTION_DIR` (a test and preview override), is honoured as given.

## Where it is decided

- Profile and default: `nix/modules/home/profile.nix`, `nix/hosts/<host>/home.nix`
- Apps: `nix/modules/home/{dev,gui,openclaw}.nix`, `nix/modules/darwin/homebrew.nix`, `ops/windows/winget/*.json`

When you change one of these, change this page too. Every app, not only the differences: [app catalogue](app-catalog.md).
