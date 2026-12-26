---
documentation:
  schema_version: 1
  id: DOC-0149
  kind: findings
  status: active
  summary: "State of all 95 outputs: open, partly built or built, with commit and evidence"
  relations:
    related: [T-0088, DOC-0148]
  review:
    approval_ref: unknown
    summary_by: agent
---

# State of the 95 outputs

**What is done, and what is left?** 12 outputs are built, 31 partly, 52 are open. The 9 open P0 places are in rows U8, C1, O3, H1, H7, H9, H15, K-A5 and K-C8.

The three inventories describe the outputs as they were on 2026-12-22. This table says what happened since. Update a row in the same change as the output.

- **Built:** changed and tested by the suite in the row. It does not mean tried on every computer.
- **Part:** some of the gaps in the inventory are closed.
- **Open:** not changed, or not checked again since the inventory. Read the code first.
- **ID:** the row in the inventory. `H` stands for [daily helpers](helpers.md) and `K-` for [checks](checks.md); the rest are [system commands](system.md).
- **Priority:** P0 and P1 come from the [comparison with the rules](books.md). A `-` means that the books add nothing; the inventory can still name a gap.
- Not checked on macOS, WSL or Windows unless the row says so.

| ID | Output | Priority | State | Commit | Evidence | Left |
| --- | --- | --- | --- | --- | --- | --- |
| U1 | Report (default of `mise run update`) | P0 | Part | `6a9ec09b` | `update-all-apply.bats` | Raw commands in the preview (group 2) |
| U2 | Report on a dirty tree | P1 | Part | `bd5e8dca`, `6a9ec09b` | `update-all-apply.bats` | Long recovery lines |
| U3 | Apply: one line per step | P0 | Built | `6a9ec09b` | `update-all-apply.bats`; a build in a private copy on Linux, not applied | No real apply yet; macOS |
| U4 | Progress line | P1 | Part | `6a9ec09b` | `update-ui.bats` | No expected time |
| U5 | Failure and recovery block | P1 | Part | `bd5e8dca` | `update-ui.bats` | The result is not the last line |
| U6 | Final summary | P1 | Part | `6a9ec09b` | `update-ui.bats` | The result is not the last line |
| U7 | Package changes | P1 | Built | `1c0a943d`, `6a9ec09b` | `update-all-apply.bats` | None known |
| U8 | Rollback | P0 | Part | `874ae882`, `461b6a99` | `update-all-rollback.bats` | The question names no version (P0 place 5) |
| U9 | Lock held | P1 | Built | `ba3904e6` | `update-all-state.bats` | macOS |
| U10 | `--selection-diff`, text and `--json` | P0 | Built | `6a9ec09b` | `selection-diff.bats`; run on the Linux desktop | None known |
| I1 | Install steps | P1 | Part | `0e58a9df` | `install-preflight.bats` | See the inventory |
| I2 | Degraded result | - | Open |  |  | See the inventory |
| I3 | Selection preview and questions | P1 | Open |  |  | See the inventory |
| I4 | Host question | - | Open |  |  | See the inventory |
| I5 | Bootstrap preview | P1 | Part | `cf53c2b6` | `bootstrap-preflight.bats` | See the inventory |
| I6 | Waiting lines | P1 | Built | `289e51aa` | `wait-feedback.bats` | None known |
| C1 | `sys-readiness` | P0 | Part | `bd5e8dca`, `3308e215` | `readiness.bats` | "ALL SET" (P0 place 17); 44 lines that say OK (group 1) |
| C2 | `doctor.sh` | P1 | Built | `289e51aa` | `doctor.bats` | None known |
| C3 | `audit.sh` | P1 | Open |  |  | See the inventory |
| C4 | `wsl-check.sh` | - | Part | `38a44940` | `wsl-check.bats`; not run on WSL | See the inventory |
| C5 | `install-git-hooks.sh`, install and `--check` | - | Open |  |  | See the inventory |
| M1 | `sys-cleanup` | P0 | Part | `76836e59`, `0e58a9df` | `cleanup.bats`, `generation-retention.bats` | The words of group 3 |
| M2 | `sys-setup` | P1 | Built | `bd5e8dca` | `system-setup.bats` | None known |
| M3 | System-setup failure and restore | - | Open |  |  | See the inventory |
| M4 | `tailscale-setup.sh` | - | Removed |  |  | The script is gone since 2026-12-26 |
| M5 | `syncthing-obsidian-stignore.sh` | P1 | Open |  |  | See the inventory |
| M6 | `snapshot-home.sh` | P0 | Built | `461b6a99` | `update-all-rollback.bats` tests the same text in the rollback | macOS |
| M7 | `uninstall.sh` | P0 | Built | `41354786`, `124c7d97` | `uninstall-inventory.bats` | macOS |
| M8 | Update helpers | P1 | Part | `b8d52e62` | `update-codebase-memory-mcp.bats` | See the inventory |
| V1 | Bare values | - | Open |  |  | See the inventory |
| V2 | `detect-os-disks.sh` | P1 | Open |  |  | See the inventory |
| V3 | `macos-memory-report.sh` | P1 | Open |  |  | See the inventory |
| O1 | Niri `sys-*` commands | P1 | Part | `6d8e42c8` | `niri-maintenance.bats` | Shows no package changes; guest tests not run |
| O2 | Fish `sys-update-log` | P1 | Open |  |  | See the inventory |
| O3 | mise `sync:dry-run` and `sync:apply` | P0 | Open |  |  | No result line (P0 place 7) |
| O4 | `--help` | P1 | Open |  |  | See the inventory |
| H1 | `ws-verify` | P0 | Part | `66adb58d`, `0cec79b5`, `44adfaa5` | `projects-workspace-exact.bats` | P0 place 8; the state comes from the display text |
| H2 | `ws-health`, `ws-health-once` | P1 | Part | `289e51aa` | No suite changed with it | Order of the facts |
| H3 | `ws-health-raw` | P1 | Part | `289e51aa` | No suite changed with it | Length |
| H4 | `mise run projects:health` | P1 | Part | `32bad60b` | `projects-config-errors.bats` | See the inventory |
| H5 | `ws-start` panes | P1 | Open |  |  | See the inventory |
| H6 | `projects:repo` | P1 | Part | `44adfaa5` | `projects-worktree.bats` | See the inventory |
| H7 | `projects:sync-main` | P0 | Part | `32bad60b` | `projects-worktree.bats` | P0 place 9 |
| H8 | `projects:pr-watch` | P1 | Open |  |  | See the inventory |
| H9 | Start and stop | P0 | Part | `289e51aa`, `7ccc7f5c`, `44adfaa5` | `projects-workspace-exact.bats` | `ws-stop-stack` is silent (P0 place 10) |
| H10 | `ws-components-local`, `ws-frontend-debug` | - | Open |  |  | See the inventory |
| H11 | Tmux workspace | P1 | Open |  |  | See the inventory |
| H12 | AI login check | P1 | Part | `289e51aa` | `ai-auth-status.bats` | The main fact first |
| H13 | Weekly repo audit | P1 | Part | `289e51aa` | `repo-audit-timer.bats` | Counts lines that start with FAIL |
| H14 | Remote-control checks | P1 | Part | `7cd5de80` | `codex-remote-control-check.bats` | See the inventory |
| H15 | macOS memory guard | P0 | Open |  |  | P0 place 11; macOS only |
| H16 | Memory pressure monitor | P1 | Open |  |  | See the inventory |
| H17 | `heavy-run` | P1 | Open |  |  | See the inventory |
| H18 | `reindex-cbm` | P1 | Part | `0289049a` | `reindex-cbm.bats` | See the inventory |
| H19 | `git-switch-pick`, `git branch-origin`, Git aliases | P0 | Built | `5811eb18` | `git-shortcuts.bats` | macOS |
| H20 | `ports`, `conns`, `psmem`, `topn`, `logtop`, `rgc`, `curl-timing` | - | Open |  |  | See the inventory |
| H21 | `killport` | - | Open |  |  | See the inventory |
| H22 | `gh-stars-export`, `clipcopy`, `wsl-open` | - | Open |  |  | See the inventory |
| H23 | fish and zsh functions | P0 | Built | `5811eb18` | `cli-abbr.bats` | macOS |
| H24 | Starship prompt | - | Open |  |  | See the inventory |
| H25 | Claude status line | - | Open |  |  | See the inventory |
| H26 | Claude subagent rows | - | Open |  |  | See the inventory |
| H27 | tmux bar, `log-workspace` titles | - | Open |  |  | See the inventory |
| H28 | Updaters, `sync-*`, window helpers, browser and MIME setup, `flameshot-area` log | P1 | Open |  |  | See the inventory |
| K-A1 | Hook dispatchers | P1 | Open |  |  | See the inventory |
| K-A2 | Shared pre-commit | P1 | Part | `289e51aa`, `c67f068a` | `git-hooks.bats` | Failures still go to standard output |
| K-A3 | Commit message check | P1 | Built | `289e51aa` | `git-hooks.bats` | None known |
| K-A4 | Private data guard | P1 | Open |  |  | See the inventory |
| K-A5 | Pre-push | P0 | Part | `6ad8a857` | `git-hooks.bats` | Prints the variable that skips the scan (P0 place 18) |
| K-A6 | Post-merge hints | - | Open |  |  | See the inventory |
| K-A7 | Hook installer | - | Open |  |  | See the inventory |
| K-B1 | Document front matter | - | Open |  |  | See the inventory |
| K-B2 | Repository scanners | - | Open |  |  | See the inventory |
| K-B3 | Repository rules | P1 | Open |  |  | See the inventory |
| K-B4 | Shell lint | P1 | Open |  |  | See the inventory |
| K-B5 | CI runner | P1 | Part | `289e51aa` | No suite changed with it | A test for the result line |
| K-B6 | Bats runner and time budget | - | Open |  |  | See the inventory |
| K-B7 | Release evidence | P1 | Open |  |  | See the inventory |
| K-B8 | Committed security scan | P1 | Open |  |  | See the inventory |
| K-B9 | GitHub workflow summaries | P1 | Open |  |  | See the inventory |
| K-B10 | Nix lint task | P1 | Open |  |  | See the inventory |
| K-B11 | Package matrix draft | - | Done | | | Script removed 2026-12-25 |
| K-C1 | Installed system check | P1 | Part | `289e51aa`, `3308e215` | `niri-first-boot.bats` | Guest tests not run |
| K-C2 | Niri maintenance commands | P1 | Open |  |  | See the inventory |
| K-C3 | First-login service | P1 | Part | `289e51aa` | `niri-first-login.bats` | Guest tests not run |
| K-C4 | Summary.txt and Details.log | P1 | Open |  |  | See the inventory |
| K-C5 | Live USB installer | P1 | Open |  |  | See the inventory |
| K-C6 | Shell file seeding | P1 | Open |  |  | See the inventory |
| K-C7 | Niri acceptance snapshot | P1 | Part | `3308e215` | No test for the text | See the inventory |
| K-C8 | Disk and memory helpers | P0 | Open |  |  | P0 place 12; the script must read the bad blocks first |
| K-D1 | WSL readiness lines | - | Open |  |  | See the inventory |
| K-D2 | Windows bootstrap: progress and waits | P1 | Part | `0e58a9df`, `32bad60b` | Windows tests not run | See the inventory |
| K-D3 | Windows bootstrap: stops and failures | P1 | Open |  |  | See the inventory |
| K-D4 | Claude status line setup (step S) | P1 | Open |  |  | See the inventory |
| K-D5 | Windows taskbar | P1 | Open |  |  | See the inventory |
