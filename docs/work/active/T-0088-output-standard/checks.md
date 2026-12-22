---
documentation:
  schema_version: 1
  id: DOC-0140
  kind: findings
  status: active
  summary: "Output inventory: checks and installers"
  relations:
    related: [T-0088]
  review:
    approval_ref: unknown
    summary_by: agent
---

# Output inventory: checks and installers

This is a snapshot from commit `875c0c39`, taken before the first fixes. [The ticket](ticket.md) says what has changed since. The format itself is in [ADR-0083](../../../architecture/decisions/0083-command-output-standard.md); where a proposal here differs, the ADR wins.

Revision described: `875c0c39`. It includes the new checker output from `01b22f64` (B1, B2).

**From source** means rebuilt from print code, not run.

**Scope.** The assigned area, plus `ops/niri/*` helpers and `ops/install-git-hooks.sh`. `doctor`, `readiness`, `audit` and `update-ui.sh` belong to other agents and appear only as consumers.

## Summary

### Totals

31 outputs: 8 keep (some with small repairs), 6 shorten, 17 reformat, 0 remove. Smallest useful fix: 21 S, 9 M, 1 L. Two parts have no reader need: the exit triples in C5 and the repeated storage list in C2.

### Status vocabularies

Approximate counts of print sites in source.

| Family | Words | Where |
| --- | --- | --- |
| Two-space words | FAIL 39, PASS 36, UNKNOWN 27, INFO 21, WARN 11, SKIP 11, RESULT 3, ACTION 3 | `nix/hosts/linux-niri/**`, `ops/ci.sh` |
| Bracketed words | `[OK]`, `[FAIL]`, `[NOTE]` | `validate-config.sh` |
| Tag, then word | PASS 5, FAIL 5, NOT APPLICABLE 7, NOT RUN 3, WARNING 1, FALLBACK 1 | pre-push, `committed-security.sh`, `validate-config --quiet` |
| Bare word | OK 5, TODO 7 | `wsl-check.sh`, read by `readiness.sh` |
| Lowercase phrases | `step N:` 164, `would` 26, `error:` 15, `probe` 8, `warning:` 5 | `bootstrap.ps1` (groups overlap) |
| Refusal phrases | `refused:`, `ERROR:`, `problem:` | Git hooks |

`validate-config.sh` uses two of these, depending on `--quiet`.

### Existing helpers and decisions to extend

| Item | Already covers | Gap |
| --- | --- | --- |
| `ops/lib/wait-feedback.sh` | Start, heartbeat and result lines on stderr | Not used by `ci.sh` or the Niri installer |
| `ops/lib/update-ui.sh` | Counts, log path, failure tail, `NO_COLOR` | Its symbols (`✓ ! ✗ → ·`) carry the status with no word |
| `record()` in `verify-first-boot.sh:40` | One record model for both text and `--json` | Text drops the `required` flag |
| T-0050 `findings.md`, "Output contract (proposed)" | Per-step result, one final `Next:` line | Third word list: PASS, SKIP, REBOOT_REQUIRED, BLOCKED, DEGRADED, FAIL |
| `.claude/rules/project.md` | Agent reporting words: PASS, FAIL, NOT_APPLICABLE, DEFERRED, BLOCKED | Fourth word list |
| ADR-0052, ADR-0074 | Progress display; `--help`, preview and prompts | Neither defines status words |

ADR-0083 should settle T-0050's word list, or it adds a fifth.

### Five highest-value size S fixes

1. **Show that an optional FAIL does not fail the run (C1).** `verify-first-boot.sh` prints `FAIL` for Btrfs space at 90% or a failed scrub, then `RESULT  Required checks passed` and exit 0. Append `(optional)` to those lines in text mode. Tests match only their start.
2. **Say why first login stopped (C3).** Five guards in `first-login.sh:44-61` exit silently. Tests check only the exit status.
3. **Pass `--quiet` to `validate-config` in pre-commit (A2).** Pre-push already does. It cuts 17 lines to 5. No test reads this text through the hook.
4. **End `ci.sh` with a result and next command (B5).** `audit.sh:108` reads only the exit status.
5. **Tell people how to retry a rejected commit message (A3).** Git keeps the text, but the hook does not say so. Tests check only the exit status.

## A. Git hooks

