---
adr: 84
title: "Logs on NixOS and Niri: one store, one tool per goal"
status: proposed
date: 2026-12-22
platforms: [linux, nixos]
domain: operations
areas: [logging, journald, diagnostics, crashes, monitoring, journal-viewers, read-only-log-command, resource-recorder-trial]
permits: []
forbids: [second-log-store, cloud-log-account, unreviewed-log-sharing]
amends: []
supersedes: []
superseded_by: []
related: [14, 37, 46, 47, 63, 64, 68, 69, 70, 74, 81, 82, T-0032, T-0042, T-0069, T-0082, T-0085]
documentation:
  schema_version: 1
  id: ADR-0084
  kind: adr
  status: proposed
  summary: "Use journalctl to browse and lnav on demand on Niri. The lazyjournal trial is deferred."
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0084: Logs on NixOS and Niri: one store, one tool per goal
Status: proposed · Date: 2026-12-22 · Cites: [ADR-0064](0064-niri-resource-monitoring.md) (interactive tools), [ADR-0069](0069-workstation-resource-health-and-rollout.md) (resource evidence)

**Proposal:** keep the systemd journal as the only log store. Browse it with `journalctl` and analyse it with lnav on demand. Use `coredumpctl` for crashes. Add no log server.

**Why:** the journal already holds kernel, system and user-service messages from earlier boots. What is missing is an easy way to read them, not another place to keep them.

**Owner, 2026-12-31:** lnav is not installed on Niri and is run on demand: "keep lnav then on demand and suggest that command". The command for this boot is `journalctl -b -o json --no-pager | nix run nixpkgs#lnav -- -q`. The first run downloads it; later runs start from the Nix store until it is cleaned. This covers lnav only.

