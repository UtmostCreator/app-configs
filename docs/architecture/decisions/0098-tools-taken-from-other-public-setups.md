---
adr: 98
format: 2
status: proposed
date: 2026-12-30
platforms: [linux, nixos]
domain: applications
tags: [tool-selection, niri, media, removable-disks, network-diagnosis, survey]
related: [13, 29, 36, 41, 47, 57, 79, 85, T-0082]
documentation:
  schema_version: 1
  id: ADR-0098
  kind: adr
  summary: "Proposed: from 52 public setups take mpv, an image viewer, udiskie, dig and mtr for Niri; replace nothing"
---

# ADR-0098: Which tools to take from other public setups

## Decision

Proposed: we will add five tools to the Niri laptop, in this order, and replace no tool that is installed.

| Order | Tool | Job | Named in (of 52) | How |
| --- | --- | --- | --- | --- |
| 1 | `mpv` | Play a video file | 28 | 14-day trial |
| 2 | `imv` | Look at an image | 8 (Loupe 6, `feh` 9) | 14-day trial, with `mpv` |
| 3 | `udiskie` | Mount a USB disk when it is plugged in | 15 | 14-day trial, after external disks were tried by hand |
| 4 | `dig`, `mtr` | Find out whether DNS or the route is at fault | 12 for `mtr` | Install without a trial: needed rarely, and then `nix run` cannot fetch them |

On 2026-12-30 the owner asked for the outstanding tickets to be carried out. Rows 1, 2 and 4 are in the Niri configuration since then, as a trial; the record itself still waits for the owner's word. This record chooses and orders. It does not install anything by itself, and it does not decide the questions that other records own: the desktop shell ([ADR-0013](0013-desktop-shell-bar-notifications-trial.md)), the login screen ([ADR-0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md)), screenshots ([ADR-0057](0057-wayland-screenshots-and-image-editing.md)) and the file manager ([ADR-0079](0079-file-managers-by-platform.md)). At most two trials run at once ([tool rules](../../../.claude/rules/tools.md)).

## Context and decision drivers

- Problem: the Niri laptop has no video player, no image viewer and no automatic mount for USB disks ([task table](../../reference/desktop-apps.md#can-niri-do-the-task-evidence-on-2026-12-30)). The owner asked on 2026-12-30 which tools of the other setups are worth taking, and whether any should replace ours.
- Evidence: six readers listed the software of 52 public setups on 2026-12-30: the 53 of [ADR-0096](0096-setup-ratings.yaml) without two that are tools and not setups, plus dc0d32. A count means "named in the files of that many setups". It is an upper bound, it was not checked line by line, and nothing was run. The [counts](../../research/ideas-from-public-configs.md#counted-in-full-2026-12-30) are on the research page.
- Driver: a tool needs a real job here and one installer. How often others use it only ranks the candidates.

## Options and rationale

| Option | Relevant benefit | Limitation / cost / risk | Disposition |
| --- | --- | --- | --- |
| Keep what we have | Nothing to maintain | Video and images open in the browser; USB disks are mounted by hand | Rejected for the five tools above |
| Take the five tools | Closes three "missing" tasks with the most common tools, which setups on Niri also use | `udiskie` runs always and shows its notice through a notification service | Proposed |
| Take every tool that many setups share | Nothing left to wish for | Most have no job here, or a tool here does it | Rejected |

**Replacements looked at.** In each pair the other tool is more common, and none does the job better by enough to change:

| Ours | More common there | Why ours stays |
| --- | --- | --- |
| Brave (11) | Firefox (32) | A browser choice of the owner; Firefox is already the second browser on GNOME |
| Ghostty (21) | kitty (33) | Works, and the memory limits are built around it |
| Vicinae (8) | rofi (16), fuzzel (14) | Also does clipboard history and window actions |
| `btop` (27) | `bottom` (24) | The same job |
| `swaylock` (18) | hyprlock (11) | Ours is the more common one |
| greetd with tuigreet | Nothing | The most common login in the 32 desktop setups counted |
| Dux trial (2, both on Niri, as DankMaterialShell) | waybar (21), Noctalia (9, at least three of them on Niri) | More common, not shown to be better. It belongs to ADR-0013, which the owner left out of the present sprint |

Not taken, although common: `direnv` (37) and `comma`, both refused before; `zathura` (13), because Brave opens PDFs; virt-manager (22) and `jujutsu` (12), no job named; `restic` and `rclone`, because the backup is Kopia and outside this sprint; `cliphist` (12), because Vicinae keeps the clipboard history.

**Pinning a screenshot:** no setup has a tool for it. `grim` with `slurp` (25) and an annotator (`swappy` 12, `satty` 7) is the usual set, and none of them pins. Flameshot is named in 3. This stays open in ADR-0057.

## Consequences

- Benefits: three missing desktop tasks get the tool that most setups on Niri use.
- Costs and accepted risks: five more packages; one more service that runs always (`udiskie`).
- Obligations: each trial gets its job, end date and success written down first, and is removed on day 14 unless the answer is a clear yes.

## Open questions and revisit triggers

- Owner: accept this order? Is `imv` the viewer, or Loupe?
- Owner: are USB disks used weekly? If not, `udiskie` waits.
- Revisit when the shell choice is opened again: a shell such as Noctalia may bring its own notices for disks and battery.