### A1. Hook dispatchers
- **Place:** `ops/githooks/_lefthook.sh:16,57`; `ops/githooks/pre-commit:51,56,76`
- **Reader:** committer, when refused
- **Why:** stops a hook bypass or a shared `git stash`
- **Consumers:** `githooks.bats:87,150,346,358,533`
- **Problems:** "Nothing was changed" sits mid-paragraph; three prefixes for one job
- **Fix:** reformat, S; keep `refused:` and the pinned sentence

From source:
```text
[pre-commit] refused: these paths have both staged and unstaged changes:
docs/example.md
Lefthook may stash the unstaged part, and git stash is shared by every worktree (AGENTS.md forbids it). Nothing was changed. Stage the whole file, or follow "Partial commits" in docs/getting-started/install.md.
```
After:
```text
[pre-commit] refused: these paths have both staged and unstaged changes:
  docs/example.md
Nothing was changed. Next: git add docs/example.md
To commit only part of a file, see "Partial commits" in docs/getting-started/install.md
```

### A2. Shared pre-commit
- **Place:** `ops/hooks/pre-commit.sh:7,25,39,55,58,63`
- **Reader:** committer, every commit
- **Why:** decides whether the commit may proceed
- **Consumers:** `git-hooks.bats:51-101,181,392-479` (`conflict markers`, `env file staged`, `pre-commit passed`)
- **Problems:** about 61 lines on success (doctor 40, validate-config 17, hook 4); failures use stdout
- **Fix:** shorten, S for `validate-config --quiet`; M for a quiet doctor

Parts run separately; combined from source:
```text
[hook] pre-commit checks
[hook] running ops/doctor.sh
  ... 40 lines ...
[hook] running ops/validate-config.sh
  ... 17 lines ...
[hook] pre-commit passed
```
After: `[hook] pre-commit passed`, plus any WARN lines.

### A3. Commit message check
- **Place:** `ops/hooks/commit-msg.sh:6,21-22`
- **Reader:** committer, after writing a message
- **Why:** Keeps conventional commit subjects
- **Consumers:** `git-hooks.bats:23-35`, exit status only
- **Problems:** no types, example or recovery; uses stdout
- **Fix:** Reformat, S

Run:
```text
[hook] commit message should follow: type(scope): summary
[hook] got: bad message
```
After:
```text
[hook] FAIL  commit message: expected type(scope): summary
       got: bad message
       types: feat fix docs style refactor perf test build ci chore revert
Next: git commit -e -F "$(git rev-parse --git-path COMMIT_EDITMSG)"
```

### A4. Private data guard
- **Place:** `ops/hooks/no-personal-yaml.sh:11-17`
- **Reader:** committer
- **Why:** prevents a privacy leak
- **Consumers:** `hook-no-personal-yaml.bats:44,65,78,91,102` pin the full first line
- **Problems:** uses stdout; several files break the `Run:` command across lines
- **Fix:** keep wording; use stderr and one-line paths, S

From source:
```text
ERROR: private per-host data is staged: home/.chezmoidata/<file>.yaml
It contains real identity, hosts or paths and must never be committed.
Run: git restore --staged home/.chezmoidata/<file>.yaml
```

### A5. Pre-push
- **Place:** `ops/hooks/pre-push.sh:22-223`; `ops/lib/committed-security.sh:24-65`
- **Reader:** person pushing
- **Why:** shows which security checks ran, did not run or did not apply (T-0072)
- **Consumers:** `git-hooks.bats:217-219,228-229,241,299-300,369-382,550,599-600`
- **Problems:** lines 56, 149, 190 and 202 send failures to stdout, others to stderr; a finding and a scanner crash share one message
- **Fix:** reformat, M; keep every coverage line

From source:
```text
[pre-push] Ref refs/heads/main
[pre-push] PASS conflict marker check · 3 commits
[pre-push] PASS Gitleaks · 3 commits scanned
[pre-push] NOT APPLICABLE workflow checks (no GitHub configuration changes).
```
After:
```text
[pre-push] OK    refs/heads/main  conflict markers, 3 commits
[pre-push] OK    refs/heads/main  Gitleaks, 3 commits
[pre-push] SKIP  refs/heads/main  workflow checks: no GitHub changes
```

### A6. Post-merge hints
- **Place:** `ops/hooks/post-merge.sh:11-22`
- **Reader:** person who just merged
- **Why:** names the command that applies the change
- **Consumers:** `git-hooks.bats:152-154` (`chezmoi apply`, `mise install`)
- **Problems:** none; silent when nothing is needed
- **Fix:** keep, S

