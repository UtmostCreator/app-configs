---
documentation:
  schema_version: 1
  id: T-0078
  kind: ticket
  status: pending_review
  summary: "Review of every ADR: names, collisions, splits, real state and the next action for each"
  review:
    approval_ref: unknown
    summary_by: agent
---

# T-0078: Review every decision record

Status: pending review (the review is finished; the gap backlog and the owner questions below are open)

## Result

All 82 ADRs were compared with the code on 2026-12-22. Each one now has a state, one next action and one person who can take it. The [ADR index](../../../architecture/decisions/index.md) shows the states and groups the records by question.

"Resolved" here means **classified with a next step**. It does not mean the owner's choices were made for them.

| State | ADRs |
| --- | ---: |
| Built, checks open | 22 |
| Needs owner | 15 |
| Partly built | 13 |
| Built, needs owner | 8 |
| Needs evidence | 8 |
| Policy | 5 |
| Selected, not built | 4 |
| In trial | 3 |
| Superseded | 3 |
| Implemented | 1 |

Next step belongs to: Owner 44, Agent 19, Hardware 14, None 5.

## Scope

- Names, collisions, splits, facts that the code contradicts, and status labels of every ADR.
- Missing decisions, compared with other configuration repositories.
- Rules for writing ADRs, documentation and commands.
- No package, setting or command changes. Those need the answers below and their own change.

## Gap backlog: every gap is P0

The owner set every gap to P0 on 2026-12-22. That replaces the P1 and P2 labels used earlier, here and in the [Niri desktop register](../../../platforms/nixos/niri-desktop-register.md). There are 123 gaps. Listing a gap here records it; **it does not approve the fix**.

With one priority for everything, this is the suggested order:

1. **Protect data and rollback:** S01 to S06.
2. **Answer the owner questions:** D01 to D04. Many other rows wait for them.
3. **Make the laptop safe:** G01, G13, G17, G21, G27, G28, then H14.
4. **Fix contradictions and defects:** C01 to C18.
5. **Prove what is built on real machines:** the other H rows.
6. **Finish decided work:** U01 to U13.
7. **Complete daily use on Niri and the remaining comparisons:** the other G and D rows.

The B rows wait for another session's files and can be done as soon as those are free.

### S: data, rollback and system safety

| ID | Priority | Gap | Closed when | Home |
| --- | --- | --- | --- | --- |
| S01 | P0 | System generations can be deleted by age, although ADR-0063 keeps the running, last verified and trial systems plus three more. `ops/system-setup.sh` writes a 14-day `nix.gc`. The weekly Home Manager timer in `nix/modules/common/nix-settings.nix` and `ops/cleanup.sh --gc` delete the user's own generations after 14 days too. `docs/platforms/nixos/rebuild.md` and `docs/getting-started/install.md` recommend the same limit | The owner confirms the rule; all three paths are audited together; a test proves that protected generations survive | ADR-0063, T-0070 |
| S02 | P0 | There is no Kopia repository location or schedule, and no real project has been restored | The owner restores project files, settings and essential credential data to independent storage with the original disk unavailable, and checks contents, permissions and access privately. A backup that merely succeeded, a fixture or a same-disk snapshot does not count | ADR-0033, T-0066 |
| S03 | P0 | Time Machine recovery has never been checked, and no ticket covers it | One restore from Time Machine is recorded separately from the Kopia one | This ticket, until T-0046 or a new ticket takes it |
| S04 | P0 | `sys-setup --apply` adds your user to `trusted-users`, which is equal to root | The owner decides; updates still work without it, or the risk is accepted in ADR-0075 | ADR-0075 |
| S05 | P0 | `ops/audit.sh` does not tell storage failures apart | It checks free bytes, free inodes where meaningful, and unexpected read-only state for the mounts behind root, home, the Nix store and scratch. It reuses the Btrfs allocation and metadata checks, counts shared mounts once, and reports unsupported or stale readings as unknown. Full blocks, full inodes and read-only mounts are tested separately | ADR-0056, T-0066 |
| S06 | P0 | Nobody has tested what an interrupted update leaves behind | Guest updates are interrupted at the critical publication points, and the previous or the new complete state is usable | T-0066 |

### G: Niri laptop

IDs match the register, which holds the evidence and the candidates.

