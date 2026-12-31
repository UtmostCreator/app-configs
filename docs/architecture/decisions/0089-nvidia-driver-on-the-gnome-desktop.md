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
- `linux-niri` has a second entry with the same name, but not the same driver: until 2026-12-31 [nvidia-open.nix](../../../nix/hosts/linux-niri/nvidia-open.nix) pinned no version. With the lock of 2026-12-23 its default is 620.85.02; before that it was 595.112.07. The laptop runs 620.85.02 (read on 2026-12-30, [T-0082](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md#checked-on-the-laptop-2026-12-30), and again on 2026-12-31). Since 2026-12-31 the file pins 620.73.04; see [the pin on the Niri laptop](#the-pin-on-the-niri-laptop-2026-12-31).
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

2026-12-31, after the question whether the hold on 620.85.02 also covers the Niri laptop:

> lets pin safe verion now for nvidia.

> yes, pin 620.73.04 right now

> or whatever nvidia version is safe

These words cover a pin away from 620.85.02 on `linux-niri`, to 620.73.04 or another version judged safer.

### The pin on the Niri laptop, 2026-12-31

`nvidia-open.nix` builds 620.73.04 with `mkDriver` and sets it as `hardware.nvidia.package`. Only the `nvidia-open` boot entry changes; the plain entry has no NVIDIA driver.

| Candidate | Result | Why |
| --- | --- | --- |
| 620.73.04 | **Pinned** | The version before 620.85.02 on the same branch. Three upstream reports (issues 1695 and 1717, and a freeze report) say the fault went away after going back to it. The pinned packages no longer have it, so the file keeps its five hashes, taken from nixpkgs commit `b723e5d671e9` |
| 580.196.07 (`legacy_580`) | Runner-up | A maintained older branch that the pinned packages still carry, so it needs no hashes and gets its updates. Take it if 620.73.04 stops building for a newer kernel or misses a security fix |
| 615.78.08, 595.45.04, 621.73.04 | Not taken | Feature or beta branches; no report says they are free of the fault |

**Not proven:** no version is known to be safe on this laptop. The reports come from users, and NVIDIA has confirmed no cause. Whether 620.73.04 has the fixes of NVIDIA's security bulletin of December 2026 was not checked.

**Built, not started:** on 2026-12-31 the driver and its open kernel module were built for kernel 6.18.68, and so was 580.196.07. Neither has started on the laptop. After `sys-update --apply` and a restart into `nvidia-open`, check `cat /proc/driver/nvidia/version`, the external screen, sleep and wake, and `nvidia-smi`. If the entry does not start, the plain entry starts after three tries ([T-0103](../../work/active/T-0103-niri-boot-recovery/ticket.md)).

**Upkeep:** a pinned version gets no updates, and a newer kernel may stop it from building; the build then fails and does not fall back to another driver. The pin does not lift itself. The build warns when nixpkgs has a stable driver other than 620.85.02; then read the reports again and decide.

On generation 6 with `nvidia-open`, `/sys/module/nvidia/version` reported 620.73.04. This confirms the pin took effect. It does not establish driver stability or data integrity. On 2026-12-31 the Btrfs error counters were all 0 and the kernel log had no checksum error; no scrub had run yet.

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
| Does the hold on 620.85.02 also cover the `linux-niri` laptop? | **Answered 2026-12-31:** yes, pinned to 620.73.04 | See [the pin](#the-pin-on-the-niri-laptop-2026-12-31). Not started on the laptop yet |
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
- [NVIDIA issue 1717](https://github.com/NVIDIA/open-gpu-kernel-modules/issues/1717): lockups on 620.85.02, gone after going back to 620.73.04; read as a search summary on 2026-12-31.
- [nixpkgs commit b723e5d671e9](https://github.com/NixOS/nixpkgs/commit/b723e5d671e9): the hashes of 620.73.04.
- [Driver versions in nixpkgs](https://github.com/NixOS/nixpkgs/blob/nixos-unstable/pkgs/os-specific/linux/nvidia-x11/default.nix).
