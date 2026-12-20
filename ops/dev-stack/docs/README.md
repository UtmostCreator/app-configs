---
documentation:
  schema_version: 1
  id: DOC-0103
  kind: index
  status: recorded
  summary: "Find the reference documents for the external Docker Compose stack"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Documentation

> **Reference only, not runnable.** These pages describe a Docker Compose dev stack whose
> Compose files, `scripts/` and `tests/` are not in this repository. Commands and paths below
> refer to that stack, not to app-configs. Kept as written for reference (2026-11-20).

- [Architecture](architecture.md) - services, networks, profiles
- [Setup](development/setup.md) - first-time setup and daily commands
- [Environment](development/environment.md) - `.env`, ports, app env safety validation
- [Troubleshooting](development/troubleshooting.md)
- [Docker images](operations/docker-images.md) - image pinning and verification
