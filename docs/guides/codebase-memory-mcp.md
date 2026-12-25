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

The program comes from nixpkgs, so `sys-update` updates it with everything else. Do not use its own `install` or
`update` command: the installed program belongs to the read-only Nix store.
