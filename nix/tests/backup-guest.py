import functools
import shlex
import shutil
from contextlib import contextmanager

problems = []
print = functools.partial(print, flush=True)  # noqa: A001
SRC = "/home/alice/Documents"
# The environment of rule K1: nothing from outside, no cache folder, no update check.
KOPIA = (
    "env -i PATH=$PATH HOME=$HOME KOPIA_PASSWORD=${PW:-made-up-password} "
    "KOPIA_CHECK_FOR_UPDATES=false KOPIA_PERSIST_CREDENTIALS_ON_CONNECT=false timeout 300 kopia"
)
NO_CACHE = "--content-cache-size-mb=0 --metadata-cache-size-mb=0"


def run(command, code=0, on=None):
    """Run a command as alice. `code` None accepts any exit code, "fails" any but 0."""
    status, output = (on or machine).execute(f"su - alice -c {shlex.quote(command)} 2>&1", timeout=600)
    if (code == "fails" and status in (0, 124)) or (isinstance(code, int) and status != code):
        raise Exception(f"exit {status}, not {code}: {command}\n{output[-1500:]}")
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
        raise Exception(f"{what}: {got[:800]!r}, not {wanted[:800]!r}")


def has(text, part):
    if part not in text:
        raise Exception(f"no {part!r} in:\n{text[-1500:]}")


def facts(folder, on=None):
    """Content, type, permissions, date and link target of everything, without Kopia."""
    return run(
        f"cd {folder} && find . -type f -print0 | sort -z | xargs -0 sha256sum && "
        "find . -printf '%y %m %U:%G %s %Ts %l %p\\n' | grep -v '^d' | sort && find . -type d -printf '%m %p\\n' | sort",
        on=on,
    )


def mount(device, folder, on=None):
    m = on or machine
    kind = m.succeed(f"blkid -o value -s TYPE /dev/{device}").strip()
    own = "-o uid=1000,gid=100,umask=077" if kind == "exfat" else ""
    # As a desktop does before it mounts a disk that was not removed safely.
    m.execute(f"fsck.{kind} {'-p' if kind == 'ext4' else '-y'} /dev/{device}")
    m.succeed(f"mkdir -p {folder}; mount {own} /dev/{device} {folder}")
    if kind != "exfat":
        m.succeed(f"chown alice:users {folder}")


class Repository:
    """The commands of T-0090 for one repository."""

    def __init__(self, name, disk, on=None):
        self.name, self.disk, self.on = name, disk, on

    def do(self, command, code=0, config=None):
        return run(f"{KOPIA} --config-file=$HOME/{config or self.name}.config {command}", code, self.on)

    def create(self):
        self.do(f"repository create filesystem --path={self.disk}/kopia")
        # Before the first backup: Kopia's own history deletes older backups. Keep all.
        keep = " ".join(f"--keep-{k}=100000" for k in ("latest", "hourly", "daily", "weekly", "monthly", "annual"))
        self.do(f"policy set --global {keep}")

    def back_up(self, folder=SRC, code=0):
        return self.do(f"snapshot create {folder}", code)

    def list(self):
        """Every backup, oldest first. Kopia itself groups them by folder."""
        return run(
            f"{KOPIA} --config-file=$HOME/{self.name}.config snapshot list --all --incomplete --json 2>/dev/null | "
            "jq -r 'sort_by(.startTime) | .[] | [.id, .rootEntry.obj, .incomplete // \"complete\", (.pins // [\"unpinned\"] | join(\",\"))] | join(\" \")'",
            on=self.on,
        ).splitlines()

    def check_connection(self, code=0):
        """A separate, read-only connection without a cache, so that it reads the disk."""
        run(f"rm -f ~/{self.name}-check.config", on=self.on)
        return self.do(
            f"repository connect filesystem --readonly {NO_CACHE} --path={self.disk}/kopia", code, f"{self.name}-check"
        )

    def verify(self, code=0):
        self.check_connection()
        return self.do("snapshot verify --verify-files-percent=100", code, f"{self.name}-check")

    def restore(self, root, folder, code=0):
        self.check_connection()
        return self.do(f"snapshot restore --no-overwrite-files {root} {folder}", code, f"{self.name}-check")


def approve(repository, name):
    """Full check, restore elsewhere, compare, and only then the pin."""
    snapshot, root = repository.list()[-1].split()[:2]
    repository.verify()
    run(f"rm -rf ~/restored-{name}")
    repository.restore(root, f"$HOME/restored-{name}")
    equal(facts(f"~/restored-{name}"), facts(SRC), "restored files")
    repository.do(f"snapshot pin {snapshot} --add approved-{name}")
    return root


