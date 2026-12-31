import functools
import shlex
from contextlib import contextmanager

REPO = "/home/alice/Projects/app-configs"
STATE = "/home/alice/.local/state/sys-update"
HM = "/home/alice/.local/state/nix/profiles/home-manager"
UPDATE = "bash ops/update-all.sh --apply --yes"
problems = []
print = functools.partial(print, flush=True)  # noqa: A001


def run(command, code=0):
    """Run a command as alice in the repository. `code` None accepts any exit code."""
    inner = f"export HOST_PROFILE=linux-cli; PATH=/srv/bin:$PATH; cd {REPO} 2>/dev/null; {command}"
    status, output = machine.execute(f"su - alice -c {shlex.quote(inner)} 2>&1", timeout=600)
    if code is not None and status != code:
        raise Exception(f"exit {status}, not {code}: {command}\n{output}")
    return output.strip()


@contextmanager
def scenario(name):
    """A failure is reported at the end, so one run shows all of them."""
    with subtest(name):
        try:
            yield
            print(f"RESULT ok    {name}")
        except Exception as error:
            problems.append(name)
            print(f"RESULT FAIL  {name}\n{error}")


def equal(got, wanted, what):
    if got != wanted:
        raise Exception(f"{what}: {got!r}, not {wanted!r}")


def release(version):
    """The tool gets a new version on the server."""
    machine.succeed(f"cd /srv/tool && echo {version} > version && git -c user.name=t -c user.email=t@example.invalid commit -qam {version}")


def tool():
    return run("acceptance-tool", None)


def pinned():
    """The version that the committed lock file names."""
    rev = run("git show HEAD:nix/flake.lock | jq -r .nodes.tool.locked.rev")
    return machine.succeed(f"git -C /srv/tool show {rev}:version").strip()


def healthy(version, lock_free=True):
    """The computer runs this version, and repository, lock and store are in order."""
    equal(tool(), version, "active tool")
    equal(run("cat ~/.config/acceptance/managed"), f"version {version}", "managed file")
    equal(pinned(), version, "version in the committed lock")
    equal(run("git status --porcelain"), "", "worktree")
    if lock_free:
        machine.fail(f"test -e {STATE}/lock.d")
    run("git fsck --no-dangling")
    untouched()


INVENTORY = "find ~/Documents ~/.config/other -type f -exec sha256sum {} + -exec stat -c '%a %U %n' {} + | sort"


def untouched():
    """Content, permissions and number of alice's own files."""
    equal(run(INVENTORY), alice_files, "alice's own files")


def control(name, present=True):
    machine.succeed(f"rm -f /srv/control/holding; {'touch' if present else 'rm -f'} /srv/control/{name}; chown -R alice /srv/control")


def power_cut():
    """Whatever is not on the disk yet is lost."""
    machine.crash()
    machine.start()
    machine.wait_for_unit("multi-user.target")


def programs_intact():
    """Nix does not notice a file that a power cut left empty, so compare every one."""
    run("nix-store --verify-path $(nix-store -qR ~/.nix-profile ~/.local/state/nix/profiles/home-manager)")


def way_back_intact():
    """The version from before the last update, and the record that names it."""
    old = run(f"sed -n 's/^hm_path_before=//p' $(cat {STATE}/last-run) | tail -1")
    if not old:
        raise Exception("the record names no earlier version")
    run(f"nix-store --verify-path $(nix-store -qR {old}) && test -x {old}/activate")
    run("git fsck --no-dangling")


def held(point, unit, command=UPDATE):
    """Start a command in the background and stop it at this point."""
    control(f"hold-{point}")
    machine.succeed(
        f"systemd-run --unit={unit} --uid=alice --setenv=HOME=/home/alice --setenv=HOST_PROFILE=linux-cli"
        f" --setenv=XDG_RUNTIME_DIR=/run/user/1000 --setenv=PATH=/srv/bin:/home/alice/.nix-profile/bin:/run/wrappers/bin:/run/current-system/sw/bin"
        f" --property=WorkingDirectory={REPO} --property=RemainAfterExit=yes {command}"
    )
    machine.wait_until_succeeds("test -e /srv/control/holding", timeout=120)


