---
documentation:
  schema_version: 1
  id: DOC-0078
  kind: findings
  status: draft
  summary: "T-0046 findings (DRAFT): issues likely on macOS, predicted from the Windows WSL2 setup"
  relations:
    related: [T-0046]
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0046 findings (DRAFT): issues likely on macOS, predicted from the Windows WSL2 setup

**Status: predicted, NOT verified on a Mac.** Each row is a hypothesis to check on the first real-Mac run. Nothing here was run on macOS. Evidence is from reading the repo, mainly `docs/work/active/T-0046-macos-first-run-readiness/ticket.md` ("ticket") and `docs/platforms/macos/setup.md` ("setup"). Rows marked "general macOS knowledge, unverified" have no repo support.

WSL issue numbers refer to `docs/work/archive/2026/T-0047-nixos-wsl/findings.md`. A dash means a macOS-only risk with no Windows analogue.

| # | Likely issue | Why it may happen (repo evidence) | Mitigation | Check on the Mac | Source WSL issue # |
|---|--------------|-----------------------------------|------------|------------------|--------------------|
| 1 | Homebrew is missing, so no cask is installed and the default-browser step fails | nix-darwin does not install brew; the script exits 1 with "Brave Beta is missing"; nothing in the installers checks for brew (setup:34-38; ticket Findings, BLOCKER 2; `set-default-browser-macos.sh:7`; `ops/install.sh` has no brew check; its only "brew" match is the brewup hint at line 768) | Install Homebrew first; add a brew preflight (ticket fix 2) | `/opt/homebrew/bin/brew --version` | 10 (missing prerequisite on a fresh home) |
| 2 | The `aerospace` cask token is not found, so `brew bundle` may abort activation | `nix/modules/darwin/homebrew.nix:61` uses the plain token; no `homebrew.taps` (ticket BLOCKER 3, inferred) | Use `nikitabobko/tap/aerospace` and set `homebrew.taps` (ticket fix 3) | `brew info --cask nikitabobko/tap/aerospace` | - |
| 3 | `darwin-rebuild switch` or `check` is refused without root | Newer nix-darwin requires root (ticket BLOCKER 1). `ops/update-all.sh` (darwin-rebuild switch step near line 1302) and `mise.toml:115,186` call it without sudo, while `ops/install.sh:607,609` and `bootstrap.sh:256,258` use sudo | Run through sudo (ticket fix 1) | `sudo darwin-rebuild check --flake "$PWD/nix#macos"`, then `bash ops/update-all.sh` in report mode | 7 (elevation rules differ per step) |
| 4 | The Nix install and the darwin switch need sudo, so a non-TTY or agent run stalls | `ops/install.sh:371` runs `sudo -v` on a TTY; the Determinate installer runs at `ops/install.sh:411-420`; setup step 4. The APFS /nix volume part is general macOS knowledge, unverified | Run the real install from an interactive Terminal | Run `bash ops/install.sh --profile work` interactively; note every password prompt | 1, 7 |
| 5 | `ops/update-all.sh` fails under `/bin/bash` 3.2 | `mapfile` is used in `ops/update-all.sh` with no version guard (7 uses at the time of this draft; the ticket's line numbers have shifted since). Per the ticket, the uses in the non-macOS branch are not reached on darwin. `tests/bash/portable-bash.bats` did not cover this file when the ticket was written | Guard or replace `mapfile` (ticket fix 4) | `grep -n mapfile ops/update-all.sh`; `/bin/bash ops/install.sh --dry-run` per setup step 2; then `/bin/bash ops/update-all.sh` | - |
| 6 | Quoting and exit-status surprises from the login shell | Fish is never the macOS login shell; zsh does not exec fish (ticket Findings). The `$?` breakage in WSL came from fish as login shell, so the analogue is zsh, not fish | Run automation as `bash -lc` or `zsh -lc`, not through the login shell | `echo $SHELL`; `zsh -lc 'false; echo $?'` prints 1 | 12 |
| 7 | A launchd user service starts with missing prerequisites or never starts | The Codebase Memory template searches PATH at render time, falls back to `~/.local/bin/codebase-memory-mcp` and sets no `CBM_ALLOWED_ROOT` (`home/Library/LaunchAgents/com.local.codebase-memory-mcp.plist.tmpl:9-12`). The systemd units with that variable are Linux-only (`nix/modules/home/dev.nix:206`). Nothing loads the agent before the next login and the repository does not create the agent log directories (ticket Findings). Whether the macOS daemon needs a project root is `unknown` | Do not create a new project root for the tool: set `CBM_ALLOWED_ROOT` to the existing development directory if the daemon supports it; load the agent only after its executable exists; create the log dirs | `launchctl list \| grep codebase`; check the plist's log paths and the effective allowed root | 10, 11 |
| 8 | The LiteLLM LaunchAgent may repeatedly fail to start | The plist runs `~/.config/litellm-copilot/scripts/start.sh`, which no repo source provides, and has `KeepAlive` (ticket Findings). As on WSL, a loop can hide behind a "running" state | Provide the script or drop the plist; add a readiness check | `ls ~/.config/litellm-copilot/scripts/start.sh`; `launchctl list \| grep litellm` | 11 |
| 9 | Key passphrase prompt, or an agent that cannot answer it | `home/dot_config/app-configs/ssh-agent.sh:80-95` runs `ssh-add --apple-use-keychain`, falls back to `-K`, then to a plain `ssh-add` that prompts. The loader runs only in interactive shells (line 30). `ops/unix/ssh-agent-setup.sh:131-142` writes `IgnoreUnknown` then `UseKeychain yes` | Do one interactive `ssh-add --apple-use-keychain ~/.ssh/<key>` before any agent run | `ssh-add -l`; `grep -n UseKeychain ~/.ssh/config`; `ssh -T git@github.com` from a non-interactive shell | 1, 2 |
| 10 | Pushing from the clone needs credentials and none are stored | The clone uses HTTPS (setup:25, README.md:46). `home/dot_gitconfig.tmpl:351-353` bypasses the osxkeychain helper (it caused repeated Keychain prompts), so HTTPS has no stored credential; SSH uses the Keychain | Switch the remote to SSH after the first install | `git -C ~/app-configs remote -v`; `git ls-remote origin` | 13 |
| 11 | First SSH connection prompts for GitHub's host key | Fresh `known_hosts`. General macOS knowledge, unverified; same as WSL | Verify against GitHub's published fingerprint before accepting | `ssh -T git@github.com`; compare the offered fingerprint | 14 |
| 12 | A package manager collision on the first switch | `ops/install.sh:443-447` no longer installs home-manager into the profile for this reason (fix 3ef84a6 on the WSL side); `ops/lib/hm-switch.sh` is not reached on darwin (ticket). A different collision is possible: "Unexpected files in /etc" for stock `/etc/bashrc`, `zshrc`, `zshenv`, `zprofile` (ticket Findings, unverified) | If it aborts, rename the named files to `*.before-nix-darwin` and re-run | After activation: `nix profile list` shows no home-manager; read the activation output for "Unexpected files in /etc" | 3 |
| 13 | `git` is missing or is the Xcode stub | setup:21 says `xcode-select --install` provides git, needed to clone; ticket "Manual needs" | Install the CLT first | `xcode-select -p`; `git --version` | 34 (system tools needed before Home Manager) |
| 14 | Homebrew prefix differs on Intel (`/usr/local`) | The repo evaluates prefix `/opt/homebrew` (ticket Findings; setup:23); the planned preflight checks `/opt/homebrew/bin/brew` only (ticket fix 2). An Intel Mac would be a false failure. Intel support is `unknown` | Decide whether Intel is in scope; otherwise state Apple Silicon only | `uname -m`; `brew --prefix` | - |
| 15 | Gatekeeper, Karabiner driver and Input Monitoring prompts block unattended steps | ticket "Manual needs": Gatekeeper prompts, Karabiner driver and Input Monitoring approval, a probable default-browser dialog; the `duti` dialog can fail the Home Manager activation (inferred) | Run the install attended; approve prompts in System Settings | Note each dialog during `brew bundle` and the first Karabiner launch | - |
| 16 | Full Disk Access or Rosetta turns out to be needed | setup:40 and ticket say not needed; none of the 23 other cask tokens is Intel-only. Low risk, to be confirmed | None expected | Watch for FDA prompts and for an "install Rosetta" prompt | - |
| 17 | `personal.yaml` is missing or empty and the first apply uses blank identity | setup:38: the first install seeds `home/.chezmoidata/personal.yaml` with `gui: true`; name and email are filled by hand and never committed | Fill it in by hand; never copy it between machines unread | `test -f home/.chezmoidata/personal.yaml`; `git status` does not list it | 8 |
| 18 | Hook installer `--check` fails on an exec bit | `ops/install-git-hooks.sh:154` checks `-x` on the dispatchers. The WSL failure was NTFS; APFS keeps exec bits, so this is expected to pass (fix 8f6b4eb) | None expected | `bash ops/install-git-hooks.sh --check` exits 0 | 9 |
| 19 | The time zone or 24-hour format differs from the baseline | No macOS time zone or clock setting found in `nix/hosts/macos` or `nix/modules/darwin`. General macOS knowledge, unverified | Decide the baseline and record it (T-0048 style inventory) | `sudo systemsetup -gettimezone`; `defaults read -g AppleICUForce24HourTime` | 19 |
| 20 | The wrong macOS login user stops the install early | `ops/lib/preflight.sh:92-107 (preflight_check_login_user)` stops if the login user differs from `nix/vars/default.nix`; setup:30 | Log in as the configured user | `id -un` | - |
| 21 | Verification recipes use tools stock macOS lacks | The T-0042 AC14 recipe uses `sha256sum`; stock macOS has `shasum -a 256` (ticket Docs drift) | Use `shasum -a 256` | `command -v sha256sum shasum` | 22 |
| 22 | Long silent steps look like a hang | `ops/install.sh:609` says the darwin build takes 5-30 minutes; heartbeat output landed in 6862dfc (T-0050) | Use the announce and heartbeat output; wait before interrupting | Watch for a heartbeat at least every 30 s during the darwin build | 27 |

## Dropped for lack of repo evidence
- Case-insensitive APFS: no repo file addresses it.
- CRLF line endings: not expected on macOS.
- The TCC permission list beyond row 15 is general macOS knowledge.

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| H09 | P0 | First run on a real Mac | The order in T-0046 is completed | None |
