# NixOS desktop stability

Audit of a `linux-desktop` host after a session loss. It covers one long-running boot.

## What happened

- At night, RAM and swap filled up completely. The kernel OOM killer fired.
- It killed Xwayland, so GNOME Shell shut down. There was no reboot, only a new login.
- The memory hog: nine parallel `shellcheck` processes from a repo verify tool.
- The OOM victim (a small editor process) was not the hog. Read the kernel's task dump, not only `Killed process`.
- After relogin, Ghostty crashed on every start (an input-method bug, unrelated to the OOM).

## Issues

| Issue | Cause | Fix | Status |
| --- | --- | --- | --- |
| Session lost to OOM (repeated OOM kills in one boot) | One terminal's workload filled RAM and swap; nothing bounded it | Per-tab and shared terminal memory limits | Mitigated |
| Runaway lint/test tooling | Unbounded parallel `shellcheck -x`; jq/mawk crashes in tests | Parallelism and memory caps in that tool | Fixed (separate repo) |
| Ghostty segfault at start | ibus GTK4 module recursion (stack overflow) | Ghostty-only wrapper with GTK's simple IM | Fixed |
| Restart storms (thousands of restarts per service) | `Restart=always` with no back-off on a persistent error | Exponential back-off to 10 min | Fixed |
| openclaw down after upgrade | New build needs a DB migration; Nix mode blocks `doctor` repairs | Rehearsed migration (see below) | Open, gateway stopped |
| Launcher apps share one cgroup | Apps opened from Vicinae run inside `vicinae.service` | The `app.slice` cap bounds them as a group; per-app limits still need a scope-per-app launcher | Partly fixed |
| dGPU (nouveau) RPC timeouts, hung tasks | Driver/firmware; seen after the OOM, not before | Driver decision (see below) | Open |
| GNOME "Settings stopped" notice | Upstream crash in the global-shortcuts dialog | None; upstream | Documented |
| "Device nearly full" notice | Unknown; no filesystem was near full when checked | Detect scratch growth first | Monitoring |
| Fish `Unsupported use of '='` at login | Managed fish file older than the repo fix | Applied the managed file | Fixed |

## Fixed in this repo