From source: `[post-merge] home/ changed -> run: chezmoi apply`

### A7. Hook installer
- **Place:** `ops/install-git-hooks.sh:49-50,100,174,177,250`
- **Reader:** person, doctor, readiness and Windows bootstrap
- **Why:** proves the installed hooks match Git
- **Consumers:** `bootstrap.ps1:1000` relays lines; `post-merge.sh:21` reads the exit code; `githooks.bats:866` pins exit 64
- **Problems:** usage error exits 64, not 2
- **Fix:** keep text; exit 2 with its test, S

From source:
```text
[git-hooks] problem: core.hooksPath is 'unset', expected <path>
[git-hooks] 1 problem(s); run: bash ops/install-git-hooks.sh (from the main worktree)
```

## B. Checks and CI

### B1. Document front matter
- **Place:** `ops/check-docs-frontmatter.py` (`explain_failure`, `check_documents`)
- **Reader:** author, after editing documents
- **Why:** Names the document to fix
- **Consumers:** `docs-frontmatter.bats` (new); task `docs:frontmatter`
- **Problems:** Already fixed: before `01b22f64` one failure printed 2,354 lines of JSON. RestSift's exit code 3 is still undocumented
- **Fix:** keep; document exit 3 in `--help`, S

Run: `Checked 321 documents and 36 related IDs.` (exit 0)

### B2. Repository scanners
- **Place:** `tests/lib/find-missing-paths.py`, `find-managed-writes.py:255-262`, `find-dead-bang-asserts.py:47`
- **Reader:** developer, when a contract test fails
- **Why:** gives the file and line to fix
- **Consumers:** `path-contract.bats:46-105`, `managed-writers.bats:58-129`, `test-hygiene.bats`
- **Problems:** dead-assert scanner prints a blank line on success; none gives a count
- **Fix:** keep `file:line: detail`; remove the blank line, S

Run without the test's allowlist, so this shows format only:
```text
ops/run-bats.sh:85: redirect -> .gitconfig (unguarded write to a chezmoi-managed path)
```

### B3. Repository rules
- **Place:** `ops/validate-config.sh:47-51,626,789,798,901-909`
- **Reader:** committer, pusher, CI
- **Why:** decides whether repository rules hold
- **Consumers:** `validate-config.bats:288,336,492-504,614-731,804-865` match `[OK]   ` and `[NOTE]` exactly. I found none for the final line
- **Problems:** lists every pass; NOTE uses stdout and ignores `--quiet`; `--quiet` prints a blank line
- **Fix:** shorten, M; `--verbose` keeps the lines tests read

Run (17 lines):
```text
[OK]   .chezmoiroot present and pointing at home
[OK]   no tracked secret paths (personal data, projects.yaml, .env)
[NOTE] nix/modules/home/codex-remote-control.nix:93: xdg.configFile = takeOver is not checked in text mode; run with --eval
[OK]   xdg.configFile keys limited to the allowlist
  ...
[validate-config] all invariants pass
```
After:
```text
WARN  2 Nix settings not checked in text mode. Next: bash ops/validate-config.sh --eval
OK    validate-config: 13 checks passed
```

### B4. Shell lint
- **Place:** `ops/lint-shell.sh:32,49,53,73-81,105`
- **Reader:** developer or CI
- **Why:** shows broken scripts and how many were checked
- **Consumers:** `lint-shell.bats:24-89` (`bash -n: 3 files`, `(rendered): 1 templates, 0 failed`)
- **Problems:** on failure the last line is still a neutral count
- **Fix:** reformat, S; add a final result

Run:
```text
[lint:shell] bash -n: 153 files, 0 with syntax errors
[lint:shell] bash -n (rendered): 8 templates, 0 failed
[lint:shell] shellcheck: 46 files
```
After, added last: `[lint:shell] OK    all files passed` or `[lint:shell] FAIL  2 problems, listed above`.

### B5. CI runner
- **Place:** `ops/ci.sh:44-45,52,80-90`
- **Reader:** developer, or maintainer of a failed run
- **Why:** shows which gate failed
- **Consumers:** `audit.sh:108`, exit status only
- **Problems:** no verdict, time or retry command; the cause may be far above
- **Fix:** Reformat, S

