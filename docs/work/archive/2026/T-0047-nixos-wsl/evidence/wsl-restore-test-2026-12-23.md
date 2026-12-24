---
documentation:
  schema_version: 1
  id: DOC-0159
  kind: evidence
  status: recorded
  summary: "WSL export and restore test (2026-12-23)"
  relations:
    related: [T-0047, ADR-0007]
  review:
    approval_ref: unknown
    summary_by: agent
---

# WSL export and restore test (2026-12-23)

Can a `wsl --export` of a used NixOS distro be restored? The `.tar` export: no. The `.vhdx` export: yes.

Measured on one PC: Windows 11 build 26300, WSL 3.0.5.0, NixOS-WSL. Each export was imported beside the original as a second distro, `NixOS-restore`. The original was stopped for the export and was not changed.

| Step | `.tar` (default format) | `.vhdx` (`--format vhd`) |
| --- | --- | --- |
| Export | Exit 0, 24.6 GB | Exit 0, 35.2 GB |
| SHA-256 recorded | Yes | Yes |
| Archive can be listed to the end | Yes, exit 0 | Not applicable |
| Import | **Failed**: exit -1, `WSL_E_IMPORT_FAILED` | Exit 0 |
| Distro registered | No | Yes |
| Distro starts | Not possible | Yes: systemd `running`, no failed system units |
| Contents match the original | Not possible | Yes, see below |

## Why the .tar failed

A tar archive cannot hold sockets, so the export left four out and only printed a warning. One of them, in the `/tmp` folder of the codebase-memory daemon, had a second name (a hard link). The export kept that second name as a link to the missing file. The import stopped there: `Hard-link target ... does not exist`.

Exit code, size, checksum and a complete listing all looked good. Only the import showed the fault.

## What was compared for the .vhdx

| Item | Method | Result |
| --- | --- | --- |
| Repository folder, 790 files | SHA-256 of each file; `git fsck --full` | Identical; exit 0 |
| Home folder, 1,410 entries | Names, sizes and link targets, without `.cache` | Identical |
| Nix store, 17,901 paths | Names; `nix-store --verify` | Identical; exit 0 |

## Not proven

- File contents in the home folder and the Nix store were not compared.
- The older before-setup `.tar` was not imported.
- The backup was on the same drive as the original, so it does not cover a failed drive.
- Replacing the original distro with the backup was not tried.