**Coverage verified 2026-12-03.** The standalone `linux-desktop` configuration and the integrated `linux-niri` user both declare the application drop-in and the terminal slice. A Niri guest measured the kernel-enforced values and the placement listed under [Niri session coverage](#niri-session-coverage). The installed laptop gets them with its next generation and remains unmeasured. [T-0064](../../work/active/T-0064-niri-workload-isolation/ticket.md)

- `app.slice` declares `MemoryMax=90%` and `MemorySwapMax=75%`. It bounds eligible applications including workloads launched in `vicinae.service`. Other slices, containers and kernel allocations can still exhaust host memory. [Application limit](../../../nix/modules/home/memory-limit.nix)
- `app-terminals.slice` declares `MemoryHigh=60%`, `MemoryMax=70%` and `MemorySwapMax=25%`. Each Ghostty and GNOME Console tab declares 40% high, 50% max and `MemorySwapMax=12%` via scope drop-ins. [Shared slice and Ghostty tabs](../../../nix/modules/home/terminal-memory-limits.nix) · [GNOME Console tabs](../../../nix/modules/home/gui.nix)
- Each AI remote-control service also declares 40% high, 50% max and `MemorySwapMax=12%`. On the standalone desktop, the services join the shared terminal slice. On profiles without that slice, the service ceilings apply individually. Slice placement changes take effect on the next service restart. [Remote-control limits](../../../nix/modules/home/ai-cli-updates.nix)

On systemd 260.1 these swap percentages scale with physical RAM. The same version's manual describes a different scaling basis. With 30.54 GiB RAM and 33.59 GiB active swap, the live kernel reported 22.91 GiB for `app.slice` and 7.64 GiB for `app-terminals.slice` in `memory.swap.max`. The 12% per-scope setting corresponds to about 3.66 GiB on this host, calculated from RAM. Inspect the live scope and its ancestor ceilings to verify the effective budget. [ADR-0054](../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md)

The same live audit placed GNOME Shell and Xwayland in `session.slice` and counted 37 Brave processes sharing `vicinae.service`. Applications that share that service share its failure boundary. The cause of the cumulative memory pressure remains unresolved.

- Ghostty ibus workaround (version-guarded): `nix/overlays/default.nix`. It sets `GTK_IM_MODULE=gtk-im-context-simple`, which everything started from a Ghostty shell inherits: GTK apps launched from a tab lose ibus input. GNOME Shell layout switching is unaffected.
- Restart back-off: `nix/modules/home/openclaw.nix`, `nix/modules/home/dev.nix`, `nix/modules/home/ai-cli-updates.nix`.
- System baseline (fwupd discovery, smartd; zram opt-in): `nix/modules/nixos/desktop-stability.nix`, wired by `ops/system-setup.sh`. smartd runs with `-q nodev0`, so a host with no SMART device does not fail activation.

What the memory limits do and don't do:

- At the slice's `MemoryMax`, the kernel picks a victim inside the slice by OOM score, and `OOMPolicy=stop` then stops that one tab scope or service per kill. It is not necessarily the largest process.
- Home Manager switches no longer restart `app-terminals.slice` (`X-SwitchMethod=keep-old` in `nix/modules/home/terminal-memory-limits.nix`). On 2026-11-24 a switch applied changed slice limits by restarting the slice, which stopped every terminal tab and every `claude-remote-control@` service inside it. `Restart=always` does not undo a deliberate stop, so the machine was missing from the Claude app's Code tab until 2026-11-28. A second layer, `claude-remote-control-watchdog.timer` (every 5 minutes, and once after each switch; `nix/modules/home/claude-remote-control.nix`), starts any enabled server that is down, skips masked units and missing project folders, and sends a desktop notification when it had to act. Check it with `systemctl --user list-timers claude-remote-control-watchdog.timer` and `journalctl --user -u claude-remote-control-watchdog.service`. To stop a project's server for good, `systemctl --user disable claude-remote-control@<project>.service`.
- Codex remote control is managed the same way (`nix/modules/home/codex-remote-control.nix`, replacing the hand-made units): every 10 minutes (calendar timer) `codex-remote-control.service` reads the daemon's own records (`remoteControlEnabled` in `~/.codex/app-server-daemon/settings.json`, the pid file's pid, boot id and start time, and the control socket) and does nothing when the daemon is healthy or turned off. Only a down daemon gets `codex remote-control start --json`; because pairing state is only visible through that command, a full check also runs at most every 6 hours (`CODEX_RC_FULL_CHECK_HOURS`). The status goes to `~/.local/state/codex-remote-control/status`, with one notification when it stops being `connected`. The hand-made timer it replaces called `start` every 2 minutes regardless. After each Home Manager switch, first setup included, the service starts straight away; if Codex is not connected it runs `codex remote-control pair` when someone is at the terminal, or prints that command otherwise.
- `MemoryMax=50%` on the remote-control services (about 15.3 GiB on a 32 GB machine) can stop a session that peaks above it (18-19 GiB was seen). The restart back-off then applies. That is the intended trade-off.
- Where the Ghostty main process runs depends on how it was launched: from the GNOME launcher it is `app-com.mitchellh.ghostty.service`, outside the slice; from Vicinae it runs in `vicinae.service`, outside the terminal budget and bounded only by the `app.slice` cap.
- GNOME is outside the slice, which lowers the risk. It is not a guarantee: tabs opened before the change keep their old limits, and apps launched from Vicinae share one cgroup bounded only by the 90% `app.slice` cap.

## Baseline audit