From source:
```text
== summary ==
PASS  validate-config
FAIL  bats
PASS  nix flake check
SKIP  linux activation build (not Linux)
PASS  unchanged flake lock
```
After:
```text
== summary ==
OK    validate-config         2s
FAIL  bats                  3m10s   Next: bash ops/run-bats.sh
SKIP  linux activation build        not Linux
RESULT  1 of 7 steps failed
```

### B6. Bats runner and time budget
- **Place:** `ops/run-bats.sh:33-55,118,136-207,253-262`; `ops/check-bats-timings.py:42,51`
- **Reader:** developer or CI
- **Why:** shows failed or slow tests, and writes to the real home
- **Consumers:** `run-bats.bats:37-38,88-90,169,203,214,224,240-266`; exact stub output at 130-189
- **Problems:** outside a terminal Bats lists every test (about 2,200); a late failure after green tests has no verdict
- **Fix:** shorten, M; add a final line, full output in a log

From source:
```text
[test:timing] 1840 ms exceeds 1000 ms — example.bats: slow case
[test:bash] tests wrote outside their temp dirs, into HOME:
[test:bash]   ~/.config
[test:bash] Give those tests their own HOME (e.g. HOME=$BATS_TEST_TMPDIR).
```
After, added last: `[test:bash] FAIL  tests passed, but 1 was too slow and 1 wrote to HOME`.

### B7. Release evidence
- **Place:** `ops/ci-release.sh:24-58` (stderr), `:60` (JSON on stdout); `ops/niri/deployment-state.sh:44`
- **Reader:** release workflow; a person if a build fails
- **Why:** records exactly what was built
- **Consumers:** `nix-verification.yml:47` redirects stdout to `release.json`; `nix-verification.bats:78,82,119,123`
- **Problems:** JSON without `--json`, by documented design; "requires a clean checkout" names no command
- **Fix:** keep stdout byte-for-byte; improve stderr, S

From source: `{"schema": 1, "revision": "<sha>", "target": "linux-niri", "builds": [...], "deployedClosure": null}`

### B8. Committed security scan
- **Place:** `ops/ci-security.sh:8,22`; `ops/lib/committed-security.sh:42-67` in `ci` mode
- **Reader:** maintainer reading a GitHub run
- **Why:** shows secrets or unsafe workflows in pushed history
- **Consumers:** `git-hooks.bats:516-517` (`leaks found`), `:543`
- **Problems:** success prints no result; only `local` mode prints PASS
- **Fix:** reformat, S

After: `[security] OK    12 commits scanned, workflows checked`

### B9. GitHub workflow summaries
- **Place:** `.github/workflows/ci.yml:62-69,75`; `security.yml`; `nix-verification.yml`
- **Reader:** maintainer on the run page
- **Why:** shows skipped Windows tests that a green check hides
- **Consumers:** `ci.yml:64` parses `^SKIP ` from `bootstrap.tests.ps1:172`
- **Problems:** Linux failures never reach the job summary
- **Fix:** reformat, M; append the B5 summary from the workflow, because `ci-local.sh:26` clears the environment

From source:
```text
### Skipped PowerShell bootstrap tests
- SKIP <test name> : <reason>
```

### B10. Nix lint task
- **Place:** `mise.toml`, task `nix:lint`
- **Reader:** developer editing Nix
- **Why:** required format check plus advice
- **Consumers:** None found
- **Problems:** advisory findings look like errors; a missing tool passes with only `missing:`
- **Fix:** Reformat, S

From source: `missing: statix`

After: `SKIP  statix (advisory): not installed. Next: sys-update`

### B11. Package matrix draft
- **Place:** `ops/generate-package-matrix.sh:40,50,138-201`
- **Reader:** maintainer
- **Why:** draft for a human decision
- **Consumers:** `generate-package-matrix.bats:31-35`
- **Problems:** usage error exits 1
- **Fix:** keep; exit 2 for usage, S

From source: `[generate-package-matrix] draft written: .ai-logs/migration/migration-package-ownership.draft.md`

## C. Installed linux-niri, installer and live USB

