---
adr: 98
format: 2
status: proposed
date: 2026-12-30
platforms: [linux, nixos]
domain: applications
tags: [tool-selection, niri, media, removable-disks, network-diagnosis, survey]
related: [13, 29, 36, 41, 47, 57, 79, 85, T-0032, T-0082]
documentation:
  schema_version: 1
  id: ADR-0098
  kind: adr
  summary: "Try mpv and imv on Niri, keep network diagnostics available offline and defer automount until the USB check."
---

# ADR-0098: Which tools to take from other public setups

## Decision

Proposed: on the Niri laptop, try two media viewers and keep network diagnostics available offline. Defer automatic mounting until a USB check shows a gap.

| Order | Tool | Job | Named in (of 52) | How |
| --- | --- | --- | --- | --- |
| 1 | `mpv` | Play a video file | 28 | 14-day trial |
| 2 | `imv` | Look at an image | 8 (Loupe 6, `feh` 9) | 14-day trial, with `mpv` |
| 3 | `udiskie` | Mount a USB disk when it is plugged in | 15 | Conditional 14-day trial if the file manager leaves an everyday tray or automount gap |
| 4 | `dig`, `mtr` | Find out whether DNS or the route is at fault | 12 for `mtr` | Install without a trial: needed rarely, and then `nix run` cannot fetch them |

Since 2026-12-30 [Niri home](../../../nix/hosts/linux-niri/home.nix) declares rows 1, 2 and 4. Only the viewers are trials. The owner selected `imv` for trial ([T-0107](../../work/active/T-0107-choose-one-tool-per-job/ticket.md#2-the-ten-close-calls-answered), row 7) and deferred `udiskie` ([answer 17](../../work/archive/2026/T-0105-owner-questions/ticket.md#answers-of-2026-12-30)). The order as a whole remains proposed.

Other records own the desktop shell ([ADR-0013](0013-desktop-shell-bar-notifications-trial.md)), the login screen ([ADR-0041](0041-login-greeter-gdm-greetd-tuigreet-regreet.md)), screenshots ([ADR-0057](0057-wayland-screenshots-and-image-editing.md)) and the file manager ([ADR-0079](0079-file-managers-by-platform.md)). The [tool rules](../../../.claude/rules/tools.md) limit trials to two at once. The two viewers and yazi already exceed that limit. Defer further trials.

### Proposed desktop additions for the current Niri setup

Keep Dux, Vicinae, PipeWire and WirePlumber. Dux startup and app grouping are already declared. The [physical checks in T-0032](../../work/active/T-0032-niri-trial-session/ticket.md#desktop-checks-before-adding-tools) come first because device discovery and a successful build leave call audio, display reconnect and window behavior unproven.

| Priority | Proposed addition and reason |
| --- | --- |
| P0 · File browsing | Double Commander is the declared folder handler where the user has no override. Check folder links and USB eject on the laptop before adding `Super+E` ([ADR-0079](0079-file-managers-by-platform.md#acceptance-criteria)). If it falls short, compare Thunar with the existing GVfs and udisks2. Try yazi for terminal browsing and GTK for file dialogs. |
| P1 · Sound controls | After the real-call check, adapt [gvolpe's Dux layout](https://github.com/gvolpe/nix-config/blob/79cd1758/home/programs/dux/settings.json#L597-L646) for speaker and mic selection, volume and Bluetooth. Add Dux's active mic, camera and screen-share indicator. The hardware keys stay with Niri and detailed per-app routing stays with the installed `pavucontrol`. This adds settings to the existing shell. |
| P2 · Specific gaps | Consider `udiskie` or Duxkie if regular USB use needs tray eject or automount after the file-manager test. Test the declared Satty for annotation. Consider named workspaces if projects are hard to find and mic filtering only after reproducing noise in a call. Revisit the shell fallback under ADR-0013 only if Dux fails a required workflow. |

Roll back the file integration by restoring the previous handler and removing the binding. Roll back audio controls by reverting their Dux settings. Trials of new packages still need a defined end and success criterion. Verify that undocking restores the laptop panel before accepting automatic panel shutoff.

## Context and decision drivers

- Before the changes on 2026-12-30 the Niri laptop had no video player, no image viewer and no automatic mount for USB disks ([task table](../../reference/desktop-apps.md#can-niri-do-the-task-evidence-on-2026-12-30)). The owner asked on 2026-12-30 which tools of the other setups are worth taking, and whether any should replace ours.
- Evidence: six readers listed the software of 52 public setups on 2026-12-30: the 53 of [ADR-0096](0096-setup-ratings.yaml) without two that are tools and not setups, plus dc0d32. A count means "named in the files of that many setups". It is an upper bound, it was not checked line by line, and nothing was run. The [counts](../../research/ideas-from-public-configs.md#counted-in-full-2026-12-30) are on the research page.
- Driver: a tool needs a real job here and one installer. How often others use it only ranks the candidates.

## Options and rationale

| Option | Relevant benefit | Limitation / cost / risk | Disposition |
| --- | --- | --- | --- |
| Keep what we have | Nothing to maintain | Video and images open in the browser; USB disks are mounted by hand | Rejected for the five tools above |
| Take the tools in stages | Covers media and network diagnosis, then removable disks if a gap remains | `udiskie` would add a background service that uses the existing notification provider | Proposed |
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
| Dux (2, both on Niri, as DankMaterialShell) | waybar (21), Noctalia (9, at least three of them on Niri) | More common, not shown to be better. The owner chose Dux on 2026-12-30 (ADR-0013) |

Not taken, although common: `direnv` (37) and `comma`, both refused before; `zathura` (13), because Brave opens PDFs; virt-manager (22) and `jujutsu` (12), no job named; `restic` and `rclone`, because the backup is Kopia and outside this sprint; `cliphist` (12), because Vicinae keeps the clipboard history.

**Pinning a screenshot:** no setup has a tool for it. `grim` with `slurp` (25) and an annotator (`swappy` 12, `satty` 7) is the usual set, and none of them pins. Flameshot is named in 3. This stays open in ADR-0057.

## Consequences

- Benefits: media playback and network diagnosis have declared tools. The file and sound proposals address specific daily workflows.
- Costs: an additional graphical file manager if the trial succeeds and a background service only if the USB trial is needed.
- Obligations: each trial gets its job, end date and success written down first, and is removed on day 14 unless the answer is a clear yes.

## Open questions and revisit triggers

- After the trials, do `imv` and `mpv` meet their needs well enough to keep? Does the owner accept the order?
- Owner: after testing the file manager, is there still a weekly need for tray eject or automount?
- Revisit when the shell choice is opened again: a shell such as Noctalia may bring its own notices for disks and battery.
