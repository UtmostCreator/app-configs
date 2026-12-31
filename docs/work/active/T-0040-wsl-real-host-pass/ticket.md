---
documentation:
  schema_version: 1
  id: T-0040
  kind: ticket
  status: blocked
  summary: "Real WSL2 host acceptance pass (human verification)"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0040: Real WSL2 host acceptance pass (human verification)

Status: waiting. The remaining NixOS-WSL checks need a person at the Windows host.

## Recorded results

The [December 23 restore](../../archive/2026/T-0047-nixos-wsl/evidence/wsl-restore-test-2026-12-23.md) and the [December 24 acceptance run](../../archive/2026/T-0047-nixos-wsl/evidence/live-acceptance-2026-12-24.md) cover one personal NixOS-WSL installation. The latter used `df66cec1`. They predate the flake migration and current shell and AI packages.

| Earlier checklist | Result | Evidence and limit |
| --- | --- | --- |
| 1, 3, 4, 5. WSL and systemd | Partial | WSL 2 and systemd ran after restart. A clean installation and host detection at the current revision remain open. |
| 2. Recovery | Passed for VHDX, failed for tar | The VHDX import booted and matched the original. The tar export exited 0 but could not be imported. A new migration needs its own verified export. |
| 6, 12. Before and after | Partial | The repeat installation left managed files, units, versions, hooks and commit unchanged. A full Windows and WSL comparison for the next update remains open. |
| 7, 9. Preview and selection | Partial | The extension installer skipped WSL and the selection comparison found no changes. Fresh interactive and unattended previews remain open. |
| 8. Activation | Failed, then passed | A masked timer stopped the first install. The second and third runs passed after the verified services were unmasked. |
| 10. Health | Passed with one known omission | Doctor passed 31 checks. Readiness exited 3 because Docker was off by choice. Both systemd managers reported running. |
| 10a, 10b, 11. Daily work | Partial | Windows interop and Git over the Windows SSH agent worked. The remaining checks are below. |
| 13. Update | Open | The earlier system activation does not prove a current update and rollback. |

## Ordered checklist (mark only what ran; attach evidence)