def approved_still_good(repository, root, name, wanted):
    """The approved backup opens, passes the full check, and gives the same files."""
    if not [s for s in repository.list() if root in s and f"approved-{name}" in s]:
        raise Exception(f"approved-{name} is not in the list: {repository.list()}")
    snapshot = next(s for s in repository.list() if root in s and f"approved-{name}" in s).split()[0]
    repository.check_connection()
    repository.do(f"snapshot verify --verify-files-percent=100 {snapshot}", 0, f"{repository.name}-check")
    run("rm -rf ~/again")
    repository.restore(root, "$HOME/again")
    equal(facts("~/again"), wanted, "files of the approved backup")


machine.start()
machine.wait_for_unit("multi-user.target")
machine.succeed("mkfs.ext4 -q -L one /dev/vdb && mkfs.exfat -L two /dev/vdc && mkfs.ext4 -q -L small /dev/vdd")
for letter, place in (("vdb", "one"), ("vdc", "two"), ("vdd", "small")):
    mount(letter, f"/mnt/{place}")
run(
    f"""mkdir -p {SRC}/'with space'/ünï {SRC}/empty-folder && cd {SRC} &&
    for i in $(seq 200); do head -c $((i * 137)) /dev/urandom > "with space/$i.bin"; done
    echo secret > private.txt; chmod 600 private.txt; : > empty; echo ü > 'with space/ünï/名前.txt'
    printf '#!/bin/sh\\n' > run.sh; chmod 750 run.sh; ln -s private.txt link; ln -s /nowhere broken
    touch -d '2001-02-03 04:05:06' empty; head -c 60000000 /dev/urandom > video.bin; truncate -s 50M sparse
    sqlite3 notes.db 'create table t(x); insert into t values(42);'
    git init -q project && cd project && git config user.name a && git config user.email a@example.invalid
    echo 1 > a && git add a && git commit -qm one && echo 2 > a && git stash -q && echo 3 > a && echo new > untracked"""
)
original = facts(SRC)
one, two = Repository("one", "/mnt/one"), Repository("two", "/mnt/two")
roots = {}

for repository in (one, two):
    with scenario(f"first backup on {repository.name}: checked, restored to another folder, same files; originals unchanged"):
        repository.create()
        repository.back_up()
        roots[repository.name] = approve(repository, "first")
        equal(facts(SRC), original, "original files")
        equal(run("sqlite3 ~/restored-first/notes.db 'select x from t'"), "42", "database")
        has(run("cd ~/restored-first/project && git fsck 2>&1; git stash list; git status --short"), "?? untracked")
        run("grep -rq private.txt /mnt/%s/kopia" % repository.name, "fails")

with scenario("wrong password: refused, nothing changes, and the right one still opens it"):
    before = run("cd /mnt/one && find . -type f -exec sha256sum {} + | sort")
    run("rm -f ~/wrong.config")
    said = run(
        f"PW=wrong; {KOPIA} --config-file=$HOME/wrong.config repository connect filesystem --readonly --path=/mnt/one/kopia", "fails"
    )
    has(said, "invalid repository password")
    equal(run("cd /mnt/one && find . -type f -exec sha256sum {} + | sort"), before, "files of the repository")
    one.check_connection()

with scenario("a restore never overwrites a file that is there"):
    run("mkdir -p ~/mine && echo mine > ~/mine/private.txt")
    one.restore(roots["one"], "$HOME/mine", "fails")
    equal(run("cat ~/mine/private.txt"), "mine", "existing file")


def slow_backup(repository, name):
    """Start a backup of 400 MB of new data and return while it is writing."""
    run(f"mkdir -p ~/{name} && head -c 400000000 /dev/urandom > ~/{name}/new.bin")
    used = int(run(f"du -sm {repository.disk}/kopia | cut -f1"))
    repository.do("repository throttle set --upload-bytes-per-second=25000000")
    run(f"nohup sh -c 'date +%s > ~/{name}.start; {KOPIA.replace("timeout 300", "timeout -k 5 100")} --config-file=$HOME/{repository.name}.config snapshot create ~/{name}; echo exit $? > ~/{name}.end; date +%s >> ~/{name}.end' >~/{name}.log 2>&1 &")
    machine.wait_until_succeeds(f"[ $(du -sm {repository.disk}/kopia | cut -f1) -gt {used + 60} ]", timeout=90)
    run(f"test ! -e ~/{name}.end")


def goes_on(repository, name):
    """After the trouble: nothing half-done counts, the old backup is good, a new one works."""
    if [s for s in repository.list() if " complete " in s and "approved" not in s and s.split()[1] not in seen]:
        raise Exception(f"a backup that did not finish is listed as complete: {repository.list()}")
    approved_still_good(repository, roots[repository.name], "first", original)
    repository.do("repository throttle set --upload-bytes-per-second=unlimited")
    repository.back_up(f"~/{name}")
    repository.verify()
    root = [s for s in repository.list() if " complete " in s][-1].split()[1]
    seen.update(s.split()[1] for s in repository.list())
    run(f"rm -rf ~/back-{name}")
    repository.restore(root, f"$HOME/back-{name}")
    equal(facts(f"~/back-{name}"), facts(f"~/{name}"), "files of the new backup")
    run(f"rm -rf ~/back-{name} ~/again ~/{name}")


