---
documentation:
  schema_version: 1
  id: DOC-0157
  kind: evidence
  status: recorded
  summary: "Live acceptance of the NixOS-WSL setup (2026-12-24)"
  relations:
    related: [T-0047, T-0035, T-0037, T-0045, T-0079]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Live acceptance of the NixOS-WSL setup (2026-12-24)

One PC (Windows 11 build 26300, WSL 3.0.5.0, NixOS-WSL, personal profile), one commit: `df66cec1`. The owner approved the activation.

## Before the activation

| Check | Result |
| --- | --- |
| Bash suite | 2685 passed, 0 failed, 7 skipped. Of the 7: 3 need macOS, 1 needs Ghostty, 3 passed in a separate run |
| Flake check | 26 of 26 parts evaluated, 7 checks built |
| Backup | `.vhdx` export; restore proven the day before; SHA-256 computed again and equal |
| System build | Package sources pinned to those of the installed system. No package differences. The only change is the clean-up command, which lost its 14-day limit |

## Activation

| Step | Result |
| --- | --- |
| Checkout | Replaced by a clean clone of `df66cec1`; the old one is kept |
| System | `sys-setup --apply`: version 5 is active and equals the tested build. Version 4 is kept. No failed services |
| User setup, first run | Version 6 became active and equals the tested build, but the installer **failed**: a clean-up timer was still masked on purpose (`Unit codebase-memory-mcp-update.timer is masked`) |
| Masks | Removed only after systemd had loaded the tested services and their commands were read |
| User setup, second run | Exit 0, `doctor` 31 of 31 |
| Restart | `wsl --terminate`, then the checks below |
| User setup, third run | Exit 0. Managed files, units, hooks, versions and commit were the same before and after |

A masked timer stops a Home Manager switch halfway. Verify the new service, remove the mask, then run the installer again.

## After the restart

| Check | Result |
| --- | --- |
| systemd | System and user state `running`; no failed units |
| Versions | Booted and active system equal the tested build; the previous system and user versions exist |
| Clean-up timers | System and user timers active. Both commands are `nix-collect-garbage` without options |
| Readiness | Exit 3: 45 OK, 1 TODO (no Docker daemon, which is off by choice) |
| Next update | `--selection-diff`: 0 changes. `chezmoi status`: 0 files |
| Login shell, time zone | fish; Europe/London |
| Interop | A Windows program runs; Git reaches GitHub through the Windows SSH agent |
| Code graph page | HTTP 200 on the loopback port |
| Status line | Prints branch, model and context |
| Extension installer | Skipped on WSL2, in the installer and in a dry run |
| Git hooks | Installed and checked |
| Tools | 26 commands start from fish |

## Not covered

- Sign-ins to Claude, Codex and `gh` inside NixOS, and the tailnet. They need the owner.
- The documentation header check: `res` (RestSift) is not installed on this PC.
- Starting an older system version, a failed drive, macOS and the other Linux hosts.
- The two fixes made after this run, `1fd3de77` and `317349f0`. They are tested, but not yet applied on this PC.