### C1. Installed system check
- **Place:** `nix/hosts/linux-niri/scripts/verify-first-boot.sh:40-50,306-320`
- **Reader:** owner running `sys-readiness`; first login; `sys-update`
- **Why:** decides whether the system is safe to use or update
- **Consumers:** `niri-first-boot.bats:102-515`; exact lines in `niri-install.nix:175-176` and `niri-install-iso.py:170-172`; `niri-storage-rehearsal.py:174,528`; `--json` readers
- **Problems:** about 46 lines when healthy, 13 for folders; optional FAIL exits 0, pinned by `niri-first-boot.bats:470-515`; three SKIP lines (549-551) are advice; no next steps
- **Fix:** reformat, S for `(optional)`, M for grouping; change exact lines only with the VM tests

From source:
```text
PASS  Root EXT4 recorded errors: 0
PASS  Projects is an owned directory
FAIL  Btrfs metadata occupation 90% (4500/5000 B); allocated headroom 500 B
SKIP  Inspect SMART using sudo smartctl -x on the verified installation disk
RESULT  Required checks passed
```
After:
```text
FAIL  Btrfs metadata occupation 90% (4500/5000 B); allocated headroom 500 B (optional)
RESULT  Required checks passed
```

### C2. Niri maintenance commands
- **Place:** `nix/hosts/linux-niri/maintenance.sh:5-16,66,74-125,155-191`
- **Reader:** owner updating or rolling back
- **Why:** says what boots next and how to go back
- **Consumers:** `niri-maintenance.bats:61,105,112,183,190,233,269`; `niri-storage-rehearsal.py:224` matches `PASS  Staged generation \d+ \(base\), commit`
- **Problems:** `--apply` prints the storage list twice; the report never mentions `--apply`; many failures lack a next step; line 97 can show a raw jq error
- **Fix:** Reformat, M

From source:
```text
Booted system: /nix/store/<hash>-nixos-system-linux-niri-<version>
System profile (generation 41): /nix/store/<hash>-nixos-system-linux-niri-<version>
## main...origin/main
```
After:
```text
OK    Booted generation 41. Nothing was changed.
INFO  Checkout: main, clean
Next: sys-update --apply builds this checkout for the next boot
```
Keep the current success text:
```text
PASS  Staged generation 42 (base), commit <sha>
      Reboot when ready. Recovery: sys-update rollback 41
```

### C3. First-login service
- **Place:** `nix/hosts/linux-niri/scripts/first-login.sh:44-63,161,166`
- **Reader:** owner reading the journal
- **Why:** explains why no report was written
- **Consumers:** `niri-first-login.bats:59-92`, exit status only
- **Problems:** lines 44, 55, 56, 57 and 61 exit silently
- **Fix:** Reformat, S

From source: no output, exit 1.

After: `FAIL  First-login setup: the report folder must be yours with mode 700. Next: ls -ld ~/Documents/app-configs-setup`

### C4. Summary.txt and Details.log
- **Place:** `nix/hosts/linux-niri/scripts/first-login.sh:67-158`
- **Reader:** new owner after first login
- **Why:** shows whether setup worked and what is still manual
- **Consumers:** `niri-first-login.bats:34-36,61,85,115`; `niri-install.nix:174,192` and `niri-install-iso.py:168` match `RESULT  Automatic steps passed` exactly; `niri-first-boot-handoff.md:20-28`
- **Problems:** result is last; a profile failure says only "See Details.log"; shows a store path
- **Fix:** reformat, M; keep the final RESULT line; raw output stays out by design

From source:
```text
Niri setup report • 2026-01-01 10:00:00 UTC
PASS  Root health and installation disk topology
PASS  mise available to user
FAIL  Installed profile verification (exit 1). See Details.log
ACTION  Test audio, Bluetooth and suspend with your devices.
RESULT  Review failed steps before updating
```
After:
```text
Niri setup report • 2026-01-01 10:00:00 UTC
1 step failed. Fix it before updating.

FAIL  Installed profile: NetworkManager service. Next: sys-readiness
TODO  Test audio, Bluetooth and suspend with your devices
RESULT  Review failed steps before updating
```

### C5. Live USB installer
- **Place:** `nix/hosts/linux-niri/scripts/install.sh:14-24,45,65-80,239-261,267-296,343-349,484-486`
- **Reader:** owner at the live console, possibly about to erase a disk
- **Why:** supports disk choice, erase confirmation and safe recovery
- **Consumers:** `niri-media-install.bats:124-137,196-271` (mostly the log; `command_exit=23` at 232 is on screen). `first-login.sh:91` parses `elapsed=Ns stage=0N/08`
- **Problems:** copying may take 90 minutes with no progress; exit triples reach the screen; elapsed time is only in the log
- **Fix:** reformat, L; keep `[06/08]`, the erase prompt and "Never repeat formatting for recovery"

