---
documentation:
  schema_version: 1
  id: DOC-0109
  kind: guide
  status: active
  summary: "Index book text with QMD, check coverage and enable semantic search"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Search books with QMD

Use QMD for books and notes. For repository symbols and callers, use
[Codebase Memory MCP](codebase-memory-mcp.md#refresh-the-repository-graph).

## Set up once

Checked with QMD 2.9.0. If missing, install with `npm install -g @tobilu/qmd`.
Run `qmd --index library collection list` first. Add only missing collections.
Choose a dedicated folder containing material you want indexed.

```bash
qmd --index library collection add "$HOME/Documents/Books" --name library --mask '**/*.{md,txt}'
```

On a fresh install with network access, `qmd --index library pull` downloads
the models. Skip this if they are already cached. QMD 2.9.0 can remove a
cached model before its replacement finishes downloading.

Replace the example path with your book folder. The quoted pattern includes
root and nested files. Extract PDF, EPUB and AZW3 text first. For a separate
folder of extracts, repeat the add command with that path and `--name ebooks`.
Keep one searchable copy per edition and exclude private material.

On the existing setup, `pm` holds project management books. The local
`~/.local/share/qmd-library/manifest.json` maps source files to indexed copies.
Recreate the adjacent `ebooks/` folder on a new machine before indexing it.

## Refresh and check coverage

```bash
qmd --index library update
qmd --index library ls library
qmd --index library embed --max-docs-per-batch 1 --max-batch-mb 4 --timeout 30
qmd --index library status
```

Repeat `ls` for each collection. Compare paths with the expected titles,
including a deeply nested file. Check roots, masks and ignores in `~/.config/qmd/library.yml`
if anything is missing. QMD skips hidden paths, symlinks and files over
10 MiB. Split large books by chapter and refresh extracts when originals change.

`update` refreshes keyword search. Run `embed` again after changes or a timeout
until `status` shows no pending embeddings. The timeout is in minutes.
Model downloads and CPU embedding can take time.

```bash
qmd --index library search 'NixOS flakes'
qmd --index library vsearch 'how to revert a system upgrade'
qmd --index library query 'how Bash handles exit traps'
```

These use keyword, vector and hybrid search respectively. Omit `-c` to
search across the default collections. Add `-c pm` to narrow a noisy query.
