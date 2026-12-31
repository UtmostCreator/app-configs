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
Wave: 4
Depends on: T-0034, T-0035, T-0036, T-0037, T-0038, T-0039, T-0045
Order: last. Recommended implementation order for the WSL2 work: T-0035, T-0038, T-0037, T-0036, T-0034, T-0045 (Wave 2), T-0039 (its wsl.conf fix may land first), T-0040 last. Full test order and fix-before gates: T-0040.

Re-verified 2026-11-15 against main ed39171: this ticket's findings were re-checked and none of the WSL2 tickets has been executed. Claims changed: the checklist is replaced by the ordered test list. User decisions unchanged: Wave 1 = T-0034..T-0038; Windows-side provisioning stays manual; T-0041 is docs-only.

## Summary
The owner accepted one NixOS-WSL installation on 2026-12-24. The [live record](../../archive/2026/T-0047-nixos-wsl/evidence/live-acceptance-2026-12-24.md) confirms an export, prior restore, activation, restart, healthy units, Windows interop and Git access at `df66cec1`. It predates the shell and AI package changes. Retain that evidence separately from the remaining Windows checks and the trial on a copy.

## Owned files (write boundary)
- docs/platforms/wsl/test-pass.md (adds the "Acceptance checklist" section)
- docs/work/active/T-0040-wsl-real-host-pass/evidence/** (sanitised outputs)
- docs/plans/migration/followups.md ("WSL validation" row only, around line 18, after the pass;
  tracked file, the user approves the edit)

## Ordered checklist (mark only what ran; attach evidence)

For an existing NixOS-WSL installation, follow the [copy-first migration plan](../T-0029-nixos-system-ownership/wsl-plan.md). Do not run step 1 alongside an existing distribution named `NixOS`. The plan owns the order of migration and rollback.

[C] = verifiable from a Linux host or CI; [W] = needs a real Windows 11 + WSL2 machine.

- [ ] 1. [W, manual] Set up NixOS-WSL with `ops/windows/bootstrap.ps1`; `wsl --list --verbose` shows VERSION 2.
- [ ] 2. [W, manual] Back up: `wsl --shutdown`, then `wsl --export` (the tar stays out of the repo; note its size). Take the Windows "before" snapshots (`wsl --version`, `wsl --list --verbose`, `winget list`). Install the Windows prerequisites (VS Code, Windows Terminal, a Nerd Font) per setup.md section 1 (owned by T-0039), and T-0041's list if it has landed (T-0041 is not a dependency).
- [ ] 3. [W] Write /etc/wsl.conf (`[boot] systemd=true`, `[user] default=`, `[interop] enabled=true`, `appendWindowsPath=true`), each comment on its own line. Run `wsl --shutdown` and reopen. Confirm `cat /proc/1/comm` prints `systemd` and `systemctl is-system-running` is not `offline`; no failed user units (`systemctl --user list-units --failed`).
- [ ] 4. [W] Clone into the Linux filesystem (under ~), never /mnt/c.
- [ ] 5. [C+W] `bash ops/detect-host.sh` prints `wsl`; `--wsl-version` prints 2. Covered in CI by `tests/bash/detect-host.bats`.
- [ ] 6. [W] WSL "before" snapshot: `bash ops/host-snapshot.sh --label before` (needs T-0034).
- [ ] 7. [C+W] `bash ops/install.sh --dry-run </dev/null`. With no selection file and no TTY it prints the "no local selection ... nothing written" line and no macInput row; on a TTY it prompts. `--profile work` prints "would write .../selection.toml". With XDG_CONFIG_HOME under /mnt/c the ignore note prints once and the Linux path is used. Covered in CI by the AC15 tests in `tests/bash/selection.bats`.
- [ ] 8. [W] Real `bash ops/install.sh`. systemd must be on (NixOS-WSL has it on). It seeds the chezmoi data with hostProfile wsl and gui false.
- [ ] 9. [W] T-0042 human check 4 (see `docs/work/archive/2026/T-0042-install-selection/evidence/t6-t8-results.md`), plus `mise run sync:dry-run` with no prompt.
- [ ] 10. [W] Post-install: `sys-doctor`/doctor, `bash ops/wsl-check.sh`, `sys-readiness` (exit 0; exit 3 is acceptable only with explained TODOs: no Docker engine chosen, or `code` missing when Windows VS Code is not installed); `systemctl --user list-timers` (codebase-memory-mcp and audit); `systemctl --user status codebase-memory-mcp-ui`; `curl 127.0.0.1:9749`.
- [ ] 10a. [W] Confirm Claude Code and Codex start from the pinned Nix packages. Check that a separate installation does not shadow either command ([ADR-0006](../../../architecture/decisions/0006-ai-clis-claude-code-and-codex.md)).
- [ ] 10b. [W] Add the GitHub SSH key to GitHub before step 11 (the first nvim run clones plugins over SSH). Observation: `CBM_ALLOWED_ROOT` is `$HOME/Projects` (dev.nix); record whether ~/Projects exists on this fresh home and that the repo clone under ~/app-configs (setup.md around line 52) is outside that root.
- [ ] 11. [W] Behaviour checks: tmux copy of non-ASCII text (`café — Привет`) pastes into Notepad; in fish, zsh and the Bash fallback (`NO_FISH=1`), confirm `BROWSER=wsl-open`, `open https://example.com` opens the Windows browser and `open .` opens Explorer; `gh auth login` opens the Windows browser; `git commit` without `-m` opens VS Code and waits; `docker compose version` (and `docker info` with the chosen engine); first `nvim` launch clones plugins over SSH. Observation only: `code --list-extensions` from WSL, recording which side it lists. Optional: the AI login-expiry toast.
- [ ] 12. [W] Run `git status --short` and `git log -1` first (the weekly CBM updater can commit release.json or switch during the test window). `chezmoi diff` is empty; `bash ops/update-all.sh` in report mode is clean; WSL "after" and Windows "after" snapshots; `diff -ru` and `Compare-Object`; record unexpected changes.
- [ ] 13. [W] Only then `sys-update --apply` (clean worktree, a GitHub SSH key, no concurrent codebase-memory-mcp updater run).

### Fix-before gates
- T-0039's wsl.conf fix before step 3.
- T-0035 before step 10.
- T-0038 before the first activation (step 8).
- T-0037 before steps 8 and 10 (`ops/update-all.sh` does not call the extension installer, so step 13 does not depend on it).
- T-0036 before step 11.
- T-0034 before steps 6 and 12.
- T-0045: option (c), the install preflight, before step 7; option (b), readiness, before step 10; option (a), the update-all false green, before step 12.

### Implementation order
T-0035, T-0038, T-0037, T-0036, T-0034, T-0045 (Wave 2, not Wave 1), T-0039 (its wsl.conf fix may land first), T-0040 last.

## Acceptance criteria
- AC1: every checklist step is marked ran/passed, ran/failed or not run, with
  evidence for each line that ran.
- AC2: each failure gets its own new ticket; none are fixed here.
- AC3: the followups.md "WSL validation" row states what was verified and when.
- AC4: the evidence holds no tokens, `op` output, `~/.ssh` content, the backup tar
  or personal.yaml; a person reviews it before it is saved.

## Verification
- Human handoff; reproducible steps in docs/platforms/wsl/test-pass.md.

## Out of scope / notes
- Windows app installs (T-0041).
- Never `wsl --unregister` as part of this pass.

## Decision 2026-12-28: NixOS only

The owner said on 2026-12-28: "we fully remove all notes about Ubuntu on WSL" and "nixos is only required on wsl2". Recorded as [ADR-0097](../../../architecture/decisions/0097-wsl2-runs-nixos-only.md).

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| H01 | P0 | Docker on WSL | A container runs on the WSL PC | [ADR-0003](../../../architecture/decisions/0003-docker-on-wsl-one-engine-in-nixos.md) |
| H02 | P0 | Tailscale reached from WSL | WSL reaches one host through Windows | [ADR-0004](../../../architecture/decisions/0004-tailscale-on-windows-only.md) |
| H04 | P0 | Restore of a WSL export | A saved export imports and starts | [ADR-0007](../../../architecture/decisions/0007-safety-net-restore-points-and-pinned-downloads.md) |
| I01 | P1 | Only one real WSL install is recorded, at `531c4d8` | A clean install from a named current commit passes, and a second run changes nothing | [ADR-0015](../../../architecture/decisions/0015-wsl-distro-selection-nixos-or-ubuntu.md) |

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

