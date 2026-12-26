---
documentation:
  schema_version: 1
  id: T-0067
  kind: ticket
  status: closed
  summary: "Bound Vicinae file indexing on Linux"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0067: Bound Vicinae file indexing on Linux

Status: closed (2026-12-26)

Opened 2026-12-06. The owner asked to document the Vicinae index growth and
exclude Git internals, temporary files and other low-value paths while keeping
useful documents searchable.

## Why this is closed

The bounded folder list is active on the main Linux PC. The index shrank from 15.8 GB to 3.7 GB, and `vicinae.service` ran for more than two days without a restart (2026-12-26). This also closes H18 and H19.

Still open, and tracked elsewhere: The choice of a file-name search tool (D09): [T-0078](../../../active/T-0078-adr-review/ticket.md#left-over-from-closed-tickets).

Everything below is the ticket as it was. Its last status: bounded roots committed. Local rollout and live verification pending.

## Host evidence

The coordinator measured Vicinae 0.30.1 on the Linux desktop at about 10:40 UTC
on 2026-12-06. `vicinae.service` ran `vicinae-file-indexer` as a child process.
The database at `~/.cache/vicinae/file-indexer/file-indexer.db` occupied 9.58 GB
plus a 294 MB WAL. It contained 3,488,423 `indexed_file` rows plus `path_idx`,
`skeleton_idx` and `spellfix_vocab` data. Scan history showed one full home scan
and 633 incremental home scans. The most recent home scan recorded 2,891,813
indexed files. Agent lock files and `.claude/bridge-spawn` also appeared in
scan history.

The existing index included caches, Git internals, dependencies, build output,
worktrees, backups and temporary directories. On disk, `~/.cache` accounted for
49 GB, `~/.gradle` for 22 GB and individual `~/glive-stage1` run directories
held about 56,000 files. Those are source-tree measurements, independent of the
database size. The clipboard database was measured separately at 302 MB plus
external clipboard data. Clipboard cleanup has its own owner.

On 2026-12-15, the database had grown to 15.81 GB. The service's active
timestamp preceded `22291ac1`, which declared the bounded roots and
exclusions. This does not prove which settings the active indexer was
using. Read back the effective roots after deployment and use 15.81 GB as
the new on-disk baseline.

## Cause and supported controls

The installed package comes from nixpkgs (`pkgs.vicinae`). The `vicinae` input
in [flake.nix](../../../../../nix/flake.nix) provides the official Home Manager
module. Vicinae's System files provider defaults to indexing all of `$HOME`
with no user exclusions. Wide traversal supplied millions of entries and a
wide scope for incremental scans. The GUI-written `settings.json` can coexist
with declarative settings. The pinned Home Manager module renders
`programs.vicinae.settings` as store JSON and the package wrapper passes it
with `VICINAE_OVERRIDES`, which takes precedence over GUI values of the same
preferences. [v0.30.1 defaults](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/server/src/services/files-service/file-preferences.hpp#L20-L24)
· [Pinned Home Manager module](https://github.com/vicinaehq/vicinae/blob/ff0a1db48bb809abc696432a4f052da7a1a8ddb7/nix/home-manager-module.nix#L290-L307)
· [Override merge order](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/server/src/config/config.cpp#L252-L299)

| Setting or behavior | Vicinae 0.30.1 on Linux |
| --- | --- |
| `providers.files.preferences.indexingPaths` | List of search directories. The indexer normalizes them to absolute paths. The default is the home directory. [File Search manual](https://docs.vicinae.com/file-search#linux) · [Provider keys](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/server/src/builtins/file/file-extension.hpp#L60-L106) · [Normalization](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/file-indexer/util.hpp#L32-L45) |
| `providers.files.preferences.excludedIndexingPaths` | The GUI offers directory selection. The scanner compares exact paths for files and directories, and watcher-triggered scans reject excluded subtrees. There is no wildcard syntax in this setting. [Provider keys](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/server/src/builtins/file/file-extension.hpp#L60-L106) · [Exact match](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/entry-filter.cpp#L209-L233) · [Watcher scan filter](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/file-system-watcher.cpp#L9-L42) |
| `providers.files.preferences.autoIndexing` | Defaults to `true`. Setting it to `false` stops the helper and makes indexed search unavailable. [Defaults](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/server/src/services/files-service/file-preferences.hpp#L20-L24) · [Preference handler](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/server/src/services/files-service/file-indexer/file-indexer.cpp#L236-L249) |
| Hidden files and `.gitignore` | There is no provider setting for either. Hidden entries are eligible by default. Ignore-file code exists but the indexer does not populate the ignore-file list. [Filter defaults](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/file-indexer/entry-filter.hpp) · [Full scanner](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/indexer-scanner.cpp) · [Incremental scanner](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/incremental-scanner.cpp) |
| Built-in filters | The entry filter skips symlink entries, `.git`, `.cache`, `.gradle`, `node_modules`, several other basenames and names ending in `.noindex`. The recursive walker also recognizes valid `CACHEDIR.TAG` files. The old index already contains rows in some of these paths. Its historical contents alone cannot establish what a fresh scan admits. [Entry filter](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/entry-filter.cpp) · [Walker](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/filesystem-walker.cpp#L49-L103) |
| Linux watcher | The static inotify watch set starts from home, visible first-level home directories, and XDG config and data directories. It can watch outside the indexed roots. Scan dispatch and the dynamic watches honor the configured roots and exclusions. Periodic sweeps use the configured roots. [Static watcher](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/important-dir-watcher-linux.cpp#L48-L70) · [Scan dispatch and dynamic watches](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/file-system-watcher.cpp#L9-L94) |

The [configuration manual](https://docs.vicinae.com/config) describes the main
settings file. The [published JSON schema](https://vicinae.com/schemas/config.json)
types `providers` as an object and leaves provider contents open. The tagged
source supplies the key names and types even when `vicinae config default`
does not print them. See the [v0.30.1 release](https://github.com/vicinaehq/vicinae/releases/tag/v0.30.1).

## Options and decision

1. Keep `$HOME` and maintain exact exclusions across the whole home tree.
2. Index `Desktop`, `Documents`, `Downloads`, `Pictures` and `Projects` under
   the configured home directory. Use built-in filters and discovered exact
   paths to preserve project source and documentation search.
3. Disable `autoIndexing` if index maintenance still costs too much. This
   trades away indexed file search and stops the inotify helper.

The owner approved option 2, including `~/Projects`, on 2026-12-06. The proposed policy covers both Linux desktop profiles. Keep exact
machine-specific exclusions in local configuration.
The allowlist omits top-level agent state, `Scratch`, `Archive`, stage runs,
home caches, SDKs, Trash, `/tmp` and `/nix`. The existing VS Code recent-projects
workflow uses its own project history. This fits the launcher trial under
[ADR-0048](../../../../architecture/decisions/0048-niri-launcher-vscode-project-workflows.md).

The names-only `find -P` scan pruned builtin basenames, symlinks, agent-state
trees, known archive and snapshot trees, and the explicitly protected
project directory. It looked through the full remaining depth because
subprojects place build outputs and private configuration several levels
down. The scan identified generated and cache directories such as
`build`, `dist`, `out`, `coverage`, `.kotlin`, `graphify-out`, and Niri
`result-*` directories, along with exact matches for `.env*`, `local.properties`,
keystores and credential files or directories. Other exclusion candidates include agent logs,
local Glyphbrace state, vendored dependencies, and an extracted app bundle.
Vicinae applies path equality to these entries, including discovered files.
Each newly added repository needs a names-only review for non-built-in
output and private paths before it enters the index. New paths need review because exclusions match exact paths. [Built-in basenames](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/entry-filter.cpp#L61-L95)
· [Exact matches and `.noindex`](https://github.com/vicinaehq/vicinae/blob/v0.30.1/src/file-indexer/src/entry-filter.cpp#L209-L233)

The 2026-12-06 simulation retained 100,763 regular files across the five roots,
including 37,286 under `Projects`. That included 13,035 files with common
source extensions and 11,398 documentation paths. These are filesystem counts.
The SQLite count will also include directory rows and depends on the files
present at rebuild time.

## Verification and rollback

- [ ] Apply the generation and verify the five configured roots in System
  files preferences.
- [ ] Move the old index aside with Vicinae stopped. Start the service and
  compare the fresh row count and database plus sidecar sizes to the baseline.
  Only existing configured roots should have successful full scans. Confirm a
  known document and project source file appear, and a known file in a
  skipped subtree is absent.
- [ ] Open an application, use recent projects and open clipboard history
  through the existing shortcuts.
- [ ] Compare database plus sidecar bytes, indexed row count, and indexer
  memory and CPU or disk activity after startup and scan completion. Record
  a substantial reduction from the 15.81 GB baseline with the measured
  reduction stated. Preserve the old index until verification passes.

The [desktop stability runbook](../../../../platforms/nixos/desktop-stability.md#vicinae-file-index)
covers apply, one-time rebuild, measurement and rollback. Keep the old index
directory until live verification is complete. Roll back by selecting the
previous generation and restoring the archived database while Vicinae is
stopped, or let that generation rebuild the index.

On 2026-12-19 the indexer was reported at 90 to 140% CPU while builds and tests
changed files, and the owner's session stopped `vicinae.service`. Before starting
it again, confirm the bounded roots are active and leave out agent worktrees and
test scratch directories. [T-0076](../../../active/T-0076-heavy-job-isolation/findings.md)

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../../../active/T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| D09 | P0 | No Linux file-name search tool is chosen | Vicinae file search is tested first, then compared | [ADR-0055](../../../../architecture/decisions/0055-linux-file-search-navigation-and-archives.md) |
| H18 | P0 | Desktop memory changes and bounded Vicinae indexing | Both are activated and checked on the live desktop | None |
| H19 | P0 | On the GNOME desktop, `vicinae.service` and its focus tracker have been stopped since 2026-12-19, and Vicinae runs outside its service. The cause is unknown | The cause is found and the service runs it again | [ADR-0081](../../../../architecture/decisions/0081-autostart-apps-and-services.md) |