| ID | Priority | Gap | Closed when | Home |
| --- | --- | --- | --- | --- |
| G01 | P0 | Destination hardware, disk identity and boot recovery | The disk layout is validated on a disposable disk and on the laptop | ADR-0038 |
| G02 | P0 | Session services | Session units stop on logout, and X11 apps start on demand | T-0032 |
| G03 | P0 | Notifications, tray, permission prompts, lock and idle | One provider for each works on the laptop | ADR-0013 |
| G04 | P0 | No permanent shell or taskbar is chosen | The trial evidence selects one | ADR-0013, T-0032 |
| G05 | P0 | Window switching and bilingual shortcuts are proven only in a guest | The same keys pass on the laptop | T-0031 |
| G06 | P0 | No final clipboard history provider | The owner chooses one, and duplicates are removed | ADR-0013, T-0075 |
| G07 | P0 | Power menu, quick settings and on-screen volume or brightness | Each works in the chosen shell | T-0032 |
| G08 | P0 | Wallpaper, theme, cursor and night light | The chosen shell or a named tool owns each | ADR-0013 |
| G09 | P0 | Shell plugins have no reproducible install or update path | Plugins are pinned, or an exception is recorded | ADR-0021 |
| G10 | P0 | Monitor layout, GPU, scaling and hotplug | `niri msg outputs` is captured and reconnecting works on the laptop | T-0032 |
| G11 | P0 | Screenshots and screen sharing | Both work on the laptop, including with two monitors | ADR-0036, T-0032 |
| G12 | P0 | File manager and file chooser | The owner picks after a test of Nautilus and Double Commander | ADR-0079, T-0032 |
| G13 | P0 | Rollback and data restore on the laptop | A distinct older generation boots, a mount-only rescue is rehearsed and data is restored | ADR-0049 |
| G14 | P0 | Validation, pilot and shell regression checks | The checks pass on real graphics hardware, not only in a guest | T-0032 |
| G15 | P0 | Login screen comparison | tuigreet is confirmed, or ReGreet or gtkgreet replaces it | ADR-0041 |
| G16 | P0 | Old migration instructions are stale | Each guide is corrected or marked as history | T-0033 |
| G17 | P0 | Emergency recovery of a broken session | A text console recovers a dead locker, a shell crash, a display failure and a broken shortcut | T-0032 |
| G18 | P0 | Portal shortcuts, secrets and routing | Each portal interface has one working provider | ADR-0080, T-0032 |
| G19 | P0 | Links and file types | Web, mail, VS Code, PDF and folder links open the right app | ADR-0027, T-0032 |
| G20 | P0 | Input methods and accessibility | English, Russian, Compose and keyboard-only use work | T-0032 |
| G21 | P0 | Lid, suspend and resume security | The screen locks before suspend, and resume asks for a password | T-0032 |
| G22 | P0 | GNOME parts are not retired one by one | Each part is listed as kept or removed | ADR-0047, T-0033 |
| G23 | P0 | Launcher and VS Code projects | The chosen launcher opens and focuses the right project | ADR-0048, T-0031 |
| G24 | P0 | Audio, network, Bluetooth and removable drives | Microphone, sound routing, Wi-Fi and safe eject work | T-0032 |
| G25 | P0 | Update ownership and how many generations to keep | One tool updates, and rollback is proven | ADR-0063, T-0029 |
| G26 | P0 | Privacy during capture | Sensitive windows can be left out of a screen share | ADR-0036, T-0032 |
| G27 | P0 | Acceptance of the Niri-only host | The exact system is built and signs in from a blank disk | T-0029, T-0032 |
| G28 | P0 | User environment and installer choice | An empty home gets its config, terminal, launcher and commands | T-0042 |
| G29 | P0 | Heavy jobs can still slow the session | The laptop session check passes, and the VS Code limit is decided | T-0064 |
| G30 | P0 | Firmware updates and drive health are off | The existing module is enabled; flashing stays manual | ADR-0037 |
| G31 | P0 | The terminal font is not installed | JetBrainsMono Nerd Font is declared and icons show | ADR-0025 |
| G32 | P0 | No image viewer or media player | One of each is tested and declared | ADR-0036 |
| G33 | P0 | F1 may send a media key instead of opening Brave | The key is tested on the laptop, and the module is imported only if needed | ADR-0027 |
| G34 | P0 | The time zone is unset, so the clock shows UTC | The zone is set and checked at first login | ADR-0049 |
| G35 | P0 | `p7zip`, Neovim, lazygit, delta and difftastic are missing | The owner chooses which parts of `dev.nix` Niri gets | ADR-0028, T-0042 |
| G36 | P0 | No container engine | A project needs one and it is installed, or the row says not needed | ADR-0030 |
| G37 | P0 | `nix-ld` is off, so some downloaded programs will not start | A real failure is recorded and it is enabled, or it stays off on purpose | ADR-0026 |
| G38 | P0 | Printing and scanning are off, with no decision | The owner says whether a printer or scanner is used | New ADR only if yes |
| G39 | P0 | External monitor brightness cannot be changed | `ddcutil` is tested, or the gap is accepted | T-0032 |
| G40 | P0 | Fingerprint and thermal services are off | The laptop's reader and CPU are checked | ADR-0041, T-0032 |
| G41 | P0 | No secret store for system services | A service needs one and an ADR selects it, or the owner defers it | New ADR when needed |
| G42 | P0 | Secure Boot is off | The owner decides after recovery works on the laptop | New ADR |
| G43 | P0 | No email client decision on any system | The owner chooses webmail or a client | ADR-0033 |

### D: missing decisions, pages and comparisons

| ID | Priority | Gap | Closed when | Home |
| --- | --- | --- | --- | --- |
| D01 | P0 | Batch 1 is unanswered: installed choices still count as unapproved | The owner accepts or rejects each row in batch 1 | Batch 1 below |
| D02 | P0 | Batch 2 is unanswered: real choices are open | Each row in batch 2 has an answer in its ADR | Batch 2 below |
| D03 | P0 | Batch 3 is unanswered: the laptop's extra tools are not chosen | Each row in batch 3 has an answer | Batch 3 below |
| D04 | P0 | Three label changes were the agent's choice | The owner confirms or reverses them | ADR-0045, 0053, 0043 |
| D05 | P0 | Which apps start automatically is proposed but not approved | The owner answers the seven questions, and a test checks the approved list | ADR-0081 |
| D06 | P0 | No page shows what is evaluated, built, booted and proven on each platform | One support page exists and is kept current | ADR-0019, ADR-0021 |
| D07 | P0 | No native Apple Silicon build runs | One build passes on that hardware or in hosted CI | T-0070 |
| D08 | P0 | Commands have few expected-output tests | The pattern in `tests/bash/system-setup.bats` covers the main commands | T-0020 |
| D09 | P0 | No Linux file-name search tool is chosen | Vicinae file search is tested first, then compared | ADR-0055, T-0067 |
| D10 | P0 | No disk usage tool is chosen | dua, gdu and ncdu are compared on one read-only folder | ADR-0056 |
| D11 | P0 | No annotation tool is chosen for Wayland | Satty and Swappy are tested against Flameshot | ADR-0057 |
| D12 | P0 | No PDF editor is chosen | Annotate, fill, save and reopen pass with dummy files | ADR-0058 |
| D13 | P0 | The Nix package finder has no measurements | Index size, speed and stale entries are measured in a guest | ADR-0065 |
| D14 | P0 | No Linux tool for cloud file transfer is chosen | The owner names a cloud provider, or says none is needed | ADR-0061 |
| D15 | P0 | The health indicator in the desktop bar waits for the monitor trial | ADR-0069's trial ends and ADR-0070 is decided | ADR-0070, T-0069 |
| D16 | P0 | The password manager for work PCs waits on employer policy | The owner checks it, then installs by hand | ADR-0039 |
| D17 | P0 | Herdr has not been compared | Five real sessions are recorded | ADR-0053 |

### U: decided but not finished

