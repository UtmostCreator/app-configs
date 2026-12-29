"""Backup CLI safety and reporting with disposable files and stand-ins for Kopia, the disk and Docker."""

import fcntl
import json
import os
import socket
import subprocess
import sys
from pathlib import Path

import pytest
from kopia_box import PLAN, SCRIPT, Box

pytestmark = pytest.mark.skipif(sys.platform != "linux", reason="the script needs findmnt")


def test_run_takes_every_priority_and_exports_everything(box: Box) -> None:
    before = sorted(path.name for path in (box.home / "a").iterdir())
    code, output = box.run()
    assert code == 0, output
    assert {str(box.home / "repo"), str(box.exports)} <= set(box.snapshots())
    assert (box.exports / "postgres/vol/one.dump").stat().st_size
    assert (box.exports / "postgres/vol/two.dump").stat().st_size
    for name in ("dbname=one", "--schema-only", "template1", "custom_template"):
        assert (box.exports / f"postgres/vol/{name}.dump").read_text() == f"dump {name}\n"
    assert (box.exports / "backup-plan-used.yaml").read_text() == PLAN
    assert sorted(path.name for path in (box.home / "a").iterdir()) == before
    assert f"SNAPSHOT CREATED  {box.home / 'a'}  (2 files, " in output
    assert not list(box.exports.parent.glob("errors-*"))


def terminal_run(box: Box, **env: str) -> subprocess.CompletedProcess[str]:
    driver = """
import runpy, sys
for stream in (sys.stdin, sys.stdout, sys.stderr):
    stream.isatty = lambda: True
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")
"""
    return subprocess.run(
        [sys.executable, "-IS", "-c", driver, str(SCRIPT), "run"],
        env={**box.env, **env, "TERM": "xterm"},
        text=True,
        capture_output=True,
        check=False,
        timeout=15,
    )


def test_terminal_groups_permission_errors_without_losing_the_details(box: Box) -> None:
    tool = box.root / "bin/kopia"
    messages = r"""
if [[ "$1 $2" == "snapshot create" && "${!#}" == "$HOME/repo" ]]; then
    echo "Snapshotting user@host:$HOME/repo ..." >&2
    for name in first second; do
        echo "Error when processing \"$name\": unable to open file: permission denied" >&2
    done
    echo "Other diagnostic" >&2
    exit 1
fi
"""
    tool.write_text(tool.read_text().replace("\n", "\n" + messages, 1))
    result = terminal_run(box)
    assert "✓ PostgreSQL exported" in result.stdout
    assert result.returncode == 1, result.stderr
    assert "repo — 2 permission errors" in result.stderr and "Other diagnostic" in result.stderr
    assert "first" in result.stderr and "second" not in result.stderr
    assert "Sources captured: 2/3" in result.stderr and "Failed sources:   1" in result.stderr
    assert "Snapshot creation failed" in result.stderr.split("Backup incomplete.")[-1]
    assert "\033[31mBackup incomplete." in result.stderr and "\033[32m" not in result.stdout
    assert "SNAPSHOT CREATED" not in result.stdout and "Snapshotting" not in result.stderr
    (log,) = box.exports.parent.glob("errors-*/errors.log")
    assert result.stderr.count(f"Details: {log}") == 2
    assert log.stat().st_mode & 0o777 == 0o600 and log.parent.stat().st_mode & 0o777 == 0o700
    details = log.read_text()
    assert "first: permission denied" in details and "second: permission denied" in details
    assert "Snapshot creation failed" in details and "Other diagnostic" not in details
    code, output = box.run()
    assert code == 1 and output.count("unable to open file: permission denied") == 2
    assert len(list(box.exports.parent.glob("errors-*/errors.log"))) == 2 and log.read_text() == details


def test_the_wrong_disk_little_retention_or_a_missing_path_writes_no_snapshot(box: Box) -> None:
    for env, message in (({"DISK": "other"}, "Expected UUID: U1"), ({"KEEP": "10"}, "Retention safety check failed")):
        code, output = box.run(**env)
        assert code == 2 and message in output, output
    (box.home / "repo").rmdir()
    code, output = box.run()
    assert code == 2 and "paths are missing" in output, output
    assert not box.snapshots()


