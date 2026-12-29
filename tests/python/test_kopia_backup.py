"""Tests of ops/kopia/kopia-backup.py: no false success, no write to the wrong disk.

Kopia, the disk and Docker are stubs; every file is made up.
"""

import fcntl
import importlib
import json
import os
import shutil
import sqlite3
import subprocess
import sys
import tarfile
from contextlib import closing
from pathlib import Path

import pytest
from kopia_box import PLAN, Box

pytestmark = pytest.mark.skipif(sys.platform != "linux", reason="the script needs findmnt")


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
    for name in ("dbname=one", "--schema-only"):
        assert (box.exports / f"postgres/vol/{name}.dump").read_text() == f"dump {name}\n"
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


@pytest.mark.parametrize("name", ["lock", "receipts.tsv"])
@pytest.mark.parametrize("hard_link", [False, True])
def test_state_writes_cannot_modify_a_linked_source(box: Box, name: str, *, hard_link: bool) -> None:
    source = box.home / "a/marker"
    source.write_text("keep")
    state_file = box.exports.parent / name
    state_file.parent.mkdir(parents=True)
    if hard_link:
        state_file.hardlink_to(source)
    else:
        state_file.symlink_to(source)
    code, output = box.run()
    assert code == 2 and str(state_file) in output, output
    assert source.read_text() == "keep"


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


def test_live_sqlite_export_restores_committed_wal_data(box: Box) -> None:
    source = box.home / "immutable.db"
    with closing(sqlite3.connect(source)) as writer:
        assert writer.execute("PRAGMA journal_mode=WAL").fetchone() == ("wal",)
        writer.execute("CREATE TABLE t(x)")
        writer.execute("INSERT INTO t VALUES (42)")
        writer.commit()
        code, output = box.run()
        assert code == 0, output
    target = box.root / "recovered"
    code, output = box.run("restore-test", str(target), box.repository())
    assert code == 0, output
    assert box.value(next(target.rglob("immutable.db"))) == 42


def test_repository_inside_exports_survives_preflight(box: Box) -> None:
    repository = box.exports / "nested"
    repository.mkdir(parents=True)
    marker = repository / "kopia.repository.f"
    marker.write_text("keep")
    code, output = box.run(REPO=str(repository))
    assert code == 2 and "overlap" in output, output
    assert marker.read_text() == "keep"
    assert not box.snapshots()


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
    code, output = box.run("restore-test", str(box.root / "link") + "/", copy)
    assert code == 2 and "is a link" in output, output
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
    index.write_text(json.dumps(items[:-2]))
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
    code, output = box.run("verify", copy)
    assert code == 1 and "was not confirmed" in output, output
    target = box.root / "pinned"
    code, output = box.run("restore-test", "--allow-incomplete", str(target), copy)
    assert code == 1 and "Partial recovery only" in output and box.value(target / "01-a/b.db") == 1, output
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
    assert f"UNDECIDED        {box.home / 'new-project'}" in output, output
    assert code == 1 and "Check Kopia's ignore rules" in output, output


def test_a_run_record_that_could_not_be_captured_cleanly_is_not_a_success(box: Box) -> None:
    code, output = box.run(TOUCH=str(box.home / ".local/state/kopia-backup/record"))
    assert code == 1, output
    code, output = box.run("verify", box.repository())
    assert code == 1 and "was not confirmed" in output, output


def test_the_system_archive_leaves_out_what_the_plan_excludes(box: Box) -> None:
    sudo = next(box.root.rglob("docker")).with_name("sudo")
    sudo.write_text('#!/bin/sh\nexec "$@"\n')
    sudo.chmod(0o755)
    etc = box.root / "etc"
    (etc / "private[1]").mkdir(parents=True)
    for name in ("kept", "private[1]/key", "old.bak"):
        (etc / name).write_text("x")
    excluded = f'exclude:\n  - {{ path: "{etc}/private[1]" }}\n  - {{ path: "{etc}/*.bak" }}\n'
    box.plan.write_text(
        PLAN.replace("system_needs_root: []", f'system_needs_root: [{{path: "{etc}", backup-status: true}}]') + excluded
    )
    code, output = box.run()
    assert code == 0, output
    code, output = box.run("restore-test", str(etc / "restore"), box.repository())
    assert code == 2 and "overlaps" in output and not (etc / "restore").exists(), output
    with tarfile.open(box.exports / "system-config.tar") as archive:
        names = [name.removeprefix(str(etc).lstrip("/")).strip("/") for name in archive.getnames()]
    assert sorted(name for name in names if name) == ["kept"], names


def test_a_run_of_only_some_priorities_is_not_a_complete_backup(box: Box) -> None:
    code, output = box.run(PRIORITIES="P0")
    assert code == 0, output
    copy = box.repository()
    code, output = box.run("verify", copy)
    assert code == 1 and "only some priorities" in output, output
    code, output = box.run("restore-test", str(box.root / "part"), copy)
    assert code == 1 and "Nothing was restored" in output, output