| Area | State | Action |
| --- | --- | --- |
| UEFI, systemd-boot, current BIOS | OK | None |
| CPU microcode | Loaded | None |
| LTS kernel | OK | None |
| SSD TRIM (`fstrim.timer`) | On | None |
| Nix GC timer | On | None |
| Persistent journal | On | None |
| Core dump storage | Capped by systemd default (10%, max 4 GiB) | None |
| Firmware updates (`services.fwupd`) | Missing | Module: discovery only, flashing stays manual |
| Drive health (`services.smartd`) | Missing | Module: autodetect, journal + wall + desktop notifications; `-q nodev0` keeps activation green with no SMART device |
| zram swap | Missing | Module option, off by default (`DESKTOP_STABILITY_ZRAM=1`) |

## Needs sudo

`--apply` does more than this baseline. It also (re)manages docker, tailscale, the time zone (`mkForce`), trusted-users and Nix GC, then runs `nixos-rebuild switch`. Read the report first.

```bash
sudo bash ops/system-setup.sh       # 1. report only; sudo lets it read the current module
sudo sys-setup --apply              # 2. writes files, dry-builds, then switches
                                    #    (or: sudo bash ops/system-setup.sh --apply)
sudo nixos-rebuild switch --rollback   # if the new generation misbehaves
```

- A dry-build failure restores every file. A switch that activates but has failed units keeps the files and prints the rollback command.
- The script has no non-persistent mode. `sudo nixos-rebuild test --flake /etc/nixos#nixos` only checks the config already in `/etc/nixos`, not the new module.
- `ENABLE_DESKTOP_STABILITY=0` skips the module. `DESKTOP_STABILITY_ZRAM=1` adds zram.
- Every value is `lib.mkDefault`, so `configuration.nix` wins (the report names any option you already set).
- Firmware: `fwupdmgr get-updates`, read the notes, then flash explicitly with `fwupdmgr update`.

openclaw (the gateway is stopped; a state backup was taken while it was stopped):

- Do not run `openclaw doctor --fix` here. It is a general repair (plugins, config, services), not only the database, and `--non-interactive` still applies automatic repairs.
- Safe path: wait for a supported database-only migration. Or rehearse on a disposable copy of the state directory (`OPENCLAW_STATE_DIR` pointing at the copy, network isolated, Nix config untouched). Verify integrity, copy back only the migrated database files, keep the backup, and restart in Nix mode.

## Deliberately not changed

- Core dump caps: the systemd default already caps them.
- `vm.swappiness`: low values suit disk-only swap; with zram they work against compression.
- `systemd.oomd.enableUserSlices` / `ManagedOOMSwap`: oomd kills whole cgroups, and launcher apps still share one. Fix isolation first, then test with `sudo nixos-rebuild test`.
- journald size: the default cap kept the history this audit needed.
- GPU driver: needs a choice. Options: `nouveau.config=NvGspRm=0`, the iGPU only (blacklist nouveau), or the proprietary driver with PRIME offload. Test with a fallback boot entry.
- Disk encryption: changing it means reinstalling. Not a stability fix.
- Secure Boot: not needed for stability.
- XMP/ECC: not applicable to soldered laptop memory.
- Swap size: more swap only delays an unbounded workload.
- Scratch cleanup: agent scratch under `/tmp` grows large. Detect growth first, and clean up only by owner. Keep cleanup separate from detection.

## Check again

```bash
last -x | head                                     # reboot vs session loss
journalctl -k -b | grep -E 'Out of memory|oom-killer|blocked for more than'
coredumpctl list --since -7d                        # crashes
journalctl -b -o cat | grep -aoP '\S+\.service(?=: Scheduled restart job)' | sort | uniq -c | sort -rn
oomctl                                              # what systemd-oomd watches
systemctl --user show app-terminals.slice -p MemoryPeak -p MemoryMax
df -h / ; df -i /                                   # disk and inodes
```

## Niri session coverage

