"""Backup selections must not bypass exclusions."""

import errno
import hashlib
import importlib
import importlib.util
import json
import os
import sys
from pathlib import Path
from types import SimpleNamespace

import pytest
from kopia_box import PLAN, SCRIPT, Box

pytestmark = pytest.mark.skipif(sys.platform != "linux", reason="the script needs findmnt")


def test_exported_plan_matches_the_selection_even_if_edited_during_the_run(box: Box) -> None:
    initial = box.plan.read_bytes()
    docker = box.root / "bin/docker"
    docker.rename(docker.with_name("docker-original"))
    docker.write_text('#!/bin/sh\necho "include: []" > "$PLAN"\nexec "$0-original" "$@"\n')
    docker.chmod(0o755)
    code, output = box.run()
    assert code == 0 and box.plan.read_bytes() != initial, output
    assert str(box.home / "a") in box.snapshots()
    assert (box.exports / "backup-plan-used.yaml").read_bytes() == initial
    record = json.loads((box.exports.parent / "record/run.json").read_bytes())
    assert record["plan_sha256"] == hashlib.sha256(initial).hexdigest()


def test_cleanup_refuses_a_same_filesystem_mount_before_removing_old_files(
    box: Box, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    module = importlib.import_module("kopia_exports")
    old, bind = box.exports / "old", box.exports / "nested/bind"
    bind.mkdir(parents=True)
    old.write_text("old")
    outside = bind / "unrelated"
    outside.write_text("keep")

    def mount_id(fd: int) -> int:
        return 2 if os.path.samestat(os.fstat(fd), bind.stat()) else 1

    monkeypatch.setattr(module, "mount_id", mount_id)
    with pytest.raises(OSError) as caught:
        module.reset_stage(box.exports)
    assert caught.value.errno == errno.EBUSY
    assert old.read_text() == "old" and outside.read_text() == "keep"


def test_cleanup_refuses_a_folder_replaced_on_the_same_mount(box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    module = importlib.import_module("kopia_exports")
    nested, replacement = box.exports / "nested", box.root / "replacement"
    nested.mkdir(parents=True)
    replacement.mkdir()
    (nested / "file").write_text("old")
    (replacement / "file").write_text("keep")
    old = (nested / "file").stat()

    def swap(fd: int) -> int:
        if os.path.samestat(old, os.fstat(fd)) and replacement.exists():
            nested.rename(box.root / "moved")
            replacement.rename(nested)
        return 1

    monkeypatch.setattr(module, "mount_id", swap)
    with pytest.raises(OSError) as caught:
        module.reset_stage(box.exports)
    assert caught.value.errno == errno.EBUSY
    assert (nested / "file").read_text() == "keep"


def test_exclusion_lists_also_apply_to_separately_selected_files(box: Box) -> None:
    file = box.home / "report.tmp"
    file.write_text("excluded")
    plan = (
        PLAN.replace('"~/repo"', '"~/report.tmp"') + 'exclusion_lists: [{source: all sources, patterns: ["*.tmp"]}]\n'
    )
    box.plan.write_text(plan)
    code, output = box.run(IGNORE='["*.tmp"]')
    assert code == 2 and str(file) in output and not box.snapshots(), output
    file.rename(box.home / "report.txt")
    box.plan.write_text(plan.replace("report.tmp", "report.txt"))
    code, output = box.run(IGNORE='["*.tmp"]')
    assert code == 0 and str(box.home / "report.txt") in box.snapshots(), output


def test_permissions_checked_before_reading_a_private_plan(box: Box) -> None:
    for mode, parent in ((0o640, 0o700), (0o600, 0o750)):
        box.plan.chmod(mode)
        box.root.chmod(parent)
        code, text = box.run("run")
        assert code == 2 and "Unsafe backup plan permissions" in text and "0600" in text and "0700" in text
        assert not box.snapshots() and box.plan.stat().st_mode & 0o777 == mode
    box.root.chmod(0o700)
    box.plan.chmod(0o400)
    assert box.run("check")[0] == 0


def test_conflicting_normalized_priorities_stop_but_metadata_does_not_select(box: Box) -> None:
    box.plan.write_text(PLAN.replace("~/repo", "~/./a"))
    code, text = box.run(PRIORITIES="P2")
    assert code == 2 and str(box.home / "a") in text and "P0" in text and "P2" in text
    # The optional inventory label does not change selection or traversal.
    box.plan.write_text(
        PLAN.replace('path: "~/repo"', 'path: "~/repo", type: folderish, reviewed_on: pending, size_bytes: unknown')
    )
    code, text = box.run()
    assert code == 0 and str(box.home / "repo") in box.snapshots(), text


def test_directory_only_policy_never_excludes_a_file_or_link(box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    rules = importlib.import_module("kopia_exclusions")
    top = box.home / "repo"
    (top / "private-data").write_text("required")
    (top / "cache").mkdir()
    (top / "alias").symlink_to(top / "cache")
    raw = {"exclusion_lists": [{"source": str(top), "patterns": ["private-data/", "cache/", "alias/"]}]}
    assert rules.below("/repo/cache/", ("repo",)) == "/cache/"
    assert rules.excluded(raw, str(top / "cache/child"), [str(top)])
    assert not rules.excluded(raw, str(top / "private-data"), [str(top)])
    assert not rules.excluded(raw, str(top / "alias"), [str(top)])
    box.plan.write_text(PLAN + 'exclusion_lists: [{source: "~/repo", patterns: ["private-data/"]}]\n')
    for command in ("check", "run"):
        code, text = box.run(command, IGNORE='["private-data/", "private-data"]')
        assert code == 2 and "Unexpected exclusion rules" in text and "private-data" in text, text
    assert not box.exports.exists() and not box.snapshots()


def test_a_directory_rule_does_not_excuse_a_missing_file(box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    exclusions = importlib.import_module("kopia_exclusions")
    source = box.home / "a"
    (source / "data").write_text("x")
    (source / "folder/data").mkdir(parents=True)
    plan = {"exclusion_lists": [{"source": str(source), "patterns": ["data/"]}]}
    assert not exclusions.excluded(plan, str(source / "data"), [str(source)])
    assert exclusions.excluded(plan, str(source / "folder/data"), [str(source)])
    anchored = {"exclusion_lists": [{"source": str(box.home), "patterns": ["/a/data/"]}]}
    assert exclusions.required(anchored, [str(source)]).patterns[str(source)] == {"/data/"}


def test_a_rule_the_plan_does_not_name_stops_the_run(box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    (box.home / "a/.kopiaignore").write_text("surprise\n")
    code, output = box.run()
    assert code == 2 and "more than the plan says" in output and "surprise" in output, output
    assert not box.snapshots()


@pytest.mark.parametrize(
    ("change", "message"),
    [("priorities", "Conflicting priorities"), ("permissions", "Unsafe backup plan permissions")],
)
def test_an_ambiguous_or_unprotected_plan_is_refused(box: Box, change: str, message: str) -> None:
    if change == "priorities":
        box.plan.write_text(PLAN.replace('"~/repo"', '"~/a"'))
    else:
        box.plan.chmod(0o666)
    code, output = box.run()
    assert code == 2 and message in output and not box.snapshots(), output


@pytest.mark.parametrize("kind", ["link", "fifo", "unreadable", "directory"])
def test_unsafe_ignore_file_stops_before_exports(box: Box, kind: str) -> None:
    folder = box.home / "a/sub"
    folder.mkdir()
    ignore = folder / ".kopiaignore"
    if kind == "link":
        target = box.home / "empty"
        target.touch()
        ignore.symlink_to(target)
    elif kind == "fifo":
        os.mkfifo(ignore)
    elif kind == "directory":
        ignore.mkdir()
    else:
        ignore.touch(mode=0)
    code, output = box.run()
    assert code == 2 and "Could not read Kopia's rules" in output and "Traceback" not in output, output
    assert not box.snapshots() and not box.exports.exists()


def test_a_file_deleted_during_a_scan_is_not_a_scan_error(box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    common = importlib.import_module("kopia_common")
    top = box.home / "repo"
    listed = os.listdir

    def with_a_journal(path: str) -> list[str]:
        return [*listed(path), "gone-journal"] if path == str(top) else listed(path)

    monkeypatch.setattr(os, "listdir", with_a_journal)
    errors: list[OSError] = []
    names = [name for name, _ in common.walk(str(top), errors)]
    assert str(top) in names and not errors and not any("gone-journal" in name for name in names)
    assert not list(common.walk(str(box.home / "absent"), errors)) and len(errors) == 1  # the folder itself must exist


def test_system_partition_blocks_the_whole_disk_and_manual_entry(box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    module = importlib.import_module("kopia_drives")
    data = {"mountpoints": [str(box.root)], "uuid": "U1"}
    disk: dict[str, object] = {"type": "disk", "name": "USB", "tran": "usb", "children": [data]}

    def devices(*args: str) -> object:
        return {"blockdevices": [disk]}

    monkeypatch.setattr(module, "output_json", devices)
    assert len(module.drives()) == 1
    for other in ({"fstype": "swap"}, {"mountpoints": ["/"]}, {"parttype": "0xef"}, {"mountpoints": [None]}):
        disk["children"] = [data, other]
        assert module.drives() == []
    unlocked = {"fstype": "crypto_LUKS", "children": [dict(data, type="crypt")]}
    reserved = {"parttype": "e3c9e316-0b5c-4db8-817d-f92df00215ae"}
    disk["children"] = [reserved, unlocked]
    assert [d.uuid for d in module.drives()] == ["U1"]
    for sibling in ({"fstype": "crypto_LUKS"}, dict(reserved, fstype="ntfs"), {"parttype": "0xef"}):
        disk["children"] = [unlocked, sibling]
        assert not module.drives()
    disk["children"] = [data]
    replies = iter(["2", "/", "99", "0"])

    def reply(prompt: str) -> str:
        return next(replies)

    monkeypatch.setattr("builtins.input", reply)
    assert module.choose_drive() is None
    for name in ("Windows", "etc", "boot", "EFI", "System"):
        (box.root / name).mkdir()
    assert len(module.drives()) == 1
    (box.root / "Windows/SYSTEM32").mkdir()
    assert not module.drives()


def test_space_reserve_and_recheck_after_exports(box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    space = importlib.import_module("kopia_space")
    gib = 1 << 30
    assert space.reserve(1) == 2 * gib
    assert space.reserve(100 * gib + 1) == 5 * gib + 1

    class Disk:
        free = 105 * gib

    def usage(path: object) -> type[Disk]:
        return Disk

    monkeypatch.setattr(space.shutil, "disk_usage", usage)
    space.require_space(box.root, 100 * gib)
    with pytest.raises(SystemExit):
        space.require_space(box.root, 100 * gib + 1)
    Disk.free = 2 * gib
    with pytest.raises(SystemExit):
        space.require_space(box.root, 0, margin=5 * gib)
    exports = importlib.import_module("kopia_exports")
    target = box.root / "growing.dump"
    with pytest.raises(SystemExit):
        exports.Staging(Disk.free - 10).save(target, sys.executable, "-c", "print('x'*100)")
    assert target.stat().st_size == 0


@pytest.mark.parametrize("skip", [True, False])
def test_low_space_after_exports_is_not_reported_as_not_started(
    box: Box, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str], *, skip: bool
) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    spec = importlib.util.spec_from_file_location("kopia_backup_script", SCRIPT)
    assert spec and spec.loader
    script = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(script)
    space = importlib.import_module("kopia_space")

    class Full:
        free = 0

    def usage(path: object) -> type[Full]:
        return Full

    def same(path: object) -> bool:
        return True

    (box.root / "kopia.repository.f").write_text("fixture")
    budget = space.Capture(box.root)

    def ready(plan: object, state: str, *, skip: bool, running: bool) -> tuple[object, dict[str, int], int, str]:
        return budget, {}, 0, "test"

    def export(plan: object, reserve: int, destination: object) -> None:
        monkeypatch.setattr(space.shutil, "disk_usage", usage)

    monkeypatch.setattr(space, "check_disk", lambda: None)
    monkeypatch.setattr(space, "PINNED", type("Pinned", (), {"samefile": staticmethod(same)}))
    monkeypatch.setattr(script, "STATE", box.root)
    monkeypatch.setattr(script, "readiness", ready)
    monkeypatch.setattr(script, "export_all", export)
    with pytest.raises(SystemExit):
        script.cmd_run(SimpleNamespace(paths=[]), skip=skip)
    assert "Backup stopped before snapshots" in capsys.readouterr().err

    # Even when actual exports shrink, keep the larger preflight reserve.
    budget.margin = 13 << 30
    Full.free = 14 << 30

    def actual_size(path: str) -> tuple[int, int]:
        return 1, 2 << 30

    monkeypatch.setattr(script, "tally", actual_size)
    with pytest.raises(SystemExit):
        script.cmd_run(SimpleNamespace(paths=[]), skip=skip)
    assert budget.margin == 13 << 30
    assert "Backup stopped before snapshots" in capsys.readouterr().err

    Full.free = 400 << 30
    budget.after_exports(300 << 30, 2 << 30)
    budget.after_exports(200 << 30, 2 << 30)
    assert budget.margin == 15 << 30
    assert capsys.readouterr().out.count("Backup safety reserve increased to 15.0 GiB") == 1


def test_readiness_does_not_create_snapshots_or_exports(box: Box) -> None:
    code, text = box.run("check")
    assert code == 0 and "Required space" in text and not box.exports.exists(), text
    assert "Linux login password" not in text
    assert "Scanned " not in text and "Estimating local exports" not in text and "\r" not in text
    code, text = box.run("check", DISK="different")
    assert code != 0 and "Backup disk check failed" in text and not box.snapshots(), text


@pytest.mark.parametrize("location", ["environment", "settings file", "both"])
def test_retired_export_settings_block_capture_but_not_recovery(box: Box, location: str) -> None:
    assert box.run()[0] == 0
    existing = box.snapshots()
    if location != "environment":
        with box.settings.open("a") as file:
            file.write(f"SQLITE_DIRS={box.root}/outside\n")
    if location != "settings file":
        box.env["SQLITE_DIRS"] = str(box.root / "other")
    original = box.settings.read_bytes()
    for command in ("check", "run"):
        code, text = box.run(command)
        assert code == 2 and "SQLITE_DIRS is no longer supported" in text, text
        assert ("environment" in text) == (location != "settings file")
        assert ("settings file" in text) == (location != "environment")
    assert box.snapshots() == existing and box.settings.read_bytes() == original
    assert box.run("verify", box.repository())[0] == 0
    assert box.run("restore-test", str(box.root / "restore"), box.repository())[0] == 0


def test_check_reports_unreadable_files_by_source_without_creating_snapshots(box: Box) -> None:
    paths = [box.home / "repo" / name for name in ("locked1", "locked2")]
    for path in paths:
        path.touch(mode=0)
    code, text = box.run("check")
    assert code == 1 and f"Unreadable files in {box.home / 'repo'}: 2." in text, text
    assert text.count("First affected path:") == 1 and "Details:" in text
    (log,) = box.exports.parent.glob("errors-*/errors.log")
    assert all(str(path) in log.read_text() for path in paths)
    assert not box.snapshots() and not box.exports.exists()


def test_a_middle_slash_pattern_counts_from_the_source_root(box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    exclusions = importlib.import_module("kopia_exclusions")
    source = box.home / "a"
    (source / "sub").mkdir()
    plan = {"exclusion_lists": [{"source": str(source), "patterns": ["target/debug"]}]}
    assert exclusions.excluded(plan, str(source / "target/debug"), [str(source)])
    assert not exclusions.excluded(plan, str(source / "sub/target/debug"), [str(source)])
    wanted = exclusions.required(plan, [str(source), str(source / "sub")])
    assert wanted.patterns == {str(source): {"target/debug"}}
    # A subfolder's policy must not repeat it from "all sources": there it would count from the subfolder.
    lists = [("all sources", ["target/debug", "*.log"]), (str(source / "sub"), ["*.tmp"])]
    plan = {"exclusion_lists": [{"source": name, "patterns": patterns} for name, patterns in lists]}
    assert exclusions.required(plan, [str(source)]).patterns[str(source / "sub")] == {"*.log", "*.tmp"}


@pytest.mark.parametrize("name", ["b\\\\s", "sp ", "sp /", "sp /."])
def test_an_excluded_path_that_kopia_would_read_differently_is_refused(box: Box, name: str) -> None:
    box.plan.write_text(PLAN + f'exclude:\n  - {{path: "~/a/{name}"}}\n')
    code, output = box.run()
    assert code == 2 and "backslash or end in a space" in output and not box.snapshots(), output


@pytest.mark.parametrize(
    ("hosts", "expected"),
    [
        ({"r1": "mine", "r2": "other"}, "r1"),  # another computer's newer run must not hide ours
        ({"r1": "other", "r2": "other"}, "r2"),  # recovery on a new computer
        ({"r1": "mine", "r2": "mine.site-b"}, "r1"),
        ({"r1": "mine.site-a", "r2": "mine.site-b"}, None),
        ({"r1": "one", "r2": "two"}, None),  # nobody can say which is meant
    ],
)
def test_the_default_run_belongs_to_this_computer(
    monkeypatch: pytest.MonkeyPatch, hosts: dict[str, str], expected: str | None
) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    runs = importlib.import_module("kopia_runs")
    tagged = [({"tag:run": run}, {"source": {"host": host}}) for run, host in hosts.items()]
    if expected is None:
        with pytest.raises(SystemExit):
            runs.default_run(tagged, sorted(hosts), "mine")
    else:
        assert runs.default_run(tagged, sorted(hosts), "mine") == expected


@pytest.mark.skipif(os.geteuid() == 0, reason="root can read every folder")
def test_an_unreadable_folder_beside_the_plan_is_named(box: Box) -> None:
    closed = box.home / "Projects"
    (closed / "new").mkdir(parents=True)
    closed.chmod(0)
    try:
        for command in ("list", "check", "run"):
            code, output = box.run(command)
            assert code == 0 and f"Inventory incomplete: could not inspect {closed}" in output, output
    finally:
        closed.chmod(0o700)


@pytest.mark.parametrize(
    "saved",
    [None, "{", '{"readonly":false,"caching":{}}', '{"readonly":true}', '{"readonly":true,"caching":{"size":1}}'],
)
def test_unsafe_connection_stops_before_querying_the_repository(
    box: Box, monkeypatch: pytest.MonkeyPatch, saved: str | None
) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    runs = importlib.import_module("kopia_runs")

    def connect(*args: str, env: dict[str, str]) -> bool:
        if saved is not None:
            Path(env["HOME"], "check.config").write_text(saved)
        return True

    def query(*args: str, **kwargs: object) -> None:
        pytest.fail("queried an unchecked connection")

    monkeypatch.setattr(runs, "succeeds", connect)
    monkeypatch.setattr(runs, "output_json", query)
    with pytest.raises(SystemExit) as stopped, runs.connected(box.repository(), password="dummy", enroll=True):
        pytest.fail("used an unchecked connection")
    assert stopped.value.code == 2
