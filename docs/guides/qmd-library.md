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

The setup of each system installs QMD 2.9.0 (`ops/install-qmd.sh`, `--check` to look only).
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

## Use the GPU

`qmd` uses the GPU by default. On NixOS, [the qmd script](../../home/dot_local/bin/executable_qmd)
chooses NVIDIA when its driver is running, then the AMD or Intel chip, then the CPU.
Other systems use QMD's own detection. `qmd doctor` names the device in use.
Set `QMD_FORCE_CPU=1` for one command to use the CPU.

To refresh the indexes on the GPU, run `qmd-update`; [it needs a list](#refresh-and-check-coverage).
To change the QMD version, change `VERSION` in `ops/install-qmd.sh`, run it, then
check `qmd doctor`: the line `device probe` must name the graphics card. The
graphics driver itself comes with the system update.
Seen on the Niri laptop on 2026-12-30: `device probe: GPU vulkan; offloading
enabled; devices: NVIDIA GeForce RTX 4070 Laptop GPU`.

Measured on 2026-12-23 with an RTX 4070 Laptop GPU:

| Command | GPU | CPU |
| --- | --- | --- |
| `embed`, 116 chunks | 4 s | 27 s |
| `query` with plain words (expands and reranks) | 10 s | 70 s |
| `query` with `vec:` and `--no-rerank` | 3 s | 2 s |

Loading the model takes most of a short search. For many searches, run
`qmd --index library mcp --http`: later searches took under 0.5 s.

## Refresh and check coverage

```bash
qmd --index library update
qmd --index library ls library
qmd --index library embed --max-docs-per-batch 1 --max-batch-mb 4 --timeout 30
qmd --index library status
```

`qmd-update` does the update and embed steps for every index in
`~/.config/qmd-update/indexes.txt` and touches no others; `qmd-update --list` shows them.
Copy [the example list](../../home/qmd-indexes.txt.example) to `home/dot_config/qmd-update/indexes.txt` to start.
Git ignores that copy, because it can name private projects.

Repeat `ls` for each collection. Compare paths with the expected titles,
including a deeply nested file. Check roots, masks and ignores in `~/.config/qmd/library.yml`
if anything is missing. QMD skips hidden paths, symlinks and files over
10 MiB. Split large books by chapter and refresh extracts when originals change.

`update` refreshes keyword search. Run `embed` again after changes or a timeout
until `status` shows no pending embeddings. The timeout is in minutes.
Model downloads and CPU embedding can take time.

QMD returns one result per file. Split a long book by chapter: in a test with one
book and 14 questions, the first result was right 11 times instead of 4.

```bash
qmd --index library search 'NixOS flakes'
qmd --index library vsearch 'how to revert a system upgrade'
qmd --index library query 'how Bash handles exit traps'
```

These use keyword, vector and hybrid search respectively. Omit `-c` to
search across the default collections. Add `-c pm` to narrow a noisy query.