Measured on 2026-12-03 in a 4 GiB QEMU guest built from the `linux-niri` host, with systemd 262.2 and no swap. These are guest results. Repeat the read-only checks on the laptop after it boots a generation that contains the limits.

| Process or launch path | Cgroup in the guest | Memory ceiling |
| --- | --- | --- |
| Niri, Xwayland, PipeWire, the portal front end | `session.slice` | None |
| swayidle and the swaylock it starts for idle, sleep and logind locks | `session.slice/swayidle.service` | None |
| swaylock from the lock shortcut | `session.slice/app-niri-swaylock-<pid>.scope` | None |
| Soteria polkit agent | `session.slice/polkit-soteria.service` | None |
| Application started by a Niri bind or `niri msg action spawn` | `app.slice/app-niri-<name>-<pid>.scope` | 90% of RAM shared by `app.slice` |
| Ghostty main process | `app.slice/app-niri-ghostty-<pid>.scope` | 90% shared |
| Shell in a Ghostty tab and everything started from it | `app.slice/app-terminals.slice/app-ghostty-surface-transient-<pid>.scope` | 40% high and 50% max per tab, 60% high and 70% max for all tabs |
| Vicinae itself, GNOME and GTK portal back ends, `gcr-ssh-agent` | `app.slice/<unit>.service` | 90% shared |
| Application chosen in the Vicinae window or started with `vicinae app launch` (since 2026-12-04) | `app.slice/app-niri-<command>-<pid>.scope` | 90% shared |
| Process in a VS Code integrated terminal (measured with a task) | The scope of VS Code itself: `app.slice/app-code-<pid>.scope` or `app-niri-code-<pid>.scope` | 90% shared; not in the terminal budget |
| `claude` or `codex` typed into a Ghostty tab | That tab's `app-ghostty-surface-transient-<pid>.scope` | The tab's 40% high and 50% max |

- Before the change, the same guest had no ceiling on `app.slice`, and swayidle, the polkit agent and the shortcut's swaylock ran inside it beside the workloads.
- With no swap in the guest, `memory.swap.max` still read 75%, 25% and 12% of RAM. systemd 262.2 therefore scales `MemorySwapMax` percentages against physical RAM, as 260.1 does.
- A 256 MiB allocation in a 64 MiB leaf under `app-terminals.slice` was killed by the cgroup OOM killer. The leaf's sibling process, the open tab, Niri, swayidle, Vicinae and the polkit agent stayed up. The guest logged no global OOM.
- Not exercised in the 3 December guest: launching an application through the Vicinae window, a Ghostty split, a VS Code integrated terminal, real Claude or Codex sessions, and zram or disk swap (the first four were measured on 4 December, see the launch paths below). With the default test QEMU, Niri has no display output in the guest: `niri msg --json outputs` prints `{}`, because neither the emulated VGA nor the virtio GPU of that QEMU gives it a usable renderer, and no window has keyboard focus. Since 2026-12-04 a third guest test, `nix/tests/niri-graphical.nix`, boots the same system with a virtual GL GPU. There a command typed into a Ghostty tab and a second tab each ran in their own capped tab scope, and swaylock accepted the typed password. Processes inherit their parent's cgroup, so a VS Code terminal shares the VS Code scope and the 90% ceiling. It is outside the terminal budget.
- The portal back ends and Vicinae share the 90% group with the workloads. A cgroup OOM at that ceiling can select them.
- Launch paths, 2026-12-04, graphical guest. An application chosen in the Vicinae window used to stay in `vicinae.service`, sharing one cgroup with the launcher. The Niri home now sets Vicinae's launch prefix to `niri msg action spawn --`, and the chosen application runs in its own `app-niri-<command>-<pid>.scope`. A VS Code task terminal runs in the scope of VS Code itself, so the first limit above it is the one on `app.slice`. The real `claude` and `codex` binaries, with no account, run in their tab's capped scope. Not exercised: a VS Code terminal opened by hand, what Claude or Codex start for a task on Niri, and processes a Vicinae extension starts itself. Not covered by the prefix: what Vicinae starts without its application launcher (a file run as a program, system-extension and shell commands), which stays in `vicinae.service`. With the prefix a launch that fails is silent, because Vicinae does not read the exit status of `niri msg`; see [T-0064](../../work/active/T-0064-niri-workload-isolation/ticket.md).
- What happens at the `app.slice` ceiling, 2026-12-04, isolation guest. With the ceiling lowered for the test to the slice's use plus 384 MiB and swap out of the way, a 1536 MiB allocation in a scope without a limit was killed by the cgroup OOM killer. systemd then stopped the whole scope, including a sibling that only slept: a scope's default is `OOMPolicy=stop`. The open tab, Niri, swayidle, the polkit agent and Vicinae stayed up and no global OOM was logged. For VS Code this means a runaway in its terminal that is killed at the ceiling takes every VS Code window with it. The kernel chooses the victim among everything in `app.slice`; in the test the allocator was the largest process.
- A limit of `niri msg action spawn` and of Niri binds: Niri starts the command and only then moves it into its scope. A child forked in between stays in `session.slice/niri.service`, which has no ceiling. Measured in the guest: 1 of 20 children that a script forked at once, none of 20 forked 50 ms later, and none of 40 commands that the script replaced itself with. A command started by Niri should therefore become its long-lived process with `exec`, not fork it in its first lines.

