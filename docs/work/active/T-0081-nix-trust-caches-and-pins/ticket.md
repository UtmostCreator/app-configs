---
documentation:
  schema_version: 1
  id: T-0081
  kind: ticket
  status: open
  summary: "Review Nix trust, caches and version pins"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0081: Review Nix trust, caches and version pins

Status: open (checked on 2026-12-30, was proposed). Left first: Remove an old entry on the main Linux PC; a review date for the pins. Earlier note: open (`sys-setup` no longer adds the user; removing an old entry on each computer, caches and pins are left)

## Problem

Three trust choices were made without a review. `sys-setup --apply` put your user in `trusted-users`, which is equal to root. Two extra download caches are trusted, but their benefit was never measured. Nobody owns the review of pinned GitHub Actions, the installer or the WSL image.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| S04 | P0 | `sys-setup --apply` added your user to `trusted-users`, which is equal to root. Since 2026-12-25 only with `TRUST_USER=1`; an old entry stays until `TRUST_USER=0` | The owner decides; updates still work without it, or the risk is accepted in ADR-0075. The conditions are [below](#before-the-user-loses-the-right) | [ADR-0075](../../../architecture/decisions/0075-nix-binary-caches-and-trust.md) |
| C11 | P0 | Two extra Nix caches have no measured benefit | They are measured, and only useful ones stay | [ADR-0075](../../../architecture/decisions/0075-nix-binary-caches-and-trust.md) |
| C12 | P0 | Pins for GitHub Actions, the installer and the WSL image have no owner or review date | The owner accepts an interval | [ADR-0076](../../../architecture/decisions/0076-dependency-update-ownership.md) |
| D18 | P0 | The system follows `nixpkgs-unstable`, which does not wait for the NixOS boot and install tests | The owner chooses. Recommended: try `nixos-unstable`, which does wait. macOS and WSL share this input, so every host is evaluated first, and `sys-update` writes the lock | [ADR-0076](../../../architecture/decisions/0076-dependency-update-ownership.md) |
| V01 | P0 | Nothing reports known vulnerabilities in the installed programs. Fixed older inputs (`nixpkgs-last-good`) can keep one for ever | An existing report (`sys-readiness` or the audit) names the affected packages, the computer, and which nixpkgs revision each one comes from. "Not known" and "none found" are two different results. It only reports and never upgrades | [ADR-0076](../../../architecture/decisions/0076-dependency-update-ownership.md) |
| W01 | P1 | Temporary workarounds have no common list, so one can outlive its cause | The [list](#temporary-workarounds) is complete, each row says when it may go, and it is read before each change of `flake.lock` | [ADR-0076](../../../architecture/decisions/0076-dependency-update-ownership.md) |
| I02 | P1 | A bad dependency update is noticed only when `sys-update` runs | A scheduled check builds newer inputs in a temporary copy and only reports. It never writes the lock | [ADR-0076](../../../architecture/decisions/0076-dependency-update-ownership.md) |

## Temporary workarounds

Commit `688fecbc` retired the Semgrep override. Only the GNOME desktop uses `nixpkgs-last-good` for OpenClaw. Keep it until the gateway moves or the normal package passes its build.

The only list. The comment in the code explains the fault; this table says when it can go. ADR-0076 keeps the pins that are meant to stay. Add a row with the workaround and delete it in the commit that removes it. The idea is from [colemickens and ryan4yin](../../../research/ideas-from-public-configs.md#all-53-again-2026-12-29).

| Where | Since | Remove when | How to try |
| --- | --- | --- | --- |
| Ghostty with the simple input method, `nix/overlays/default.nix` | 2026-11-16 | Ghostty is no longer 1.4.0 **and** starts under ibus. The version check already switches the workaround off, but silently | Start the unwrapped Ghostty with `GTK_IM_MODULE=ibus` |
| OpenClaw from `nixpkgs-last-good`, `nix/flake.nix` | 2026-10-26 (from Git) | The desktop home builds with the normal overlay | The command is in the comment there |
| The input `nixpkgs-last-good`, `nix/flake.nix` | 2026-10-26 (from Git) | The OpenClaw row is gone | `git grep nixpkgs-last-good` |
| NVIDIA 620.73.04 in place of 620.85.02, `nix/hosts/linux-niri/nvidia-open.nix` | 2026-12-31 | The file damage report (NVIDIA issue 1695) is explained or fixed in a newer driver, and that driver passed the checks of [ADR-0089](../../../architecture/decisions/0089-nvidia-driver-on-the-gnome-desktop.md#the-pin-on-the-niri-laptop-2026-12-31). The build warns when nixpkgs has another stable driver; it never lifts the pin by itself. Earlier if 620.73.04 no longer builds for the kernel: then take `legacy_580` | Read the issue, then build the entry without the `package` line |

Read on 2026-12-29 by searching for `TEMPORARY`. None of the tries was run that day. Marks of the Niri trial are not here: [T-0032](../T-0032-niri-trial-session/ticket.md#everything-that-belongs-to-the-trial) owns them.

## Before the user loses the right

The owner approved these conditions on 2026-12-25. No live computer changes before all of them hold.

- The system's own Nix configuration sets `fsync-store-paths` ([T-0096](../T-0096-critical-script-faults/ticket.md#disk-settings)). The Niri laptop reported both sync options enabled on December 31, including with user settings excluded.
- In a virtual machine, a user who is not trusted updates and rolls back, and the protection works. **Shown on 2026-12-25** ([T-0097](../T-0097-real-computer-acceptance/ticket.md#scenarios)).
- No other right that equals root replaces this one.

## Order of work

0. Wait for the disk settings in T-0096 and for the first restored backup ([T-0090](../T-0090-sys-backup/ticket.md)).
1. ~~Test in a guest that `sys-update` works with only `root` trusted.~~ Done on 2026-12-25.
2. ~~Stop adding the user.~~ Done on 2026-12-25: only `TRUST_USER=1` adds it, and the script, `sys-readiness` and the guides say what it means. Open: `sudo TRUST_USER=0 sys-setup --apply` on each computer that has the old entry, after the first restored backup.
3. Measure what each extra cache provides for the locked packages. Remove one that provides nothing. Fill in the cache table in ADR-0075.
4. Set the review interval for the other pins, including the fixed flake inputs and our own packages.
5. Add the report of known vulnerabilities (V01).
6. Add the report-only check of newer inputs.

## Not included

A private cache, a bot that opens changes, and any change to `nix/flake.lock`, which `sys-update` owns.

## Next step

**Owner:** answer the questions in [ADR-0075](../../../architecture/decisions/0075-nix-binary-caches-and-trust.md) and [ADR-0076](../../../architecture/decisions/0076-dependency-update-ownership.md).

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
