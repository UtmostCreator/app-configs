---
documentation:
  schema_version: 1
  id: TPL-0040
  kind: index
  status: active
  summary: "Every open ticket on 2026-12-30: status, what is left, the questions for the owner and each open issue"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Status of every open ticket

This snapshot covers 43 tickets reviewed on **2026-12-30**. Counts below refer to that date. See the [work index](index.md) for current priorities and closures.

It lists 346 open issues: 86 for you to decide, 75 to check at the laptop, 53 on another computer, 46 for an agent, 85 for later and 1 for nobody.

Decision records have [their own page](adr-status.md).

## Status

Statuses: 23 `open`, 8 `blocked`, 6 `pending_review`, 3 `in_progress`, 3 `proposed`. A changed status shows the old one in brackets.

| Ticket | Status | Area | Open issues | What is left first |
| --- | --- | --- | ---: | --- |
| [T-0029: NixOS system ownership via nixosConfigurations (feature)](active/T-0029-nixos-system-ownership/ticket.md) | `in_progress` | architecture | 10 | WSL: the push, the trial on a copy (T5, T6), your yes for the real move (T7), then the clean-up (T8) |
| [T-0031: Compositor-neutral window actions (refactor)](active/T-0031-compositor-neutral-window-actions/ticket.md) | `open` (was `blocked`) | niri | 6 | Press every window key on the laptop, with both keyboard layouts |
| [T-0032: Prove the Niri installation and trial session](active/T-0032-niri-trial-session/ticket.md) | `open` (was `blocked`) | niri | 15 | Reject failed partition scans before erasing. Laptop checks remain open. |
| [T-0036: WSL open/BROWSER in zsh and the bash fallback (bug)](active/T-0036-wsl-open-zsh-bash/ticket.md) | `pending_review` | wsl | 2 | See `open` and `BROWSER` work once on the WSL computer |
| [T-0040: Real WSL2 host acceptance pass (human verification)](active/T-0040-wsl-real-host-pass/ticket.md) | `blocked` | wsl | 7 | Needs a person at the Windows computer, after the WSL trial |
| [T-0046: macOS first-run readiness: blockers, fixes and a real-Mac verification order (bug)](active/T-0046-macos-first-run-readiness/ticket.md) | `blocked` | macos | 10 | Needs a real Mac: first run, permissions and rollback |
| [T-0048: Cross-OS settings inventory, baseline and per-host overrides (feature)](active/T-0048-cross-os-settings/ticket.md) | `open` | architecture | 9 | The list of Niri settings, and your choice of the common values |
| [T-0055: Windows safe settings: snapshot first, profiles, telemetry, NVIDIA (feature)](active/T-0055-windows-safe-settings/ticket.md) | `blocked` (was `open`) | other | 6 | Your choice: what happens to the Windows settings when `bootstrap.ps1` goes |
| [T-0059: OpenCode OTel plugin: verify against a live session, redact at the source (bug)](active/T-0059-opencode-otel-plugin-verification/ticket.md) | `blocked` (was `open`) | tools | 5 | Your choice: keep or drop the OpenCode tracing plugin. It can pass on private error text |
| [T-0060: GitHub date userscript blocks modifier and middle clicks on timestamps (bug)](active/T-0060-github-date-userscript-modifier-clicks/ticket.md) | `pending_review` | tools | 1 | Try the new script once in the browser |
| [T-0064: Protect the integrated Niri session from runaway developer workloads](active/T-0064-niri-workload-isolation/ticket.md) | `open` (was `blocked`) | niri | 10 | Find what filled the terminal tab that was stopped on 2026-12-30; a sustained work session |
| [T-0066: Adopt Btrfs for NixOS/Niri storage](active/T-0066-btrfs-niri-storage/ticket.md) | `blocked` | niri | 11 | A restore from an independent backup, and your yes to the missed speed limits |
| [T-0069: T-0069 Desktop memory-pressure monitor](active/T-0069-memory-pressure-monitor/ticket.md) | `pending_review` | tools | 6 | Read the results of the seven-day trial on the main Linux PC |
| [T-0075: Declarative Niri clipboard sanitisation](active/T-0075-clipboard-sanitisation/ticket.md) | `in_progress` | niri | 4 | Owner confirmed cleanup on 2026-12-31. Verify that history receives only clean links. |
| [T-0076: Stop heavy developer jobs from freezing the desktop and AI sessions](active/T-0076-heavy-job-isolation/ticket.md) | `open` | tools | 8 | Measure a heavy job on a daily computer; find the unstable Herdr part of the guest test |
| [T-0078: Review every decision record](active/T-0078-adr-review/ticket.md) | `pending_review` | architecture | 9 | Your answers to batch 1, and the NVIDIA version on this laptop |
| [T-0079: Stop clean-up from deleting safe rollback versions](active/T-0079-safe-rollback-generations/ticket.md) | `open` (was `blocked`) | niri | 3 | Confirm the record file, and the old timer on the GNOME computer |
| [T-0080: Set up backups and prove a restore](active/T-0080-backup-and-restore-proof/ticket.md) | `open` | backup | 11 | A backup on the Kingston SSD, restored without the original disk |
| [T-0081: Review Nix trust, caches and version pins](active/T-0081-nix-trust-caches-and-pins/ticket.md) | `open` (was `proposed`) | architecture | 10 | Remove an old entry on the main Linux PC; a review date for the pins |
| [T-0082: Add the tools and services the Niri laptop lacks](active/T-0082-niri-laptop-missing-tools/ticket.md) | `open` | niri | 14 | Install the new system: `sys-update --apply`, restart, then the checks |
| [T-0083: Fix unreachable pages and weak documentation checks](archive/2026/T-0083-documentation-checks/ticket.md) | `closed` on 2026-12-31 | docs | 4 | ADR-0047 moves confirmed. RestSift availability is tracked in T-0078. |
| [T-0084: Start only the apps and services that need it](active/T-0084-startup-apps-and-services/ticket.md) | `proposed` | architecture | 4 | Your yes to the start rules in ADR-0081 |
| [T-0085: Test and choose the remaining everyday tools](active/T-0085-everyday-tool-choices/ticket.md) | `open` (was `proposed`) | tools | 8 | Try Satty and Beekeeper once on the laptop |
| [T-0086: Give each command one installer](active/T-0086-one-installer-per-command/ticket.md) | `proposed` | architecture | 5 | Your yes to ADR-0078, then a small warning check |
| [T-0087: Fix the Git pull setting and the failing prompt test](active/T-0087-small-git-and-prompt-defects/ticket.md) | `pending_review` | tools | 2 | Run `git up` once on the laptop with the new setting |
| [T-0088: Bring every command output to one format](active/T-0088-output-standard/ticket.md) | `blocked` | tools | 14 | Your yes to five remaining texts |
| [T-0089: Drop what is not used](active/T-0089-discard-review/ticket.md) | `blocked` | tools | 9 | The clean-up on the main Linux PC, which can go together with GNOME |
| [T-0090: Build `sys-backup`](active/T-0090-sys-backup/ticket.md) | `open` (was `in_progress`) | backup | 11 | Filter and worktree query failures now stop the project check in source. The choice of backup command remains open. |
| [T-0093: Small follow-ups after the NixOS-WSL setup](active/T-0093-wsl-follow-ups/ticket.md) | `open` | wsl | 7 | Two small choices, and a look at the WSL computer |
| [T-0094: Messages that are still wrong or incomplete](active/T-0094-output-findings/ticket.md) | `open` | tools | 19 | Your choice of the rows to repair |
| [T-0095: Left over from the test review](active/T-0095-test-review/ticket.md) | `open` | tests | 6 | Decide R11, R14 and R15. Disposable disk checks passed. Persistent coverage remains open. |
| [T-0096: Choices left over from the fault search](active/T-0096-critical-script-faults/ticket.md) | `open` | backup | 14 | Your yes to the rest of the table, first the shared lock for install and update |
| [T-0097: Does it safely set up, update and repair a real computer?](active/T-0097-real-computer-acceptance/ticket.md) | `in_progress` (was `open`) | niri | 11 | Update, restart, rollback, restore and 14 days of normal use on the laptop |
| [T-0098: Do the tests of the most repaired scripts find real faults?](active/T-0098-most-repaired-scripts-review/ticket.md) | `open` | tests | 5 | Rollback without jq can replace a valid file with a truncated copy. |
| [T-0099: In which order do we refactor this repository?](active/T-0099-refactor-order/ticket.md) | `blocked` (was `open`) | architecture | 10 | Waits until the finish line in T-0097 is reached |
| [T-0100: Which tests are useless, and which can the code make unnecessary?](active/T-0100-test-necessity-review/ticket.md) | `open` | tests | 5 | All 144 suites reviewed twice. Two suites await the private setup repair. |
| [T-0101: How do we replace the GNOME system by Niri without losing anything?](active/T-0101-replace-gnome-with-niri/ticket.md) | `in_progress` (was `open`) | niri | 8 | Backup proof, a real upgrade and rollback, 14 days; then your yes to remove GNOME |
| [T-0102: Show what was written after an installer USB is made](active/T-0102-usb-write-summary/ticket.md) | `open` | niri | 3 | Reject failed disk identification before writing. |
| [T-0103: Recover the Niri laptop from a system that does not start](active/T-0103-niri-boot-recovery/ticket.md) | `open` | niri | 6 | See the fallback on the laptop, and test the rescue USB |
| [T-0104: Which large parts can go, and how do we avoid regressions?](active/T-0104-smaller-repository/ticket.md) | `open` | architecture | 8 | The approved removals. You put them last in the order |
| [T-0105: Questions for the owner](archive/2026/T-0105-owner-questions/ticket.md) | `closed` (2026-12-31) | niri | 14 | All 33 questions answered. T-0082 tracks checks and T-0078 tracks decisions. |
| [T-0106: Which user setup steps on Niri to automate, and which to leave](active/T-0106-niri-user-setup-automation/ticket.md) | `open` | niri | 8 | See the first login on the laptop; shorten the VS Code list |
| T-0107: Choose one tool for each desktop job (not in Git yet) | `open` (its own file still says `proposed`) | tools | 8 | Install and try the chosen apps; your yes to tables 3 to 5 |