| ID | Priority | Gap | Closed when | Home |
| --- | --- | --- | --- | --- |
| U01 | P0 | Windows settings have no snapshot, apply or rollback step | T-0055 T4 and later steps pass on Windows | ADR-0020, T-0055 |
| U02 | P0 | Windows telemetry settings and work-PC detection are not built | T-0055 T8 passes | ADR-0035, T-0055 |
| U03 | P0 | The NVIDIA profile is not captured | It is exported from the Windows PC and reviewed | ADR-0034, T-0055 |
| U04 | P0 | Beekeeper Studio, and the Mac and Windows database entries, are missing | A ticket allows them and they are declared | ADR-0024 |
| U05 | P0 | IINA is not declared on macOS | It is declared and opens a video | ADR-0036 |
| U06 | P0 | The Git editor is not set per host | A failing template test exists first, then the setting | ADR-0008, T-0047 |
| U07 | P0 | AI command-line tools have no install-only-when-missing script | The script passes and changes nothing on a second run | ADR-0006, T-0047 |
| U08 | P0 | zsh does not match the main shell yet | Parity passes and the owner ends the trial | ADR-0017, T-0036 |
| U09 | P0 | Nobody owns the audit before two context packers are removed | The audit is done and both are removed | ADR-0032, T-0042 |
| U10 | P0 | Settings are not compared across systems | The NixOS inventory, baseline and overrides exist | ADR-0010, T-0048 |
| U11 | P0 | The `op` command is absent on Niri | The owner says whether the laptop needs it | ADR-0023 |
| U12 | P0 | Nothing warns when two tools install the same command, and some packages were installed by hand | The warning exists, and hand-installed packages are declared or removed | ADR-0078 |
| U13 | P0 | The Claude remote-control and background-session services were made by hand, so the repository cannot review or rebuild them | They are declared, or listed as machine-local on purpose | ADR-0081 |

### H: built, but not proven on a real machine

| ID | Priority | Gap | Closed when | Home |
| --- | --- | --- | --- | --- |
| H01 | P0 | Docker on WSL | A container runs on the WSL PC | ADR-0003 |
| H02 | P0 | Tailscale reached from WSL | WSL reaches one host through Windows | ADR-0004 |
| H03 | P0 | Git hooks at push on Windows | One push from the Windows clone runs them | ADR-0005, T-0051 |
| H04 | P0 | Restore of a WSL export | A saved export imports and starts | ADR-0007 |
| H05 | P0 | Ubuntu on WSL | The Ubuntu checks pass | ADR-0015, T-0040 |
| H06 | P0 | Claude status line on Windows | It shows correctly in Windows Terminal | ADR-0016, T-0052 |
| H07 | P0 | App import on Windows | One `winget import` is recorded, with its failures | ADR-0043, T-0041 |
| H08 | P0 | Taskbar pins on Windows 11 Home | The script runs and the pins stay | ADR-0044 |
| H09 | P0 | First run on a real Mac | The order in T-0046 is completed | T-0046 |
| H10 | P0 | Cold bootstrap install | One cold install passes in a disposable machine | ADR-0067, T-0071 |
| H11 | P0 | Release verification in hosted CI | The workflow runs once on `main` | ADR-0066, T-0070 |
| H12 | P0 | Heavy-job limits for a real job | A baseline exists and one real job uses `heavy-run` | ADR-0068, T-0076 |
| H13 | P0 | Memory-pressure monitor | Seven warn-only days are recorded on one Linux host | ADR-0069, T-0069 |
| H14 | P0 | Laptop lock, suspend, monitor reconnect, screen sharing, older generation and rescue USB | Each is recorded on the laptop | ADR-0012, 0047, 0049, T-0032 |
| H15 | P0 | Btrfs on a physical disk; its speed limits were missed in the guest | The owner accepts the results, then a blank-disk trial passes | ADR-0051, T-0066 |
| H16 | P0 | Secret storage after a reboot on Niri | A secret is stored and read back | ADR-0080 |
| H17 | P0 | The main Linux PC has no recorded host profile (`detect-host.sh --source` prints `default`) | The installer has recorded `linux-desktop` | ADR-0029, T-0044 |
| H18 | P0 | Desktop memory changes and bounded Vicinae indexing | Both are activated and checked on the live desktop | T-0067, T-0068 |
| H19 | P0 | On the GNOME desktop, `vicinae.service` and its focus tracker have been stopped since 2026-12-19, and Vicinae runs outside its service. The cause is unknown | The cause is found and the service runs it again | T-0067, ADR-0081 |
| H20 | P0 | The GNOME desktop has no `smartd` or `fwupd`, although `sys-setup` offers them | They are applied and report, or the owner declines | ADR-0037 |

### C: contradictions and defects in code and documents

Reading found these. None was fixed here, because this ticket changes documents only.

| ID | Priority | Gap | Closed when | Home |
| --- | --- | --- | --- | --- |
| C01 | P0 | `home/dot_gitconfig.tmpl` rebases on pull, while ADR-0009 requires fast-forward | The setting and the ADR agree | ADR-0009 |
| C02 | P0 | `sys-cleanup --gc` exits 2 on `linux-niri` without saying why, and the README describes only the other hosts | The command explains itself, and the README covers Niri | T-0020 |
| C03 | P0 | `sys-update` behaves differently on Niri and elsewhere under one name | The names or the help text make the difference clear | ADR-0074, T-0020 |
| C04 | P0 | The committed Niri tests lack the file-chooser and keyring checks. Those results used a test override that was never committed | The checks are committed and pass | T-0032 |
| C05 | P0 | `mise run cleanup:gc` deletes without a preview or a question | It previews first | ADR-0074 |
| C06 | P0 | `mise run vscode:extensions` installs, although its bare name does not say so | The name or default follows ADR-0074 | ADR-0074 |
| C07 | P0 | `docs/plans/migration/implementation.md` shows an unpinned Nix installer command | It uses the pinned installer | T-0071 |
| C08 | P0 | The `sys-update` version report has a spacing defect (`ops/update-version-report.sh`) | The output is aligned and tested | T-0010 |
| C09 | P0 | Comments in `ops/windows/` and `tests/windows/` name ADR-0020 and ADR-0035 as the contract, which moved | They name the T-0055 specification | T-0055 |
| C10 | P0 | `tests/bash/starship-untracked.bats` test 6 fails, and failed before this review | The cause is found and the test passes unweakened | This ticket, until one takes it |
| C11 | P0 | Two extra Nix caches have no measured benefit | They are measured, and only useful ones stay | ADR-0075 |
| C12 | P0 | Pins for GitHub Actions, the installer and the WSL image have no owner or review date | The owner accepts an interval | ADR-0076 |
| C13 | P0 | ADR-0047, 0048, 0041, 0049, 0038 and 0071 still hold research or test details that belong elsewhere | Each is moved as listed under "Considered, not changed" | Agent, with each next edit |
| C14 | P0 | `sys-update rollback` does three different things. It switches the user profile on Home Manager hosts, restores only files on macOS, and picks a system for the next boot on `linux-niri`. The README command table gives only the first | One table says which undo to use for what broke | T-0020 |
| C15 | P0 | Readers cannot reach some pages by links. Two agents counted 17 and 20 outside `docs/work`, under different rules; 13 of them are lasting guides or references. No check covers this, or links to a missing heading (none is broken today) | The lasting pages are linked, and a test covers headings and those pages. Recommended: leave out archived tickets and evidence | This ticket |
| C16 | P0 | `.claude/rules/project.md` tells agents to run `bats tests/bash`, which skips the scratch `HOME` and guards in `ops/run-bats.sh` | It names `mise run test:bash` | After the other session releases the file |
| C17 | P0 | One wrong field makes `ops/check-docs-frontmatter.py` print about 79 KB, which hides the problem | It prints one line per problem and still fails; tests cover unknown errors too | This ticket |
| C18 | P0 | No test compares an ADR's date, platforms and title with its index row. Today only the ADR-0066 heading breaks the format | `adr-contract.bats` compares all three | This ticket, after B03 |

