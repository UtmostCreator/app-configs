---
paths:
  - "tests/bash/**"
  - "tests/lib/**"
  - "ops/projects/logging/test/**"
---

# Bash tests

Methods and bug types are in [bug detection](../../docs/reference/bug-detection.md).
Read its "Naming a test" section before you add a test.

## Run

- Full suite: `mise run test:bash`. It gives the tests a scratch `HOME`, their own tmux sockets and guard wrappers.
- Some tests only: `bash ops/run-bats.sh -f '<name regex>'`. Add `tests/bash/<name>.bats` to load only that file: about 1 second instead of 11.
- Calling `bats` directly skips that isolation. Do it only for tests that make their own `HOME`.

## Write

- Give the test its own `HOME` under `$BATS_TEST_TMPDIR`. Put stubs first on `PATH`.
- A test must not read this computer: not its time zone, services, `/etc` or real Nix. Set the script's test variable or use a stub. For `ops/install.sh`, set `INSTALL_NIX_DEFAULT_PROFILE` and `INSTALL_ETC_PROFILE_D`, or it finds the real Nix before your stub. `mise run ci:local` hides most of this computer, but not Nix.
- `! cmd` and `[ a ] && [ b ]` cannot fail a test unless they are its last statement. Use one assertion per line, or `|| return 1`. `tests/bash/test-hygiene.bats` checks this.
- In a contract test, plant the defect in a copy of the repo and prove the check finds it. Remove an allowlist entry once nothing needs it.
- Keep each test under 1,000 ms. The runner times a slower one again, alone. If it is still slower on an idle machine, add a row to `tests/bash-timing-exceptions.tsv`: file, exact title, reason, limit in ms, measurement. Update that row when you rename the test.
- Check what the user gets: the file, link, exit code or message. Check a call log only when the call is the risk: an apply before the yes, a `--force`, the order or the number of calls.
- Use the real tool when it is fast and works in a temporary folder: Git, jq, files. Otherwise use a stub that answers as the real tool does, exit code included, and fails on a call it does not know. A stub proves nothing about the real tool, so say what still needs a real run.
- Test the failure too: the tool is missing, fails or is interrupted. "Failed" must never look like "nothing found".
- Write the expected result out in the test; do not compute it the way the script does. Someone who reads only this test must see why the result is right. `setup` and helpers hold what does not matter to it.
- Wait for a state, with a limit. Do not wait a fixed time.
- A test that fails now and then is a bug. Find the cause; do not run it again until it passes.
- A refactor or speed-up leaves the assertions alone. If one must change, behaviour changed: say so in the commit.
- A script with an apply mode needs `preflight_bats_guard`. `tests/bash/single-owner.bats` checks this.
