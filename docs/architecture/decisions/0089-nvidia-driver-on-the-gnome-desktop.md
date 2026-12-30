---
adr: 89
title: "NVIDIA driver on the GNOME desktop"
status: trial
date: 2026-12-23
platforms: [nixos]
domain: desktop
areas: [gpu, drivers, boot, cuda]
permits: [nvidia-boot-entry]
forbids: [nvidia-default-on-the-gnome-pc-before-acceptance, unreviewed-nvidia-driver-upgrade]
amends: []
supersedes: []
superseded_by: []
related: [12, 46, 54, 63]
documentation:
  schema_version: 1
  id: ADR-0089
  kind: adr
  status: trial
  summary: "On trial: NVIDIA from a second boot entry on 595; default only after the checks"
  review:
    approval_ref: "#owner-decisions"
    summary_by: agent
---

# ADR-0089: NVIDIA driver on the GNOME desktop
Status: trial · Date: 2026-12-23

**Proposal:** run NVIDIA's own driver from a second boot entry, stay on 595.71.05 for now, and make that entry the default only after the checks below pass.

**Why:** CUDA needs NVIDIA's driver, and a second entry keeps a working system one restart away.

**Still open:** sleep and wake, external screens and battery use are not tested, so NVIDIA is not selected automatically yet.

## Context

The computer has an AMD chip and an NVIDIA card. Only one driver can control the card at a time, so changing it needs a restart.