## Questions for you

94 questions in 37 tickets. What you answered in [T-0105](archive/2026/T-0105-owner-questions/ticket.md) is left out. "Agreed" is enough where you take the recommendation.

| Ticket | Question | Recommended |
| --- | --- | --- |
| T-0029 | Shall bootstrap.ps1 still learn to apply the flake (Phase 5 step 1), or does the short guide replace it at once? | Go straight to the guide. It avoids new code and tests in a script of 2,262 lines that you already chose to remove. Remove the old script only after one new WSL was set up by the guide. |
| T-0029 | Shall sudo in WSL ask for a password after the move? | Yes, as a separate change after the move, and only after checking that the user has a password. This can wait until T7 is done. |
| T-0032 | Does Veila stay as the lock screen for good, with swaylock only as the way back? | Yes, if it works for 14 days of normal use. Password, suspend, lid and unplugging the Dell worked today. Until then keep swaylock installed. |
| T-0032 | Must the taskbar be able to hide a window and bring it back? The ticket still lists this as a must-have. | No. Niri has no minimise, and on 2026-12-04 you chose not to imitate it for the app keys. Dropping it closes one failed must-have. |
| T-0032 | The ticket still asks for a frozen ext4 installation kit for the Kingston. May this milestone be dropped now that Btrfs Niri runs on the laptop? | Yes. Keep one tested rescue USB that matches the installed Btrfs system, and keep the old ext4 kit only while an ext4 installation exists. |
| T-0036 | May the fish trial end now, with fish as the final shell and zsh kept only as it is? | Yes. You use fish on every Linux system, and it ends the open-ended zsh parity work. The Mac keeps zsh as its login shell. |
| T-0040 | Will you use Docker and Tailscale inside or through WSL at all? | If not, drop H01 and H02 as checks. Docker is off there now, and nothing else depends on them. |
| T-0046 | May the LiteLLM login agent leave the repository, since its start script does not exist? | Yes. Remove the plist; bring it back only together with its script. |
| T-0046 | If you decline the default-browser question of macOS, should the whole activation fail? | No. Warn and continue, and set a handler only when it differs. |
| T-0046 | Should fish become the login shell on the Mac? | No. Keep zsh; fish is installed and can be started by the terminal. |
| T-0048 | May this ticket shrink to one read-only Niri inventory and a short comparison, without an override system or apply command? | Yes. Nix, chezmoi and Home Manager already hold values per computer; no fault shows a need for more. |
| T-0048 | Should touchpad scrolling on Niri be natural (as now) or not (as on your Mac)? | Match the Mac if you use both; it is one line in config.kdl. |
| T-0048 | Is locking after 5 minutes and screen off after 10 right for Niri? | Keep it. It locks earlier than your old proposal, which is safer. |
| T-0048 | Should the Mac show a 24-hour clock, as the repository declares, and should JSON open in the editor? | Yes to both, unless your employer manages these settings. |
| T-0055 | bootstrap.ps1 goes. Should the Windows settings, telemetry and NVIDIA steps go too, or get a script of their own? | Drop the automation and keep a short manual checklist. The settings change rarely, and no fault shows a need for the script. |
| T-0055 | If you keep it: may machine-wide telemetry change only through -MachineWide, and must the NVIDIA step refuse managed PCs? (From T-0078, not answered in T-0105.) | Yes to both. The question disappears if you drop the automation. |
| T-0059 | Do you use the traces of OpenCode (Phoenix or Langfuse)? If not, may the plugin and its test go? | Drop it. No collector listens on this laptop, opencode is only optional, and the plugin can pass on private error text. Git keeps it. |
| T-0064 | Should a VS Code window group get a memory limit of its own? | Not a hard limit yet: it would close every VS Code window. Run heavy work in a Ghostty tab or through heavy-run, and decide after one measured working week. |
| T-0064 | May the limit of a Ghostty tab change, after systemd-oomd killed a tab with 144 processes on 2026-12-30? | First find what ran there and move such jobs to heavy-run. Change the 40%/50% values only if a normal AI session is killed again. |
| T-0066 | Do you accept that Btrfs missed the proposed speed limits in the virtual machine (item 8 AC2, AC3, AC5)? | Yes, for this laptop, because it already runs on Btrfs and the space and file-recovery benefits passed. Open it again if daily work feels slow. |
| T-0066 | Do you accept the running rules: seven daily and four weekly snapshots of /home, warnings at 80% and 90% used, and a monthly check? | Yes. They are active on the laptop and passed in a guest. |
| T-0066 | After the 14 days and a proven restore, may Btrfs become the only Niri layout and ext4 be retired? | Yes, once you confirm that the old Kingston installation is no longer needed as an ext4 system. |
| T-0069 | May the warn-only monitor be switched on for seven days on the Niri laptop, once the GNOME trial has been reviewed? | Yes. It only warns, the guest test passed, and Niri is the system that stays. Today's tab kill is a real case that it should report. |
| T-0075 | Do you still want copied text to be cleaned automatically of ChatGPT anchors and tracking parameters? | **Answered 2026-12-31.** Remove ChatGPT tracking before history saves the link. Check the separate Mermaid cases too. |
| T-0075 | Is Vicinae the final owner of the clipboard history on Niri? | Yes. It runs, Alt+V opens it and the history in Dux is switched off. A yes closes gap G06. |
| T-0076 | Do heat or fan noise need a target during heavy work? | No. The findings say the reported reading was below the CPU's published limit. Judge by whether the desktop stays responsive, and use the power-saver profile when noise disturbs you. |
| T-0076 | Who moves restsift to heavy-run, and should advanced-gym share one lock with it? | One small ticket in each repository. Keep the stricter Gradle guard of advanced-gym, and only add a shared lock. |
| T-0078 | ADR-0089: this laptop already runs NVIDIA 620.85.02, the version you hold back on the GNOME PC. Go back to an accepted version here, or accept the risk? | **Answered 2026-12-31:** pin 620.73.04. The repository now does; until the update is applied, start the plain entry for work with real data. |
| T-0078 | Do you accept batch 1 (the records that describe what is already installed)? | Yes for all rows except ADR-0081 and ADR-0098, which are not ready. A yes changes records only. |
| T-0078 | ADR-0082: do you confirm the questions that agents already ask before a new tool or ticket? | Yes; they can change later. |
| T-0078 | ADR-0069: keep the memory monitor and its alert values after the seven-day trial on the main PC? | Look at its log first. Keep it only if the alerts were useful, and do not add it to Niri before the finish line. |
| T-0078 | ADR-0038: drop the route that prepares an SSD attached to the running PC? | Yes. The live USB route works, and the installer refuses extra disks on purpose. |
| T-0078 | Do you confirm the three label changes (0045 superseded, 0053 trial, 0043 decided-unverified)? | Yes. |
| T-0079 | Is ~/.config/app-configs/keep-generations the right place and format for versions you verified (kind, number, 'verified' or 'protected', store path, note)? | Yes. Pruning refuses to work without it, and the store path stops a number from meaning another version. |
| T-0079 | Will the GNOME computer still be used, or may its timer stay masked until GNOME is removed? | If you still use it, run 'sudo sys-setup --apply' there once. If not, keep the mask and drop this check when GNOME goes. |
| T-0080 | Is the Kingston SSD 'Storage' a different disk from the old Kingston that holds the first Niri installation? | Check model, size and contents before setup. If it is the old Niri disk, say first that this installation may go. |
| T-0080 | Which disk will hold the second copy, and in which other building? | A second encrypted disk outside your home, as ADR-0086 proposes. You already said it comes later; name it before the old disk or GNOME is erased. |
| T-0080 | May Kopia keep its default history, which deletes older backups? | Not yet. Keep every version, as the script does now, and decide after the first proven restore. |
| T-0080 | Should a backup stop when a folder beside the plan cannot be read? | No. Keep the warning; the selected folders are still saved. |
| T-0081 | Is a monthly review right for GitHub Actions, the Nix installer, the WSL image and the fixed flake inputs? | Yes. The agent prepares each change and you approve it. A security warning is handled at once. |
| T-0081 | Should the system follow nixos-unstable, which waits for the boot and install tests, in place of nixpkgs-unstable? | Yes, after every host was evaluated with it. sys-update writes the lock. |
| T-0081 | May the two extra caches (nix-community, Garnix) go without measuring, because only the build-only pilot host uses them? | Yes. Remove them with the pilot host when GNOME goes; no computer in use loses anything that was measured. |
| T-0082 | May LocalSend receive files on this laptop (open port 53317)? | No for now. It can already send. Open the port only when you really need to receive. |
| T-0082 | Do you accept ADR-0084: lnav installed for deep log reading, and lazyjournal as a 14-day trial? | **Answered 2026-12-31:** lnav on demand, not installed: `journalctl -b -o json --no-pager \| nix run nixpkgs#lnav -- -q`. No lazyjournal trial now. |
| T-0082 | Is the missing brightness control for the external monitor acceptable? | Yes, use the buttons on the monitor. Add ddcutil only if this bothers you every week. |
| T-0083 | C13 only moves text between pages and changes no behaviour. Drop the moves that wait (0041, 0048, 0049, 0071) and close the ticket after ADR-0047? | Yes. Move those parts when somebody edits the records anyway. |
| T-0083 | Should RestSift (res) be installed on the Niri laptop, so that the documentation and structure checks run here? | Yes if this laptop becomes the main computer, from its own pinned source. Until then the check must be reported as BLOCKED here. |
| T-0084 | Do you accept the start rules of ADR-0081 (one owner for each item; start only input, session, protection and what must answer at any moment)? | Yes. The Niri laptop follows most of it already. |
| T-0084 | Do you still use OpenClaw, the Codebase Memory page and Claude remote control on the old desktop? | If not, do not carry them to Niri; they go with GNOME. This removes four of the seven questions. |
| T-0084 | Should Telegram or Vesktop start at login? | No. |
| T-0084 | Is a daily check for new Claude and Codex versions enough on the computers that still check every hour? | No change is needed: on Niri and WSL both now come with the system update. |
| T-0085 | Do you want Herdr at all? It was started on 2026-12-20 and has no recorded session, while other trials are running. | **Answered 2026-12-31:** yes. The trial is ended and Herdr stays in the personal setup. |
| T-0085 | May the test of the Nix package finder (ADR-0065, with Comma) be dropped? | Yes. `nix run` and the search page are enough, and nix-index was removed as unused. |
| T-0085 | Do you need file transfer to a cloud? | None until you name a provider. This closes the row. |
| T-0085 | Do you accept the tool numbers: weekly use, a 14-day trial, at most two trials at once, and a review every three months? | Yes. Note that three trials (yazi, mpv, imv) run now, without counting Herdr. |
| T-0085 | Should Beekeeper and IINA be added on the Mac now, or when you next need them there? Your answer 13 said no more default apps. | When you next use the Mac for that job. |
| T-0085 | Does your employer allow KeePassXC or Bitwarden on the work PC? | Ask them. If yes, install it by hand; the repository does nothing. |
| T-0086 | Do you accept ADR-0078: each command has one installer, a short list of allowed duplicates, and a warning only? | Yes. It removes nothing. |
| T-0086 | Declare or remove the hand-installed packages on the old desktop (gcc, gnumake, gnupg, sqlite, yamllint, google-cloud-sdk, libxml2, maestro, miller)? | Do nothing there, because GNOME goes. Name only those that you miss on Niri. |
| T-0088 | May the 5 remaining P0 texts change as in the 'Better' column of books.md (numbers 5, 7, 11, 12 and 18)? | Yes, in one batch after you saw the samples. Number 12 also needs code that reads the bad-block count. |
| T-0088 | Do you confirm the six status words, rules 1 to 11, the notification text and the exceptions in ADR-0083? | Yes. They are already in use. Keep PASS where tests and programs match it. |
| T-0088 | Should saved reports, such as Summary.txt on the Niri laptop, start with the conclusion? | Yes; in a terminal the result stays last. |
| T-0088 | After the 5 P0 texts, should this ticket stop, with every other output changed only when somebody edits that command anyway? | Yes. ADR-0083 already says there is no large rewrite, and it fits the finish line. Then this ticket can close. |
| T-0089 | R6: may the DeepSeek leftovers on the main Linux PC go together with GNOME, instead of a separate clean-up? | Yes. This laptop showed none of the four paths checked. Close R6 here and add one line to T-0101. If you keep that disk, use the list in T-0056. |
| T-0089 | May agents merge finished work without your request? | No: only on your request, said once in project.md. Change the shared text through Glyphbrace, not by hand. |
| T-0089 | Should the Glyphbrace install record be in Git? | **Answered 2026-12-31:** yes. Installed again from the newest build; `.glyphbrace/installed/` is no longer ignored, skills and agents stay out of Git. Not committed yet. |
| T-0089 | May `.claude/rules/project.md` be shortened, keeping every safety and incident rule? | Yes, but after the finish line, as a separate reviewed change. |
| T-0090 | Should backup, check and restore move into sys-backup, or may the interim script ops/kopia/kopia-backup.py stay as the backup tool? | Keep the interim script and leave sys-backup as the read-only report. It already ran a real backup and restore, and building it again adds code during the freeze. |
| T-0090 | Must the project check find tags that exist only on this computer, although that needs contact with the server? | No. Drop that case: a commit that only a tag holds is already found, and the backup keeps the tags. |
| T-0090 | Do the corrected example outputs 2, 3, 4, 7 and 8 in output.md look right to you? | Do not spend time on it unless you want the new sys-backup. Close output.md if the interim script stays. |
| T-0093 | O3: shall ops/hooks/pre-push.sh lose SKIP_HOOKS=1? | Yes, remove it. The installed hooks refuse it already, so it only lets somebody skip the secret scan when the script is started by hand. |
| T-0093 | U07: how should Claude Code and Codex reach linux-cli? | From Nix, as on Niri and WSL, and only when such a computer is really used. Drop the planned install script. On a work computer, check the employer's rules first. |
| T-0094 | Which rows may be repaired? | N1, N2, N11, N14 and N15, because they give wrong advice or a wrong result when an update fails. Leave the wording rows until somebody edits that command. |
| T-0094 | May the wording rows N5, N8, N19, N20, N24, N25 and N26 move into T-0088, so this ticket can close? | Yes. One ticket for output text is enough. |
| T-0095 | May a commit title use the breaking-change mark, such as 'feat!: ...' (R11)? | Yes. It is one small change in the pattern of ops/hooks/commit-msg.sh, and T-0096 lists two breaking commits that nobody could mark. |
| T-0095 | If the agent rows are not shown in Claude Code 2.1.347, may the script and its 38 tests go (R14)? | Look at the agent panel once. Keep both if the rows show, remove both if not. |
| T-0095 | Should a stopped 'sys-update --allow-dirty' put your own flake.lock edits back (R15)? | Leave it. The message names the copy, and the Niri laptop does not use this option. |
| T-0095 | Do you accept the new messages for R7 to R10? They replace false or missing ones, such as 'not signed in' for a login file that cannot be read. | Yes. |
| T-0096 | Should 'sys-install' refuse while an update runs (C6)? | Yes. Reuse the existing lock in ops/lib/state-lock.sh. |
| T-0096 | Is it worth repairing C5 (rollback after a failed update) in the old update path? | Only if the main PC or WSL keeps it for months. |
| T-0096 | Do you agree with the recommended column for the rows that are left (C6, C10, C20, C22, C52 to C57)? | Yes, in one answer. First C6 (install and update must not run at once) and C22 (Niri). Only document C52 to C57. |
| T-0097 | From which day do the 14 days of normal use count? | **Answered 2026-12-31:** not yet. They start on a day you name, when the system is fully set up and the days are quiet. Testing a half-finished set-up proves nothing. |
| T-0098 | Fault 17: which text should readiness show for another time zone? | Show the zone as information and never ask for a rebuild because of it. Your own zone stays Europe/London (T-0105 answer 15). |
| T-0098 | The 15 duplicate tests were kept. May they go when another test catches the same planted fault? | Yes, one at a time under T-0100, with that proof. |
| T-0099 | Is it enough when a rule checks only what is really built, and not parts that no computer uses? | Yes for Home Manager settings. But keep the text check until T-0104 row 8 has a replacement that catches the same planted faults. |
| T-0099 | Are the goals of 10,000 shell lines, 20,000 code lines and 15,000 test lines still right? | No. T-0104 measured that about 25% less is reachable. Use that one goal and drop these numbers. |
| T-0100 | Must every Bats file still get two separate reviews, now that T-0104 plans the large removals? | No. Review only the files that stay after those removals, and use two reviews only where a test would be deleted. That keeps the protection and cuts most of the work. |
| T-0101 | Does the computer that has GNOME also get Niri, and when? | Yes, but only after this laptop passed the 14 days and a restore from an independent backup worked. |
| T-0105 | Do you accept ADR-0099 (laptop power), ADR-0100 (printing) and ADR-0041 (login screen)? | Battery thresholds and printing settled on December 31. Login remains in trial. |
| T-0105 | Neovim stays. Do the long plan and the key tables (docs/plans/nvim-defaults.md, docs/reference/nvim/) still go, as in answer 11? | Remove the plan and the translation tables, and keep the one-page cheatsheet. Git keeps the rest. |
| T-0106 | Is the new text of `sys-readiness` right? Example: `WARN User setup, required and still open: dotfiles. Run: niri-setup` | Yes. It names what was checked and keeps required and optional apart. |
| T-0107 | Do you agree with tables 3, 4 and 5 (the tools already in use, what is not installed until needed, and macOS and Windows)? | Yes. Most rows describe what is installed, and table 4 installs nothing. |
| T-0107 | Three trials run now, the rule says two. Allow it once, or keep mpv without a trial? | Keep mpv without a trial, because there is no other video player here. Then only yazi and imv are trials. |
| T-0107 | macOS: does Sequel Ace go when Beekeeper Studio is there? | Yes, but only after Beekeeper did the real work once on the Mac. |

