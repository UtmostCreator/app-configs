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

**Coverage correction (2026-12-02):** the limits below describe the existing standalone Linux profiles, not a proven effective policy on every integrated NixOS host. The dedicated `linux-niri` home omits the `memory-limit.nix` import and legacy GUI terminal-limit declarations; existing tests evaluate standalone outputs. See [T-0064](../../work/active/T-0064-niri-workload-isolation/ticket.md) for integrated evaluation, process placement and bounded verification. Runtime protection on the laptop remains unverified. Do not import the GNOME GUI module or enable broad oomd to work around this.

- Memory limits are percentages of physical RAM, so they follow RAM upgrades and smaller machines. Checked by `tests/bash/terminal-memory-limits.bats`.
- Outer cap on everything in `app.slice` (terminals, editors, browsers, Vicinae and the apps it launches): Max 90% of RAM and 75% of swap, in the existing standalone Linux Home Manager profiles, so a runaway job hits a cgroup OOM inside `app.slice` before the global OOM killer can pick the desktop shell: `nix/modules/home/memory-limit.nix`, checked by `tests/bash/app-slice-memory-limit.bats`. `app-terminals.slice` sits inside it.
- All tabs in one budget, `app-terminals.slice` (High 60%, Max 70%, swap 25% of total swap), which leaves 30% of RAM outside the terminal budget (other apps can still use it): `nix/modules/home/gui.nix`.
- Each Ghostty and GNOME Console tab is capped (High 40%, Max 50%, swap 12% of total swap per tab) by a scope drop-in: `nix/modules/home/gui.nix`. Ghostty's `linux-cgroup-memory-limit` is no longer set, because it only takes a fixed byte size.
- AI remote-control services are capped (High 40%, Max 50%, swap 12% of total swap each) in profiles importing the AI updates module: `nix/modules/home/ai-cli-updates.nix`. They join `app-terminals.slice` through a desktop-only drop-in: `nix/modules/home/gui.nix`. On other Linux hosts, WSL included, each service is capped but nothing caps their total, so two sessions together can still reach all of RAM. They had peaked at 18-19 GiB outside every budget. The caps and the slice move take effect at the next restart of each service (restarting is the owner's call).
- Ghostty ibus workaround (version-guarded): `nix/overlays/default.nix`. It sets `GTK_IM_MODULE=gtk-im-context-simple`, which everything started from a Ghostty shell inherits: GTK apps launched from a tab lose ibus input. GNOME Shell layout switching is unaffected.
- Restart back-off: `nix/modules/home/openclaw.nix`, `nix/modules/home/dev.nix`, `nix/modules/home/ai-cli-updates.nix`.
- System baseline (fwupd discovery, smartd; zram opt-in): `nix/modules/nixos/desktop-stability.nix`, wired by `ops/system-setup.sh`. smartd runs with `-q nodev0`, so a host with no SMART device does not fail activation.

What the memory limits do and don't do:

- At the slice's `MemoryMax`, the kernel picks a victim inside the slice by OOM score, and `OOMPolicy=stop` then stops that one tab scope or service per kill. It is not necessarily the largest process.
- Home Manager switches no longer restart `app-terminals.slice` (`X-SwitchMethod=keep-old` in `nix/modules/home/gui.nix`). On 2026-11-24 a switch applied changed slice limits by restarting the slice, which stopped every terminal tab and every `claude-remote-control@` service inside it. `Restart=always` does not undo a deliberate stop, so the machine was missing from the Claude app's Code tab until 2026-11-28. A second layer, `claude-remote-control-watchdog.timer` (every 5 minutes, and once after each switch; `nix/modules/home/claude-remote-control.nix`), starts any enabled server that is down, skips masked units and missing project folders, and sends a desktop notification when it had to act. Check it with `systemctl --user list-timers claude-remote-control-watchdog.timer` and `journalctl --user -u claude-remote-control-watchdog.service`. To stop a project's server for good, `systemctl --user disable claude-remote-control@<project>.service`.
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