- Before 2026-12-23 the card used nouveau. It has no CUDA, and this computer logged timeouts from it ([desktop stability](../../platforms/nixos/desktop-stability.md)).
- `linux-niri` has a second entry with the same name, but not the same driver: [nvidia-open.nix](../../../nix/hosts/linux-niri/nvidia-open.nix) pins no version. With the lock of 2026-12-23 its default is 620.85.02; before that it was 595.112.07. The laptop runs 620.85.02 (read on 2026-12-30, [T-0082](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md#checked-on-the-laptop-2026-12-30)). Whether the hold below covers it is an [open question](#open-decisions).
- The GNOME system configuration is in `/etc/nixos`, outside this repository. `sys-update` does not change it, so it changes neither the driver nor the boot entries.

Measured on 2026-12-23, in the NVIDIA entry:

| Check | Result |
| --- | --- |
| Driver | 595.71.05 with the open kernel modules, kernel 6.18.33; nouveau not loaded |
| CUDA | A 256 MB buffer was reserved, filled and read back correctly |
| Connected screens | Both run on the AMD chip |
| Failed services, GPU errors (Xid) | None |

## Owner decisions

2026-12-23:

> asap lets switch to nvidia gpu

> document that we have to pin nvidia to auto select and explain why we dont do it now

> document about nvidia live driver issue into ADR and explain if we should consider switching to nwer version why, why not?

These words cover the switch to NVIDIA, automatic start later but not now, and this comparison. They do not cover the driver version, the acceptance numbers or anything on `linux-niri`.

## Proposed decision

This applies to the GNOME desktop. It sets no rule for which entry `linux-niri` starts by default.

1. The settings live in a NixOS specialisation named `nvidia-open`. The normal entry keeps nouveau and stays the default during the trial:

   ```nix
   specialisation.nvidia-open.configuration = {
     services.xserver.videoDrivers = [ "modesetting" "nvidia" ];
     hardware.graphics.enable = true;
     hardware.nvidia = {
       open = true;
       modesetting.enable = true;
       nvidiaSettings = false;
     };
   };
   ```

2. Select it for one start with `sudo bootctl set-oneshot <id>`; `bootctl list` shows the id. If that start fails, the next one uses the normal entry.
3. Look at the driver version before every update of the packages in `/etc/nixos`. Do not take 620.85.02.

### Selecting NVIDIA automatically

**Later:** move the settings out of the specialisation, so NVIDIA is the normal entry, and add a specialisation that keeps nouveau as the fallback. Every later system version then starts with NVIDIA by itself. `bootctl set-default` with a full id is not enough: the id contains the version number, so it still points at the old version after the next rebuild.

**Not now, because:**

- The driver has run for less than a day here.
- A default that fails to start would fail at every start. With one-time selection, switching the computer off and on is enough.
- Sleep and wake are not tested, and the warning below appears when the card changes its power state.
- Only one older system version is kept here as a further fallback. [ADR-0063](0063-nixos-recovery-retention.md) asks for at least three generations.

### Should we switch to a newer driver now?

**No. Stay on 595.71.05.** Look again when a 620 version newer than 620.85.02 reaches NixOS.

| For a newer version | Against it today |
| --- | --- |
| 610.43.02 and later are reported to remove the warning below | The warning has done no visible harm here |
| New drivers bring fixes and support for new programs | Nothing used here is known to need one |
| 620 is NixOS's current production driver | 620.85.02 has open reports of damaged files and freezes |
| Old drivers stop getting security fixes at some point | Not checked for 595; check it at the next review |

| Version | For this computer | Why |
| --- | --- | --- |
| 595.71.05 | Use now | It comes with the pinned packages and passed the checks above. It logs the warning below |
| 610.43.02 | Fallback if the warning becomes a problem | First version reported to fix it. The pinned packages already contain it. Not tested here |
| 620.85.02 | Wait | The production version in current nixos-unstable. Open reports describe changed bits in files on a hybrid laptop, and freezes |

The 620.85.02 reports come from users. NVIDIA has asked for more tests in the file corruption report and has not confirmed a cause. The kernel changed at the same time in that report. Damaged files would be hard to notice and could reach backups, so waiting costs less.

An update of the packages in `/etc/nixos` brings the then-current production driver. To update the rest and keep this version, set `hardware.nvidia.package` to a pinned 595.71.05 build first. That also needs a kernel the old driver compiles for.

### Known issue on the running driver: a warning in the kernel log

```text
NVRM: _kgspProcessRpcEvent: Attempted to process RPC event from GPU0: 0x101a (PFM_REQ_HNDLR_STATE_SYNC_CALLBACK) during bootup without API lock
NVRM: nvAssertFailedNoLog: Assertion failed: 0 @ kernel_gsp.c:1447
```

It repeats when the card starts or wakes: 38 times in the first minutes after the restart. The driver drops one message from the card because that message is missing from a list of allowed ones. The upstream issue describes log noise, with a card that keeps working, and a comment there says 610.43.02 contains the fix. CUDA worked here after the warnings.

One forum report shows the same line before a complete freeze on 595.71.05. That does not show it was the cause. Treat the warning as harmless unless there is also a freeze, a failed wake or a line with `Xid`:

```bash
journalctl -k -b --grep "Xid|kgspProcessRpcEvent"
```

## Comparison

| Option | Use when | Avoid when |
| --- | --- | --- |
| nouveau only | CUDA is not needed | CUDA is needed |
| NVIDIA as a second entry | The driver is new on this computer | Choosing it at every restart becomes a burden |
| NVIDIA as the normal entry | The acceptance criteria pass | Sleep, wake or a screen still fails |

## Acceptance criteria

Proposed, not approved by the owner. NVIDIA becomes the default on the GNOME desktop when all of these hold in the NVIDIA entry:

- Seven days of normal use without a freeze or an `Xid` line.
- At least five sleep and wake cycles, some with an external screen. `nvidia-smi` works after each.
- Every external port in use shows a picture, including HDMI.
- Battery use is acceptable to the owner, compared with the normal entry.
- The CUDA build of the owner's search tool runs.
- The nouveau fallback entry was started once after the change.

## Consequences and rollback

- After a restart the computer uses nouveau unless NVIDIA was selected.
- The NVIDIA entry needs about 800 MB more disk space.
- A restart also removes runtime limits, such as the CPU limit of the terminals.
- Programs that do not find CUDA need `LD_LIBRARY_PATH=/run/opengl-driver/lib`.

Roll back by starting the normal entry. To remove NVIDIA, delete the specialisation and run `sudo nixos-rebuild boot --flake /etc/nixos#nixos`.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Does the hold on 620.85.02 also cover the `linux-niri` laptop? | Yes; pin an accepted version there | The same reports of damaged files apply, nothing pins the driver there, and the laptop already runs 620.85.02 |
| When does NVIDIA start automatically? | After the acceptance criteria pass | A failed default is harder to leave than a failed trial |
| When to move to a 620 driver? | When the file corruption report is explained or fixed in a newer version | Damaged files are worse than a log warning |
| Update the packages in `/etc/nixos`, last updated in May 2026? | Yes, as a separate change with the driver version checked | Security fixes for the system come from there |

## Sources

Read on 2026-12-23.

- [NixOS wiki: NVIDIA](https://wiki.nixos.org/wiki/NVIDIA): the driver options.
- [NVIDIA issue 1145](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1145): the warning, its effect and the version with the fix.
- [Freeze report on 595.71.05](https://forums.developer.nvidia.com/t/system-hard-freeze-gsp-firmware-pfm-req-hndlr-state-sync-callback-assertion-during-hda-controller-enable-595-71-05/371541): the same line before a freeze. Seen in search results, not read in full.
- [NVIDIA issue 1695](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1695): changed bits in files on 620.85.02, open.
- [Freeze report on 620.85.02](https://forums.developer.nvidia.com/t/rtx-3070-driver-620-85-02-nvidia-open-linux-7-3-9-xid-31-xid-56-storm-kills-kwin-wayland-full-system-freeze-vram-not-exhausted/393395): one user, no answer from NVIDIA.
- [Driver versions in nixpkgs](https://github.com/NixOS/nixpkgs/blob/nixos-unstable/pkgs/os-specific/linux/nvidia-x11/default.nix).
