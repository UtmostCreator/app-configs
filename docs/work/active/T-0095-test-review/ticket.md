---
documentation:
  schema_version: 1
  id: T-0095
  kind: ticket
  status: open
  summary: "Faults and gaps found while reviewing every Bats test, which need the owner's choice"
  relations:
    related: [T-0094]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0095: Left over from the test review

Status: open. R1–R10 and R12 are implemented. R11, R14 and R15 need choices here. R13 and R16 moved with the workspace commands.

On 2026-12-24 all 2,746 Bats tests were read. That review left 2,625. The [latest review](../../archive/2026/T-0100-test-necessity-review/ticket.md) counted 2,604 at closure on 2026-12-31. The commits name each removed test and the test that still finds its fault. Merged tests are only counted, not listed: 132 went into another test, with their checks kept. "Run" means that the fault was reproduced; "Code" means that it was only read.

## Done on the owner's choice, 2026-12-24

- R1, R2, R4: `sys-setup` keeps every setting that is not given, and records the given ones in `app-configs-extra.nix`, so "off" differs from "not given". Not run on a real NixOS computer.
- R3: stopped before the switch starts, `sys-setup` restores the files. A started switch ends first.
- R6: the Claude settings merge leaves a damaged file alone and warns, as the VS Code merge does.

## Needs a choice