```bash
systemctl --user show app.slice app-terminals.slice -p MemoryHigh -p MemoryMax -p MemorySwapMax
cat /proc/"$(pidof swayidle)"/cgroup
systemd-cgls --no-pager "/user.slice/user-$(id -u).slice/user@$(id -u).service"
```

## Storage monitoring on an installed Niri system

The generic Niri image leaves SMART discovery disabled. To select one drive, identify the whole disk backing the installed root in an ordinary Bash terminal. Compare its model, capacity and serial locally with its label. Other connected drives, including a Windows disk, do not need SMART probing. This check issues no device-management commands.

```bash
findmnt -no SOURCE,FSTYPE,OPTIONS /
lsblk -o NAME,TYPE,MODEL,SIZE,SERIAL,MOUNTPOINTS
ls -l /dev/disk/by-id
read -r -p 'Verified whole-disk by-id path: ' DISK
check_root_disk() {
  local root_disk selected
  [[ $DISK == /dev/disk/by-id/* && -L $DISK ]] || return 1
  selected=$(readlink -e -- "$DISK") || return 1
  root_disk=$(lsblk -snrpo NAME,TYPE "$(findmnt -nro SOURCE -M /)" |
    awk '$2 == "disk" {print $1}') || return 1
  [[ -n $root_disk && $selected == "$root_disk" ]]
}
check_root_disk && printf 'PASS  Selected disk backs the mounted root\n'
```

For ongoing monitoring, set `myConfig.desktopStability.smartDevice` to that exact path in the destination's reviewed NixOS host definition. Keep the physical identifier in the deployment-specific configuration. Leave the full desktop stability baseline disabled on Niri. The existing smartd owner then monitors the selected device, saves its state privately under `/var/lib/smartmontools`, and reports changes to the journal. A disconnected disk or a USB bridge lacking SMART support leaves its health unknown. Check the service and discovery outcome after staging and booting the generation.

```bash
systemctl status smartd.service --no-pager
sudo journalctl -b -u smartd.service -n 25 --no-pager
```

Capture a private baseline before comparing counters. Run in the same Bash terminal as the identity check.

```bash
(
  set -eu
  check_root_disk
  umask 077
  mkdir -p "${XDG_STATE_HOME:-$HOME/.local/state}/app-configs"
  baseline=$(mktemp -d "${XDG_STATE_HOME:-$HOME/.local/state}/app-configs/smart.XXXXXXXX")
  printf 'Baseline directory: %s\n' "$baseline"
  sudo smartctl -x -j "$DISK" > "$baseline/baseline.json"
)
```

