---
documentation:
  schema_version: 1
  id: T-0105
  kind: ticket
  status: open
  summary: "Every open question for the owner in one list, with the recommended answer"
  relations:
    related: [T-0078, T-0082, T-0101, T-0103, T-0104]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0105: Questions for the owner

Status: open. Collected on 2026-12-30, because the owner wants to answer them together. "Agreed" is enough for a row where you take the recommendation. The linked record keeps the reasons; an answer goes there, and the row leaves this list.

## First: these protect data or the laptop

| # | Question | Recommended | Why | Record |
| --- | --- | --- | --- | --- |
| 1 | Which two disks hold the backups? | Name one now, the second later | No backup of this laptop is recorded | [T-0080](../T-0080-backup-and-restore-proof/ticket.md) |
| 2 | Is this laptop the computer that updates the pinned versions? | Yes, with `sys-update --upgrade` | Otherwise nobody does after GNOME, and security updates stop | [T-0101](../T-0101-replace-gnome-with-niri/ticket.md) |
| 3 | Three tries before the earlier system starts? | Yes | Each try asks for the disk passphrase; switching off there counts as a try | [T-0103](../T-0103-niri-boot-recovery/ticket.md) |
| 4 | Where may the hash of the repair-shell password lie? | Nowhere yet: use the installer USB for repairs | The boot partition is not encrypted, so a thief could copy the hash | T-0103 |
| 5 | Let TRIM through the encrypted disk? | Yes, after a trial | The weekly trim does nothing today. It shows which blocks are free | [ADR-0072](../../../architecture/decisions/0072-luks-trim-on-encrypted-disks.md) |

## Size of the repository

| # | Question | Recommended | Lines | Record |
| --- | --- | --- | ---: | --- |
| 6 | Is the Windows `bootstrap.ps1` still needed, or is a written guide enough? | A guide, if you set up WSL less than once a year | 9,070 | [T-0104](../T-0104-smaller-repository/ticket.md) |
| 7 | May the archive leave `main` after a Git tag? | Yes | 9,900 to 16,000 | T-0104 |
| 8 | Does anybody use the menu for choosing programs? | Remove it if nobody does | about 4,450 | T-0101, question 6 |
| 9 | May the browser userscripts move to a repository of their own? | Yes | 1,937 | T-0104 |
| 10 | May repeated tests become one table each, when every planted fault is still caught? | Yes, `detect-host.bats` first | about 3,000 | T-0104 |
| 11 | Is Neovim still planned? | If not, its plan and key table go | 2,200 | T-0104 |
| 12 | Must another Linux desktop work when GNOME is gone? | No, until such a computer exists | with GNOME | T-0101, question 4 |

## Daily use of Niri

| # | Question | Recommended | Record |
| --- | --- | --- | --- |
| 13 | Which of these do you use every week: Firefox, Vesktop, LocalSend, 1Password CLI? | Only those | [T-0082](../T-0082-niri-laptop-missing-tools/ticket.md) |
| 14 | Do you miss a remapped key (`keyd`)? | Leave it off until you do | T-0082 |
| 15 | Is the timezone Europe/London right? | – | T-0082 |
| 16 | Which jobs do you have: Signal, Thunderbird, Spotify, KDE Connect, `git-lfs`, Ollama, `cloudflared`? | None without a job | [ideas page](../../../research/ideas-from-public-configs.md) |
| 17 | Are USB disks used every week? | Then try `udiskie` | [ADR-0098](../../../architecture/decisions/0098-tools-taken-from-other-public-setups.md) |
| 18 | Which printer and scanner, connected how? | – | [ADR-0100](../../../architecture/decisions/0100-printing-and-scanning.md) |
| 19 | Dux first and Noctalia second: still right? | Yes. Dux fits the lock and idle programs you have | [ADR-0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md) |
| 20 | Does the same key switch between two windows of one app? | Yes | [T-0031](../T-0031-compositor-neutral-window-actions/ticket.md) |
| 21 | Do the 14 days of normal use count on Niri? | Yes | T-0101 |

## Other computers

| # | Question | Recommended | Record |
| --- | --- | --- | --- |
| 22 | May WSL become a normal computer of the flake? | Yes, tried on an exported copy | [ADR-0092](../../../architecture/decisions/0092-nixos-system-configuration-owner.md) |
| 23 | Touch ID for `sudo` on the Mac? | Yes; nine of the setups with a Mac do | [T-0046](../T-0046-macos-first-run-readiness/ticket.md) |
| 24 | May the setup install Homebrew on a Mac by itself? | Not yet: it now stops early and says what to do | T-0046 |
| 25 | May CI build the Mac system on a hosted Mac? | Yes, at the next push | T-0046 |
| 26 | Is the Mac ever used privately? | Only then KeePassXC, Telegram and Syncthing | ADR-0023, ADR-0033 |
| 27 | `git pull` only when nothing has to be merged? | Yes | [T-0087](../T-0087-small-git-and-prompt-defects/ticket.md) |

## Records to accept

Each needs your own words, "accepted" is enough: ADR-0098 (tools), ADR-0099 (power), ADR-0100 (printing), ADR-0041 (login), ADR-0081 (what starts at login), ADR-0078 (one owner per command). The older questions are in [T-0078](../T-0078-adr-review/ticket.md).
