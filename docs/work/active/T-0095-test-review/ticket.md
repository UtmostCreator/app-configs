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

Status: open (waits for the owner's choice; nothing here is changed)

On 2026-12-24 all 2,746 Bats tests were read. 2,625 are left. The commits name each removed test and the test that still finds its fault. Merged tests are only counted, not listed: 132 went into another test, with their checks kept. "Run" means that the fault was reproduced; "Code" means that it was only read.

## Needs a choice

| ID | Where | Problem | Choice | How known |
| --- | --- | --- | --- | --- |
| R1 | `sys-setup`, second run | A new `SYSTEM_TIMEZONE` and `ENABLE_DOCKER=0` are ignored | Repair both together with R2 | Run |
| R2 | `sys-setup`, second run | When it writes its file again, a setting that is not given goes back to the default: Docker off on WSL2, the time zone to Europe/London | Keep the earlier values, or say what changes and ask | Run |
| R3 | `sys-setup`, stopped during the test build | `/etc/nixos` stays changed, without a message | Restore as after a failed build | Run |
| R4 | `sys-setup`, second run | `DOCKER_GROUP=1` is ignored, and an old copy of the Docker module is never renewed | Treat both as a change to write | Run |
| R5 | `sys-setup` | A `configuration.nix` that is a symbolic link becomes a normal file | Refuse, or follow the link | Run |
| R6 | Claude settings merge | A settings file that is not valid JSON, or a missing `jq`, replaces all own settings. The VS Code merge leaves the file alone and warns | Do the same as for VS Code | Test |
| R7 | Syncthing step | A broken Syncthing `config.xml` reads as "no folders configured" | Stop with a message | Run |
| R8 | `ai-auth-status` | A login file that cannot be read shows "not signed in" | Say that it could not be read | Code |
| R9 | `reindex-cbm` | Every failure of `fzf` counts as "cancelled" | Only exit code 130 is a cancel | Code |
| R10 | `update-brave.sh` | A refused release gives a raw `jq` error, or no reason | One line with the reason | Run |
| R11 | `commit-msg.sh` | Refuses `feat!: ...`, the usual mark for a breaking change | Allow it, or say that it is not used | Run |
| R12 | `pre-commit.sh` | A commit that only deletes files skips `doctor.sh` and `validate-config.sh` | Run them for deletions too | Code |
| R13 | `ws-start-frontend`, `ws-restart-frontend` | The server of another project can count as "already running" | Use the check that `ws-stop-frontend` has now | Code |
| R14 | Agent rows script | Its header says that Claude Code removed the setting that shows it. 38 tests guard it | Keep both, or remove both | Code |
| R15 | `sys-update --allow-dirty` | With own edits in `flake.lock`, a stop right after the new file is written leaves the new file in place. The message names the copy with the edits | Leave it, or put the edits back | Run |
| R16 | Project health check, HTTP | The printed fix command does not work for a project id with a space | Quote the id | Code |

## Weak spots in the tests

- `tests/lib/update-all-fixture.bash`: several stubs answer `exit 0` to a call that they do not know. They should fail and name it.
- Most rows in `tests/bash-timing-exceptions.tsv` have no limit, so those tests can get slower unnoticed.
- A few tests still read the source of a script instead of running it, because no better check was found.

## Still without a test

- `ops/tailscale-setup.sh --apply` changes `/etc/nixos`. `sys-setup` also sets up Tailscale, so the script may be able to go.
- `ops/niri/scan-kingston.sh`, `acceptance.sh` and `check-filesystem-write.sh`.
- The installer's `disk_idle`, and a failing `nix build` during a Niri update.
- `sys-update` when it cannot write the new pins.
- `tests/opencode/otel-tracing.test.js` exists, but nothing runs it.

## Not verified

- macOS and WSL2: only with stubs. Bash 3.2 is never run.
- The Niri virtual machine tests and the Windows PowerShell tests.
- Tests that need zsh, Ghostty or user namespaces are skipped where those are missing. Whether they run on GitHub was not checked.