seen = {r for r in roots.values()}
for repository, device in ((one, "vdb"), (two, "vdc")):
    with scenario(f"a power cut in a backup on {repository.name}: the approved one is good, and the next one works"):
        slow_backup(repository, f"cut-{repository.name}")
        run("sync -f ~")
        machine.crash()
        machine.start()
        machine.wait_for_unit("multi-user.target")
        for letter, place in (("vdb", "one"), ("vdc", "two"), ("vdd", "small")):
            mount(letter, f"/mnt/{place}")
        goes_on(repository, f"cut-{repository.name}")

    with scenario(f"the disk is pulled out in a backup on {repository.name}: it fails, and nothing is lost"):
        slow_backup(repository, f"pull-{repository.name}")
        address = machine.succeed(f"readlink -f /sys/block/{device}/device/.. | xargs basename").strip()
        machine.succeed(f"echo 1 > /sys/bus/pci/devices/{address}/remove")
        machine.wait_until_succeeds(f"test -e /home/alice/pull-{repository.name}.end", timeout=200)
        end, when = run(f"cat ~/pull-{repository.name}.end").splitlines()
        print(f"NOTE without its disk, Kopia ended with '{end}' after {int(when) - int(run(f'cat ~/pull-{repository.name}.start'))} s: "
              + run(f"tail -c 300 ~/pull-{repository.name}.log"))
        if end == "exit 0":
            raise Exception("the backup says that it worked, without a disk")
        machine.succeed(f"umount -l {repository.disk}")

        # The folder is still there, without a disk.
        repository.back_up(code="fails")
        equal(machine.succeed(f"ls -A {repository.disk}"), "", "folder without its disk")
        machine.succeed("echo 1 > /sys/bus/pci/rescan")
        machine.wait_until_succeeds(f"blkid -L {repository.name}", timeout=60)
        mount(machine.succeed(f"blkid -L {repository.name} | xargs basename").strip(), repository.disk)
        goes_on(repository, f"pull-{repository.name}")

with scenario("a full disk: the backup fails, and the approved one is good"):
    small = Repository("small", "/mnt/small")
    small.create()
    small.back_up()
    roots["small"] = approve(small, "first")
    run("mkdir -p ~/large && head -c 400000000 /dev/urandom > ~/large/new.bin")
    small.back_up("~/large", "fails")
    run("rm -r ~/large")
    approved_still_good(small, roots["small"], "first", original)

with scenario("history: 14 more backups, clean-up included, delete none of the earlier ones"):
    before = {s.split()[0] for s in one.list() if " complete " in s}
    for n in range(14):
        run(f"echo {n} > {SRC}/counter")
        one.back_up()
    one.do("snapshot expire --all --delete")
    one.do("maintenance run --full")
    now = {s.split()[0] for s in one.list() if " complete " in s}
    if len(before) < 3 or not before <= now or len(now) != len(before) + 14:
        raise Exception(f"{len(before)} before, 14 more, but {len(now)} now")
    run(f"rm {SRC}/counter")
    equal(facts(SRC), original, "original files")
    approved_still_good(one, roots["one"], "first", original)

with scenario("damaged data: the full check names it, a restore fails, and the other disk is good"):
    machine.succeed(
        "cp -a /mnt/two/kopia /home/alice/damaged && chown -R alice /home/alice/damaged && cd /home/alice/damaged && "
        "for f in $(find p* -type f -size +1M); do printf XXXXXXXX | dd of=$f bs=1 seek=5000 conv=notrunc 2>/dev/null; done"
    )
    run("mkdir -p ~/bad && mv ~/damaged ~/bad/kopia")
    bad = Repository("bad", "/home/alice/bad")
    bad.check_connection()
    said = bad.do("snapshot verify --verify-files-percent=100", "fails", "bad-check")
    print(f"NOTE damage is called: {said[-300:]}")
    bad.restore(roots["two"], "$HOME/from-damaged", "fails")
    approved_still_good(one, roots["one"], "first", original)
    approved_still_good(two, roots["two"], "first", original)

with scenario("another computer, with only the disk and the password: the same files"):
    machine.succeed("sync; umount /mnt/one")
    machine.shutdown()
    shutil.copyfile(machine.state_dir / "empty0.qcow2", other.state_dir / "empty0.qcow2")
    other.start()
    other.wait_for_unit("multi-user.target")
    mount("vdb", "/mnt/one", other)
    other.fail(f"test -e {SRC}")
    there = Repository("one", "/mnt/one", other)
    there.check_connection()
    there.do("snapshot verify --verify-files-percent=100", 0, "one-check")
    there.restore(roots["one"], "$HOME/recovered")
    equal(facts("~/recovered", other), original, "files on the other computer")

if problems:
    raise Exception(f"{len(problems)} scenarios failed: {problems}")