ROLLBACK = "bash ops/update-all.sh rollback --yes"


start_all()
machine.wait_for_unit("multi-user.target")
machine.succeed(
    "mkdir -p /srv/control /srv/tool && cd /srv/tool && git init -q -b main && echo 1 > version && git add -A"
    " && git -c user.name=t -c user.email=t@example.invalid commit -qm 1",
    "git config --system --add safe.directory '*'",
    # The made-up server must survive the power cuts.
    "git -C /srv/tool config core.fsync all",
    f"git clone -q --bare -b main {repository} /srv/origin.git && chown -R alice /srv/origin.git",
)
# The store of the host is visible in the guest, and Nix would try to copy
# it (optimise) or to delete it (garbage). So the first is left out, and the
# second deletes what Nix calls unused among the files the guest made.
machine.succeed(
    """mkdir -p /srv/bin
cat > /srv/bin/nix <<'EOF'
#!/bin/sh
[ "$1 $2" = "store optimise" ] || exec /run/current-system/sw/bin/nix "$@"
EOF
cat > /srv/bin/nix-collect-garbage <<'EOF'
#!/bin/sh
set -e
nix-store --gc --print-dead > /tmp/dead
while read -r path; do
  if [ -e "/nix/.rw-store/upper/${path##*/}" ]; then echo "$path"; fi
done < /tmp/dead > /tmp/own
if [ -e /srv/control/hold-garbage ]; then : > /srv/control/holding; while [ -e /srv/control/hold-garbage ]; do sleep 0.1; done; fi
xargs -r nix-store --delete < /tmp/own
EOF
cat > /srv/bin/git <<'EOF'
#!/bin/sh
/run/current-system/sw/bin/git "$@"; code=$?
case " $* " in *" commit "*) if [ -e /srv/control/hold-commit ]; then : > /srv/control/holding; while [ -e /srv/control/hold-commit ]; do sleep 0.1; done; fi ;; esac
exit $code
EOF
chmod +x /srv/bin/*; sync"""
)
run("echo '# my own line' > ~/.bashrc; mkdir -p ~/Documents ~/.config/other; echo thesis > ~/Documents/thesis; echo mine > ~/.config/other/settings")
run("chmod 600 ~/Documents/thesis")
alice_files = run(INVENTORY)

with scenario("the guest itself: real disk, abrupt power cut, nothing of the host can be written"):
    for path in ("/home/alice", "/nix/.rw-store", "/nix/var/nix/db", "/srv"):
        equal(machine.succeed(f"stat -f -c %T {path}").strip(), "ext2/ext3", path)
    machine.fail("touch /nix/.ro-store/x")
    machine.succeed("echo kept > /srv/written; sync", "echo lost > /srv/not-written")
    power_cut()
    equal(machine.succeed("cat /srv/written").strip(), "kept", "a file that was written to the disk")
    equal(machine.succeed("cat /srv/not-written 2>/dev/null || true").strip(), "", "a file that was not")
print("not the real thing here: nix store optimise (left out), nix-collect-garbage (deletes only files of the guest),"
      " git commit (the real one, then a pause)")
run(f"git clone -q /srv/origin.git {REPO}")
run("git config user.name Alice; git config user.email a@example.invalid; nix flake lock ./nix && git add -A && git commit -qm lock && git push -q")

with scenario("the guest itself: who Nix trusts, and whether it waits for the disk"):
    trusted = part == "recovery"
    equal('"trusted":true' in run("nix store info --json"), trusted, "alice is trusted")
    equal(run("nix config show fsync-store-paths"), "false" if trusted else "true", "fsync-store-paths")
    equal(run("nix config show fsync-metadata"), "true", "fsync-metadata")

with scenario("install: stops at a file of yours, then replaces it when it is named, and keeps a copy"):
    refused = run("bash ops/install.sh --yes 2>&1", 1)
    if "--replace=~/.bashrc" not in refused:
        raise Exception(f"the file is not named: {refused}")
    equal(run("cat ~/.bashrc"), "# my own line", ".bashrc after a refused install")
    print(run("bash ops/install.sh --yes --replace=~/.bashrc"))
    if part == "interruption":
        power_cut()
        programs_intact()
    equal(run("cat ~/.local/state/dotfiles-snapshots/*/.bashrc"), "# my own line", "copy of .bashrc")
    healthy("1")