Inspect the smartctl exit status and JSON locally. A transport or command failure can leave an incomplete baseline. Compare like-for-like readings from the same drive and firmware. smartd tracks raw changes for ATA attributes 5, 170, 187, 192, 196, 199 and 231, alongside its usual health checks and temperature changes. Decode attribute meanings with the drive manufacturer's definitions. Compare hardware resets, resets during accepted commands and endurance information from the extended baseline where the device exposes them. Nonzero lifetime counts alone do not date an incident.

With the operator present, the following starts the drive's extended self-test. Wait the time reported for this test, then run the second command and look for a new completed extended test. If the drive does not expose the test through its bridge, record that limitation.

```bash
check_root_disk && sudo smartctl -t long "$DISK"
check_root_disk && sudo smartctl -l selftest "$DISK"
```

## Preserve evidence from an earlier boot

The Niri host requests persistent journals. Journald applies its filesystem-relative space limits. Retention under disk pressure can still remove older boots. Check the available boots, journal size and integrity before taking recovery action.

```bash
sudo journalctl --list-boots
sudo journalctl --disk-usage
sudo journalctl --verify
```

If verification reports a corrupt file, record its exact name and result privately. A successful verification after quarantine describes only the files that remain in the journal search path. Keep active journals in place. For manual quarantine of a **verified failing historical** `.journal~`, use a maintenance boot with the healthy installed filesystem mounted at `/mnt` and its journald stopped. Use the existing non-destructive rescue steps if the root is unhealthy. After verifying the mount identity and the precise failing file, move only that file.

```bash
(
  set -eu
  read -r -p 'Exact verified failing file under /mnt/var/log/journal/: ' bad
  [[ $bad =~ ^/mnt/var/log/journal/[a-f0-9]{32}/[^/]+\.journal~$ ]]
  [[ $(sudo realpath -e -- "$bad") == "$bad" ]]
  sudo test -f "$bad"
  quarantine=/mnt/var/log/journal-quarantine
  sudo test ! -L "$quarantine"
  sudo install -d -o root -g root -m 0700 "$quarantine"
  sudo test ! -e "$quarantine/${bad##*/}"
  sudo mv --no-clobber -- "$bad" "$quarantine/"
  sudo test ! -e "$bad"
)
```

For current boot health and read-only EXT4 rescue, use the [first-boot handoff](niri-first-boot-handoff.md).

## Warn-only memory-pressure trial

The monitor samples Linux memory PSI and a bounded shortlist of user and
system cgroups once per minute. It follows the actual systemd cgroup paths
through their ancestors. Compare local throttle and max events, PSI deltas and
refaults using each group's own baseline. Nix builders and containers can
contribute outside `app.slice`. An I/O stall is supporting evidence. Compare it
with the backing-device counters. The 7 December capture showed substantial
service-level reclaim and file refaults with zero instantaneous memory
`full avg10` at capture. Its overlapping OOM counters left the victim and OOM
origin unresolved. [ADR-0054](../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md)
[T-0069](../../work/active/T-0069-memory-pressure-monitor/ticket.md)

The trial enters WARN/CRITICAL after two samples of host or bounded cgroup
memory `full avg60` at or above 5%/15%. Two samples below 10% downgrade
CRITICAL, and two below 3% clear WARN. Swap occupancy levels of 80%/95% are
capacity advisories with clear points below 75%/90%. Expected swap loss and a
new global kernel OOM are immediately critical on detection. Repeated desktop
alerts for the same unit and reason have a 10-minute cooldown. Escalations can
bypass it, and restoration is journalled once. Current, peak and swap bytes
are tracked separately, including zero swap ceilings. Kernel global and memcg
OOMs have separate labels. A systemd-oomd journal selection records a queued
action with unknown completion, even if
the cgroup disappears before the next poll. A cgroup xattr increase alone
leaves provenance unknown. During pressure the incident record can include
sampled paths reported by oomd and possible candidates inferred from its
monitored roots. Journal evidence records selection separately.