@pytest.mark.parametrize(
    ("header", "reason"),
    [
        ("schema_version: 2", "version 2 is unsupported"),
        ("schema_version: true", "Expected integer 1"),
        ("schema_version: null", "Expected integer 1"),
        ('schema_version: "1"', "Expected integer 1"),
        ("schema_version: 2\nschema_version: 1", "Duplicate key"),
        ("exlude: []", "exlude"),
        ("exclude: [{path: relative}]", "path"),
        ("exclusion_lists: [{source: all sources, patterns: [null]}]", "patterns"),
    ],
)
def test_invalid_plan_never_starts_capture(box: Box, header: str, reason: str) -> None:
    box.plan.write_text(PLAN.replace("schema_version: 1", header))
    code, output = box.run()
    assert code == 2 and reason in output and "example-plan.yaml" in output, output
    assert not box.snapshots() and not box.exports.exists()


def test_unversioned_plan_uses_the_same_validation_without_rewriting_it(box: Box) -> None:
    original = PLAN.removeprefix("schema_version: 1\n") + "other_steps: []\n"
    box.plan.write_text(original)
    assert box.run("check")[0] == 0 and box.plan.read_text() == original
    for bad in ("typo: true, ", "path: /duplicate, "):
        box.plan.write_text(original.replace('path: "~/a"', bad + 'path: "~/a"'))
        for command in ("list", "git", "check", "run"):
            code, output = box.run(command)
            assert code == 2 and "Invalid backup plan" in output, output
    assert not box.snapshots()


def test_manual_steps_are_reminders_only_and_counts_are_selected_roots(box: Box) -> None:
    (box.home / "single.txt").write_text("example")
    original = PLAN.replace(
        "  - priority: P2",
        """  - priority: P1
    items:
      - {path: "~/single.txt", backup-status: true}
      - {path: "~/unused", backup-status: false}
  - priority: P2""",
    )
    marker = box.root / "must-not-run"
    original += f'other_steps: ["touch {marker}"]\n'
    box.plan.write_text(original)
    for command in ("list", "check", "run"):
        code, output = box.run(command)
        assert code == 0 and "Manual steps are not performed or verified." in output, output
        assert "must-not-run" not in output and not marker.exists()
        if command == "list":
            assert "P0: 1 dir, 0 files" in output and "P1: 0 dirs, 1 file" in output
            assert "P2: 1 dir, 0 files" in output
    assert box.plan.read_text() == original


def test_move_after_restore_is_metadata_only(box: Box) -> None:
    destination = box.root / "do-not-move"
    plan = PLAN.replace(
        'path: "~/repo"', f'path: "~/repo", move-after-restore: "{destination}", move-condition: "After review"'
    )
    plan = plan.replace('path: "~/a"', 'path: "~/a", move-after-restore: true')
    box.plan.write_text(plan)
    (box.home / "repo/example.txt").write_text("keep")
    code, output = box.run()
    assert code == 0, output
    assert "Manual restore notification only" in output
    box.plan.write_text(PLAN)  # The reminder belongs to the saved run.
    restored = box.root / "test-restore"
    code, output = box.run("restore-test", str(restored), box.repository())
    assert code == 0 and not destination.exists(), output
    assert "Manual restore notification only" in output and "backup-plan-used.yaml" in output
    assert (restored / "02-repo/example.txt").read_text() == (box.home / "repo/example.txt").read_text()
    assert (restored / "03-exports/backup-plan-used.yaml").read_text() == plan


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
    result = terminal_run(box, BADDB="two")
    assert result.returncode == 1 and "PostgreSQL exported" not in result.stdout
    assert not (box.exports / "postgres/vol/one.dump").exists()
    assert not (box.exports / "postgres/gone/old.dump").exists()