| ID | Where | Problem | Choice | How known |
| --- | --- | --- | --- | --- |
| R5 | `sys-setup` | [Fixed in `49c3fcb9`](../../../../ops/system-setup.sh). Setup preserves a linked `configuration.nix` and explains where to add the import | [Three link checks passed on 31 December](../T-0096-critical-script-faults/ticket.md#installer-and-recovery-checks-on-2026-12-31) | Run |
| R7 | Syncthing step | [Fixed in source](#built-on-2026-12-30). Original fault — A broken Syncthing `config.xml` reads as "no folders configured" | Stop with a message | Run |
| R8 | `ai-auth-status` | [Fixed in source](#built-on-2026-12-30). Original fault — A login file that cannot be read shows "not signed in" | Say that it could not be read | Code |
| R9 | `reindex-cbm` | [Fixed in source](#built-on-2026-12-30). Original fault — Every failure of `fzf` counts as "cancelled" | Only exit code 130 is a cancel | Code |
| R10 | `update-brave.sh` | [Fixed in source](#built-on-2026-12-30). Original fault — A refused release gives a raw `jq` error, or no reason | One line with the reason | Run |
| R11 | `commit-msg.sh` | Refuses `feat!: ...`, the usual mark for a breaking change | Allow it, or say that it is not used | Run |
| R12 | `pre-commit.sh` | [Fixed in source](#built-on-2026-12-30). Original fault — A commit that only deletes files skips `doctor.sh` and `validate-config.sh` | Run them for deletions too | Code |
| R13 | `ws-start-frontend`, `ws-restart-frontend` | The server of another project can count as "already running" | Use the check that `ws-stop-frontend` has now | Moved to [multi-repo-setup](../../../shared/overview/project-interaction.md). |
| R14 | Agent rows script | [The installed version deprecates the setting](#agent-rows-on-2026-12-31). The repository still configures it. | Keep the renderer until the panel check | Code |
| R15 | `sys-update --allow-dirty` | With own edits in `flake.lock`, a stop right after the new file is written leaves the new file in place. The message names the copy with the edits | Leave it, or put the edits back | Run |
| R16 | Project health check, HTTP | The printed fix command does not work for a project id with a space | Check quoting in multi-repo-setup | Moved in `5d1123c1`. The earlier change in `2a887b08` preserved spaces when reading IDs. It did not verify the suggested command. |

## Agent rows on 2026-12-31

The [upstream changelog](https://raw.githubusercontent.com/anthropics/claude-code/main/CHANGELOG.md) records removal of `subagentStatusLine` in 2.1.323. The [follow-up discussion](https://github.com/anthropics/claude-code/issues/109446) documents the transition to the AgentRow hook in 2.1.326. The installed Nix package is 2.1.358. Its deprecation notice describes removal as a future change. The older comment in the [renderer](../../../../home/dot_claude/executable_subagent-statusline.sh) only covers versions through 2.1.325.

The managed Claude settings template still names the renderer. It sources the main status line for colours. All 28 [agent-row tests](../../../../tests/bash/claude-subagent-statusline.bats) and 46 [main status-line tests](../../../../tests/bash/claude-statusline.bats) passed. These exercise the scripts directly. In a normal Claude Code session with an active agent, check whether its row shows the custom model, effort and context fields. Keep the script and tests pending that result.

## Weak spots in the tests

Where such tests came from: [what the commit history says](../../../research/commit-history-review-2026-12-25.md).

- Most rows in `tests/bash-timing-exceptions.tsv` have no limit, so those tests can get slower unnoticed.
- A few tests still read the source of a script instead of running it, because no better check was found.

## Verification on 2026-12-31

The [shared updater fixture](../../../../tests/lib/update-all-fixture.bash) now rejects unsupported argument lists for `systemctl`, `nix-store` and `nix-env`. In disposable directories, seven malformed calls previously returned success. One even changed the profile link. All seven now exit 97 without changing it. All six supported forms passed. A regular file blocking the parent directory caused both root and profile creation to fail as expected.

All 267 cases in the seven consuming suites passed on Linux. One WSL rollback simulation took 1,009 ms alone on the first run, then 895 ms in isolation. The complete repeat passed the unchanged timing checks. A second check placed directories at the four expected link paths. The old stubs created links inside all four and reported success. The revised stubs refused all four without writing inside them. Replacing an existing symlink to a directory still worked. All 267 cases passed again.

Commit `c5f635d0` removed the separate Tailscale setup script and connected the OpenCode tracing tests to `unit-suites.bats`. The full Linux run passed that case and the Niri build failure case.

Seventeen disposable checks passed. [Three repeatable Bats tests](../../../../tests/bash/niri-recovery-checks.bats) now cover the four subjects. They simulate the disk, privileges, flush, direct read and boot environment. Only the earlier one-off filesystem check used real direct I/O.

| Subject | What passed |
| --- | --- |
| Installer `disk_idle` and `scan-kingston.sh` | Both accepted an idle synthetic disk and refused a mounted partition, an unreadable mount query and an active holder. The scanner stopped when the disk sequence changed after authentication and returned the simulated sector scan failure. All device, privilege and scan commands were simulated. |
| `check-filesystem-write.sh` | A temporary directory passed a real 16 MiB write, flush and direct readback. Simulated read-only, emergency read-only and unknown mount options were refused. No probe file remained. |
| `acceptance.sh` | With a synthetic boot revision and no graphical session, a successful first boot check reported skipped graphical probes. A failed check returned 1 and an unavailable revision returned 2. |

In isolated copies the tests caught an installer ignoring a holder, a scanner missing either identity check after selection, a write probe ignoring a checksum mismatch and acceptance ignoring a failed boot check. Each test also rejected replacing its subject with an unconditional exit 0 or 1.

The [installer](../T-0032-niri-trial-session/ticket.md#failed-partition-scan-on-2026-12-31) now erases only the partitions checked by the final guard. The media test exercises that handoff.

Four more disposable cases used the isolated Bats recovery fixture. Failing either the copy or rename for `nix/flake.lock` or the Brave release file stopped the update with exit 1 before activation. Both pins matched the starting commit, no temporary file remained and no commit was added. This includes failure on the second pin after the first changed.

## Not verified

- Native macOS and WSL2. The [Bash 3.2.57 checks](../T-0046-macos-first-run-readiness/ticket.md#bash-32-compatibility-on-december-31) used Linux with simulated Mac tools.
- The full Niri virtual machine suite and Windows PowerShell tests. The [boot fallback guest](../T-0079-safe-rollback-generations/ticket.md) passed separately.
- Tests that need zsh, Ghostty or user namespaces are skipped where those are missing. Whether they run on GitHub was not checked.

## Built on 2026-12-30

Reviewed separately and tested in this repository. Not installed on a computer and not pushed. What is still open: [ticket status](../../ticket-status.md).

- Test for a failing nix build during '--apply' on Niri. It showed a real gap: the command stopped without a FAIL line. That line is added.
- R7: a Syncthing config.xml that cannot be read or parsed stops the script with exit 1 and names the file. No folder is changed. --folder still works.
- R8: ai-auth-status says that a login file cannot be read, instead of 'not signed in'. File contents are never shown.
- R9: reindex-cbm ends with 1 and gives the exit code when fzf fails. Only 130 (closed) and 1 (nothing matched) still end with 0.
- R10: update-brave.sh gives one line with the reason for every refused release.
- R12: a commit that only deletes files now runs doctor.sh and validate-config.sh.