### B: waiting for another session's edits

These files had uncommitted changes from other work, so they were left alone.

| ID | Priority | File | Still to do |
| --- | --- | --- | --- |
| B01 | P0 | ADR-0014 | Plainer title "Configuration ownership: one tool per concern"; remove the pointer to superseded ADR-0060; name `linux-niri` in the system-services row |
| B02 | P0 | ADR-0033 | Split backup into its own record and add the Kopia notes kept in ADR-0061 |
| B03 | P0 | ADR-0066 | Standard title line, a "Decision" heading and a plainer title |
| B04 | P0 | `docs/work/index.md` | Add the row for this ticket |
| B05 | P0 | `AGENTS.md` | Mention the new rule files for agents other than Claude |
| B06 | P0 | The session re-entry guide in the managed agent docs | It is deleted in the worktree, but the context economy guide still links to it. Restore it or remove the link |

## Owner questions

These are the main questions. Each ADR gives the reasons, and any smaller questions, in its "Open decisions" section.

### Batch 1: agree to the records

Most of these describe what is already installed or done by hand. **A yes changes the records only.** It does not run, install, remove or apply anything, and it does not approve the actions in batches 2 and 3.

| ADR | Accept as recorded |
| --- | --- |
| 0021, 0078 | The remaining app-parity rules, `linux-niri` as a personal host, and the rule that each command has one installer (the check that would warn is not written) |
| 0022, 0025, 0026, 0027 | Browsers, terminal set, editors, and the Linux and macOS desktop tools (except the Niri launcher and clipboard) |
| 0024, 0028, 0079 | Sequel Ace and the `mysql` command, disk and archive tools (including WinDirStat, installed by hand on work PCs), and the current file managers |
| 0029, 0030, 0031, 0032 | Tailscale on personal machines only, OpenSSH everywhere, one Docker engine per host, and the developer and AI tools installed today |
| 0036, 0037, 0064 | The screenshot, media and PDF apps in use, the monitoring tools in use, and btop without a graphical monitor |
| 0041, 0049, 0050 | tuigreet, the staged install order, and the home folders on Niri |
| 0054 | Keep the current memory limits, never empty swap automatically, and add no new process killer (items 1, 4 and 7) |
| 0001, 0011 | Mark both `decided` |
| 0077 | Publish no install images for now |

### Batch 2: real choices, most important first

| Priority | ADR | Question | Recommended |
| --- | --- | --- | --- |
| P0 | 0063 | Never delete system generations by age alone? `ops/system-setup.sh` still sets a 14-day limit | Yes, then fix the script |
| P0 | 0033 | Where is the Kopia repository, and when is one real project restored from it? | Before personal data moves to the laptop |
| P0 | 0075 | Stop `sys-setup --apply` adding your user to `trusted-users`? It gives that user root-level power | Yes, after checking that updates still work |
| P0 | 0082 | Use the eight questions and the risk signs for every new tool as written? | Yes |
| P0 | 0081 | Accept the start rules, and open the Codebase Memory page by hand? | Yes. Start OpenClaw by hand too, unless you message it daily |
| P0 | 0051 | Accept the slower Btrfs results for a blank-SSD trial only? | Yes; ext4 stays the default |
| P0 | 0072 | Allow TRIM on encrypted disks after a trial, although it shows which blocks are free? | Yes |
| P0 | 0071 | Microsoft Office for work on Windows and macOS, LibreOffice at home unless the trial favours ONLYOFFICE? | Yes |
| P0 | 0013 | Stop at the first Niri shell that passes, skip iNiR and COSMIC unless both candidates fail, and accept the listed trial limits? Had you already chosen Noctalia? | Yes |
| P0 | 0042 | Allow NixOS-WSL at work when IT approves, and fold the rule into ADR-0015? | Yes |
| P0 | 0009 | Keep fast-forward only for `main`, and correct `pull.rebase = true`? | Yes |
| P0 | 0069 | Run the warn-only monitor on one Linux host for seven days? | Yes, after the guest checks |
| P0 | 0074 | Adopt the command naming rules and make `cleanup:gc` preview first? | Yes |
| P0 | 0052, 0073 | Add step counts and timings, then measure before any partial update? | Yes |
| P0 | 0029 | Run `sys-install --host linux-desktop` once? This runs the full installer, and a later `sys-setup --apply` then turns Tailscale on by default | Yes, when you have time to watch it |
| P0 | 0032 | Move Copilot on macOS from Homebrew to Nix? | Yes, after a build test on a Mac |
| P0 | 0005 | Install the Git hooks right after the base tools, so a stopped install still has them? | Yes |
| P0 | 0010 | Mark it `partly-decided`, because where overrides live is still open? | Yes |
| P0 | 0075 | Measure the two extra Nix caches on the pilot host and keep only what helps? | Yes |
| P0 | 0076 | Review Actions, installer and WSL image pins monthly? | Yes |
| P0 | 0040 | Create Scratch and Archive on the Mac, with report-only cleanup? | Yes |
| P0 | 0038 | Drop the route that prepares an SSD attached to the running PC? | Yes |
| P0 | 0018, 0062 | Build a setup wizard, or automatic text expansion? | No to both for now |

### Confirm three label changes made in this review

These follow the label definitions, but the choice was the agent's. Say so if you want one reversed.

| ADR | Change | Reason |
| --- | --- | --- |
| 0045 | `proposed` to `superseded` by 0013 | Both chose the Niri shell. The open points moved to 0013 as questions |
| 0053 | `proposed` to `trial` | You asked for the Herdr trial, and the launcher exists |
| 0043 | `decided` to `decided-unverified` | No `winget import` run is recorded |

### Batch 3: what the Niri laptop should get