@pytest.mark.parametrize(
    "late",
    [
        "fail",
        '{"one":"9","two":"2","dbname=one":"3","--schema-only":"4","template1":"5","custom_template":"6"}',
        '{"one":"1","two":"2","dbname=one":"3","--schema-only":"4","template1":"5","custom_template":"6","new":"7"}',
    ],
)
def test_a_database_list_that_changes_during_the_dumps_fails_the_run(box: Box, late: str) -> None:
    code, output = box.run(LATE_DATABASES=late)
    assert code == 1 and "PostgreSQL database list could not be confirmed after the dumps: vol." in output, output
    assert not (box.exports / "postgres/vol/one.dump").exists()
    assert str(box.home / "repo") in box.snapshots()


def test_borrowed_git_data_fails_the_run_but_the_rest_is_saved(box: Box) -> None:
    (box.root / "outside").mkdir()
    for clone in ("first", "second"):
        alternates = box.home / f"repo/{clone}/.git/objects/info/alternates"
        alternates.parent.mkdir(parents=True)
        alternates.write_text(f"{box.root / 'outside'}\n{box.root / 'missing'}\n")
    for command in ("check", "run"):
        code, output = box.run(command)
        assert code == 1 and "OUTSIDE PLAN  2 references · 1 target" in output, output
        assert "MISSING TARGET  2 references · 1 target" in output
        assert "python3 -I ops/kopia/kopia-backup.py git" in output
        assert "/objects/info/alternates" not in output
        notice = "Continuing with remaining sources. This backup will be incomplete."
        assert output.count(notice) == (1 if command == "run" else 0)
        if command == "run":
            assert "Git dependency check failed" in output.partition("Backup incomplete.")[2]
        assert "\033" not in output and "Checking saved paths" not in output
    assert str(box.home / "repo") in box.snapshots()
    assert not list((box.root / "kopia-captures").glob("*.json"))
    code, output = box.run("git")
    assert code == 1 and output.count("OUTSIDE PLAN") == output.count("MISSING TARGET") == 2
    for clone in ("first", "second"):
        for target in ("outside", "missing"):
            assert f"/{clone}/.git/objects/info/alternates -> {box.root / target}" in output

    bare = box.home / "repo/snapshot/id/objects/info"
    bare.mkdir(parents=True)
    (bare / "alternates").write_text(f"{box.root / 'missing'}\n")
    box.plan.write_text(
        PLAN + 'exclusion_lists:\n  - source: "~/repo"\n'
        '    patterns: ["/first/.git/", "/snapshot/id/", "/second/.git/objects/info/alternates"]\n'
    )
    code, output = box.run("git")
    assert code == 1 and output.count("MISSING TARGET") == output.count("OUTSIDE PLAN") == 1
    assert "/second/.git/objects/info/alternates ->" in output
    box.plan.write_text(box.plan.read_text().replace("/second/.git/objects/info/alternates", "/second/.git/"))
    code, output = box.run("git")
    assert code == 0 and "Git dependency check passed" in output, output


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
    if name == "lock":
        assert code == 2 and str(state_file) in output, output
    else:
        assert code == 0 and state_file.samefile(source), output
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


