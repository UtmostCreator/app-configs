---
paths:
  - "tests/bash/**"
  - "tests/lib/**"
---

# Bash tests

Methods and bug types are in [bug detection](../../docs/reference/bug-detection.md).
Read its "Naming a test" section before you add a test.

## Test necessity and scope

Before adding, changing or removing a test, ask:

- What observable failure would a user or caller see? Which safety boundary, platform difference or documented contract matters?
- Which existing test or native check would miss it? Can that check be reused or extended?
- Could a preference change or internal refactor break it? Check the outcome. Pin exact values, wording or layout only for a documented contract, safety boundary, operational guarantee or explicit owner request.

Reuse equivalent checks. Add only missing coverage. Preserve security, recovery, isolation, data protection and false-success coverage. Never weaken assertions to make a change pass.

**Sufficient evidence.** In an isolated copy, show the check fail for the intended reason on the old code or with a planted fault, then pass on the fix. A test of a script must also reject stubs that only exit 0 or exit 1. Keep project files and Git state intact.

Remove or consolidate tests with the owner's authorisation. Show the retained check catch each meaningful fault in an isolated copy, or trace the entry points to confirm retired behaviour is gone. For a preference-only assertion, show it rejects only a valid preference change. Record the evidence in the commit.

Run the checks required by the change and repository rules. Stop when the requested behaviour is verified. Keep optional coverage outside that gate and use the existing test tools.

## Run

- Full suite: `mise run test:bash`. Every run is in a box (bubblewrap on Linux, sandbox-exec on macOS): only a scratch folder can be written; your home, services, network and the Nix store in use are out of reach. A test cannot opt out.
- Some tests only: `bash ops/run-bats.sh -f '<name regex>'`. Add `tests/bash/<name>.bats` to load only that file: about 1 second instead of 11.
- One group: `bash ops/run-bats.sh --filter-tags component:update`. The critical scripts: `--filter-tags risk:critical`. With a comma a test needs both tags, `!` leaves a tag out. A group is never the full suite.
- The Niri trial: `--filter-tags niri-trial`. Its code: `git grep -n "TODO(niri-trial)"`. A new file or block for the trial gets both, so that it can be found and removed.
- What exists, how long it takes and whether the last complete run passed: `mise run test:overview`. A run of some tests never counts as complete.
- Calling `bats` directly is refused: there is no box then.
- In the box `/tmp` is empty and Nix works offline on a store of its own, so a test must not build a package: read the value or `.text` from the evaluation.

## Write

- A new file needs `# bats file_tags=component:<name>` on line 2; add `,risk:critical` when the script installs, updates, restores or deletes. `test-hygiene.bats` has the list of names.
- Give the test its own `HOME` under `$BATS_TEST_TMPDIR`. Put stubs first on `PATH`.
- A test must not read this computer: not its time zone, services, `/etc` or real Nix. Set the script's test variable or use a stub. For `ops/install.sh`, set `INSTALL_NIX_DEFAULT_PROFILE` and `INSTALL_ETC_PROFILE_D`, or it finds the real Nix before your stub. `mise run ci:local` hides most of this computer, but not Nix.
- `! cmd` and `[ a ] && [ b ]` cannot fail a test unless they are its last statement. Use one assertion per line, or `|| return 1`. `tests/bash/test-hygiene.bats` checks this.
- Check the exact exit code, then something that must be there, and only then what must be absent. Use the same pattern for "is there" and "is absent", or a changed text makes the second one pass for ever.
- `run some_function` switches `set -e` off inside the function. When the real script uses it, run the function in a subshell that sets it again, as `strict` in `tests/bash/niri-maintenance.bats` does. A helper with a pipe sets `pipefail`, or a script that fails looks fine.
- Answer "yes" in a test of a refusal, and pass `--apply`. Otherwise it passes because nobody agreed.
- Remove an allowlist entry once nothing needs it.
- Keep each test under 1,000 ms. The runner times a slower one again, alone. If it is still slower on an idle machine, add a row to `tests/bash-timing-exceptions.tsv`: file, exact title, reason, limit in ms, measurement. Update that row when you rename the test.
- Three results stay apart. A failed test and a run stopped by the limit for the whole run (`RUN_BATS_LIMIT`, 1800 s) are failures of the tests. A slow test is a failure of performance. When other programs use 25% or more of the processor, slowness is only a warning, "not judged": run it again on a quiet computer before you push.
- A limit in the exceptions file is no room to get slower. After a change to a main command, run `mise run test:speed`: it times the old and the new version here, one after the other.
- Do the tests of a critical script notice a mistake? `python3 ops/plant-faults.py run SCRIPT --tests FILE...` plants faults in a sandbox and names the ones they miss. It is no gate and has no target score. Record a fault as equivalent in `tests/planted-faults.tsv` only after checking that it changes nothing. Stop when new faults mostly show wording or harmless changes.
- After a change to how `sys-install`, `sys-update` or `sys-cleanup` applies, commits, restores or removes something, run `mise run test:guests`: about 10 minutes, in virtual machines. Stubs do not show what a power cut leaves behind.
- Do not set `BATS_TEST_TIMEOUT` for the whole suite: with Bats 1.14 each failed test then takes the full limit.
- Check what the user gets: the file, link, exit code or message. Check a call log only when the call is the risk: an apply before the yes, a `--force`, the order or the number of calls.
- When the risk is that a program is missing, start the installed command or built package with a `PATH` that holds only what it declares. A program that happens to be on this computer hides the fault.
- Use the real tool when it is fast and works in a temporary folder: Git, jq, files. Otherwise use a stub that answers as the real tool does, exit code included, and fails on a call it does not know. A stub proves nothing about the real tool, so say what still needs a real run.
- Test the failure too: the tool is missing, fails or is interrupted. "Failed" must never look like "nothing found".
- A script that gives a verdict: in one test, make each program whose answer it uses exit 1, one at a time, and require that the success verdict never appears.
- Write the expected result out in the test; do not compute it the way the script does. Someone who reads only this test must see why the result is right. `setup` and helpers hold what does not matter to it.
- Wait for a state, with a limit. Do not wait a fixed time.
- A test that fails now and then is a bug. Find the cause; do not run it again until it passes.
- A refactor or speed-up leaves the assertions alone. If one must change, behaviour changed: say so in the commit.
- A script with an apply mode needs `preflight_bats_guard`. `tests/bash/single-owner.bats` checks this.

## Keep or remove

Use [Test necessity and scope](#test-necessity-and-scope). A passing record or slow runtime alone does not justify removal.