## Safety findings on 2026-12-31

These three P0 findings came from disposable tests after the December 30 count. No physical disk was changed.

- [T-0102](active/T-0102-usb-write-summary/ticket.md#failed-identity-query-on-2026-12-31). A failed disk identity query can still return a plausible USB target. Resolve this before writing an installer.
- [T-0032](active/T-0032-niri-trial-session/ticket.md#failed-partition-scan-on-2026-12-31). The installer can begin erasing after a failed partition scan. Require a successful scan before the first write.
- [T-0098](active/T-0098-most-repaired-scripts-review/ticket.md#rollback-without-jq-on-2026-12-31). Without `jq`, standalone rollback can install truncated JSON over working files. Keep the active files if validation cannot run.

## Open issues of each ticket

P0 protects data or the laptop; P3 can wait longest.

| Ticket | Priority | Open issue | Who |
| --- | --- | --- | --- |
| T-0029 | P1 | WSL code T3 and T4 is not on GitHub, so its Windows CI job has not run and the trial cannot start. | You decide |
| T-0029 | P1 | The GitHub checks failed because the tests had no downloads. Repaired here; not proven until a push. | Agent |
| T-0029 | P1 | T5: nobody has started the new WSL system; the trial on the copy NixOS-test, with rollback and recovery shell, is open. | Another computer |
| T-0029 | P1 | T6: the way to move the real WSL while keeping its present package versions is unknown and must be tried on the copy. | Another computer |
| T-0029 | P1 | T7: the real WSL is not moved; it needs T5, T6, a real restore, a real update with rollback and a separate yes. | Later |
| T-0029 | P1 | T8: the replaced WSL parts of system-setup.sh, about 40 script and 260 test lines, must go after the move; this step is required. | Later |
| T-0029 | P1 | G25: the updater is chosen, but keeping and starting an older generation is not proven on a real system. | You, at the laptop |
| T-0029 | P2 | The plan first extends bootstrap.ps1 step 9, although the owner has chosen to replace that script with a short guide. | You decide |
| T-0029 | P3 | The GNOME computer's system is still not in the flake; this waits, and closes when GNOME is deleted. | Later |
| T-0029 | P3 | H20: the GNOME computer has no smartd or fwupd; new work for GNOME only is not allowed now. | Later |
| T-0031 | P1 | No record says that each window key was pressed on the laptop, under both the US and the Russian layout (G05). | You, at the laptop |
| T-0031 | P1 | It is not proven on the laptop that Alt+E focuses the right VS Code project among several windows (G23); two projects with the same folder name are a known limit. | You, at the laptop |
| T-0031 | P2 | Telegram and Obsidian are installed on Niri, and Vesktop is declared, but none of them has its GNOME key there. | Agent |
| T-0031 | P2 | The 20-tap test with four VS Code windows, across workspaces and monitors and with a window closed, was not run. | You, at the laptop |
| T-0031 | P3 | The GNOME part of the plan (first check a real GNOME session, replace the focus tracker, one source for all bindings) should not be done. | Later |
| T-0031 | P3 | Resizing was not measured on a scaled screen, a second monitor or in a column with several windows. | You, at the laptop |
| T-0032 | P0 | No independent backup restore is proven, although this laptop is already in use and the order wanted the backup first. | You, at the laptop |
| T-0032 | P0 | Rollback to an older system, rescue from the USB stick and a disk-only start afterwards are not proven on this laptop (G01, G13, G17, H14). | You, at the laptop |
| T-0032 | P0 | The ticket says to keep the Kingston installation, but answer 1 uses a Kingston external SSD for backups; nobody recorded whether it is the same disk. | You, at the laptop |
| T-0032 | P1 | The running system is a live test of uncommitted work: it differs from the booted system and from both saved generations. | You, at the laptop |
| T-0032 | P1 | The permanent Dux service has not been seen running; Dux still runs from the old trial unit. | You, at the laptop |
| T-0032 | P1 | Most shell and taskbar checks for Dux were not run: ten monitor reconnects, notifications with the screen off, closing windows from the dock, crash recovery and long use. | You, at the laptop |
| T-0032 | P1 | Screen sharing, hiding private windows while sharing, and screenshots with two monitors are not proven on the laptop (G11, G26). | You, at the laptop |
| T-0032 | P2 | The laptop check fails because of a terminal tab that ran out of memory. Repaired here; it needs the next update. | You, at the laptop |
| T-0032 | P2 | Sound, microphone, Bluetooth, USB stick, file dialogs, the admin password window and an offline start were not each tried on the laptop (G12, G24). | You, at the laptop |
| T-0032 | P2 | Storing a secret and reading it back after a restart was not tried (G18, H16). | You, at the laptop |
| T-0032 | P2 | The NVIDIA driver logs repeated platform power messages and one out-of-memory line; their effect is unknown. | You, at the laptop |
| T-0032 | P2 | The desktop register still names swaylock, while Veila does the locking. Another session has that page open. | Agent |
| T-0032 | P3 | Mail links open no app, and links, PDFs, folders and images were not each tried (G19). | You, at the laptop |
| T-0032 | P3 | The committed guest tests still lack the file-dialog and keyring checks (C04). | Later |
| T-0032 | P3 | The temporary installer parts and the trial marks can only go after the laptop is accepted and a rollback and a rescue have worked. | Later |
| T-0036 | P2 | Nobody has seen open and BROWSER work in zsh and bash on a real WSL computer. | Another computer |
| T-0036 | P3 | U08: the trial of fish against zsh has no end, so full zsh parity is not decided. | You decide |
| T-0040 | P1 | Daily behaviour in WSL is not seen: links, non-ASCII copy, GitHub login, Git editor, VS Code, first nvim start and login message. | Another computer |
| T-0040 | P1 | A recorded sys-update --apply with snapshots before and after is missing on the WSL computer. | Another computer |
| T-0040 | P1 | I01: a clean WSL install from a named current commit, with a second run that changes nothing, is not recorded. | Another computer |
| T-0040 | P2 | All 14 checklist steps are unticked, although several ran on the real computer on 2026-12-24; the list does not show what is really left. | Agent |
| T-0040 | P2 | H01 and H02: no container and no tailnet address was tried from WSL; Docker is off there by choice. | Another computer |
| T-0040 | P2 | H03, H06 and H07 on Windows are open: one commit and push with hooks, the Claude status line, and one recorded winget import. | Another computer |
| T-0040 | P2 | The checklist tests the old setup with bootstrap.ps1, which the flake move and the guide will replace, so checks would be done twice. | Agent |
| T-0046 | P1 | The setup never ran on a real Mac: verification steps 1 to 10, AC-D, the /etc conflicts, launchd, Gatekeeper and rollback have no result. | Another computer |
| T-0046 | P1 | A CI job that builds the Mac system is written. It has not run; it needs a push. | Another computer |
| T-0046 | P1 | The LiteLLM login agent runs a script that nobody provides and restarts for ever; it is still deployed to every Mac. | You decide |
| T-0046 | P2 | Touch ID for `sudo` is declared now. Nobody has tried it, or the password beside it, on a Mac. | Another computer |
| T-0046 | P2 | No repository file creates the log folders of the LiteLLM and Codebase Memory agents, and nothing documents how to check or unload them (AC-F). | Another computer |
| T-0046 | P2 | The default-browser step sets every handler at each switch and stops activation when duti fails; whether a declined question should stop it is undecided. | You decide |
| T-0046 | P2 | Karabiner uses the left Cmd key, while the keyboard page and its descriptions say right Cmd. The intended key is not confirmed. | Another computer |
| T-0046 | P2 | No page sorts the Mac settings into managed, owner-configurable, observe-only and unsupported (AC-A), although the inventoried Mac is managed by an employer. | Later |
| T-0046 | P2 | Five checks moved from closed tickets are open: native build, update lock recovery, old Bash dry runs, push scan stop and the Cmd key. | Another computer |
| T-0046 | P3 | The Homebrew docker-compose and its comment are probably unnecessary, because Home Manager's docker brings compose. | Another computer |
| T-0048 | P2 | The NixOS inventory is missing (AC-3, gap U10). The table still names GNOME as its source, but Niri replaces GNOME. | Later |
| T-0048 | P2 | Niri differs from your earlier wish: touchpad natural scrolling is on, while the Mac and the proposal have it off. | You decide |
| T-0048 | P2 | No real run of the Windows taskbar script is recorded, so it is unknown whether pins work and stay on Windows 11 Home (H08). | Another computer |
| T-0048 | P3 | No baseline of common values is chosen (AC-4); the only proposal describes GNOME. | You decide |
| T-0048 | P3 | Niri locks after 5 minutes and turns the screen off after 10; the proposal was screen off after 10 minutes, then lock 60 seconds later. | You decide |
| T-0048 | P3 | Overrides per computer and an apply command with a dry run are not built (AC-5, AC-6). | Later |
| T-0048 | P3 | A second capture that gives the same Windows file was never done (AC-2). | Another computer |
| T-0048 | P3 | The Windows time format is missing from the inventory, although the time zone was corrected later. | Another computer |
| T-0048 | P3 | The Mac clock and the program for JSON files differ from what is declared or wanted; no choice is recorded. | You decide |
| T-0055 | P1 | The approved removal of bootstrap.ps1 also deletes the settings list, so building snapshot, apply and rollback there would be wasted work. | You decide |
| T-0055 | P2 | The snapshot, apply and rollback commands do not exist (T4, T6, T7; gap U01). | Later |
| T-0055 | P2 | The present Windows settings were never captured and committed as windows-main (T5, AC1). | Another computer |
| T-0055 | P2 | Detection of a work PC and the machine-wide telemetry mode are not built (T8; gap U02). | Later |
| T-0055 | P2 | The checks H1 to H4 and the visual-effects check never ran, so every entry stays unverified (T10). | Another computer |
| T-0055 | P3 | The NVIDIA settings are not captured. You must first update the driver by hand and set the values (T11 to T13; gap U03). | Another computer |
| T-0059 | P2 | It is not decided whether to keep the OpenCode tracing plugin (AC0). It is on this laptop already, before opencode itself. | You decide |
| T-0059 | P2 | Tool error texts are sent without removing passwords or keys, even when capture of arguments is off (AC3). | You decide |
| T-0059 | P2 | A tool result without an error field is reported as success instead of unknown (AC1). | You decide |
| T-0059 | P3 | Calls without an ID are still matched by a last-in-first-out guess, so overlapping calls can get the wrong time (AC2). | You decide |
| T-0059 | P3 | The plugin was never seen with a real opencode session, and no test uses fake keys, tokens or paths (AC1, AC4). | You, at the laptop |
| T-0060 | P3 | Firefox passed the local synthetic click checks. Verify real tab opening in Tampermonkey (T-0105 K). | You, at the laptop |
| T-0064 | P1 | A Ghostty tab with 144 processes was stopped for memory on 2026-12-30. The workload is not known, and nobody has judged whether the tab limit is right. | Agent |
| T-0064 | P1 | The tab's soft limit (40%, about 12.2 GiB) probably makes a busy tab stall until systemd-oomd kills everything in it, before the 50% hard limit applies. | You decide |
| T-0064 | P1 | AC6: no sustained development session, safe logout and known-good boot recovery are recorded for the laptop. | You, at the laptop |
| T-0064 | P2 | AC3: the real Claude and Codex task placement on Niri is now visible on this laptop, but it is not recorded in the ticket. | Agent |
| T-0064 | P2 | VS Code, its terminals and its AI extension have no limit of their own; a kill at the 90% ceiling closes every VS Code window. | You decide |
| T-0064 | P2 | The Docker memory limits (50% soft, 60% hard) are proposed numbers that nobody has measured on the laptop. | You, at the laptop |
| T-0064 | P2 | The stronger pressure test, with much disk reading below the memory limit, is conditional and not approved. | Later |
| T-0064 | P3 | AC3: the cgroup of a VS Code terminal opened by hand has not been seen. | You, at the laptop |
| T-0064 | P3 | The isolation test failed once because swaylock was still there 30 seconds after the unlock signal; the cause is suspected, not proven. | Agent |
| T-0064 | P3 | A failed launch from the Vicinae window is silent; this was read in the source and never checked on hardware. | You, at the laptop |
| T-0066 | P0 | Real project files, KeePassXC data and settings were never restored from an independent Kopia copy (item 7 AC4, item 9 AC1). | You, at the laptop |
| T-0066 | P1 | Btrfs missed the proposed speed limits in two guest benchmarks, and the owner has not accepted or rejected that (item 8 AC2, AC3, AC5; gap H15). | You decide |
| T-0066 | P1 | The 14 days of use and the hardware checks (restart, rollback, sleep, wake-up, development work) are not finished on this Btrfs disk (item 9 AC3, AC4). | You, at the laptop |
| T-0066 | P1 | The setting that writes store files safely to disk (S07) is in the repository but not active on the laptop. | You, at the laptop |
| T-0066 | P2 | The snapshot rule, the 80% and 90% space warnings and the monthly check run on the laptop, but the owner never confirmed them. | You decide |
| T-0066 | P2 | The extra update time caused by fsync-store-paths was never measured. | You, at the laptop |
| T-0066 | P2 | The first scheduled Btrfs check and the first scheduled snapshot of /home have not run yet on this laptop. | Later |
| T-0066 | P2 | TRIM through the encrypted disk is approved but not built; it waits for a backup that was restored. | Later |
| T-0066 | P2 | The live audit checks only the temporary folder's file system. It does not tell full blocks, full inodes and read-only mounts apart (S05). | Later |
| T-0066 | P2 | ext4 is still the default profile. It can go only after the owner accepts Btrfs and no Niri computer uses ext4 (item 9 AC5, AC6). | Later |
| T-0066 | P3 | Nobody recorded that the GNOME, WSL, Windows and macOS setups are unaffected (item 9 AC7). | Another computer |
| T-0069 | P1 | The seven-day trial is due for review today, but every row of its acceptance table still says 'Pending'. | Another computer |
| T-0069 | P1 | The monitor is off on the Niri laptop, although Niri replaces GNOME and a terminal tab was killed there for memory pressure today. | You decide |
| T-0069 | P2 | Going back to the previous Home Manager generation was never tried on the trial computer. | Another computer |
| T-0069 | P3 | The sampler does not read CPU pressure. | Later |
| T-0069 | P3 | A quiet sample stores an empty disk baseline, so the first anomaly has no disk differences. | Later |
| T-0069 | P3 | D15: the health indicator in the desktop bar waits for the end of this trial and for ADR-0070. | Later |
| T-0075 | P2 | A background watcher can overwrite a newer copy, and an instant paste can still get the uncleaned text; the ticket names no tested way around this. | Later |
| T-0075 | P2 | The final owner of the clipboard history is not closed in the gap list (G06), although Vicinae does the job and Dux history is off. | You decide |
| T-0075 | P2 | Alt+V, image history and leaving out passwords from the clipboard history were not checked on the laptop. | You, at the laptop |
| T-0075 | P3 | A browser prototype handles the tracking parameter in fixtures. Real history and Mermaid anchors still need checks. | Later |
| T-0076 | P2 | There is no baseline, so nobody can show that sessions stay responsive or that memory stalls do not rise under a heavy job. | Agent |
| T-0076 | P2 | No representative build and test run with its time before and after is recorded on a daily computer. | Agent |
| T-0076 | P2 | Returning to the earlier behaviour was never tried. | You, at the laptop |
| T-0076 | P2 | heavy-run and the Gradle guard of advanced-gym do not know about each other and can both count the same free memory. | Later |
| T-0076 | P2 | The full isolation guest test is unstable: the Herdr part fails in most runs, also without the new changes. Cause not known. | Agent |
| T-0076 | P3 | Ctrl+C from a real terminal and a real Gradle build were never tried through heavy-run. | You, at the laptop |
| T-0076 | P3 | Job history, the full preflight, task limits and the disk and polling trials are proposals that nobody approved. | Later |
| T-0076 | P3 | On Niri, Nix builds now give way to other work, but the effect was not measured, and builds still have no memory limit. | Later |
| T-0078 | P0 | The laptop runs NVIDIA 620.85.02. The owner answered on 2026-12-31: the repository pins 620.73.04. The laptop keeps 620.85.02 until the next update is applied. An open report describes damaged files. | You, at the laptop |
| T-0078 | P0 | Physical proof is missing for backup on another disk, lock and suspend, monitor reconnect, screen sharing and rollback (S02, H14, H16, G rows). | You, at the laptop |
| T-0078 | P1 | Batch 1 is unanswered (D01): installed choices still count as unapproved. T-0105 covers only six records, and accepts none of them yet. | You decide |
| T-0078 | P2 | The result counts, the gap index, batch 2 and batch 3 still show finished or answered work as open. | Agent |
| T-0078 | P2 | Smaller batch 2 answers are missing: trial end dates, monthly pin review, nixos-unstable channel, extra caches, Mac folders, output and tool rules, Btrfs limits. | You decide |
| T-0078 | P2 | The memory monitor trial (ADR-0069) reaches its review date today and no verdict is recorded. | Another computer |
| T-0078 | P2 | WSL, Windows and Mac proofs in the H, U and D07 rows are open. | Another computer |
| T-0078 | P3 | Three label changes made by the agent (0043, 0045, 0053) are not confirmed (D04). | You decide |
| T-0078 | P3 | Leftovers from closed tickets have no other home: mise comfort, the never-started release workflow, small rollback notes, desktop search and GNOME parts. | Later |
| T-0079 | P1 | The system timer on the GNOME computer (linux-desktop) still holds the old 14-day limit and is only masked. | Another computer |
| T-0079 | P2 | The owner has not confirmed the record file keep-generations and its format, and no version is recorded on this laptop. | You decide |
| T-0079 | P2 | G44 recovery passed with at most 16 MiB free in a VM. System cleanup that follows the retention rule is still missing. | Later |
| T-0080 | P0 | No restore was done from separate storage with the original disk disconnected, and contents, permissions and programs were not compared (S02). | You, at the laptop |
| T-0080 | P0 | The lasting backup on the chosen Kingston SSD does not exist yet, and the second disk has no name. | You, at the laptop |
| T-0080 | P0 | Nobody opened the backup on another computer with only the paper password (S09). | Another computer |
| T-0080 | P0 | The disk encryption header of this laptop has no recorded backup and there is no recorded second recovery key (S08). | You, at the laptop |
| T-0080 | P1 | No Time Machine restore was ever recorded (S03). | Another computer |
| T-0080 | P1 | Documented all seven [loss and exposure steps](../shared/operations/security/README.md#respond-to-loss-or-exposure) on December 31. The rehearsal below remains open (S14). | Agent |
| T-0080 | P1 | Nothing warns about a failed, missing or too old backup, and power loss during the receipt write was not tested in a guest (S15). | Later |
| T-0080 | P2 | The theft page was not printed and not walked through from another device (S14). | You, at the laptop |
| T-0080 | P2 | A backup only warns when a folder beside the plan cannot be read, and still ends with success. | You decide |
| T-0080 | P2 | The finished backup is now compared with the plan, but the old prediction rules remain and the time for a large backup is not recorded (S17). | Agent |
| T-0080 | P3 | Bringing back a file that file sync deleted was never tested (step 8). | You, at the laptop |
| T-0081 | P0 | An old entry in trusted-users (equal to root) may still exist on the main Linux PC and must be removed there after the first restored backup. | Another computer |
| T-0081 | P1 | The Niri laptop does not yet run with fsync-store-paths; the setting is in the repository but not applied. | You, at the laptop |
| T-0081 | P1 | Pins for GitHub Actions, the Nix installer, the WSL image and the fixed flake inputs have no owner or review date. | You decide |
| T-0081 | P1 | The system follows nixpkgs-unstable, which does not wait for the NixOS boot and install tests. | You decide |
| T-0081 | P1 | Nothing reports known vulnerabilities in installed programs (V01). | Later |
| T-0081 | P2 | Two extra caches, nix-community and Garnix, are trusted without a measured benefit, and only the build-only pilot host uses them. | You decide |
| T-0081 | P2 | The semgrep workaround can probably go: the normal pinned nixpkgs now has a finished build in the official cache. | Agent |
| T-0081 | P2 | The Ghostty workaround is still needed by its own version rule, and nobody tried Ghostty 1.4.0 under ibus again. | You, at the laptop |
| T-0081 | P2 | OpenClaw and the input nixpkgs-last-good stay pinned to an old revision, used only by the GNOME desktop once semgrep is moved. | Later |
| T-0081 | P2 | No scheduled check builds newer inputs and only reports (I02). | Later |
| T-0082 | P0 | The checkout has 36 changed or new paths, mostly from other sessions. `sys-update --apply` refuses a dirty checkout, so nothing newer can be installed until they are finished and committed. | Agent |
| T-0082 | P0 | The update after generation 2 was tried and not finished: the sudo password question timed out. The new system with Dux, mpv, imv, mtr and niri-setup is still not installed. | You, at the laptop |
| T-0082 | P0 | Lock with the screen off while a notification arrives, and waking with NVIDIA in daily use, are not confirmed by the owner. One suspend and wake-up did finish. | You, at the laptop |
| T-0082 | P0 | Pinned versions were never upgraded from this laptop: `sys-update --upgrade`, install, restart and one rollback are all untried, so newer security updates do not arrive. | You, at the laptop |
| T-0082 | P1 | Screen sharing, clipboard, sound, Bluetooth, second monitor, shutdown, disk eject, battery warning, a phone with scrcpy and each new app have not all been seen working. | You, at the laptop |
| T-0082 | P1 | TRIM through the encrypted disk is approved, but waits until a backup was really restored. | Later |
| T-0082 | P1 | The first monthly Btrfs check has no result yet. | Later |
| T-0082 | P2 | Tailscale is installed but logged out. | You, at the laptop |
| T-0082 | P2 | Missing keys: Super+E for files, one for the notification list, Alt+Shift+R for Telegram and Alt+Shift+O for Obsidian. | Agent |
| T-0082 | P2 | Telegram, Syncthing and Android Studio are installed for both profiles; the plan is to give them only to `personal`. | Agent |
| T-0082 | P2 | No log viewer except `journalctl`. lnav is run on demand since the owner's answer of 2026-12-31 (G47). | – |
| T-0082 | P2 | Brightness of the external monitor cannot be changed: ddcutil is not installed and there is no i2c device for it (G39). | You, at the laptop |
| T-0082 | P2 | Secure Boot, `nix-ld` and a secret store for services stay off until recovery works or something needs them. | Later |
| T-0082 | P2 | Niri keeps the NVIDIA card awake. The battery cost was not measured. | Later |
| T-0083 | P2 | The front matter check is blocked on RestSift (res). T-0078 tracks the missing prerequisite. | You decide |
| T-0083 | P3 | Resolved on 2026-12-31. ADR-0047 links to the research and the migration gates. | – |
| T-0083 | P3 | ADR-0048 (VS Code test matrix), ADR-0041 (trial checks) and ADR-0049 (shell steps) still hold test details. | Later |
| T-0083 | P3 | ADR-0071 still covers two topics, office suites and document preview. It is split only when a viewer is chosen. | Later |
| T-0084 | P2 | The owner has not approved the list of what starts by itself, and seven questions in ADR-0081 are open. | You decide |
| T-0084 | P2 | No test compares declared services, timers and login items with one approved list. | Later |
| T-0084 | P2 | The Claude remote-control and background-session services were made by hand on the GNOME desktop; the repository holds only drop-ins and a watchdog. | Later |
| T-0084 | P3 | The login items on the Mac were never looked at. | Another computer |
| T-0085 | P1 | Satty is chosen and declared but not installed on the laptop yet; it must mark up and save one real screenshot (D11). | You, at the laptop |
| T-0085 | P1 | Beekeeper Studio is declared on the laptop but was never opened there (U04). | You, at the laptop |
| T-0085 | P2 | The Mac and Windows entries for Beekeeper, and IINA on the Mac, are decided but not declared (U04, U05). | Another computer |
| T-0085 | P2 | The numbers in the tool rules were added by an agent and are not confirmed; the first review itself is done (D19). | You decide |
| T-0085 | P2 | The employer's rule for a password manager on work PCs was not checked (D16). | Another computer |
| T-0085 | P3 | The owner ended the Herdr trial. Commit `720e4166` restricts the launcher to personal profiles (D17). | Done |
| T-0085 | P3 | The Nix package finder has no measurements, and nobody has asked for it since (D13). | You decide |
| T-0085 | P3 | No cloud provider is named (D14). | You decide |
| T-0086 | P1 | The rule 'one installer per command' in ADR-0078 waits for the owner's word 'accepted'. | You decide |
| T-0086 | P1 | Three hand-installed packages on the Niri laptop hide the system copies: chezmoi, mise and lefthook. | You, at the laptop |
| T-0086 | P2 | No check warns when two tools install the same command. | Later |
| T-0086 | P2 | On the Niri laptop the existing check for hand-installed packages compares with the GNOME desktop, so its result does not fit this laptop. | Agent |
| T-0086 | P3 | The hand-installed packages and old copies on the GNOME desktop were last read in November and December. | Another computer |
| T-0087 | P1 | The laptop still has the old Git settings, so `git pull` and `git up` rebase there until the dotfiles are applied. | You, at the laptop |
| T-0087 | P2 | `git up` was not run once with the new setting on a real computer. | You, at the laptop |
| T-0088 | P0 | P0 place 5: the rollback question names neither the version nor the computer. | You decide |
| T-0088 | P1 | P0 place 11: the macOS memory guard stops a program and only logs it; no notification is sent. | You decide |
| T-0088 | P1 | P0 place 12: the Kingston disk scan prints only an exit status and never says how many bad blocks were found. | You decide |
| T-0088 | P1 | P0 place 18: without a scanner the pre-push hook prints the variable that skips the secret scan, and for a protected branch it suggests a pull request. | You decide |
| T-0088 | P1 | The six status words, rules 1 to 11, the notification text and the exceptions in ADR-0083 are used but not confirmed. | You decide |
| T-0088 | P2 | Reconciled on December 31. [Five local cases](active/T-0088-output-standard/books.md#five-local-proposals-december-31) remain. Case 17 is fixed and 8–10 moved with their commands. | Done |
| T-0088 | P2 | P0 place 7: `mise run sync:apply` ends without a result line. | You decide |
| T-0088 | P2 | The bare Niri `sys-update` prints two raw store paths and Git status, with no verdict and no hint to `--apply`. | You decide |
| T-0088 | P2 | The Niri guest tests were not run after the readiness and first-login texts changed, according to the ticket. | Agent |
| T-0088 | P2 | Changed outputs were never seen on a Mac: private copy of `sys-update`, `git undohard`, `git cleanf`, uninstall and restore text. | Another computer |
| T-0088 | P2 | Command arguments and output go into the private run log without a filter for secrets. | Later |
| T-0088 | P3 | About 50 outputs were never reviewed again and 31 are partly done (groups 1 to 9). They are wording and layout work, so they wait until after the finish line. | Later |
| T-0088 | P3 | The Windows bootstrap output (group 8) should wait, because the owner agreed to replace `bootstrap.ps1` with a short guide. | Later |
| T-0088 | P3 | Three scripts that people start have no `--help`: `ci-local.sh`, `ci-release.sh` and `ci-security.sh`. `wsl-check.sh` is only read by another script. | Later |
| T-0089 | P1 | C21 must wait: naming a deleted folder with `--replace` removes your files in it without a copy. T-0096 says to repair that before the first `.chezmoiremove`. | Later |
| T-0089 | P2 | R6: leftovers of the removed DeepSeek harness may still be on the main Linux PC; the owner put this off and has not seen the exact list. | You decide |
| T-0089 | P2 | C21: a file removed from the repository stays on the computer, because there is no `.chezmoiremove` file and no test. | Later |
| T-0089 | P2 | The hand-installed `chezmoi`, `mise` and `lefthook` in the Nix profile still come first on this laptop. | You, at the laptop |
| T-0089 | P2 | The managed agent text allows merging when safe checks pass, but the project rules require an explicit request. | You decide |
| T-0089 | P3 | No test covers one MIME file that both adds and removes the same app, although a planted fault passed the suite. | Agent |
| T-0089 | P3 | The agent files say the Glyphbrace install record belongs in Git, but Git ignores that folder. | You decide |
| T-0089 | P3 | `.claude/rules/project.md` has grown from about 2,100 to 3,094 words and is loaded for every task. | You decide |
| T-0089 | P3 | The removals were never seen on a Mac, where old casks stay until somebody uninstalls them. | Another computer |
| T-0090 | P0 | No test used two separate real disks, a real disconnect, or an application that opened the restored data. | You, at the laptop |
| T-0090 | P1 | Building backup, check and restore into sys-backup needs a new yes, while the interim script already does these jobs. | You decide |
| T-0090 | P1 | The rules and P0 tests did not pass on macOS, and Git checks were not run there (S11). | Another computer |
| T-0090 | P1 | The project check runs only from a private list, and this laptop has none, so nobody has used it for real. | You, at the laptop |
| T-0090 | P1 | The full-size space check can refuse a small later backup. A manual skip exists, but no safe estimate for changes. | Later |
| T-0090 | P1 | Nobody rebuilt a computer from saved files only, without GitHub and without a binary cache (S12). | Later |
| T-0090 | P1 | No backup runs by itself, and none may until a restore is proven and the owner says yes. | Later |
| T-0090 | P2 | S10 is built and its tests pass on Linux, but tags that exist only locally are not found without the remote check. | You decide |
| T-0090 | P2 | The integration test checks the saved Kopia settings. K1 still requires each real run to confirm read-only access and disabled caches. | Agent |
| T-0090 | P3 | There is no list of programs whose data an older version cannot read after a rollback (S13). | Later |
| T-0090 | P3 | Restore progress prints lines that run together and hide the current source. | Later |
| T-0093 | P1 | U06, U07 and B2 were not seen on WSL: the Git editor, Claude and Codex from Nix, and SSH through Windows. | Another computer |
| T-0093 | P1 | B1: the bootstrap still runs chown -R on the home folder and can enter mounted folders. | Later |
| T-0093 | P2 | U07: nobody decided how linux-cli gets Claude Code and Codex; the planned install script does not exist. | You decide |
| T-0093 | P2 | O1 and O2: signing in to Claude and Codex in NixOS, and to Tailscale on Windows, is not recorded. | Another computer |
| T-0093 | P3 | O3: the owner has not said whether pre-push.sh keeps SKIP_HOOKS=1, which the installed hooks already refuse. | You decide |
| T-0093 | P3 | On WSL the Codex remote control does not start with the Nix copy, because it looks only in ~/.local/bin/codex. | Later |
| T-0093 | P3 | C1 to C4: the checks on the GNOME computer, a Mac, linux-cli and a Windows computer waiting for a restart are not recorded. | Another computer |
| T-0094 | P1 | N1: after a failed switch the text says the previous version is active, but not that new dotfiles are already written and that rollback leaves them. | You decide |
| T-0094 | P1 | N2: the summary offers `sys-update rollback` right after saying that rollback is not possible. | You decide |
| T-0094 | P1 | N11: when `nixos-rebuild switch` fails, even in the build, `sys-setup` suggests a rollback that would go one version too far. | You decide |
| T-0094 | P2 | N14: when the Nix profile list cannot be read, `sys-update` says there are no entries to upgrade. | You decide |
| T-0094 | P2 | N15: `sys-update` can say 'Nothing was changed' although it already pulled new commits. | You decide |
| T-0094 | P2 | N8: 'Override' and 'the repo version wins' still do not say plainly that your edits are replaced; a kept copy is now mentioned. | You decide |
| T-0094 | P2 | N10: 'IN SYNC' compares the current lock file, but an update first fetches newer versions; the listed limits do not say so. | You decide |
| T-0094 | P2 | N16: `install.sh --host linux-niri` builds and exits without saying that nothing was installed. This also covers `sys-install` on the laptop. | You decide |
| T-0094 | P2 | N17: `killport` says nothing listens when a port belongs to another user. | You decide |
| T-0094 | P2 | N24: when a possible secret blocks a push, the hook does not say how to find the file without printing the value. | You decide |
| T-0094 | P2 | N7: the macOS memory warning does not say that the largest program will be stopped at the next limit. | You decide |
| T-0094 | P2 | N13: on macOS the general rollback hint names a command that only prints a manual switch and exits 1. | You decide |
| T-0094 | P3 | N19: 'Review and commit checkout changes before staging' reads like `git add` on the Niri laptop. | You decide |
| T-0094 | P3 | N5, N20 and N26: 'packages', 'the profile may have moved' and 'freed' are still unclear words. | You decide |
| T-0094 | P3 | N25: the installer still makes the snapshot, whose text explains a restore, before anything is replaced. Whether that text still shows was not checked. | Agent |
| T-0094 | P3 | N9: the Windows status line step says to close sessions first, then writes at once. | Later |
| T-0094 | P3 | N6 and N23: the `ws-verify` messages belong to the repository multi-repo-setup now. | Nobody |
| T-0094 | P3 | N12: `sys-readiness` and `sys-setup` may disagree about whether something is left to do. | Agent |
| T-0094 | P3 | N27: one Starship test failed once and passed five times; the cause is not known. | Later |
| T-0095 | P2 | 17 disposable checks passed for scan-kingston.sh, check-filesystem-write.sh, acceptance.sh and disk_idle. Dedicated Bats coverage remains open. | Agent |
| T-0095 | P2 | Tests on a real Mac, a real WSL2 and with Bash 3.2 were never run. | Another computer |
| T-0095 | P3 | R11: the commit hook refuses the usual mark for a breaking change, such as 'feat!:' or 'feat(x)!:'. | You decide |
| T-0095 | P3 | R14: 38 tests guard the agent rows script, whose header says Claude Code removed its setting. It is unknown whether the installed version shows the rows again. | You, at the laptop |
| T-0095 | P3 | R15: an update with --allow-dirty that is stopped right after the new flake.lock is written leaves the new file, not the owner's edits. | You decide |
| T-0095 | P3 | 246 of 319 rows in the list of slow tests have no limit, so those tests can get slower unnoticed. | Later |
| T-0096 | P1 | Disk protection is not active on the Niri laptop yet: Nix there still reports fsync-store-paths = false although the configuration sets it to true. | You, at the laptop |
| T-0096 | P1 | C6: sys-install does not take the lock of sys-update, so both can switch programs at the same time. | You decide |
| T-0096 | P2 | C5: after a failed update, sys-update rollback says there is nothing to roll back and does not offer the good update before it. | You decide |
| T-0096 | P2 | C22: after a one-time rollback on Niri, a corrected version cannot be staged while an untried one waits, and the message names no command to clear it. | You decide |
| T-0096 | P2 | The old user updater timer must be retired on the computer that still has it. It is not on the Niri laptop. | Another computer |
| T-0096 | P2 | sys-setup has not asked real Nix on NixOS-WSL, and nothing was seen on macOS or WSL2. | Another computer |
| T-0096 | P3 | C10: a selection.toml or host file that is a link becomes a normal file when the installer writes it. | You decide |
| T-0096 | P3 | C20: 'mise upgrade' depends on the folder where sys-update starts. | Agent |
| T-0096 | P3 | C33: readiness and the installer accept only the time zone Europe/London (same fault as T-0098 number 17). | You decide |
| T-0096 | P3 | C52-C57: other limits of the sys-backup project check are not repaired and not written in its help. | You decide |
| T-0096 | P3 | C61: a home snapshot cannot put a link back where a folder stands now. It stops with an error and keeps the folder. | Later |
| T-0096 | P3 | After a pull, the hook advises 'chezmoi apply', but 'mise run apply' also saves the list of written files. | Agent |
| T-0096 | P3 | validate-config.sh --eval treats a setting that fails with an error as 'off', and CI does not run --eval. | Later |
| T-0096 | P3 | A folder that the repository deletes would remove the owner's files without a copy. Repair this before the first remove or exact source. | Later |
| T-0097 | P0 | No complete update, restart, normal work, rollback and second update has been done on the Niri laptop (finish line step 3). | You, at the laptop |
| T-0097 | P0 | No independent backup copy was restored with the original disk disconnected (step 2). | You, at the laptop |
| T-0097 | P1 | Step 1 passed only for an old revision. No run of all tests and all virtual machines is recorded for today's exact commit. | Agent |
| T-0097 | P1 | The owner will name the start date once Niri is fully set up and the recovery and update checks pass. | You decide |
| T-0097 | P1 | Publication is on hold until the backup repairs, independent recovery and this finish line are done; then the whole unpublished range needs a review and secret scan. | Later |
| T-0097 | P1 | Nobody measured how much slower a normal update becomes with the safe disk writes. | You, at the laptop |
| T-0097 | P2 | No test covers uninstalling, restoring the copies of your files, or a second install in the same machine. | Later |
| T-0097 | P2 | No test notices a changed state version on Niri or WSL. Only the GNOME pilot system has one, and that goes with GNOME. | Later |
| T-0097 | P2 | The main Linux PC needs its host profile recorded, a watched update with rollback, and a check of the applied-selection record. | Another computer |
| T-0097 | P2 | macOS and WSL2 were never checked on real computers. | Another computer |
| T-0097 | P3 | `sys-readiness` does not list four separate facts: running, started, configured and last verified version. | Later |
| T-0098 | P3 | Fault 18: without `flock` (macOS), an updater that cannot restart leaves its lock behind. | Later |
| T-0098 | P3 | Fault 17: readiness calls every time zone other than Europe/London unfinished. | You decide |
| T-0098 | P3 | Fault 19: a dry run of the installer without Nix asks other questions than the real run. | Later |
| T-0098 | P3 | Several failure paths of sys-update, the installer and the test runner still have no test that would notice a fault. | Later |
| T-0098 | P3 | mise.toml, macOS, WSL2 and real Nix builds were not reviewed. | Another computer |
| T-0099 | P1 | The large refactoring waits for the finish line: a restored backup, a real update and rollback, and 14 days of use on Niri. | Later |
| T-0099 | P2 | The goal is getting further away: own code grew from 28,365 to 33,297 lines and tests from 52,915 to 55,495. | Later |
| T-0099 | P2 | update-all.sh and install.sh are still the most expensive files. Decisions should move into functions, and update and rollback rules should be joined. | Later |
| T-0099 | P2 | validate-config.sh still reads Nix files as text with its own parser. The evaluated check does not run in CI or at commit. | Later |
| T-0099 | P2 | No trial yet of 'validate-config.sh --eval' in the full check. It sees merged values that the text reader misses. | Agent |
| T-0099 | P2 | No macOS job in CI builds the Mac system. The owner agreed to it on 2026-12-30. | Another computer |
| T-0099 | P2 | The full Bash run of 2026-12-29 was not a pass: the repository changed during the run and one test took 1,084 ms against 1,000 ms. | Agent |
| T-0099 | P3 | Declaration checks in three Bats files could move to Nix checks: terminal-memory-limits, memory-pressure-monitor and selection. | Later |
| T-0099 | P3 | The rule about .prettierignore protects no file in Git, so the file can probably go. | Agent |
| T-0099 | P3 | The two pages in repo-docs could move to docs/reference with their links and the check in doctor.sh. | Later |
| T-0100 | P2 | All 144 current Bats files have two reviews. | Done |
| T-0100 | P2 | No tests removed. Require equivalent coverage before any retirement. | Done |
| T-0100 | P2 | Writing repeated tests as tables is approved and only done for detect-host.bats. | Agent |
| T-0100 | P3 | Resolved 2026-12-31. Added and reviewed all five missing files. | Done |
| T-0100 | P3 | Both reviewers retained the 12 runtime cases in `repo-audit-timer.bats` after two checks moved to Nix. | Done |
| T-0101 | P0 | Niri was installed before the backup was proven. Every needed folder still needs two independent copies, each restored. | You, at the laptop |
| T-0101 | P0 | The disk encryption header of the laptop and the `/etc/nixos` files of the GNOME computer have no recorded backup. | Another computer |
| T-0101 | P0 | Update, restart, rollback and repair from the USB stick are not proven on the laptop (step 5). | You, at the laptop |
| T-0101 | P0 | `sys-update --upgrade` is built and tested with stand-ins, but never brought a newer lock file to the laptop (step 6). | You, at the laptop |
| T-0101 | P1 | The three-command installation route has not run from start to end: write USB, `niri-install`, `niri-setup`. | You, at the laptop |
| T-0101 | P1 | 14 days of normal use on Niri are not finished (step 7). | Later |
| T-0101 | P2 | There is no dated list of what worked on GNOME before the change, so new faults cannot be told from old ones (step 3c). | Another computer |
| T-0101 | P2 | GNOME code and its disk stay until every condition is met and the owner says yes twice (step 8). | Later |
| T-0102 | P1 | The build, write, comparison and summary were never run for real, so the acceptance is not met. | You, at the laptop |
| T-0102 | P1 | The script starts only when nothing in the checkout is uncommitted. | You, at the laptop |
| T-0102 | P2 | Resolved on December 31. The comparison test rejects a one-byte mismatch, write failure, interruption and failed flush. | Done |
| T-0103 | P0 | The fallback after three failed starts is not active on the laptop: the running generation is older than this work. | You, at the laptop |
| T-0103 | P0 | The first update must start the new `sys-update` from the build, because the installed one stages in the old way without the fallback. | You, at the laptop |
| T-0103 | P0 | The installer USB is now the only repair tool when the disk does not open, and it was not tested. | You, at the laptop |
| T-0103 | P1 | The virtual machine test does not run the real `sys-update` after a fallback, although `Done when` asks for it. Only Bats tests with stand-ins cover it. | Agent |
| T-0103 | P1 | Both must be seen on the laptop only after the backup is proven. | Later |
| T-0103 | P2 | Nothing limits the number of boot entries. `/boot` has 1 GB, and an update stops when less than 200 MB is free. | Later |
| T-0104 | P1 | The repository grew instead of shrinking: about 166,100 lines without lock files, against 155,700 in the ticket. Test lines grew too. | Agent |
| T-0104 | P2 | The archive is still in `main`. It may leave only after a checked Git tag and repaired links (row 2). | Later |
| T-0104 | P2 | The program menu is still there. `install.sh --profile` must stay and must ask when no profile is given (row 3). | Later |
| T-0104 | P2 | Windows `bootstrap.ps1` is still there. A short guide must first set up one WSL system for real (row 1). | Another computer |
| T-0104 | P2 | Only `detect-host.bats` is a table so far. The other repeated tests are not done (row 7). | Agent |
| T-0104 | P2 | The commit hook still reads Nix as text with `awk`. The check that asks Nix must run there first and catch the same faults (row 8). | Later |
| T-0104 | P2 | `system-setup.sh` can go only when WSL runs from the flake and GNOME is gone; the GNOME parts wait for T-0101 (rows 4 and 5). | Later |
| T-0104 | P3 | The browser scripts wait for a repository of their own, which only the owner can create (row 6). | You decide |
| T-0105 | P0 | No backup on the Kingston SSD Storage with a proven restore is recorded. The owner put this first (answer 1). | You, at the laptop |
| T-0105 | P0 | The start fallback after three tries and the tested repair USB are not proven on the laptop (answers 3 and 4). | You, at the laptop |
| T-0105 | P1 | Update, restart and laptop checks A to J are open. The newest apps are not installed. | You, at the laptop |
| T-0105 | P1 | sys-update --apply needs a clean checkout, but over 30 files are changed and not committed, so check A cannot start yet. | You decide |
| T-0105 | P1 | Of the six records, 0099 and 0100 are now settled. 0041, 0078, 0081 and 0098 remain open. | You decide |
| T-0105 | P2 | Answer 28: the user setup lines in `sys-readiness` are built. Their exact text needs your yes. | You decide |
| T-0105 | P2 | Seven questions in ADR-0081 about what starts at login are open. They are not in the numbered list. | You decide |
| T-0105 | P2 | Answer 7: the archive has not left main. No Git tag exists and 92 archive files are still there. | Agent |
| T-0105 | P2 | Answers 8 and 31, removing the program menu and shortening the VS Code extension list, are not done. | Agent |
| T-0105 | P2 | Answer 11, removing the Neovim pages, has a condition that no longer clearly holds, because the owner later said Neovim stays. | You decide |
| T-0105 | P2 | Answer 25: the CI job for the Mac is written and not proven until a push. | Another computer |
| T-0105 | P2 | Answers 6, 23 and 34 need other computers: the WSL guide, Touch ID on a Mac, and Claude Code and Codex from Nix on WSL. | Another computer |
| T-0105 | P2 | TRIM, removing Noctalia, and the three seeded shell files wait for earlier proofs (answers 5, 19 and 32). | Later |
| T-0105 | P3 | Answer 9: the browser userscripts wait for a new repository, which only the owner can create. | You decide |
| T-0106 | P1 | Step 1 is built: `sys-readiness` shows the user setup. Its exact text needs your yes. | You decide |
| T-0106 | P1 | The guest test passed on a checkout with other sessions' changes. It must run again on the exact commit. | Agent |
| T-0106 | P1 | The new first login and the new order in `niri-setup` were not seen on the laptop. | You, at the laptop |
| T-0106 | P2 | First login still writes three shell files. They may go when a fresh offline login works without them (step 4c). | Agent |
| T-0106 | P2 | After the update, remove the three old tools from the user profile, because they hide the copies of the system. | You, at the laptop |
| T-0106 | P2 | The VS Code list must become a short core list, one list per platform and recommendations per project. | Agent |
| T-0106 | P3 | The list of home folders is written three times: installer, `home.nix` and first-boot check. | Later |
| T-0106 | P3 | The stray Ghostty file with no settings can be moved away and then deleted. | You, at the laptop |
| T-0107 | P0 | P0 and P1 workflows are not all proven: independent restore, lock and sleep, rollback, SSH agent, stored passwords, screen sharing, USB, phone and battery. | You, at the laptop |
| T-0107 | P1 | The selected new apps are declared but not installed, so none can be opened yet. | You, at the laptop |
| T-0107 | P1 | The app list and its flake change are not committed, so an update cannot install them. | Agent |
| T-0107 | P2 | Some answers are missing in their records: Brave for PDF (0058), no office suite for now (0071), xh (0031), and Pinta deferred (0057). | Agent |
| T-0107 | P2 | The yazi trial has no result. It ends 14 days after the first real use, or on 2027-01-29. | You, at the laptop |
| T-0107 | P2 | Tables 3 to 5 are recommendations without a recorded yes from the owner. | You decide |
| T-0107 | P2 | On macOS the key settings still call Rectangle, which is not installed, and Beekeeper and IINA are not declared. | Another computer |
| T-0107 | P3 | Three tool trials run at once (yazi, mpv and imv), but the tool rules allow two. | You decide |