if part == "update":
    with scenario("update: a new version is active and committed"):
        release("2")
        report = run(UPDATE)
        print(report)
        if "WARN  cleanup" in report:
            raise Exception("the clean-up of sys-update failed")
        healthy("2")

    with scenario("rollback: the earlier version is back"):
        print(run(ROLLBACK))
        healthy("1")

    with scenario("update after a rollback"):
        run(UPDATE)
        healthy("2")

    for point in ("files", "end"):
        with scenario(f"a failing activation ({point}): the update fails, a rollback repairs it"):
            release(f"3-{point}")
            control(f"fail-{point}")
            run(UPDATE, 1)
            control(f"fail-{point}", False)
            print(run(ROLLBACK))
            healthy("2")

    with scenario("clean-up: protected versions stay, and a rollback still works"):
        for version in ("6", "7"):
            release(version)
            run(UPDATE)
        numbers = run(f"ls -d {HM}-*-link | sed 's/.*-\\([0-9]*\\)-link/\\1/' | sort -n").split()
        keep = " ".join(numbers[-3:-1])
        run("mkdir -p ~/.config/app-configs; for n in " + keep + f"; do echo home-manager $n verified $(readlink {HM}-$n-link); done > ~/.config/app-configs/keep-generations")
        print("versions before:", numbers, "verified:", keep)
        path = {number: run(f"readlink {HM}-{number}-link") for number in numbers}
        # Persist the owner's records before interrupting cleanup itself.
        records = "\n".join(f"home-manager {n} verified {path[n]}" for n in numbers[-3:-1])
        machine.succeed("sync")
        control("hold-garbage")
        machine.succeed("systemd-run --unit=cleanup --uid=alice --setenv=HOME=/home/alice --setenv=HOST_PROFILE=linux-cli"
            " --setenv=PATH=/srv/bin:/home/alice/.nix-profile/bin:/run/wrappers/bin:/run/current-system/sw/bin"
            f" --property=WorkingDirectory={REPO} bash ops/cleanup.sh --gc --apply --yes")
        machine.wait_until_succeeds("test -e /srv/control/holding", timeout=120)
        power_cut()
        control("hold-garbage", False)
        equal(run("cat ~/.config/app-configs/keep-generations"), records, "verification records after power loss")
        for number in numbers[-3:]:
            equal(run(f"readlink {HM}-{number}-link"), path[number], f"version {number} after a power cut in the clean-up")
        programs_intact()
        way_back_intact()
        print(run("bash ops/cleanup.sh --gc --apply --yes"))
        left = run(f"ls -d {HM}-*-link | sed 's/.*-\\([0-9]*\\)-link/\\1/' | sort -n").split()
        print("versions after:", left)
        if not set(numbers[-3:]) <= set(left) or len(left) >= len(numbers):
            raise Exception(f"kept {left} of {numbers}")
        # What only a removed version used is gone. What the guest was built with stays.
        gone = {path[n] for n in numbers} - {path[n] for n in left}
        removed = [p for p in gone if run(f"test -e {p}; echo $?") == "1"]
        print(f"store: {len(removed)} of {len(gone)} removed versions deleted")
        if not removed:
            raise Exception("no version was really deleted")
        healthy("7")
        run(ROLLBACK)
        equal(tool(), "6", "tool after the rollback")
        untouched()

if part == "interruption":
    for point in ("files", "end"):
        with scenario(f"stopped by a signal ({point}): the next update finishes the work"):
            release(f"4-{point}")
            held(point, f"update-signal-{point}")
            run(UPDATE, 5)  # a second update does not start beside it
            machine.succeed(f"systemctl kill --kill-whom=main -s TERM update-signal-{point}")
            control(f"hold-{point}", False)
            machine.wait_until_fails(f"test -e {STATE}/lock.d", timeout=60)
            print("after the signal:", tool(), pinned(), run("git status --porcelain"))
            untouched()
            run(UPDATE)
            healthy(f"4-{point}")

    with scenario("power cut right after an update: the update is complete"):
        release("5")
        run(UPDATE)
        power_cut()
        # The lock can be back: its removal was not on the disk yet. No harm, if
        # the next update takes it over.
        healthy("5", lock_free=False)
        programs_intact()
        run(UPDATE)
        healthy("5")

    for point in ("files", "end"):
        with scenario(f"power cut in the switch ({point}): a rollback repairs it, and so does the next update"):
            release(f"6-{point}")
            before = pinned()
            held(point, f"update-power-{point}")
            power_cut()
            control(f"hold-{point}", False)
            print("after the power cut:", tool(), run("git status --porcelain", None))
            untouched()
            way_back_intact()
            print(run(ROLLBACK))
            healthy(before)
            programs_intact()
            run(UPDATE)
            healthy(f"6-{point}")
            programs_intact()