From source:
```text
INFO  [06/08] System installation
INFO  Copying NixOS. Details: /tmp/niri-install.<id>/install.log
INFO  system-copy command_exit=0 logger_exit=0 target_logger_exit=0
PASS  System copy completed.
```
After:
```text
INFO  [06/08] System installation: up to 90 minutes
INFO  [06/08] still copying, 5m00s elapsed
OK    [06/08] System copied in 12m31s
```

### C6. Shell file seeding
- **Place:** `nix/hosts/linux-niri/scripts/seed-shell.sh:7,37,96-98`
- **Reader:** owner running `app-configs-seed-shell`
- **Why:** shows which files were added or kept
- **Consumers:** `niri-seed-shell.bats:49,84`
- **Problems:** failures do not name the path
- **Fix:** Reformat, S

From source:
```text
INFO  Keeping existing .bashrc
PASS  Seeded .config/app-configs/ssh-agent.sh
FAIL  A shell configuration directory requires owner review
```
After: `FAIL  ~/.config/fish is a link or not yours; nothing was changed. Next: ls -ld ~/.config/fish`

### C7. Niri acceptance snapshot
- **Place:** `ops/niri/acceptance.sh:22-97`
- **Reader:** owner collecting evidence
- **Why:** separates automatic from physical checks
- **Consumers:** None found in tests
- **Problems:** about 90 lines and two RESULT lines, because it includes C1; a missing app is INFO
- **Fix:** shorten, S

From source:
```text
RESULT  Required checks passed
INFO  Executable absent from PATH: kopia
RESULT  Automated checks passed for the probes run. Physical acceptance is separate.
```
After: `WARN  Apps not on PATH: kopia, uv`

### C8. Disk and memory helpers
- **Place:** `ops/niri/check-filesystem-write.sh:8,22,35`; `scan-kingston.sh:7,41-107`; `resource-report.sh:29-41`
- **Reader:** owner diagnosing a disk or memory problem
- **Why:** evidence for keeping a disk or changing a limit
- **Consumers:** None found in tests
- **Problems:** the scan does not say whether bad blocks were found; memory is raw bytes
- **Fix:** reformat, S

From source: `Sector scan exit status: 0`

After: `INFO  Sector scan finished (exit 0). Check the log for bad blocks: <file>`

## D. WSL and Windows

### D1. WSL readiness lines
- **Place:** `ops/wsl-check.sh:15-59`
- **Reader:** `readiness.sh`, then the owner
- **Why:** lists WSL settings that need a person
- **Consumers:** `readiness.sh:113` reads the first word; `wsl-check.bats:29-84` match `^OK` and `^TODO`
- **Problems:** an internal protocol: always exits 0, no FAIL
- **Fix:** keep, S; call it machine input in the ADR

From source:
```text
OK WSL2 kernel
TODO systemd is off: add '[boot] systemd=true' to /etc/wsl.conf, then run 'wsl --shutdown' from Windows
```

### D2. Windows bootstrap: progress and waits
- **Place:** `ops/windows/bootstrap.ps1:256,377-390,517-556,1806-1819`, and each `step N:` line
- **Reader:** owner setting up a PC, 30 minutes or more
- **Why:** three silent minutes looked like a freeze (T-0050)
- **Consumers:** About 180 `Assert-Log`/`HostOut` lines in `bootstrap.tests.ps1`; order pinned near 1750; heartbeat at 1799-1853
- **Problems:** finished, skipped and failed steps look alike; no step total
- **Fix:** reformat, M

From source:
```text
[bootstrap] step 0: no reboot pending
[bootstrap] step 1: WSL already installed (2.6.1.0)
[bootstrap] still running: step 9: applying the system layer (60 s elapsed)
```
After:
```text
[bootstrap] OK    step 0: no reboot pending
[bootstrap] SKIP  step 1: WSL already installed (2.6.1.0)
```

