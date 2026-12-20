---
documentation:
  schema_version: 1
  id: DOC-0008
  kind: guide
  status: active
  summary: "Refresh the repository graph, inspect coverage and maintain the MCP dashboard"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Codebase Memory MCP dashboard and updates

## Refresh the repository graph

Use `list_projects` to confirm the checkout and project name. For this checkout,
call `index_repository` with the absolute repository path as `repo_path`,
`name` set to `AppConfigs` and `mode` set to `full`. Check `index_status`, then
use `check_index_coverage` for the files you need. Use `search_graph` for
symbols and `trace_path` for callers. Verify partial results in the source.

For book searches, see the [QMD library guide](qmd-library.md).

## Dashboard and package updates

Open <http://127.0.0.1:9749/?tab=stats>. On Linux, Home Manager enables
`codebase-memory-mcp-ui.service` at login. It restarts after failures and package
changes. A health timer checks HTTP every two minutes and restarts the service
if the dashboard disappears.

MCP clients should use an empty argument list. Since the shared daemon was
introduced, `--ui=false` disables its HTTP listener for every client and saves
that setting in `_config.db`. The old `config.json` may still say `true`.
The service's `--ui=true --port=9749` restores the listener at startup.

```bash
systemctl --user restart codebase-memory-mcp-ui.service
journalctl --user -u codebase-memory-mcp-ui.service -n 40
```

`codebase-memory-mcp-update.timer` checks stable GitHub releases every Monday
at 10:00 local time, with up to 15 minutes of jitter. Missed runs happen at the
next login. The updater validates release asset URLs and SHA-256 metadata for
Linux and macOS before refreshing
`nix/packages/codebase-memory-mcp/release.json`; Nix verifies the downloaded
archive against that hash. It does not use the binary's self-updater because
the installed executable belongs to the immutable Nix store.
Linux uses the upstream portable archive to avoid depending on a newer host
glibc. If that asset or its verified checksum is missing, the updater keeps
the current pin. Native package builds run the pinned binary's version check
before Home Manager can activate it.

With `--apply` (what the timer runs), the updater takes the same state lock
as `sys-update` and checks for staged or unstaged edits to `release.json`.
If it finds edits, it exits before writing the pin or switching Home Manager.
Both updaters need the same state directory to coordinate. Flock mode can
recover a dead flock-mode owner. If a mkdir-only run leaves `lock.d` behind,
check that the updater has stopped before removing it.

If the archive changes or the installed version differs, the updater runs
Home Manager for the detected host with `-b hm-bak` after checking for Nix
profile conflicts. The switch applies the current checkout, including other
local configuration edits. On Linux the updater restarts and probes the
dashboard after committing. On macOS it checks the activated binary without
a dashboard restart or probe.

If the switch or commit fails, the updater restores the previous pin when
the file still contains its update. If the file changed during activation
or restoration fails, the diagnostic gives the saved pin's location.
Restoring the previous pin leaves the Home Manager generation as it was at
the end of the switch attempt. If restart, dashboard probing or the activated
version check fails after the commit, the committed pin records the
new generation. Use `home-manager generations` to find the previous generation.
The timer finds the checkout through `chezmoi source-path`, so the clone can
live anywhere chezmoi is configured to use.

```bash
systemctl --user list-timers 'codebase-memory-mcp-*'
systemctl --user start codebase-memory-mcp-update.service
journalctl --user -u codebase-memory-mcp-update.service -n 40
# Report the latest release without changing anything:
bash ops/update-codebase-memory-mcp.sh
```

This schedule is configured for Linux. macOS can consume the same release
lock on its next Home Manager or nix-darwin rebuild.