| ADR | Tool | Recommended |
| --- | --- | --- |
| 0025 | JetBrainsMono Nerd Font | Yes; the terminal is configured for it |
| 0037 | Firmware and drive-health services | Yes; firmware updates stay manual |
| 0028, 0036 | An archive tool, an image viewer and `mpv` | Yes, after a short test |
| 0026, 0031 | Neovim, lazygit, delta and difftastic | Yes |
| 0008 | `code --wait` as the Git editor | Yes |
| 0023 | The `op` CLI | Only once the laptop does development work |
| 0030 | Docker | Only when a project needs it |

## Names, collisions and splits

| Finding | What changed |
| --- | --- |
| 0013 and 0045 both chose the Niri shell, with different rules | 0013 keeps it, because it records the trial order you chose. Its "stop at the first pass" rule has no recorded approval, so it is now a question. 0045 is superseded and stays as history |
| 0046 was a 7,000-word register, not a decision | It now holds one rule. The tables moved to the [Niri desktop register](../../../platforms/nixos/niri-desktop-register.md) |
| 0060 and 0065 had the same title | Both were renamed |
| 0028 and 0055 preferred different Linux file managers | One comparison in 0079; the disagreement is stated there |
| 0021 also held the one-installer rule | Split into 0078 |
| 0023 also compared secret services | Split into 0080 |
| 0051 also held TRIM and all test logs | TRIM is 0072. Test logs moved to [T-0066 evidence](../T-0066-btrfs-niri-storage/evidence/) |
| 0052 also designed partial updates | Split into 0073 |
| 0069 repeated 0054, 0068 and other records | Cut to the monitor and its alerts |
| 0020 and 0035 carried a full implementation contract | Moved to the [T-0055 specification](../T-0055-windows-safe-settings/spec.md) |
| 0053 was `proposed`, but the owner had asked for the trial | Status is `trial` |
| 0043 was `decided`, with no recorded import run | Status is `decided-unverified` |
| Many titles named the winner or the mechanism | Titles now start with the subject. File names did not change, so links stay valid |

New records for decisions nobody had written down: 0074 (commands), 0075 (Nix caches and trust), 0076 (dependency updates) and 0077 (published images). What starts automatically is 0081. The check for new tools and tickets is 0082.

### Considered, not changed

| Record | Suggested change | Why it stayed | Next action |
| --- | --- | --- | --- |
| 0027 | Split by platform | One owner answer covers the Windows rows, and the Niri text now points to its own records | Split only if a platform needs its own approval |
| 0036 | Split by job | The Linux jobs already have their own records | None |
| 0032, 0071 | Split out packers, or document preview | A reader would open two records for one answer | Split 0071 when a viewer is chosen |
| 0004, 0029 | One Tailscale record | They cover different hosts, and 0029 now says so | None |
| 0047 | Move candidate research and the old PC's retirement gates | Useful, but not needed to find the decision | Agent: move to `docs/research/` and the Niri migration plan at the next edit |
| 0048 | Move the VS Code test matrix to T-0031 | The laptop check still uses it | Agent: move after that check |
| 0041, 0049 | Move trial checks and shell steps to T-0032 | T-0032 is large and in use | Agent: move when the laptop checks close |
| 0038 | Move the progress paragraph to T-0032 | Many Niri records share that paragraph style | Agent: replace all of them with register links together |

## Compared with other repositories

**The test for selection:** it closes a gap that exists here, keeps one owner per concern, and makes a result easier to reproduce or a decision easier to trust. Popular but overlapping ideas were refused.

The GitHub repositories could not be opened in this session. Their rows use the owner's pasted review of 2026-12-22, web search and evidence in T-0020. **What those projects do is therefore reported, not verified; the state of this repository was checked.** The AWS study repository and the assessment template were read locally.

Priorities here rank improvements. They do not change the gap backlog.

### Selected

| Priority | From | Improvement | Why it earns a place | Home |
| --- | --- | --- | --- | --- |
| P0 | kourtni/dotfiles | Build the Mac system on Apple Silicon, with the shell tests | CI only evaluates it on Linux. Run it once by hand; add a schedule only if the time is worth it | T-0070, D07 |
| P0 | AWS study repository | One "Which undo do I need?" table, with a short glossary | A wrong guess about rollback costs most during a failure | C14 |
| P0 | AWS study repository | Tell Codex to read the path rules | Claude loads them by path; Codex gets no pointer | B05 |
| P1 | kourtni/dotfiles | Test newer inputs on a schedule, in a temporary copy | Warns before `sys-update` fails. It must only report: `sys-update` stays the only writer of the lock | ADR-0076 |
| P1 | timblaktu/nixcfg | Repeat a clean WSL install from a named commit, then run it again | One real install is recorded, at `531c4d8`. A repeat proves the current code and that a second run is safe | T-0047, T-0040 |
| P1 | sebastienrousseau/dotfiles | Expected-output tests for `sys-readiness` and the Niri maintenance command | These outputs guide decisions. One such test exists already, so no new tool is needed | T-0020, D08 |
| P1 | sebastienrousseau/dotfiles | A support page: evaluated, built, booted, real host | Every cell links to dated proof, or says unknown | D06 |
| P1 | AWS study repository | A test for broken links, anchors and unreachable pages | The rule exists, but nothing checks it | C15 |
| P1 | AWS study repository | A path rule for tests that names the isolated runner | Direct `bats` runs skip the safety guards | C16 |
| P1 | Owner's assessment template | Dated evidence, remaining risk and recheck reasons for new tools | **Done** in ADR-0082 | ADR-0082 |
| P2 | AWS study repository | Check that every active ticket has an index row | T-0078 is missing one today | B04 |

### Nothing selected

| Repository | Decision | Reason |
| --- | --- | --- |
| borland502/nix-config | 0 now | Closest match, so most of it exists here. Go Task and Scoop would add second owners. SOPS waits for G41 |
| eh8/chenglab | 0 now | Published images need upkeep and a privacy check for no current user (ADR-0077). Impermanence adds data-loss risk before restore is proven (S02) |
| dc-tec/nixos-config | 0 now | ZFS reopens ADR-0051. An own cache adds a signing key and a service without a measured need (ADR-0075) |
| tskovlund/nix-config | 0 | Private identity is already a gitignored local file. A second flake would add an input to keep in step |
| nixcafe-develop/nix-config | 0 | Host templates suit many machines. Here they would be an abstraction with one user |
| natsukium/dotfiles, mwdavisii/nyx | 0 | Module style and breadth, with no gap that they close |
| nix-config-pavlo, nixos-config (local clones) | 0 more | The useful Niri points are already in the [reference review](../../../research/niri-reference-bpavlo-nix-config.md) |
| The other 15 or so in the pasted catalogue | 0 | One line of description each is too little evidence to select from. Look at Keobkeig/nixos-config only if the Niri shell trial gets stuck |