### D3. Windows bootstrap: stops and failures
- **Place:** `ops/windows/bootstrap.ps1:932-937,1008,1692-1731,1738-1741,1768-1850,2126-2128,2187-2193,2212`
- **Reader:** owner, when a run stops
- **Why:** says what to do next; exit 3 means "your turn"
- **Consumers:** `bootstrap.tests.ps1:954,1776,1957,2011,2675,2741-2776,2831-2832`; the hook notice must be last
- **Problems:** step 9 failure is one 400-character sentence; exits 1 and 3 look the same; success has two "next" lines
- **Fix:** Shorten, M

From source (trimmed):
```text
[bootstrap] step 9: system-setup.sh exited 4: the new generation is (at least partly) activated (exit 4: some units failed; ...) and the new /etc/nixos files are kept ... Check the failed units: ... roll back only if ... re-run this script once the cause is fixed
```
After:
```text
[bootstrap] FAIL  step 9: NixOS switched, but some services failed (exit 4)
[bootstrap]       The new files were kept. Do not roll back unless NixOS is broken.
[bootstrap] Next: wsl -d NixOS -u root -- sh -lc 'systemctl --failed'
```

### D4. Claude status line setup (step S)
- **Place:** `ops/windows/bootstrap.ps1:1213-1445`
- **Reader:** owner who chose `-ClaudeStatusLine`
- **Why:** shows which personal file changes and how to undo it
- **Consumers:** `bootstrap.tests.ps1:3177-3189` extracts and runs the printed rollback command
- **Problems:** about 47 messages; rollback is not last
- **Fix:** shorten, M; keep `rollback (one command): `

From source:
```text
[bootstrap] step S: set the statusLine key in <profile>\.claude\settings.json
[bootstrap] step S: rollback (one command): Copy-Item -LiteralPath '<backup>' -Destination '<settings>' -Force
[bootstrap] step S: done; reopen Windows Terminal, then start claude
```

### D5. Windows taskbar
- **Place:** `ops/windows/taskbar.ps1:31,155-158,192-197,203-229,233`
- **Reader:** owner previewing or applying pins
- **Why:** preview, then confirmation
- **Consumers:** `taskbar.tests.ps1:155-167` (`pin:`, `skip:`, `would unpin`)
- **Problems:** `pin:` in a preview reads as done; needing elevation exits 1, but 3 in the bootstrap
- **Fix:** reformat, S; `would pin:` still matches the test

From source:
```text
taskbar: pin: File Explorer [Microsoft.Windows.Explorer]
taskbar: skip: Visual Studio Code is not installed or not found in Start; install it, then run again
taskbar: report only: nothing changed. Add -Unpin and/or -Pin to apply.
```

## Where the candidate standard is wrong or incomplete

| Rule | Conflict found | Suggested change |
| --- | --- | --- |
| 1. Result first or last | The bootstrap's hook notice must be last; Lefthook wraps hook output | "The script's own last line", plus one closing notice |
| 2. Status words | VM tests match PASS exactly. UNKNOWN is a real state. TODO/ACTION needs a person | Choose OK or PASS. Add UNKNOWN and TODO. Map NOT APPLICABLE to SKIP; judge NOT RUN by its effect |
| 2. FAIL | Can appear with exit 0 (C1) | FAIL means non-zero exit, unless marked optional |
| 3. Next command | The installer's safe step is "do not format again" | "Next command, or what not to do" |
| 4. Quiet success | Silent skipped steps were the T-0050 bug; security checks must prove coverage | Quiet for checks; one line per installer step; keep security SKIP lines |
| 5. Streams | `Details.log` receives only stdout. PowerShell `Write-Host` does not separate errors | Report lines, FAIL included, use stdout. Progress and fatal errors use stderr |
| 7. Exit codes | Usage errors exit 1, 2 or 64; 3 means "a person must act" in bootstrap and readiness | Reserve 3 for that |
| 8. Long waits | A heartbeat would spoil interactive prompts | Expected time first; heartbeat only for captured output |
| 9. `--json` | Two commands (B7) exist only to emit JSON | Exempt documented JSON commands |
| 10. No raw logs | A local log path is useless in GitHub CI | Allow a short failure tail |
| Missing | Scanners use `file:line: detail`, which editors open; `wsl-check.sh` prints for a script | Exempt both |

## Not checked

- No Windows, installer, live USB, VM or live Niri command was run, nor the full Bats suite.
- Claims about tests come from reading assertions.
- Consumer searches covered tracked files only, so personal scripts outside the repository could still parse this text.
