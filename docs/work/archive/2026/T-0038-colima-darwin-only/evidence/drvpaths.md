---
documentation:
  schema_version: 1
  id: DOC-0070
  kind: evidence
  status: recorded
  summary: "T-0038 evidence (2026-11-21, base main b89c510)"
  relations:
    related: [T-0038]
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0038 evidence (2026-11-21, base main b89c510)

Home Manager activation drvPaths, same flake.lock, before and after moving colima behind isDarwin:

| profile | before | after |
|---|---|---|
| linux-cli | `/nix/store/jzsfj0m6mfd262xhfnlbaqpkdhg8m9gi-home-manager-generation.drv` | `/nix/store/9b3v5q3gq0qv560ndb0ak6ypchx386d3-home-manager-generation.drv` |
| linux-desktop | `/nix/store/vrhccili7pi3258wbvbnapi2bpipn15j-home-manager-generation.drv` | `/nix/store/9amr9fnv9d5kwnpn22vxqxqsb4zykg4s-home-manager-generation.drv` |
| wsl | `/nix/store/jzsfj0m6mfd262xhfnlbaqpkdhg8m9gi-home-manager-generation.drv` | `/nix/store/9b3v5q3gq0qv560ndb0ak6ypchx386d3-home-manager-generation.drv` |

linux-cli and wsl share one derivation before and after.

- AC1: colima in home.packages: linux-desktop false, linux-cli false, wsl false, macos true.
- AC2: `docker compose version` from the wsl docker package (docker-29.9.3) prints "Docker Compose version 5.7.0", exit 0; no explicit docker-compose needed.
- AC3: tests/bash/chezmoiignore-colima.bats (2 tests) pass; the Linux test failed before the change.
- AC4: `nix flake check ./nix --no-update-lock-file` passes; the wsl and linux-desktop activation packages build; the full `bats tests/bash` suite ran with these changes. `chezmoi diff` on this desktop is not clean, but only from earlier unapplied repo changes; it shows no colima entry.

## Docker command line on the desktop

Moved from [ADR-0030](../../../../../architecture/decisions/0030-containers-and-local-services.md) on 2026-12-23. HM is Home Manager.

- The HM `docker` is the full package (CLI plus moby daemon binaries; dockerd resolves to moby), not only the CLI. Which copy runs: on the desktop the login fish puts ~/.nix-profile/bin before /run/current-system/sw/bin (verified for docker and fish; other hosts unverified, check with `type -a docker`), so the HM CLI talks to the NixOS or distro daemon; API version negotiation absorbs the skew.
- Compose on the desktop: the HM docker sets DOCKER_CLI_PLUGIN_DIRS to docker-compose-5.7.0 and `docker compose version` exits 0 (verified). A real WSL host is untested.