**Refused because they would weaken this repository:** a second task runner, native package managers beside Nix, bots that change the lock, updates merged because a build passed, and automatic age-based clean-up. Installer fuzzing and signed releases wait until something is published.

## Books and local references used

Read through the [QMD library](../../../guides/qmd-library.md). Open a passage with `qmd --index library get "<path>:<line>"`. The paths below leave out the author and year.

| Source | QMD path and lines | Used for |
| --- | --- | --- |
| *Touch Design for Mobile Interfaces*, ch. 11 | `ebooks/programming/UI and UX/Touch Design for Mobile Interfaces`, 8629-8661 | Grouping by question, because people arrive by search |
| *The PARA Method* | `pm/The PARA Method`, 642-648 | Putting open, actionable items first |
| *Making Work Visible*, "Create an Aging Report" | `pm/Making Work Visible`, 2178-2210 | Looking for decisions that have not moved |
| *Making Things Happen*, ch. 7 and 8 | `pm/Making Things Happen`, 5514-5546 and 6091-6118 | One owner per open question; always compare with doing nothing |
| *Clean Code*, "Use Intention-Revealing Names" | `library/programming/Refactoring Testing/txt/Clean Code and Coder Collection`, 1607-1612 | Subject-first titles |
| *Refactoring*, ch. 3, "Mysterious Name" | `library/programming/Refactoring Testing/txt/Refactoring`, 3955-3969 | Treating a hard-to-name record as a sign to split |
| *Practical UI*, on the inverted pyramid and progressive disclosure | `ebooks/programming/UI and UX/Practical UI`, 14030-14048 and 2849-2856 | The answer first, evidence later |

The library has no book dedicated to learning, technical writing or decision records. From the AWS study repository came rules that load by path, one owner per explanation, and "use when / avoid when" comparisons. Its quizzes, lesson structure and `justfile` were left out on purpose.

## Every ADR and its next action

