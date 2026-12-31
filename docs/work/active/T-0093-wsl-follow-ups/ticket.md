---
documentation:
  schema_version: 1
  id: T-0093
  kind: ticket
  status: open
  summary: "Small follow-ups after the NixOS-WSL setup"
  relations:
    related: [T-0047, T-0079, ADR-0006, ADR-0008]
  review:
    approval_ref: "#owner-decision-2026-12-24"
    summary_by: agent
---

Source: local

# T-0093: Small follow-ups after the NixOS-WSL setup

Status: open (nothing here blocks daily use of WSL2)

## Owner decision (2026-12-24)

The setup is live and accepted ([evidence](../../archive/2026/T-0047-nixos-wsl/evidence/live-acceptance-2026-12-24.md)). The owner chose to close [T-0047](../../archive/2026/T-0047-nixos-wsl/ticket.md) and move what is left here: "yes create a small folow up and close this one."

## For the owner

| ID | Step | Done when |
| --- | --- | --- |
| O1 | Sign in to Claude and Codex in NixOS, at first use | `ai-auth-status` shows both; one session starts a subagent |
| O2 | Optional: sign in to Tailscale on Windows (`tailscale up`) | WSL reaches a tailnet address |
| O3 | Decide whether `ops/hooks/pre-push.sh` keeps `SKIP_HOOKS=1`. The installed hooks already refuse it. Recommended: remove it | The decision is recorded here |

## To build

| ID | Priority | Gap | Done when |
| --- | --- | --- | --- |
| U06 | Done | [ADR-0008](../../../architecture/decisions/0008-git-editor-per-host-profile.md) sets `nvim` for WSL and Linux CLI and `code --wait` for desktop and macOS. | On 2026-12-31 the same `gitconfig-template.bats` case failed on the parent of `49c7f026` (WSL returned `code --wait`) and passed on the current template in isolated copies. Live use is C5. |
| U07 | P0 | No script installs the AI command-line tools only when they are missing ([ADR-0006](../../../architecture/decisions/0006-ai-clis-claude-code-and-codex.md)) | The script passes and changes nothing on a second run. **Built another way on 2026-12-30:** on WSL both come from Nix, as the owner chose ([question 34](../../archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)), so no script is needed there. Left: see it on WSL, and decide about `linux-cli` |
| B1 | P1 | The bootstrap repairs file ownership with a plain `chown -R`, which can cross into mounted folders | It changes only the paths it found. **Waits, 2026-12-30:** the tests may run only on GitHub's Windows computer, and the [WSL plan](../T-0029-nixos-system-ownership/wsl-plan.md) changes this same step and may remove the script |
| B2 | P2 | Git over SSH in WSL needs a setting per clone (`core.sshCommand`, the Windows `ssh.exe`) | Built on 2026-12-30 in `dot_gitconfig.tmpl` for the WSL profile. A fresh install has to show it |
| B3 | P2 | On WSL with systemd on but no user manager, `sys-update` advises `systemd=true`, which is already set | **Done 2026-12-24** (`38a44940`): it names `systemctl status user@<id>` when systemd is already on |
| B4 | P2 | The Docker reminder in `ops/wsl-check.sh` still suggests Docker Desktop, against [ADR-0003](../../../architecture/decisions/0003-docker-on-wsl-one-engine-in-nixos.md) | **Done 2026-12-24** (`38a44940`): it names `sys-setup`, and tells "no daemon" from "refuses your user" and "did not answer" |
| B5 | P2 | `.gitattributes` sets the line endings of `*.ps1` since 2026-12-30. Left: the username rule in the bootstrap and in `ops/lib/preflight.sh` is a copy without a test | Both are covered |

The gap index of the ADR review ([T-0078](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0)) shows the order of U06 and U07.

## To check on other computers

| ID | Check | Where |
| --- | --- | --- |
| C1 | T-0047 AC-D: D1 to D6 and D8, with evidence | `linux-desktop` |
| C2 | T-0047 AC-NEG: macOS and the other Linux hosts are unchanged, with builds. The Bash suite and the flake check pass on the WSL PC | A Mac, `linux-desktop`, `linux-cli` |
| C3 | T-0047 AC-B2: a failed validation leaves `/etc/nixos` as it was | Any NixOS host |
| C4 | T-0047 AC-T1: the bootstrap dry run stops at step 0 while Windows waits for a restart | A Windows PC in that state |
| C5 | In a disposable repository with a staged dummy change, no hooks and no editor override, run `git var GIT_EDITOR` and start a commit without a message argument. Expect `nvim` and cancel with `:cq`. Verify the branch tip is unchanged. | WSL2 and `linux-cli` |

## Not included

- The backup format of the bootstrap (`.tar` to `.vhdx`): [ADR-0007](../../../architecture/decisions/0007-safety-net-restore-points-and-pinned-downloads.md) and T-0040.
- Links from zsh and bash: T-0036. ADR-0097 limits support to NixOS-WSL. Clean-up on `linux-desktop`: T-0079.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- B5: a test compares the username rule in bootstrap.ps1 with the one in preflight.sh. The comment in bootstrap.ps1 that said there was no such check is corrected.
