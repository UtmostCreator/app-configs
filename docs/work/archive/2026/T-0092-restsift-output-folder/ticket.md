---
documentation:
  schema_version: 1
  id: T-0092
  kind: ticket
  status: closed
  summary: "RestSift must not save its bundles inside a source folder by default"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0092: Keep RestSift bundles out of source folders

Status: closed on 2026-12-30: this repository refuses such a file; the default of RestSift belongs to its own repository. Earlier note: open (this repo now refuses such a file; the default in RestSift itself is not changed)

**Archive note.** Filed as historical context. App-configs guards the affected folder. The remaining default and regression test belong to RestSift.

## Problem

On 2026-12-23 a RestSift bundle, `app-configs-adrs.md` (about 0.8 MB), appeared twice in `docs/architecture/decisions/`. It made the path check fail, and an untracked file stops `sys-update`.

The names inside the bundle have no folder in front, so it was probably made from within that folder and saved to the current one. The exact command is not known.

## Done when

- [x] A file in the decisions folder that is no record fails `ops/check-adr-layout.py` with its name.
- [ ] RestSift saves bundles outside the repository by default, or asks for a place.
- [ ] A RestSift test covers a run from inside a source folder.

## Not included

- Deleting or moving a bundle automatically. It can be somebody's work.

## Where

The fix belongs in the RestSift project, for all platforms. Until then, give an output path outside the repo, such as `~/.local/state/app-configs-reports/`.

## Next step

Owner: agree to a change in the RestSift project, or say that saving to the current folder is intended.