def test_an_unconfirmed_record_is_never_a_success(box: Box) -> None:
    assert box.run()[0] == 0
    index = box.store / "index.json"
    items = json.loads(index.read_text())
    index.write_text(json.dumps([item for item in items if item["tags"].get("tag:kind") != "done"]))
    code, output = box.run("verify", box.repository())
    assert code == 1 and "was not confirmed" in output, output


def test_failed_confirmation_never_supersedes_a_good_capture(box: Box) -> None:
    assert box.run()[0] == 0
    index = box.store / "index.json"
    previous = json.loads(index.read_text())[-1]["tags"]["tag:run"]
    code, output = box.run(TOUCH_DONE="1")
    assert code == 1 and "Changes detected" in output, output
    assert len(list((box.root / "kopia-captures").glob("*.json"))) == 1
    copy = box.repository()
    for args in [("verify", copy), ("restore-test", str(box.root / "refused"), copy)]:
        code, output = box.run(*args)
        assert code == 1 and "was not confirmed" in output, output
    recovered = box.root / "salvage"
    code, output = box.run("restore-test", "--allow-incomplete", str(recovered), copy)
    assert code == 1 and "Partial recovery only" in output and box.value(recovered / "01-a/b.db") == 1, output
    code, output = box.run("restore-test", "--run", previous, str(box.root / "previous"), copy)
    assert code == 0 and previous in output, output


def test_verification_cannot_cover_a_run_published_after_the_scan(box: Box) -> None:
    assert box.run()[0] == 0
    index = box.store / "index.json"
    before = index.read_text()
    assert box.run()[0] == 0
    (box.store / "pending.json").write_text(index.read_text())
    index.write_text(before)
    code, output = box.run("verify", box.repository())
    assert code != 0 and "changed during verification" in output, output


def test_invalid_records_cannot_verify_or_restore(box: Box) -> None:
    assert box.run()[0] == 0
    copy = box.repository()
    items = json.loads((box.store / "index.json").read_text())
    record = box.store / items[-2]["rootEntry"]["obj"] / "run.json"
    valid = json.loads(record.read_text())
    target = box.root / "refused"
    for data in ("{", json.dumps({**valid, "run": "another"}), json.dumps({**valid, "sources": [], "snapshots": []})):
        record.write_text(data)
        for args in [("verify", copy), ("restore-test", str(target), copy)]:
            code, output = box.run(*args)
            assert code != 0 and "invalid or mismatched record" in output, output
            assert "Traceback" not in output and not target.exists(), output


def test_receipts_travel_with_the_copy_and_never_expose_source_paths(box: Box) -> None:
    assert box.run()[0] == 0
    copy = Path(box.repository())
    destination = box.root / "second"
    other = destination / "copy"
    shutil.copytree(copy, other)
    shutil.copytree(box.store, destination / "objects")
    (other / "kopia.repository.f").write_text(str(destination / "objects"))
    box.store.rename(box.root / "disconnected")
    code, output = box.run("verify", str(other))
    assert code == 1 and "was not confirmed" in output, output
    target = destination / "recovered"
    code, output = box.run("restore-test", "--allow-incomplete", str(target), str(other))
    assert code == 1 and "Partial recovery only" in output and box.value(target / "01-a/b.db") == 1, output
    receipts = shutil.copytree(box.root / "kopia-captures", destination / "kopia-captures")
    receipt = next(receipts.glob("*.json"))
    original = receipt.read_text()
    assert str(box.home) not in original and "made-up" not in original
    assert box.run("verify", str(other))[0] == 0
    for bad in (original[:20], original.replace("captured", "verified")):
        receipt.write_text(bad)
        code, output = box.run("verify", str(other))
        assert code == 1 and "was not confirmed" in output, output


def test_receipt_write_failure_after_snapshot_creation_is_not_a_success(box: Box) -> None:
    (box.root / "kopia-captures").write_text("keep")
    code, output = box.run()
    assert code == 1 and "was not confirmed" in output and "Backup created." not in output, output
    assert (box.root / "kopia-captures").read_text() == "keep"
    code, output = box.run("verify", box.repository())
    assert code == 1 and "was not confirmed" in output, output


def test_interrupted_sync_withdraws_receipt(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "path", [str(Path(__file__).resolve().parents[2] / "ops/kopia"), *sys.path])
    receipts = importlib.import_module("kopia_receipts")
    monkeypatch.setenv("REPO_ID", "fixture")
    repo = tmp_path / "repo"
    repo.mkdir()
    folder, record = tmp_path / "kopia-captures", {"run": "fixture"}
    target = folder / "fixture.json"
    sync = os.fsync

    def interrupt(fd: int) -> None:
        if target.exists():
            assert not receipts.confirmation_checksum(folder, record, [])
            raise KeyboardInterrupt
        sync(fd)

    monkeypatch.setattr(os, "fsync", interrupt)
    with pytest.raises(KeyboardInterrupt):
        receipts.publish(repo, record, [])
    assert not list(folder.iterdir())


def test_a_different_confirmation_object_never_gets_a_receipt(box: Box) -> None:
    code, output = box.run(DIFFERENT_DONE="1")
    assert code == 1 and "invalid or mismatched record" in output, output
    assert not (box.root / "kopia-captures").exists()
