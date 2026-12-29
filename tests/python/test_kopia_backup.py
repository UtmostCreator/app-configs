"""Tests of ops/kopia/kopia-backup.py: no false success, no write to the wrong disk.

Kopia, the disk and Docker are stubs; every file is made up.
"""

import fcntl
import json
import os
import sqlite3
import subprocess
import sys
from contextlib import closing
from pathlib import Path

import pytest

pytestmark = pytest.mark.skipif(sys.platform != "linux", reason="the script needs findmnt")
SCRIPT = Path(__file__).resolve().parents[2] / "ops/kopia/kopia-backup.py"

# Stand-ins that accept only the calls the script is meant to make. The Kopia one keeps
# real copies, so a restore has something to give back.
KOPIA = r"""
import json, os, shutil, sys
from pathlib import Path

args = sys.argv[1:]
env = os.environ.get
config = None
if args and args[0].startswith("--config-file="):
    config = Path(args.pop(0).split("=", 1)[1])

def refuse(why="unexpected Kopia call"):
    sys.exit(f"{why}: {sys.argv[1:]}")

if args[:3] == ["repository", "connect", "filesystem"]:
    wanted = ["--readonly", "--no-persist-credentials", "--content-cache-size-mb=0", "--metadata-cache-size-mb=0"]
    marker = Path(args[3].removeprefix("--path="), "kopia.repository.f")
    if not config or args[4:] != wanted or not marker.is_file():
        refuse()
    config.write_text(marker.read_text())
    sys.exit()

# A connection sees only its own repository's snapshots.
store = Path(config.read_text()) if config else Path(os.environ["STORE"])
index = store / "index.json"
items = json.loads(index.read_text()) if index.is_file() else []

def copy(source, target):
    if source.is_dir():
        shutil.copytree(source, target, symlinks=True, dirs_exist_ok=True)
    else:
        shutil.copy(source, target)

if args == ["repository", "status", "--json"]:
    print(json.dumps({"uniqueIDHex": "R1", "storage": {"config": {"path": env("REPO", "/disk/kopia")}}}))
elif args[:3] == ["policy", "show", "--json"] and len(args) == 4:
    print(json.dumps({"retention": {"keepLatest": int(env("KEEP", "1000000"))},
                      "files": {"ignore": json.loads(env("IGNORE", "[]")), "ignoreDotFiles": [".kopiaignore"]}}))
elif args == ["snapshot", "list", "--all", "--json"]:
    print(json.dumps(items))
elif args[:5] == ["snapshot", "create", "--no-progress", "--json", "--tags"]:
    extra, path = args[5:-1], Path(args[-1])
    if extra[1:] not in ([], ["--tags", "kind:record"]) or not extra[0].startswith("run:"):
        refuse()
    number = len(items)
    store.mkdir(exist_ok=True)
    copy(path, store / f"o{number}")
    saved = store / f"o{number}"
    inside = [str(f.relative_to(saved)) for f in saved.rglob("*") if f.is_file()]
    files = [f for f in [path, *path.rglob("*")] if f.is_file() and not f.is_symlink()]
    if env("TOUCH") == str(path):
        (path / "written-meanwhile").write_text("x")
    if env("DROP") and path.name == env("DROP"):
        files = files[1:]
    summary = {"files": len(files), "size": sum(f.stat().st_size for f in files),
               "numFailed": int(env("UNREAD", "0")), "numIgnoredErrors": int(env("IGNORED", "0"))}
    tags = dict(("tag:" + tag).rsplit(":", 1) for tag in extra if tag != "--tags")
    item = {"id": f"i{number}", "tags": tags, "source": {"path": str(path)}, "inside": inside,
            "rootEntry": {"obj": f"o{number}", "summ": summary}}
    index.write_text(json.dumps([*items, item]))
    print(json.dumps({**item, "incomplete": env("PARTIAL", "")}))
elif args == ["snapshot", "verify", "--verify-files-percent=100"]:
    roots = [(store / item["rootEntry"]["obj"], item["inside"]) for item in items]
    if not all(root.exists() and all((root / name).exists() for name in inside) for root, inside in roots):
        refuse("an object is missing")
elif args[:1] == ["show"] and len(args) == 2:
    print((store / args[1]).read_text())
elif args[:4] == ["restore", "--no-overwrite-files", "--no-overwrite-directories", "--no-overwrite-symlinks"]:
    source, target = store / args[4], Path(args[5])
    if len(args) != 6 or target.exists():
        refuse("would overwrite")
    copy(source, target)
else:
    refuse()
"""
DOCKER = r"""
import os, sys

args = sys.argv[1:]
if args == ["ps", "--filter", "volume=vol", "--format", "{{.Names}}"]:
    print("c1")
    sys.exit()
if args[:4] != ["exec", "c1", "sh", "-c"]:
    sys.exit(f"unexpected Docker call: {args}")
script, rest = args[4], args[5:]
if script.startswith("psql ") and not rest:
    print('["one", "two"]')
elif script.startswith("pg_dumpall --globals-only ") and not rest:
    print("roles")
elif script.startswith("pg_dump -Fc -Z0 ") and rest[:1] == ["sh"] and len(rest) == 2:
    if rest[1] == os.environ.get("BADDB"):
        sys.exit(1)
    print("dump", rest[1])
else:
    sys.exit(f"unexpected Docker call: {args}")
"""
PLAN = """include:
  - priority: P0
    items:
      - {path: "~/a", backup-status: true}
  - priority: P2
    items:
      - {path: "~/repo", backup-status: true}
system_needs_root: []
databases_export_first:
  - {volume: vol, backup-status: true}
"""