def test_linked_source_protected_and_database_files_restored_verbatim(box: Box) -> None:
    (box.home / "a/bad.db").write_bytes(b"\0\xff" * 200)
    real = box.root / "real"
    (box.home / "repo").rename(real)
    (box.home / "repo").symlink_to(real)
    assert box.run()[0] == 0
    copy = box.repository()
    code, output = box.run("restore-test", str(real / "inside"), copy)
    assert code == 2 and "overlaps" in output, output
    code, output = box.run("restore-test", str(box.root / "restored"), copy)
    assert code == 0 and "completeness check passed" in output, output
    assert (box.root / "restored/01-a/bad.db").read_bytes() == (box.home / "a/bad.db").read_bytes()
    assert not list(box.exports.rglob("*.db"))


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
    assert code == 1 and "Partial recovery only" in output and (target / "01-a/b.db").read_bytes() == b"one", output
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
    # While ~/a has no policy of its own, giving it one replaces that rule: the command is the repair.
    code, output = box.run(IGNORE='["/a/top"]')
    assert code == 2 and not box.store.exists(), output
    assert f"kopia policy set {box.home / 'a'} " in output and "Unexpected exclusion rules" not in output, output
    # In its own policy, the same rule is one that nobody asked for.
    code, output = box.run(IGNORE='["/a/top"]', OWN_POLICY=str(box.home / "a"))
    assert code == 2 and not box.store.exists(), output
    assert "Unexpected exclusion rules" in output and "Resolve an unexpected exclusion" in output
    code, output = box.run()
    assert code == 2 and not box.store.exists(), output
    # A folder's own rules replace the repository-wide ones, so its command names both kinds.
    wanted = "--add-ignore /private --add-ignore /top --add-ignore node_modules"
    assert f"kopia policy set {box.home / 'a'} {wanted}" in output and "--global" not in output, output
    assert "elsewhere" not in output, output
    code, output = box.run(IGNORE='["node_modules", "/top", "/private"]', REPO_IGNORE='["node_modules"]')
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
    older = lines[0].split()[0]
    code, output = box.run("verify", "--run", older, copy)
    assert code == 0 and f"Verified run: {older}" in output, output
    target = box.root / "old"
    code, output = box.run("restore-test", "--run", lines[0].split()[0], str(target), copy)
    assert code == 0 and [f.read_text() for f in target.rglob("kept.txt")] == ["before"], output
    code, output = box.run("restore-test", "--run", "no-such-run", str(box.root / "none"), copy)
    assert code == 2 and not (box.root / "none").exists(), output


def test_excluded_git_objects_are_not_counted_as_backed_up(box: Box) -> None:
    private = box.home / "a/private"
    (private / "objects").mkdir(parents=True)
    (box.home / "repo/.git/objects/info").mkdir(parents=True, exist_ok=True)
    (box.home / "repo/.git/objects/info/alternates").write_text(f"{private}/objects\n")
    box.plan.write_text(PLAN + 'exclude:\n  - { path: "~/a/private" }\n')
    code, output = box.run(IGNORE='["/private"]', REPO_IGNORE="[]")
    assert code == 1 and "OUTSIDE PLAN  1 reference · 1 target" in output, output
    code, output = box.run("git")
    assert code == 1 and f"-> {private}/objects" in output, output
    for suffix in ("/objects/info", "/objects", ""):
        box.plan.write_text(PLAN + f'exclude:\n  - {{path: "~/a/private"}}\n  - {{path: "~/repo/.git{suffix}"}}\n')
        code, output = box.run("git")
        if suffix:
            assert code == 1 and f"-> {private}/objects" in output, output
        else:
            assert code == 0, output
    box.plan.write_text(PLAN + 'exclude:\n  - {path: "~/repo/.git/objects/info"}\n')
    code, output = box.run("git")
    assert code == 1 and "OUTSIDE PLAN" in output and "/objects/info/alternates" in output, output