if part == "recovery":
    with scenario("power cut right after the commit: whole or not there, and the next step is named"):
        release("2")
        held("commit", "commit")
        power_cut()
        control("hold-commit", False)
        way_back_intact()
        programs_intact()
        untouched()
        # The branch can still name the commit before it. Then the new pins are
        # uncommitted, and sys-update says whose they are and how to go back.
        lost = run("git status --porcelain")
        print("the commit is", "not there" if lost else "there")
        if lost:
            equal(lost, "M nix/flake.lock", "changed files")
            said = run(UPDATE, 1)
            print(said)
            if "Go back:   sys-update rollback" not in said:
                raise Exception("the way back is not named")
            # Git's own lock files are still there. Only the user can know that no
            # Git is running, so the command is printed.
            unlock = [line.strip() for line in said.splitlines() if line.strip().startswith("rm -- ")]
            equal(len(unlock), 1, "printed command for the Git locks")
            run(unlock[0])
            run(ROLLBACK)
            healthy("1")
        run(UPDATE)
        healthy("2")

    with scenario("power cut in a rollback, twice: the third one finishes it"):
        release("3")
        run(UPDATE)
        healthy("3")
        for point in ("files", "end"):
            held(point, f"rollback-{point}", ROLLBACK)
            power_cut()
            control(f"hold-{point}", False)
            print("after the power cut:", tool())
            untouched()
            way_back_intact()
        print(run(ROLLBACK))
        healthy("2")
        programs_intact()
        run(UPDATE)
        healthy("3")

    with scenario("the disk is full before the update: nothing changes, and it works again later"):
        release("4")
        machine.execute("dd if=/dev/zero of=/srv/filler bs=1M 2>/dev/null; sync")
        code = run(f"{UPDATE} > /dev/null 2>&1; echo $?")
        machine.succeed("rm /srv/filler; sync")
        if code == "0":
            raise Exception("the update says that it worked on a full disk")
        healthy("3")
        run(UPDATE)
        healthy("4")
        programs_intact()

    with scenario("the disk gets full in the switch: the way back works"):
        release("5")
        held("files", "full")
        machine.execute("dd if=/dev/zero of=/srv/filler bs=1M 2>/dev/null; sync")
        control("hold-files", False)
        machine.wait_until_fails("systemctl show -P SubState full | grep -qx running", timeout=120)
        equal(machine.succeed("systemctl show -P ExecMainStatus full").strip(), "1", "exit code of the update")
        machine.succeed("rm /srv/filler; sync")
        way_back_intact()
        print(run(ROLLBACK))
        healthy("4")
        programs_intact()
        run(UPDATE)
        healthy("5")

    with scenario("a list of programs that was left empty: named, and the printed commands repair it"):
        release("6")
        machine.succeed(": > /nix/.rw-store/upper/$(basename $(readlink -f /home/alice/.nix-profile))/manifest.json; sync")
        power_cut()  # so that the guest reads it again
        said = run(UPDATE, 1)
        print(said)
        commands = [line.strip() for line in said.splitlines() if line.startswith("        nix")]
        equal(len(commands), 3, "printed commands")
        for command in commands:
            run(command)
        run(UPDATE)
        healthy("6")
        programs_intact()

# At the end: just after a start, no guest has a network yet.
with scenario("the guest itself: no network"):
    machine.fail("timeout 3 bash -c '</dev/tcp/1.1.1.1/53'")

if problems:
    raise Exception("failed: " + "; ".join(problems))