class Box:
    def __init__(self, root: Path) -> None:
        self.root = root
        self.home = root / "home"
        self.exports = self.home / ".local/state/kopia-backup/exports"
        self.plan = root / "plan.yaml"
        self.settings = root / "settings"
        self.store = root / "store"
        bin_dir = root / "bin"
        for folder in (bin_dir, self.home / "a", self.home / "repo"):
            folder.mkdir(parents=True)
        stubs = {
            "kopia": KOPIA,
            "findmnt": 'if [[ "$*" == *elsewhere* ]]; then echo U2; else echo "${DISK:-U1}"; fi',
            "code": "echo x@1",
            "docker": DOCKER,
        }
        for name, body in stubs.items():
            shebang = f"{sys.executable} -IS" if name in ("kopia", "docker") else "/usr/bin/env bash"
            (bin_dir / name).write_text(f"#!{shebang}\n{body}\n")
            (bin_dir / name).chmod(0o755)
        self.database(self.home / "a/b.db", 1)
        self.database(self.home / "a_b.db", 2)
        self.database(self.home / "a/it's.db", 3)
        self.plan.write_text(PLAN)
        self.settings.write_text(f"PLAN={self.plan}\nMOUNT={root}\nDISK_UUID=U1\nREPO_ID=R1\nSQLITE_DIRS={self.home}\n")
        self.env = {
            "HOME": str(self.home),
            "PATH": f"{bin_dir}:{os.environ['PATH']}",
            "KOPIA_BACKUP_SETTINGS": str(self.settings),
            "KOPIA_PASSWORD": "made-up",
            "STORE": str(self.store),
        }

    def snapshots(self) -> list[str]:
        index = self.store / "index.json"
        return [item["source"]["path"] for item in json.loads(index.read_text())] if index.exists() else []

    def repository(self) -> str:
        (self.root / "copy").mkdir(exist_ok=True)
        (self.root / "copy/kopia.repository.f").write_text(str(self.store))
        return str(self.root / "copy")

    def database(self, path: Path, value: int) -> None:
        with closing(sqlite3.connect(path)) as connection, connection:
            connection.execute("create table t(x)")
            connection.execute("insert into t values (?)", (value,))

    def value(self, path: Path) -> int:
        with closing(sqlite3.connect(path)) as connection:
            return connection.execute("select x from t").fetchone()[0]

    def run(self, *arguments: str, **env: str) -> tuple[int, str]:
        done = subprocess.run(
            [sys.executable, "-I", str(SCRIPT), *(arguments or ("run",))],
            env={**self.env, **env},
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
        return done.returncode, done.stdout + done.stderr


@pytest.fixture
def box(tmp_path: Path) -> Box:
    return Box(tmp_path)


def test_run_takes_every_priority_and_exports_everything(box: Box) -> None:
    before = sorted(path.name for path in (box.home / "a").iterdir())
    code, output = box.run()
    assert code == 0, output
    assert {str(box.home / "repo"), str(box.exports)} <= set(box.snapshots())
    assert box.value(box.exports / "sqlite/home/a/b.db") == 1
    assert box.value(box.exports / "sqlite/home/a_b.db") == 2
    assert box.value(box.exports / "sqlite/home/a/it's.db") == 3
    assert (box.exports / "postgres/vol/one.dump").stat().st_size
    assert (box.exports / "postgres/vol/two.dump").stat().st_size
    assert (box.exports / "backup-plan-used.yaml").read_text() == PLAN
    assert sorted(path.name for path in (box.home / "a").iterdir()) == before
    assert f"SNAPSHOT CREATED  {box.home / 'a'}  (2 files, " in output


def test_the_wrong_disk_little_retention_or_a_missing_path_writes_no_snapshot(box: Box) -> None:
    for env, message in (({"DISK": "other"}, "Expected UUID: U1"), ({"KEEP": "10"}, "Retention safety check failed")):
        code, output = box.run(**env)
        assert code == 2 and message in output, output
    (box.home / "repo").rmdir()
    code, output = box.run()
    assert code == 2 and "paths are missing" in output, output
    assert not box.snapshots()


def test_an_undecided_status_stops_it(box: Box) -> None:
    box.plan.write_text(PLAN.replace("backup-status: true", "backup-status: maybe"))
    code, output = box.run()
    assert code == 2 and "to true or false" in output, output
    assert not box.snapshots()


def test_a_failed_dump_fails_the_run_and_leaves_no_older_dump(box: Box) -> None:
    (box.exports / "postgres/gone").mkdir(parents=True)
    (box.exports / "postgres/gone/old.dump").write_text("old")
    code, output = box.run(BADDB="two")
    assert code == 1 and "PostgreSQL export failed: vol/two" in output, output
    assert not (box.exports / "postgres/vol/one.dump").exists()
    assert not (box.exports / "postgres/gone/old.dump").exists()


def test_borrowed_git_data_fails_the_run_but_the_rest_is_saved(box: Box) -> None:
    (box.root / "outside").mkdir()
    alternates = box.home / "repo/.git/objects/info/alternates"
    alternates.parent.mkdir(parents=True)
    alternates.write_text(f"{box.root / 'outside'}\n")
    code, output = box.run()
    assert code == 1 and "OUTSIDE PLAN" in output, output
    assert str(box.home / "repo") in box.snapshots()


def test_verify_refuses_a_folder_holding_another_repository(box: Box) -> None:
    copy = box.repository()
    box.settings.write_text(box.settings.read_text().replace("REPO_ID=R1", "REPO_ID=other"))
    code, output = box.run("verify", copy)
    assert code == 2 and "Wrong Kopia repository" in output, output


def test_a_second_run_is_refused_while_one_holds_the_lock(box: Box) -> None:
    lock = box.exports.parent / "lock"
    lock.parent.mkdir(parents=True)
    with lock.open("w") as held:
        fcntl.flock(held, fcntl.LOCK_EX)
        code, output = box.run()
    assert code == 2 and "Another backup run is active" in output, output
    assert not box.snapshots()


def test_the_settings_file_is_read_and_never_run(box: Box) -> None:
    marker = box.root / "ran"
    box.settings.write_text(f"PLAN=$(touch {marker})\n")
    code, output = box.run()
    assert code == 2 and "only NAME=value" in output, output
    assert not marker.exists()


def test_two_sqlite_sources_never_share_an_export(box: Box) -> None:
    outside = box.root / "other"
    twin = box.home / str(outside).lstrip("/")
    for folder, value in ((outside, 7), (twin, 8)):
        folder.mkdir(parents=True)
        box.database(folder / "same.db", value)
    box.settings.write_text(
        box.settings.read_text().replace(f"SQLITE_DIRS={box.home}", f"SQLITE_DIRS={box.home}:{outside}")
    )
    code, output = box.run()
    assert code == 0, output
    assert sorted(box.value(path) for path in (box.exports / "sqlite").rglob("same.db")) == [7, 8]


def test_a_repository_on_another_disk_writes_no_snapshot(box: Box) -> None:
    code, output = box.run(REPO="/elsewhere/kopia")
    assert code == 2 and "not on the expected disk" in output, output
    assert not box.snapshots()


def test_a_broken_plan_entry_or_an_extra_argument_starts_nothing(box: Box) -> None:
    code, output = box.run("run", "now")
    assert code == 64, output
    box.plan.write_text(PLAN.replace('path: "~/a", ', ""))
    code, output = box.run()
    assert code == 2 and "missing a path or volume" in output and "Traceback" not in output, output
    assert not box.snapshots()


def test_entries_kopia_could_not_read_fail_the_run(box: Box) -> None:
    code, output = box.run(UNREAD="1")
    assert code == 1 and "reported 1 failed entries" in output, output
    code, output = box.run(IGNORED="2")
    assert code == 1 and "ignored 2 errors" in output, output


def test_restore_test_brings_the_latest_run_back_and_verify_finds_it(box: Box) -> None:
    assert box.run()[0] == 0
    copy, target = box.repository(), box.root / "restored"
    code, output = box.run("verify", copy)
    assert code == 0 and "All 3 snapshots" in output and "Latest run on this copy: 2" in output, output
    code, output = box.run("restore-test", str(target), copy)
    assert code == 0 and "Restore completeness check passed" in output, output
    assert box.value(target / "01-a/b.db") == 1


def test_restore_test_never_writes_over_anything(box: Box) -> None:
    assert box.run()[0] == 0
    copy = box.repository()
    for target in (box.home / "a", box.home / "a/new"):
        code, output = box.run("restore-test", str(target), copy)
        assert code == 2, output
    (box.root / "mine").mkdir()
    (box.root / "mine/note").write_text("keep")
    (box.root / "empty").mkdir()
    (box.root / "link").symlink_to(box.root / "empty")
    code, output = box.run("restore-test", str(box.root / "link"), copy)
    assert code == 2 and "is a link" in output, output
    code, output = box.run("restore-test", str(box.root / "mine"), copy)
    assert code == 2 and "is not empty" in output, output
    assert [path.name for path in (box.root / "mine").iterdir()] == ["note"]
    assert not (box.home / "a/new").exists()
    assert box.value(box.home / "a/b.db") == 1


def test_a_missing_snapshot_or_an_unfinished_run_is_not_a_success(box: Box) -> None:
    assert box.run()[0] == 0
    assert box.run()[0] == 0  # an older run holds the same paths and must not count
    copy, index = box.repository(), box.store / "index.json"
    items = json.loads(index.read_text())
    newest_a = [item for item in items if item["source"]["path"] == str(box.home / "a")][-1]
    index.write_text(json.dumps([item for item in items if item is not newest_a]))
    code, output = box.run("verify", copy)
    assert code == 1 and f"no snapshot here of {box.home / 'a'}" in output, output
    partial = box.root / "partial"
    code, output = box.run("restore-test", str(partial), copy)
    assert code == 1 and "Nothing was restored" in output and not partial.exists(), output
    code, output = box.run("restore-test", "--allow-incomplete", str(partial), copy)
    assert code == 1 and "Partial recovery only" in output and "completeness check passed" not in output, output
    assert any(partial.iterdir())
    index.write_text(json.dumps(items[:-1]))
    code, output = box.run("verify", copy)
    assert code == 2 and "did not finish" in output, output


def test_a_run_with_a_failure_or_a_damaged_restore_is_not_a_success(box: Box) -> None:
    assert box.run(BADDB="two")[0] == 1
    copy = box.repository()
    code, output = box.run("verify", copy)
    assert code == 1 and "recorded as incomplete" in output, output
    assert box.run()[0] == 0
    items = json.loads((box.store / "index.json").read_text())
    newest = [item["rootEntry"]["obj"] for item in items if item["source"]["path"] == str(box.home / "repo")][-1]
    (box.store / newest / "extra").write_text("x")
    code, output = box.run("restore-test", str(box.root / "damaged"), copy)
    assert code == 1 and "the run holds" in output, output


def test_a_snapshot_kopia_marks_incomplete_fails_the_run(box: Box) -> None:
    code, output = box.run(PARTIAL="canceled")
    assert code == 1 and "Reason: canceled" in output, output


def test_a_misspelt_priority_stops_it_and_an_empty_repository_does_not_verify(box: Box) -> None:
    code, output = box.run(PRIORITIES="P0 p2")
    assert code == 2 and "Unknown priority: p2" in output, output
    assert box.run()[0] == 0
    (box.root / "other").mkdir()
    (box.root / "other/kopia.repository.f").write_text(str(box.root / "nothing"))
    code, output = box.run("verify", str(box.root / "other"))
    assert code == 2 and "No backup run found" in output, output


def test_a_damaged_database_or_a_linked_source_stops_a_restore(box: Box) -> None:
    (box.home / "a/bad.db").write_bytes(b"SQLite format 3\0" + b"\xff" * 200)
    real = box.root / "real"
    (box.home / "repo").rename(real)
    (box.home / "repo").symlink_to(real)
    box.settings.write_text(box.settings.read_text().replace(f"SQLITE_DIRS={box.home}\n", "SQLITE_DIRS=\n"))
    assert box.run()[0] == 0
    copy = box.repository()
    code, output = box.run("restore-test", str(real / "inside"), copy)
    assert code == 2 and "overlaps" in output, output
    code, output = box.run("restore-test", str(box.root / "restored"), copy)
    assert code == 1 and "integrity check failed" in output and "completeness check passed" not in output, output


def test_a_linked_worktree_needs_its_shared_repository_in_the_plan(box: Box) -> None:
    shared, git = box.root / "shared", ("git", "-c", "user.name=t", "-c", "user.email=t@example.invalid")
    (box.home / "repo").rmdir()
    for command in (
        (*git, "init", "-q", str(shared)),
        (*git, "-C", str(shared), "commit", "-q", "--allow-empty", "-m", "one"),
        (*git, "-C", str(shared), "worktree", "add", "-q", str(box.home / "repo")),
    ):
        subprocess.run(command, check=True, capture_output=True, env={**box.env, "GIT_CONFIG_GLOBAL": "/dev/null"})
    # The worktree's own metadata is inside the plan, the shared repository is not.
    metadata = box.home / "a/metadata"
    (shared / ".git/worktrees/repo").rename(metadata)
    (metadata / "commondir").write_text(f"{shared / '.git'}\n")
    (box.home / "repo/.git").write_text(f"gitdir: {metadata}\n")
    code, output = box.run("git")
    assert code == 1 and f"OUTSIDE PLAN    {box.home / 'repo/.git'} -> {shared / '.git'}" in output, output


def test_a_file_lost_inside_a_snapshot_fails_verify(box: Box) -> None:
    assert box.run()[0] == 0
    copy = box.repository()
    next(box.store.glob("o*/b.db")).unlink()
    code, output = box.run("verify", copy)
    assert code == 1 and "verification failed" in output, output


def test_restore_refuses_the_repository_folder_and_a_record_that_does_not_match(box: Box) -> None:
    assert box.run()[0] == 0
    copy = box.repository()
    code, output = box.run("restore-test", f"{copy}/restored", copy)
    assert code == 2 and "overlaps" in output, output
    assert not Path(copy, "restored").exists()
    index = box.store / "index.json"
    items = json.loads(index.read_text())
    items[0]["id"] = "i-after-pinning"  # pinning gives a snapshot a new ID
    index.write_text(json.dumps(items))
    assert box.run("verify", copy)[0] == 0
    first = next(item for item in items if item["source"]["path"] == str(box.home / "a"))
    other = next(item for item in items if item["source"]["path"] == str(box.home / "repo"))
    first["rootEntry"], first["inside"] = other["rootEntry"], other["inside"]  # another, existing object
    index.write_text(json.dumps(items))
    code, output = box.run("verify", copy)
    assert code == 1 and f"no snapshot here of {box.home / 'a'}" in output, output


EXCLUSIONS = """exclusion_lists:
  - { source: all sources, patterns: [node_modules] }
  - { source: "~", patterns: ["/a/top", "/elsewhere/x"] }
exclude:
  - { path: "~/a/private" }
  - { docker_volume: v }
"""


def test_a_run_stops_until_kopia_leaves_out_what_the_plan_excludes(box: Box) -> None:
    box.plan.write_text(PLAN + EXCLUSIONS)
    # A parent's "/a/top" is listed for ~/a by Kopia, yet means ~/a/a/top, so it does not count.
    code, output = box.run(IGNORE='["/a/top"]')
    assert code == 2 and not box.store.exists(), output
    # A folder's own rules replace the repository-wide ones, so its command names both kinds.
    wanted = "--add-ignore /private --add-ignore /top --add-ignore node_modules"
    assert f"kopia policy set {box.home / 'a'} {wanted}" in output and "--global" not in output, output
    assert "elsewhere" not in output, output
    code, output = box.run(IGNORE='["node_modules", "/top", "/private"]')
    assert code == 0, output


def test_a_kopiaignore_file_counts_and_a_contradicting_plan_stops(box: Box) -> None:
    box.plan.write_text(PLAN + EXCLUSIONS)
    (box.home / "a/.kopiaignore").write_text("# own rules\n/top\n/private\n")
    code, output = box.run(IGNORE='["node_modules"]')
    assert code == 0, output
    box.plan.write_text(PLAN + 'exclude:\n  - { path: "~/a" }\n')
    code, output = box.run()
    assert code == 2 and "both selects" in output, output


def test_an_older_run_can_be_listed_and_restored(box: Box) -> None:
    (box.home / "a/kept.txt").write_text("before")
    assert box.run()[0] == 0
    (box.home / "a/kept.txt").unlink()
    assert box.run()[0] == 0
    copy = box.repository()
    code, output = box.run("runs", copy)
    lines = [line for line in output.splitlines() if line.split()[1:2] == ["complete"]]
    assert code == 0 and len(lines) == 2, output
    target = box.root / "old"
    code, output = box.run("restore-test", "--run", lines[0].split()[0], str(target), copy)
    assert code == 0 and [f.read_text() for f in target.rglob("kept.txt")] == ["before"], output
    code, output = box.run("restore-test", "--run", "no-such-run", str(box.root / "none"), copy)
    assert code == 2 and not (box.root / "none").exists(), output


def test_what_the_plan_excludes_is_neither_exported_nor_counted_as_backed_up(box: Box) -> None:
    private = box.home / "a/private"
    (private / "objects").mkdir(parents=True)
    box.database(private / "secret.db", 9)
    (box.home / "repo/.git/objects/info").mkdir(parents=True, exist_ok=True)
    (box.home / "repo/.git/objects/info/alternates").write_text(f"{private}/objects\n")
    box.plan.write_text(PLAN + 'exclude:\n  - { path: "~/a/private" }\n')
    code, output = box.run(IGNORE='["/private"]')
    assert code == 1 and f"-> {private}/objects" in output, output
    assert not list(box.exports.rglob("secret.db")) and list(box.exports.rglob("b.db")), output


def test_a_file_written_during_a_snapshot_fails_the_run(box: Box) -> None:
    code, output = box.run(TOUCH=str(box.home / "a"))
    assert code == 1 and "Changes detected during snapshot creation" in output, output


def test_a_plan_cannot_make_the_script_delete_or_write_outside_its_own_folder(box: Box) -> None:
    mine = box.exports / "mine.txt"
    mine.parent.mkdir(parents=True)
    mine.write_text("keep")
    box.plan.write_text(PLAN.replace('"~/repo"', f'"{mine}"'))
    code, output = box.run()
    assert code == 2 and mine.read_text() == "keep", output
    box.plan.write_text(
        PLAN.replace("system_needs_root: []", f'system_needs_root: [{{path: "{mine}", backup-status: true}}]')
    )
    code, output = box.run()
    assert code == 2 and mine.read_text() == "keep", output
    box.plan.write_text(PLAN.replace("volume: vol", "volume: ../../../escaped"))
    code, output = box.run()
    assert code == 2 and "not a Docker volume name" in output, output
    assert not list(box.home.rglob("escaped")) and not box.snapshots()


def test_exports_kopia_left_out_fail_the_run_and_undecided_folders_are_listed(box: Box) -> None:
    (box.home / "new-project").mkdir()
    code, output = box.run("list")
    assert code == 0 and f"UNDECIDED        {box.home / 'new-project'}" in output, output
    code, output = box.run(DROP="exports")
    assert code == 1 and "Check Kopia's ignore rules" in output, output