Standalone GNOME leaves swap policy unknown until the owner verifies it.
A host with verified swap can declare `expectedSwap = "present"` and pin
device identities with `myConfig.memoryPressureMonitor.swapDevices`. Integrated
Niri expects `/dev/zram0` when its layout enables zram. Set
`expectedSwap = "absent"` for an intentionally swap-free profile. That option
takes precedence over inherited devices. A missing read and confirmed loss are
distinct states.

GNOME Shell normally owns `org.freedesktop.Notifications`. The stock Niri
configuration declares no notification daemon. The optional Dux trial can
claim the same name when started explicitly. Every alert goes to the user
journal. Desktop delivery requires an active local graphical session and a
notification name owner on that user's bus. Verify the owner and delivery
from the session during the trial.

Both desktop profiles leave the timer disabled by default. Ordinary profile
switches leave the trial off.

1. Before seeking approval, record successful evaluation and build evidence
   for the opted-in GNOME Home Manager activation package and the integrated
   Niri system toplevel, which includes its Home Manager activation package.
   In disposable guests, verify GNOME delivery, the stock Niri journal fallback,
   journal fallback without a graphical session, and sibling, compositor, and
   locker survival during a bounded leaf incident. Record overhead measurements
   and the working generation. After owner approval, set
   `myConfig.memoryPressureMonitor.enable = true` in only the intended host's
   Home Manager configuration. On standalone GNOME use `sys-update --apply`
   from the reviewed clean checkout. On integrated Niri follow the generation
   staging and boot procedure in the [Niri handoff](niri-first-boot-handoff.md).
2. In the session, check `systemctl --user list-timers memory-pressure-monitor.timer`
   and `busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus NameHasOwner s org.freedesktop.Notifications`.
   Review `journalctl --user -u memory-pressure-monitor.service` and run
   `bash ops/audit.sh --live` for capability and slice-limit drift. Audit
   requires complete readback for both managed slices and compares loaded and
   kernel values with the installed Home Manager policy. The private
   evidence lives at `${XDG_STATE_HOME:-$HOME/.local/state}/memory-pressure-monitor/`.
   Each JSONL file is capped at 1 MiB with two rotations. `baseline.json`
   holds the latest poll, and the evidence log holds transitions and anomalous
   captures.
3. To pause the trial, run `systemctl --user stop memory-pressure-monitor.timer`.
   To remove it on the next managed activation, set
   `myConfig.memoryPressureMonitor.enable = false`. For generation rollback,
   use the recorded standalone `sys-update rollback` path on GNOME or select
   the previous working Niri boot entry with the same graphics variant.
   Keep the private evidence for review.

### Seven-day observation acceptance

| Measure | Trial acceptance | Observed |
| --- | --- | --- |
| Workload coverage | Seven representative days including concurrent builds, agents, browsers and monitoring services. Record missed samples and inactive sessions. | Pending |
| PSI and attribution | Review every alert with local throttle/max deltas, full PSI, refaults and the limiting ancestor. Transient stalls and high I/O PSI alone produce no memory alarm. | Pending |
| Swap | Record normal occupancy, any loss and its one recovery event. Check fixture evidence for loss if none occurs naturally. | Pending |
| OOM and resilience | Target zero new global OOMs. Report kernel memcg, oomd and unknown events separately. Verify desktop, lock and recovery access during ordinary work. | Pending |
| Delivery and repetition | Verify GNOME delivery, Niri journal fallback and any explicitly configured Niri provider. Confirm cooldown, escalation and clear behaviour. | Pending |
| Cost and rollback | Record poll wall time and CPU/RSS, D-Bus timing and evidence growth. Confirm the monitor timer can be paused and the prior generation is available. | Pending |