def test_a_file_written_during_a_snapshot_fails_the_run(box: Box) -> None:
    result = terminal_run(box, TOUCH=str(box.home / "a"))
    assert result.returncode == 1 and "✗ ~/a" in result.stderr
    assert "First: written-meanwhile" in result.stderr and "Errors:" not in result.stderr
    assert "Backup complete" not in result.stdout
    (log,) = box.exports.parent.glob("errors-*/errors.log")
    assert str(box.home / "a/written-meanwhile") in log.read_text()
    (box.home / "a/written-meanwhile").unlink()
    code, output = box.run(TOUCH=str(box.home / "a"))
    assert code == 1 and output.count("Changes detected during snapshot creation") == 1, output
    assert "Backing up to usb" in output and f"Repository: {box.root / 'copy'}" in output
    assert "Failed sources:   1" in output and "Errors:" not in output
    assert "Close applications writing to these paths and retry." in output
    assert not list((box.root / "kopia-captures").glob("*.json"))

    # The same write changes the parent directory, but this time the file is excluded.
    (box.home / "a/written-meanwhile").unlink()
    box.plan.write_text(PLAN + 'exclude:\n  - {path: "~/a/written-meanwhile"}\n')
    code, output = box.run(TOUCH=str(box.home / "a"), IGNORE='["/written-meanwhile"]', REPO_IGNORE="[]")
    assert code == 0 and "Backup complete" in output, output
    assert (box.home / "a/written-meanwhile").exists()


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
    for priority in ("P0", "P2"):
        box.plan.write_text(PLAN.replace("volume: vol", f"volume: ../../../escaped, priority: {priority}"))
        code, output = box.run(PRIORITIES="P0")
        assert code == 2 and "use a Docker volume name, not a filesystem path" in output, output
        assert mine.read_text() == "keep"
    assert not list(box.home.rglob("escaped")) and not box.snapshots()


def test_exports_kopia_left_out_fail_the_run_and_undecided_folders_are_listed(box: Box) -> None:
    (box.home / "new-project").mkdir()
    (box.home / "Projects/new").mkdir(parents=True)
    (box.home / "Projects/single.txt").write_text("new")
    (box.home / "Projects/link").symlink_to("absent")
    code, output = box.run("list")
    assert code == 0 and "unclassified paths" in output and "UNDECIDED" not in output, output
    code, output = box.run("list", "--details")
    assert code == 0 and f"UNDECIDED        {box.home / 'new-project'}" in output, output
    assert f"UNDECIDED        {box.home / 'Projects/new'}" in output
    for name in ("single.txt", "link"):
        assert f"UNDECIDED        {box.home / 'Projects' / name}" in output
    count = output.count("UNDECIDED        ")
    code, output = box.run("check")
    assert code == 0 and f"{count} unclassified paths" in output and "UNDECIDED" not in output, output
    code, output = box.run(DROP="exports")
    assert "unclassified paths" in output and "mise run backup:list" in output
    assert "UNDECIDED" not in output and str(box.home / "new-project") not in output
    assert "Continuing with remaining sources" not in output  # the exports are the last source
    assert code == 1 and "Check Kopia's ignore rules" in output, output


def test_a_run_record_that_could_not_be_captured_cleanly_is_not_a_success(box: Box) -> None:
    code, output = box.run(TOUCH=str(box.home / ".local/state/kopia-backup/record"))
    assert code == 1, output
    code, output = box.run("verify", box.repository())
    assert code == 1 and "was not confirmed" in output, output


def test_sockets_pipes_and_unusual_names_do_not_fail_a_folder(box: Box) -> None:
    repo = box.home / "repo"
    os.mkfifo(repo / "pipe")
    with socket.socket(socket.AF_UNIX) as agent:
        here = os.getcwd()
        os.chdir(repo)  # a socket path may hold only about 100 characters
        try:
            agent.bind("agent.sock")
        finally:
            os.chdir(here)
    (repo / "two\nlines").mkdir()
    (repo / "two\nlines" / "a\nb.txt").write_text("x")
    code, output = box.run()
    assert code == 0 and "Backup complete" in output, output
    assert "Full verification not run" in output and "mise run backup:verify" in output


@pytest.mark.parametrize("names", [(b"n\xffb.txt",), (b"n\xffb.txt", b"n\xfeb.txt")])
def test_lossy_names_stop_before_capture(box: Box, names: tuple[bytes, ...]) -> None:
    for name in names:
        (box.home / "repo" / os.fsdecode(name)).write_text("x")
    code, output = box.run()
    assert code == 2 and "Cannot preserve this filename in Kopia" in output, output
    (log,) = box.exports.parent.glob("errors-*/errors.log")
    for name in names:
        escaped = repr(os.fsencode(box.home / "repo") + b"/" + name)
        assert escaped in output and escaped in log.read_text()
    assert not box.snapshots() and not box.exports.exists()
