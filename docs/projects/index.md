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
and GitHub helpers) are in a repository of their own since December 2026:
[multi-repo-setup](https://github.com/utmostcreator/multi-repo-setup). Its README has the
commands, the settings and how to add a project or a check.

This repository keeps three things for it:

| Here | What it does |
| --- | --- |
| `home/dot_ws.zsh.tmpl` and `home/dot_config/fish/conf.d/ws.fish.tmpl` | The `ws` and `log-workspace` commands in zsh and fish |
| `mise run projects:ssh` and the rest | The same names as before, each after `projects:`: `ssh`, `repo`, `health`, `sync-main`, `pr-watch` |
| `home/projects.yaml.example` | The list of your projects; the real one stays out of Git |

## Set it up on a computer

```bash
# 1. In the app-configs folder: put the other repository next to it
git clone https://github.com/utmostcreator/multi-repo-setup.git ../multi-repo-setup

# 2. Your list of projects
cp home/projects.yaml.example home/.chezmoidata/projects.yaml
$EDITOR home/.chezmoidata/projects.yaml

# 3. Write ~/.config/projects/config.yaml and the shell commands
mise run apply
```

If it is in another folder, set `WS_PROJECTS_DIR` to that folder. Without it these commands
stop with `No such file or directory` and the path they looked for. It worked when
`mise run projects:health` lists your projects.
