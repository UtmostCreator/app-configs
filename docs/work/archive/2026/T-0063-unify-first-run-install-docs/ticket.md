---
documentation:
  schema_version: 1
  id: T-0063
  kind: ticket
  status: closed
  summary: "Install and bootstrap docs disagree on the first-run command (docs)"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0063: Install and bootstrap docs disagree on the first-run command (docs)

Status: closed (2026-12-26)
Relates to: T-0009, T-0044

Written 2026-11-21 against main cf53949 from a documentation audit.

## Why this is closed

`ops/install.sh` is the only installer, and the pages name it. Checked on 2026-12-26.

Everything below is the ticket as it was. Its last status: open (verified 2026-11-21; not started).

## Finding (verified)
- `docs/index.md:36` says setup docs assume `bash bootstrap.sh --yes`, while the old bootstrap page names `ops/install.sh` as the NixOS-aware path.
- `docs/platforms/nixos/install.md:14` says bootstrap step 1 runs the Determinate installer; the script skips it when `nix` exists. The same guide (lines 22-31) warns against a profile `home-manager`, which bootstrap still installs (see T-0009 BOOT-01).

## Acceptance criteria
- AC1: `ops/install.sh` is the first-run entry point everywhere it is supported.
- AC2: replaced on 2026-12-25. The owner decided to remove `bootstrap.sh`, so `ops/install.sh` is the only installer.
- AC3: the docs say when the Determinate installer runs (only without an existing `nix`).
- AC4: the NixOS guide matches what the installer does with the Home Manager package.
- AC5: dry-run, apply and recovery instructions match across docs/index.md, the install guide and the NixOS guide.