1. Choose one path. For an existing installation use [T-0029 on a copy](../T-0029-nixos-system-ownership/wsl-plan.md#phase-3-trial-on-a-copy). For a clean installation use the [WSL setup guide](../../../platforms/wsl/setup.md) and [expected results](../../../platforms/wsl/expected-results.md). Never run a second bootstrap against an existing distribution named `NixOS`.
2. Record the revision, WSL version 2, Windows app inventory and sanitised before state. Keep the checkout on the Linux filesystem. Confirm `bash ops/detect-host.sh` reports `wsl` and its `--wsl-version` option reports 2. For an existing system verify the export by importing a separate copy. The [migration plan](../T-0029-nixos-system-ownership/wsl-plan.md) governs approval and rollback. Do not unregister the original distribution.
3. Without a saved selection, check that an unattended preview uses the default without prompting or writing. Check the interactive prompt and the work-profile preview of the Linux selection path. Repeat [T-0042 human check 4](../../archive/2026/T-0042-install-selection/evidence/t6-t8-results.md#human-checks). Verify WSL detection, the selected profile, no GUI setup, no Windows extension changes and a prompt-free sync preview. Confirm that a Windows-mounted XDG configuration path is ignored and that the sync preview uses Linux paths. Record the installation result and confirm a second run makes no changes.
4. Restart and check systemd, doctor, `ops/wsl-check.sh`, `sys-readiness` and the installed sources of Claude Code and Codex. Check system and user units, audit and code graph timers, the loopback UI and any shadowing CLI installations. Require readiness exit 0. Accept exit 3 only for an explained omission of Docker by choice or missing `code` when Windows VS Code is absent. Check GitHub SSH access, the clone location relative to `~/Projects` and the first Neovim plugin fetch without recording credentials.
5. In tmux copy `café — Привет` into Notepad. In fish, zsh and the Bash fallback (`NO_FISH=1`) check `BROWSER=wsl-open` and that `open` sends a link to the Windows browser and a folder to Explorer. Check GitHub browser login and which side supplies VS Code extensions. The AI login notification is optional. When an engine is selected check `docker compose version` and `docker info`. Verify that Git waits for Neovim under [ADR-0008](../../../architecture/decisions/0008-git-editor-per-host-profile.md).
6. Confirm a clean checkout, no concurrent updater and an empty dotfile diff. Use `bootstrap.ps1 -Report` with separate before and after labels for the original installation. Keep those reports private. Require a clean update preview and compare the Windows and WSL states after the approved update and rollback sequence. Keep exports and private data out of the repository.

## Acceptance criteria

- Record pass, failure or untested for every check with evidence for each executed step.
- Track each new failure in its own ticket. Do not fix it during the acceptance pass. Keep the [WSL validation row](../../../plans/migration/followups.md) aligned with the dated evidence.
- Have a person review sanitised evidence before saving it. Physical Windows checks below remain open.

## Decision 2026-12-28: NixOS only

The owner said on 2026-12-28: "we fully remove all notes about Ubuntu on WSL" and "nixos is only required on wsl2". Recorded as [ADR-0097](../../../architecture/decisions/0097-wsl2-runs-nixos-only.md).

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| H01 | P0 | Docker on WSL | A container runs on the WSL PC | [ADR-0003](../../../architecture/decisions/0003-docker-on-wsl-one-engine-in-nixos.md) |
| H02 | P0 | Tailscale reached from WSL | WSL reaches one host through Windows | [ADR-0004](../../../architecture/decisions/0004-tailscale-on-windows-only.md) |
| H04 | Done | Restore a WSL export | The December 23 VHDX import booted. The tar path remains unsafe for recovery. | [ADR-0007](../../../architecture/decisions/0007-safety-net-restore-points-and-pinned-downloads.md) |
| I01 | P1 | The previous install and December 24 activation predate the current flake | A clean install from a named current commit passes, and a second run changes nothing | [ADR-0015](../../../architecture/decisions/0015-wsl-distro-selection-nixos-or-ubuntu.md) |

## Checks from closed tickets

Moved here on 2026-12-26. They need the Windows computer, some without WSL.

- [ ] One commit and one push from the Windows copy run the Git hooks with Git's own Bash, started from PowerShell and from Git Bash (H03, [T-0051](../../archive/2026/T-0051-windows-git-hooks/ticket.md)).
- [ ] The Claude status line shows in Windows Terminal (H06, [T-0052](../../archive/2026/T-0052-windows-claude-statusline/ticket.md)).
- [ ] One `winget import` is recorded, with its failures (H07, [T-0041](../../archive/2026/T-0041-windows-app-list/ticket.md)).

## Which steps by hand can go? Read on 2026-12-30

No public setup that we read automates anything on Windows itself. They keep files to start by hand, as we do. So only steps inside WSL can go:

| Step | Can it go? | How |
| --- | --- | --- |
| Set `core.sshCommand` to the Windows `ssh.exe` in every clone | Yes, once for all clones, in the Git settings of the WSL profile. Our own idea; nobody shows it | Agent, then a check on a WSL computer: the first contact with a host still asks for its key |
| Copy our module into `/etc/nixos` and run a script | Yes, when WSL is a computer of the flake: one `nixos-rebuild switch --flake` | [ADR-0092](../../../architecture/decisions/0092-nixos-system-configuration-owner.md). mitchellh needs 22 lines (`machines/wsl.nix`), nmasur 13 (`profiles/wsl.nix`) |
| Import a base image, then build | Yes, with an image of our own | Not before ADR-0092: a blank Windows PC cannot build one ([ADR-0077](../../../architecture/decisions/0077-published-install-images.md)) |
| Windows Update, the restart, the administrator question, logins | No | – |