| ADR | Title | State | Who | Next action |
| --- | --- | --- | --- | --- |
| [0001](../../../architecture/decisions/0001-wsl2-base-nixos-wsl.md) | WSL2 system setup: NixOS-WSL with sys-setup and Home Manager | Built, checks open | Owner | Agree that the record may become `decided` |
| [0002](../../../architecture/decisions/0002-windows-provisioning-bootstrap-winget.md) | Windows provisioning is one PowerShell bootstrap; winget is the only package manager | Implemented | None | Done |
| [0003](../../../architecture/decisions/0003-docker-on-wsl-one-engine-in-nixos.md) | Docker on WSL is one declarative engine inside NixOS-WSL | Built, checks open | Hardware | Enable Docker on the WSL PC and test it |
| [0004](../../../architecture/decisions/0004-tailscale-on-windows-only.md) | Tailscale on a WSL PC: Windows host only | Built, checks open | Owner | Log in to Tailscale on Windows and reach one host from WSL |
| [0005](../../../architecture/decisions/0005-commit-tooling-first-hooks-everywhere.md) | Git hooks and secret scanning: installed before the first commit | Built, checks open | Hardware | Push once from the Windows clone and close T-0051 |
| [0006](../../../architecture/decisions/0006-ai-clis-claude-code-and-codex.md) | AI coding CLIs: Claude Code and Codex, installed only when missing | Partly built | Agent | Build the install-only-when-missing script (T-0047) |
| [0007](../../../architecture/decisions/0007-safety-net-restore-points-and-pinned-downloads.md) | WSL setup recovery: restore points, exports and pinned downloads | Built, checks open | Hardware | Import a saved WSL export and record the result |
| [0008](../../../architecture/decisions/0008-git-editor-per-host-profile.md) | Git editor per host profile | Selected, not built | Agent | Write the failing template test, then set the editor (T-0047) |
| [0009](../../../architecture/decisions/0009-two-machines-one-history.md) | Git sync between machines: fast-forward only, desktop first | Policy | Owner | Settle fast-forward against `pull.rebase = true` |
| [0010](../../../architecture/decisions/0010-cross-os-settings-inventory-first.md) | Cross-OS settings: inventory before alignment | Partly built | Agent | Record the NixOS settings inventory (T-0048) |
| [0011](../../../architecture/decisions/0011-windows-edition-and-apps.md) | Windows edition (Home is enough) and where each app is decided | Partly built | Owner | Agree that the record may become `decided` |
| [0012](../../../architecture/decisions/0012-desktop-compositor-gnome-niri-hyprland.md) | Desktop compositor: GNOME, Niri or Hyprland | Built, checks open | Hardware | Check lock, suspend and monitor reconnect on the laptop (T-0032) |
| [0013](../../../architecture/decisions/0013-desktop-shell-bar-notifications-trial.md) | Desktop shell for Niri: bar, notifications and tray | In trial | Hardware | Run the Dux trial on the laptop (T-0032) |
| [0014](../../../architecture/decisions/0014-tool-stack-recap.md) | Tool stack recap: one owner per concern | Policy | Agent | Apply the title and stale-pointer fixes once the file is free |
| [0015](../../../architecture/decisions/0015-wsl-distro-selection-nixos-or-ubuntu.md) | WSL distro: NixOS-WSL by default, Ubuntu supported; one profile | Built, checks open | Hardware | Run the Ubuntu checks (T-0040) |
| [0016](../../../architecture/decisions/0016-native-windows-claude-status-line.md) | Claude Code status line on native Windows | Built, checks open | Hardware | Run the status-line step on the Windows PC (T-0052) |
| [0017](../../../architecture/decisions/0017-interactive-shell-fish-or-zsh.md) | Interactive shell: fish as primary, on trial against zsh | In trial | Agent | Finish zsh parity (T-0036), then the owner ends the trial |
| [0018](../../../architecture/decisions/0018-interactive-config-manager-frontend.md) | Setup wizard: an optional frontend for choosing profile and groups | Needs owner | Owner | Accept, defer or reject the wizard |
| [0019](../../../architecture/decisions/0019-platform-scope-linux-macos-wsl2-first.md) | Platform scope: Linux, macOS and WSL2 first; Windows stays bounded | Policy | None | In force |
| [0020](../../../architecture/decisions/0020-windows-safe-settings-snapshot-first.md) | Windows settings: committed snapshot, opt-in apply and rollback | Partly built | Agent | Build the snapshot step (T-0055 T4) |
| [0021](../../../architecture/decisions/0021-cross-platform-parity-and-profiles.md) | Cross-platform app parity, native exceptions and host profiles | Policy | Owner | Accept the remaining parity rules |
| [0022](../../../architecture/decisions/0022-browsers.md) | Browsers: Brave stable everywhere, Firefox secondary | Built, checks open | Owner | Accept the recorded browser rows |
| [0023](../../../architecture/decisions/0023-password-managers-and-secrets-cli.md) | Password managers and developer secrets CLI | Partly built | Owner | Say whether the Niri laptop needs `op` |
| [0024](../../../architecture/decisions/0024-database-clients.md) | Database clients: Beekeeper Studio everywhere, DBeaver on macOS, HeidiSQL on Windows | Partly built | Agent | Add Beekeeper and the Mac and Windows entries after a ticket allows it |
| [0025](../../../architecture/decisions/0025-terminal-environment.md) | Terminal, multiplexer, prompt and font | Built, needs owner | Owner | Accept the installed terminal set and a Linux Nerd Font |
| [0026](../../../architecture/decisions/0026-editors-and-ides.md) | Code editors and IDEs by platform | Built, checks open | Owner | Accept the recorded editor rows |
| [0027](../../../architecture/decisions/0027-launcher-clipboard-windows-input-macos-ux.md) | Launcher, clipboard, window and input tools by platform | Partly built | Owner | Accept the recorded Linux and macOS rows |
| [0028](../../../architecture/decisions/0028-files.md) | Disk usage, duplicate finders and archives by platform | Built, checks open | Owner | Accept the recorded rows |
| [0029](../../../architecture/decisions/0029-networking-and-remote-access.md) | Tailscale, SSH and file transfer by profile | Built, checks open | Owner | Accept the recorded rows; decide when to run `sys-install --host linux-desktop` |
| [0030](../../../architecture/decisions/0030-containers-and-local-services.md) | Docker and containers: command line and engine per host | Built, needs owner | Owner | Accept the container set that runs today |
| [0031](../../../architecture/decisions/0031-dev-runtimes-git-clients-api-client.md) | Dev runtimes, Git clients and API client | Built, needs owner | Owner | Accept the developer tools that are installed today |
| [0032](../../../architecture/decisions/0032-ai-clis-context-tools-and-desktop-apps.md) | AI command-line tools, context packers and desktop apps | Partly built | Agent | Audit, then remove the two context packers |
| [0033](../../../architecture/decisions/0033-communication-sync-notes-and-backup.md) | Communication, sync, notes and backup: Kopia plus Time Machine | Partly built | Owner | Choose the Kopia location and restore one real project |
| [0034](../../../architecture/decisions/0034-nvidia-3d-settings-as-code.md) | Windows NVIDIA 3D settings: captured profile, personal PCs only | Selected, not built | Hardware | Capture the NVIDIA profile on the Windows PC (T-0055) |
| [0035](../../../architecture/decisions/0035-windows-telemetry-reduction.md) | Windows telemetry: reduced on personal PCs, untouched on work PCs | Partly built | Agent | Build work-PC detection (T-0055 T8) |
| [0036](../../../architecture/decisions/0036-screenshots-media-images-and-pdf.md) | Screenshots, media players, image editors and PDF apps per OS | Partly built | Agent | Add IINA on macOS; test a viewer and `mpv` on Niri |
| [0037](../../../architecture/decisions/0037-system-monitoring-diagnostics-device-software.md) | System monitoring, diagnostics and device software | Built, needs owner | Owner | Accept the recorded rows and drive monitoring on Niri |
| [0038](../../../architecture/decisions/0038-disko-nixos-anywhere-fresh-hosts.md) | Disk layout for new NixOS installs (Disko, LUKS2) | Partly built | Owner | Keep or drop the attached-SSD route |
| [0039](../../../architecture/decisions/0039-windows-work-password-manager.md) | Windows work PCs: KeePassXC or Bitwarden, installed by hand | Selected, not built | Owner | Check employer policy, then install by hand |
| [0040](../../../architecture/decisions/0040-macos-home-layout-and-cleanup-policy.md) | macOS home folders and report-only cleanup | Needs owner | Owner | Accept the two folders and report-only cleanup |
| [0041](../../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md) | Login greeter: tuigreet on Niri, GDM on GNOME | Built, needs owner | Owner | Confirm tuigreet |
| [0042](../../../architecture/decisions/0042-wsl-ubuntu-on-corporate-machines.md) | WSL2 on corporate machines: Ubuntu when IT requires a standard distro, NixOS-WSL otherwise | Needs owner | Owner | Allow NixOS-WSL at work when IT approves |
| [0043](../../../architecture/decisions/0043-windows-winget-app-manifests.md) | Windows apps: one winget import manifest per profile, run by hand | Built, checks open | Hardware | Run `winget import` once and record failures |
| [0044](../../../architecture/decisions/0044-windows-taskbar-pins-script.md) | Windows taskbar: pin and unpin apps with a user-run script | Built, checks open | Hardware | Run the pin script on Windows 11 Home |
| [0045](../../../architecture/decisions/0045-niri-windows-like-desktop-shell-ux.md) | Niri desktop shell: taskbar, dock, window controls, features and ecosystem | Superseded | None | Replaced by ADR-0013 |
| [0046](../../../architecture/decisions/0046-niri-desktop-installation-decision-register.md) | One owner per Niri desktop component | Partly built | Agent | Work through the gaps in the Niri desktop register |
| [0047](../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) | GNOME components kept and excluded on Niri | Built, checks open | Hardware | Share a window and a screen from the laptop (T-0032) |
| [0048](../../../architecture/decisions/0048-niri-launcher-vscode-project-workflows.md) | App launcher and VS Code project opening on Niri | Built, checks open | Hardware | Press Alt+E with several VS Code projects open |
| [0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md) | Staged installation and recovery of linux-niri | Built, checks open | Hardware | Boot the previous generation and the rescue USB |
| [0050](../../../architecture/decisions/0050-nixos-niri-home-layout.md) | NixOS and Niri home directory layout | Built, needs owner | Owner | Confirm the folder layout |
| [0051](../../../architecture/decisions/0051-nixos-ext4-vs-btrfs.md) | Filesystem for new NixOS installs: Btrfs over ext4 | Built, checks open | Owner | Accept or refuse the missed speed limits before a real-disk trial |
| [0052](../../../architecture/decisions/0052-sys-update-download-build-progress.md) | Show progress and timings during sys-update | Needs owner | Owner | Approve stage counts and timings only |
| [0053](../../../architecture/decisions/0053-agent-aware-terminal-workspaces-herdr.md) | Terminal workspaces for AI agents: tmux, Herdr or Zellij | In trial | Owner | Use Herdr for five sessions and compare |
| [0054](../../../architecture/decisions/0054-linux-memory-pressure-and-workload-isolation.md) | Linux memory limits, swap safety and workload isolation | Built, needs owner | Owner | Accept items 1, 4 and 7 |
| [0055](../../../architecture/decisions/0055-linux-file-search-navigation-and-archives.md) | Linux file-name search and archive tools | Needs evidence | Agent | Test Vicinae file search first |
| [0056](../../../architecture/decisions/0056-linux-disk-usage-and-storage-investigation.md) | Linux disk usage tools | Needs evidence | Agent | Compare dua, gdu and ncdu on one read-only folder |
| [0057](../../../architecture/decisions/0057-wayland-screenshots-and-image-editing.md) | Linux screenshots and image editing | Needs evidence | Agent | Test Satty and Swappy against Flameshot |
| [0058](../../../architecture/decisions/0058-linux-document-and-pdf-productivity.md) | Linux PDF viewing, annotation and page tools | Needs evidence | Agent | Test annotate, fill, save and reopen with dummy PDFs |
| [0059](../../../architecture/decisions/0059-linux-system-resource-monitoring.md) | Linux system resource monitoring and diagnostics | Superseded | None | Replaced by ADR-0064 |
| [0060](../../../architecture/decisions/0060-nix-package-discovery-and-on-demand-execution.md) | Nix package discovery: first comparison | Superseded | None | Replaced by ADR-0065 |
| [0061](../../../architecture/decisions/0061-linux-cloud-storage-transfer-and-recovery.md) | Linux cloud file transfer | Needs evidence | Owner | Name a provider only if one is needed |
| [0062](../../../architecture/decisions/0062-linux-system-wide-text-expansion.md) | Linux text expansion and snippets | Needs owner | Owner | Say whether automatic text expansion is wanted |
| [0063](../../../architecture/decisions/0063-nixos-recovery-retention.md) | Which NixOS generations to keep for rollback | Selected, not built | Owner | Confirm the rule; the 14-day cleanup breaks it today |
| [0064](../../../architecture/decisions/0064-niri-resource-monitoring.md) | Linux resource monitoring tools: btop, cgroups, GPU and network | Built, checks open | Owner | Confirm that btop is enough |
| [0065](../../../architecture/decisions/0065-nix-package-discovery.md) | Find and run Nix packages without installing them | Needs evidence | Agent | Measure index size, speed and stale entries in a test VM |
| [0066](../../../architecture/decisions/0066-immutable-nix-verification.md) | Immutable Nix verification levels | Built, checks open | Owner | Start the verification workflow once on `main` |
| [0067](../../../architecture/decisions/0067-reproducible-nix-bootstrap.md) | Pinned Nix installer and first-run tools | Built, checks open | Agent | Run one cold install in a disposable VM |
| [0068](../../../architecture/decisions/0068-heavy-job-slice-and-queue.md) | Heavy developer jobs: own resource limits and one-at-a-time queue | Built, checks open | Agent | Record a baseline, then move one real job to `heavy-run` |
| [0069](../../../architecture/decisions/0069-workstation-resource-health-and-rollout.md) | Linux and macOS resource health monitor and alert rules | Needs owner | Owner | Allow a seven-day warn-only trial |
| [0070](../../../architecture/decisions/0070-desktop-resource-health-display.md) | Resource health indicator in the desktop bar | Needs evidence | Agent | Wait for the monitor trial in ADR-0069 |
| [0071](../../../architecture/decisions/0071-office-suites-by-profile.md) | Office suites by profile and document preview | Needs owner | Owner | Confirm Office for work; then the personal trial starts |
| [0072](../../../architecture/decisions/0072-luks-trim-on-encrypted-disks.md) | TRIM on encrypted SSDs (LUKS discards) | Needs owner | Owner | Accept or refuse the TRIM privacy cost |
| [0073](../../../architecture/decisions/0073-partial-sys-update-runs.md) | Partial sys-update runs: locked, maintenance and selected inputs | Needs owner | Owner | Allow measurement, then one locked mode |
| [0074](../../../architecture/decisions/0074-command-names-and-safe-defaults.md) | Command names, previews and safe defaults | Needs owner | Owner | Adopt the naming rules |
| [0075](../../../architecture/decisions/0075-nix-binary-caches-and-trust.md) | Nix binary caches and trusted users | Built, needs owner | Owner | Decide whether your user belongs in `trusted-users` |
| [0076](../../../architecture/decisions/0076-dependency-update-ownership.md) | Dependency updates: who updates what, and when | Needs owner | Owner | Accept a monthly review of other pins |
| [0077](../../../architecture/decisions/0077-published-install-images.md) | Publishing ready-made WSL and ISO images | Needs owner | Owner | Agree not to publish images yet |
| [0078](../../../architecture/decisions/0078-one-owner-per-binary.md) | One owner per installed command | Needs owner | Owner | Accept one installer per command |
| [0079](../../../architecture/decisions/0079-file-managers-by-platform.md) | File managers by platform | Needs owner | Owner | Accept the recorded file managers |
| [0080](../../../architecture/decisions/0080-linux-secret-service.md) | Linux Secret Service and keyring provider | Needs evidence | Hardware | Store and read back a secret after a laptop reboot |
| [0081](../../../architecture/decisions/0081-autostart-apps-and-services.md) | What starts at login, at boot or on demand | Needs owner | Owner | Accept the start rules and answer the seven questions |
| [0082](../../../architecture/decisions/0082-new-tool-and-ticket-intake.md) | New tools and tickets: a short check before work starts | Policy | Owner | Confirm the questions and risk signs |

## Acceptance

- [x] Every ADR has one index row, a state that fits its status, and one next action here.
- [x] Every record that answered the same question as another was merged, or says how it differs.
- [x] Every owner question has a recommended answer.
- [ ] The owner answers batch 1.
- [ ] Every row in the gap backlog is closed, or the owner has accepted the gap in writing.
- [ ] The files held by another session are updated.
