---
documentation:
  schema_version: 1
  id: TPL-0022
  kind: reference
  status: active
  summary: "app-configs stands alone; what it uses from outside and how to work across repositories"
  review:
    approval_ref: unknown
    summary_by: agent
---

<!-- glyphbrace: seeded once and yours to edit. Glyphbrace never rewrites or removes it. -->
# Project interaction

**Does app-configs depend on another project of the owner?** No. It has no shared
code, API or database, and no other repository has to be present.

## What it uses from outside

| Service | Used for | Without it |
| --- | --- | --- |
| GitHub | Holds the repository and runs the checks | You can still edit, check and commit |
| Nix sources and caches | Programs and their exact versions | No new downloads; what is installed keeps working |
| Homebrew | macOS apps | No new macOS apps |

Two tools add something to the repository but are not needed to install or update a
computer. Glyphbrace installs part of the agent guidance; update it with Glyphbrace,
not by hand. RestSift runs the extra checks in `mise run audit:deep`.

## Work that crosses repositories

- The scripts for several repositories are in multi-repo-setup; Nix installs a fixed version. Your list of projects is in `home/.chezmoidata/projects.yaml`, which stays out of Git.
- Ask the owner before you read or change another repository. Access to this one does not include it.
- This repository is public: do not write names, paths or details of private projects here.
