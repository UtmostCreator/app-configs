---
documentation:
  schema_version: 1
  id: DOC-0046
  kind: index
  status: active
  summary: "Project orchestrator"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Project orchestrator

The scripts for working on several repositories at once (the `ws` commands, health checks, logs
and GitHub helpers) are in a repository of their own, [multi-repo-setup](https://github.com/utmostcreator/multi-repo-setup).
Its README has the commands and settings.

`sys-update` installs a fixed version of it in `~/.local/share/multi-repo-setup` (`nix/modules/home/dev.nix`),
and a new shell has the `ws` commands. Nothing starts by itself. The Niri laptop does not get it. To work on
the scripts, clone the repository anywhere and set `WS_PROJECTS_DIR` to that folder.

What stays here is your list of projects, because private values stay out of Git:
copy `home/projects.yaml.example` to `home/.chezmoidata/projects.yaml`, fill it in and run
`mise run apply`. It writes `~/.config/projects/config.yaml`.
