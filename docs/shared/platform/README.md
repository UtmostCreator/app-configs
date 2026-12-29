---
documentation:
  schema_version: 1
  id: TPL-0024
  kind: index
  status: active
  summary: "Find platform setup, machine-specific checks, and automation contracts"
  review:
    approval_ref: unknown
    summary_by: agent
---

<!-- glyphbrace: seeded once and yours to edit. Glyphbrace never rewrites or removes it. -->
# Platform guides and contracts

Use the [platform setup index](../../platforms/index.md) to choose an
installation guide. For checks on a particular machine, use its operational
notes:

- [Niri first login and recovery](../../platforms/nixos/niri-first-boot-handoff.md)
  covers graphics, boot generations, storage, and devices that need a physical check.
- [macOS manual approvals and first-login checks](../../platforms/macos/setup.md#3-manual-approvals)
  covers the steps that require access to the Mac.
- [NixOS-WSL daily use](../../platforms/wsl/setup.md#daily-use) covers the Windows
  and Linux command boundaries, startup, shutdown, and restore points.
- [Existing NixOS desktop](../../platforms/nixos/install.md) covers the separate
  system and Home Manager layers.

## Contract Data

For project-owned JSON or YAML contracts used by automation, see
[contract sources and generated previews](contract-data.md).