**Still open:** the owner has approved nothing else here. Unless a date says otherwise, no command was run on `linux-niri`; live readings come from the GNOME desktop. See [Open decisions](#open-decisions).

## Owner request

- "identify most advanced and easy to use logging system nor nixos niri (possibly adr required if it is complex decision"
- "logging system requires adr multiple options for different goals must be selected or stronger must be identified"

## What exists today

| Part | `linux-niri` (from the code) | GNOME desktop (measured) |
| --- | --- | --- |
| Storage | Persistent, set in `nix/hosts/linux-niri/maintenance.nix` | Persistent, set outside this repo |
| Size limit | systemd default: 10% of the disk, at most 4 GB | Same default. A few weeks of logs fit |
| Crash dumps | On by default; systemd deletes them after two weeks | On |
| Viewers | `journalctl` only | `journalctl`, lnav 0.14.1, GNOME Logs |

Three gaps on Niri when this was written; the second is closed:

1. **App output is lost.** Niri 26.04 sends the output of every app it starts to `/dev/null`. That covers shortcuts and Vicinae's app launches. Only services reach the journal: Niri itself, Vicinae's server, portals and audio.
2. **`sys-update-log` found nothing.** Closed on 2026-12-30: the Niri `sys-update` now writes a private log for each run, and the laptop has a first one. On December 31 `sys-update-log` displayed a simulated staging failure from a mode 0600 log in a disposable folder.
3. **lnav was not installed** when this was read. It is declared in `nix/modules/home/dev.nix`, which Niri does not import. On Niri it is run on demand (owner, 2026-12-31).

## Proposed decision

Keep journald as the only log store. Use one tool per goal, as the next table lists. Trial at most one new viewer, and add a command only for steps people forget.

## The strongest tool for each goal

| Goal | Pick | Runner-up | Switch when |
| --- | --- | --- | --- |
| 1. Collect and keep | **journald** | None needed | Never on one machine; see goal 7 |
| 2. Everyday browsing | **`journalctl`** | lazyjournal | A trial slot opens and browsing by unit and boot still takes too long |
| 3. Graphical browsing | **None on Niri**; GNOME Logs stays on GNOME | KDE Journald Browser | You want a mouse and unit checkboxes |
| 4. Deep analysis | **lnav on demand** | `journalctl -o json` with `jq` | You need a script, not a screen |
| 5. Resources before a freeze | **The repo's own monitor** (ADR-0069) | atop, as a trial | You must know which short-lived process did it |
| 6. Crashes and hard freezes | **`coredumpctl`**, and pstore for kernel panics | A second machine as a network console | Freezes repeat and leave no trace |
| 7. Search across machines | **None now** | VictoriaLogs on another machine | Two or more machines need one search |
| 8. Sharing an incident | **A narrow text export, read by you** | gitleaks as an extra check | Never skip the reading step |

## Candidates compared

Versions are from the pinned nixpkgs (`898d20eb`). Memory is documented or measured only where stated.

| Tool | Use when | Avoid when |
| --- | --- | --- |
| journald + `journalctl` | Always. Filters by boot, unit, priority and text | You want to scroll and jump between services |
| lazyjournal 0.8.8 | You want units, boots and filters on one screen | You need more than its default 10,000 lines, or SQL |
| lnav 0.14.1 | You want a timeline, error jumps and SQL. Measured: 55 MB for 200,000 synthetic entries | One quick look |
| KDE Journald Browser 26.12.0 (`kdePackages.kjournald`) | You prefer a window | Disk space matters: 1.6 GB with all dependencies, some possibly shared |
| GNOME Logs 50.0 | You are on GNOME | On Niri, which [avoids GNOME parts](0047-gnome-dependency-retirement-and-wayland-components.md) |
| atop 2.13.0 (`programs.atop`) | You need past CPU, memory and disk use per process, including ended ones | Command lines may hold secrets |
| below 0.11.0 (`services.below`) | You want past use per service group, with a size limit | Same privacy concern. It also runs all the time |
| Netdata 2.12.3 | Many live charts | Here: its log page needs a Netdata Cloud account |
| VictoriaLogs 1.55.0 (`services.victorialogs`) | Several machines, fast search | One laptop. The module listens on every interface by default |
| Loki 3.7.11 + Alloy + Grafana | A team already uses Grafana | One person: three services. Promtail ended on 2026-03-02 |
| Vector; OpenTelemetry Collector | You must forward logs | Here: they have no viewer |
| Cockpit 372 | You manage servers from a browser | One laptop: a web login for little gain |

**Why not atop first?** It runs as root all day and records command lines, which ADR-0069 forbids in incident records. Its code creates history files that other users may be able to read (not tested here), and it samples every 10 minutes by default, too slow for a short freeze. ADR-0064 also rules out more monitoring services. The repo's monitor already records memory pressure and out-of-memory events, and runs a seven-day trial on the GNOME desktop since 2026-12-23. Niri has it off. An atop trial would also need a change to ADR-0064.

## Which command do I use?

| Problem | Command |
| --- | --- |
| Something failed | `systemctl --failed` and `systemctl --user --failed` |
| Niri, or any user service | `journalctl --user -b -u niri.service` |
| An app started by a shortcut | Start it from a terminal, or `systemd-run --user --collect APP`, then read that unit |
| Last boot, problems only | `journalctl -b -1 -p warning` |
| NVIDIA | `journalctl -k -b -1 -g 'nvrm\|xid'` |
| Out of memory | `journalctl -k -b -1 -g 'out of memory\|oom-kill\|killed process'` |
| A crash | `coredumpctl list`, then `coredumpctl info PID` |
| Kernel panic | `sudo ls /var/lib/systemd/pstore` |
| Repo updates | `sys-update-log`; on Niri since 2026-12-30 |
| Deep analysis on Niri | `journalctl -b -o json --no-pager \| nix run nixpkgs#lnav -- -q` |

- **Typing the patterns:** the backslash before `|` is only for this table. Type a plain `|` inside single quotes. An all-lowercase pattern ignores case.
- **lnav:** it recognises the journal's JSON by itself. Avoid its `journald://` shortcut for old boots: it adds `--follow`, which showed only 10 lines in a test.
- **Private copy:** lnav keeps piped logs for up to 48 hours. `-q` stops that.

### Hard freezes

pstore is on by default, but it saves kernel panics, not every freeze. journald writes ordinary messages to disk every 5 minutes, so the last minutes before a freeze can be lost. Syncing every 30 seconds narrows that gap at the cost of a few more disk writes.

### `sys-logs`

A small read-only command, following [ADR-0074](0074-command-names-and-safe-defaults.md). The name is unused today. `sys-logs` lists failed units and this boot's errors. `sys-logs niri`, `last-boot`, `kernel`, `gpu`, `oom` and `crashes` run the commands above. It accepts `--help`, rejects unknown words and changes nothing.

## Proposed settings (not applied)

```nix
# nix/hosts/linux-niri/maintenance.nix, beside the existing Storage line
services.journald.settings.Journal.SyncIntervalSec = lib.mkDefault "30s";
```

The size limit stays at the default. The GNOME desktop's settings live in `/etc/nixos`.

## Tool check

Answers to the [intake questions](../../../.claude/rules/intake.md). journald, `journalctl` and `coredumpctl` are part of systemd and add nothing new.

| Question | lazyjournal (deferred) | lnav (on demand) | atop (trial only) |
| --- | --- | --- | --- |
| Job | Browse services and boots | Timeline and SQL | Past resource use |
| Where | Niri if a trial starts | Run on Niri | One host, after a guest test |
| Source and installer | nixpkgs, Home Manager | `nix run nixpkgs#lnav` | nixpkgs, NixOS module |
| Licence | MIT | BSD-2-Clause | GPL-2.0-or-later |
| Access | Your journal, log files, Docker if present | What you pipe in | Root; all processes |
| Data leaving | None found, unless you use its SSH or web mode | None by default | None |
| Running | On demand | On demand | At boot, always |
| Upkeep | 0.8.9 on 2026-12-15. Two advisories (2026-11-10), one critical, about its GitHub automation, not the program | 0.14.1 on 2026-09-05 | 2.13.0 on 2026-07-19; CVE-2025-31160 was fixed in 2.11.1 |
| Remove | Delete the line and `~/.config/lazyjournal` | Stop invoking it. No Niri package declaration to remove | Turn it off; delete `/var/log/atop` |
| Remaining risk | Medium: small project | Low | High until tested |

**Limits for lazyjournal:** use only the nixpkgs build. Do not use its install script, web mode or SSH mode.

## Privacy

Logs and crash dumps can hold names, paths, network names and secrets. To share an incident, export one unit and a short time range with `--no-hostname` to a private file, read every line, then share it. No tool here removes personal data reliably. Never share a crash dump: it copies the program's memory.

## Acceptance checks

On `linux-niri`, record results without log text:

- `journalctl --list-boots` shows an earlier boot after a restart.
- `journalctl --user -b -u niri.service` returns lines without `sudo`.
- If a trial starts, lazyjournal opens, lists user units and filters by boot, without `sudo` and without a listening port.
- lnav reports the format `journald_json_log` for piped JSON.
- A test crash in a disposable guest appears in `coredumpctl list`.
- A Bats test proves that `sys-logs` rejects unknown words and calls only reading commands.

## Consequences and rollback

Nothing new runs in the background. To undo the proposed sync interval, remove its setting. The journal stays.

## Open decisions

| Question | Recommended | Why |
| --- | --- | --- |
| Keep journald as the only store? | Yes | One machine needs no log server |
| Try lazyjournal for 14 days? | Not now | Three tool trials already run (yazi, mpv, imv), and the proposed limit is two. Changed on 2026-12-31 from "Yes" |
| Add lnav to Niri? | **Answered 2026-12-31:** no, on demand: `journalctl -b -o json --no-pager \| nix run nixpkgs#lnav -- -q` | The owner's choice; nothing to keep up to date |
| Sync the journal every 30 seconds? | Yes | It keeps more evidence before a freeze |
| Build `sys-logs`? | Yes, after the trial | You remember one name instead of ten commands |
| Save a log for Niri updates? | Yes, in [T-0082](../../work/active/T-0082-niri-laptop-missing-tools/ticket.md) | Built on 2026-12-30. Before, a failed update left nothing to read later |
| Trial atop? | Not yet. Finish the ADR-0069 monitor trial first | It may answer the same question without root |

## Sources

Read on 2026-12-22.

- systemd manuals: [journald.conf](https://www.freedesktop.org/software/systemd/man/latest/journald.conf.html), [journalctl](https://www.freedesktop.org/software/systemd/man/latest/journalctl.html), [systemd-coredump](https://www.freedesktop.org/software/systemd/man/latest/systemd-coredump.html) (installed version 260; the pin has 262.2).
- Niri 26.04: [how it starts apps](https://github.com/YaLTeR/niri/blob/v26.04/src/utils/spawning.rs), and its packaged `niri.service`.
- lnav: [usage](https://docs.lnav.org/en/latest/usage.html), [journald in the README](https://github.com/tstack/lnav/blob/v0.14.1/README.md).
- lazyjournal: [README](https://github.com/Lifailon/lazyjournal), [advisories](https://github.com/Lifailon/lazyjournal/security/advisories). KDE: [kjournald](https://invent.kde.org/system/kjournald).
- atop: [source and service file](https://github.com/Atoptool/atop/tree/v2.13.0), [CVE-2025-31160](https://nvd.nist.gov/vuln/detail/CVE-2025-31160) (search summary only). [below](https://github.com/facebookincubator/below).
- [VictoriaLogs journald input](https://docs.victoriametrics.com/victorialogs/data-ingestion/journald/), [Promtail end of life](https://grafana.com/docs/loki/latest/send-data/promtail/), [Netdata journal plugin](https://learn.netdata.cloud/docs/logs/systemd-journal-logs/systemd-journal-plugin-reference).
- NixOS modules and package versions: read from the pinned nixpkgs.
