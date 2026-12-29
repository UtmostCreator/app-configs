"""Export, interruption and capture receipt regressions using the disposable Kopia box."""

import fcntl
import importlib
import json
import os
import shutil
import subprocess
import sys
import tarfile
from pathlib import Path
from types import SimpleNamespace

import pytest
from kopia_box import PLAN, SCRIPT, Box

pytestmark = pytest.mark.skipif(sys.platform != "linux", reason="the script needs findmnt")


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


@pytest.mark.parametrize("system", [True, False])
def test_export_only_plan_restores_its_selected_data(box: Box, *, system: bool) -> None:
    if system:
        sudo = box.root / "bin/sudo"
        sudo.write_text('#!/bin/sh\nexec "$@"\n')
        sudo.chmod(0o755)
        source = box.root / "config"
        source.write_text("setting")
        box.plan.write_text(f'system_needs_root: [{{path: "{source}", backup-status: true}}]\n')
        artifact = "system-config.tar"
    else:
        box.plan.write_text("databases_export_first: [{volume: vol, backup-status: true}]\n")
        artifact = "postgres/vol/one.dump"
    code, output = box.run()
    assert code == 0, output
    target = box.root / "recovered"
    code, output = box.run("restore-test", str(target), box.repository())
    assert code == 0, output
    assert (target / "01-exports" / artifact).read_bytes() == (box.exports / artifact).read_bytes()


def test_omitted_database_and_system_exports_make_a_run_partial(box: Box) -> None:
    plan = PLAN.replace("priority: P2", "priority: P0").replace("volume: vol", "volume: vol, priority: P1")
    box.plan.write_text(
        plan.replace(
            "system_needs_root: []", "system_needs_root: [{path: /example, priority: P2, backup-status: true}]"
        )
    )
    code, output = box.run(PRIORITIES="P0")
    assert code == 1 and not (box.exports / "postgres").exists(), output
    assert "OMITTED  /example" in output and "OMITTED  vol" in output
    code, output = box.run("verify", box.repository())
    assert code == 1 and "only some priorities" in output, output


def test_a_run_of_only_some_priorities_is_not_a_complete_backup(box: Box) -> None:
    code, output = box.run(PRIORITIES="P0")
    assert code == 1, output
    assert "Partial backup created" in output and str(box.home / "repo") in output
    assert "Backup complete" not in output and "No complete capture receipt" in output
    copy = box.repository()
    code, output = box.run("verify", copy)
    assert code == 1 and "only some priorities" in output, output
    code, output = box.run("restore-test", str(box.root / "part"), copy)
    assert code == 1 and "Nothing was restored" in output, output


def test_an_unconfirmed_record_is_never_a_success(box: Box) -> None:
    assert box.run()[0] == 0
    index = box.store / "index.json"
    items = json.loads(index.read_text())
    assert [item["tags"].get("tag:kind") for item in items] == [None, None, None, "record"]
    next((box.root / "kopia-captures").glob("*.json")).unlink()
    code, output = box.run("verify", box.repository())
    assert code == 1 and "was not confirmed" in output, output


def test_failed_confirmation_never_supersedes_a_good_capture(box: Box) -> None:
    assert box.run()[0] == 0
    index = box.store / "index.json"
    previous = json.loads(index.read_text())[-1]["tags"]["tag:run"]
    code, output = box.run(TOUCH_RECORD="1")
    assert code == 1 and "Changes detected" in output, output
    assert len(list((box.root / "kopia-captures").glob("*.json"))) == 1
    copy = box.repository()
    for args in [("verify", copy), ("restore-test", str(box.root / "refused"), copy)]:
        code, output = box.run(*args)
        assert code == 1 and "was not confirmed" in output, output
    recovered = box.root / "salvage"
    code, output = box.run("restore-test", "--allow-incomplete", str(recovered), copy)
    assert code == 1 and "Partial recovery only" in output and (recovered / "01-a/b.db").read_bytes() == b"one", output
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
    assert "Verified run:" not in output


def test_invalid_records_cannot_verify_or_restore(box: Box) -> None:
    assert box.run()[0] == 0
    copy = box.repository()
    items = json.loads((box.store / "index.json").read_text())
    record = box.store / items[-1]["rootEntry"]["obj"] / "run.json"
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
    assert code == 1 and "Partial recovery only" in output and (target / "01-a/b.db").read_bytes() == b"one", output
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
    assert code == 1 and "was not confirmed" in output and "Backup complete" not in output, output
    assert "Capture confirmation uncertain." in output and "python3 -I ops/kopia/kopia-backup.py runs" in output
    assert "Resolve the failures" not in output
    assert (box.root / "kopia-captures").read_text() == "keep"
    code, output = box.run("verify", box.repository())
    assert code == 1 and "was not confirmed" in output, output


@pytest.mark.parametrize(("fault", "expected"), [("interrupt", 130), ("output", 0)])
def test_fault_after_publication_preserves_the_confirmed_run(box: Box, fault: str, expected: int) -> None:
    driver = """
import os, runpy, sys
sys.path.insert(0, sys.argv[1])
import kopia_receipts
publish = kopia_receipts.publish
def after_publish(*args):
    publish(*args)
    if os.environ["FAULT"] == "interrupt":
        raise KeyboardInterrupt
    # A real pipe also exercises the interpreter's final buffered flush.
    reader, writer = os.pipe()
    os.close(reader)
    os.dup2(writer, sys.stdout.fileno())
    os.close(writer)
kopia_receipts.publish = after_publish
sys.argv = [sys.argv[2], "run"]
runpy.run_path(sys.argv[0], run_name="__main__")
"""
    result = subprocess.run(
        [sys.executable, "-IS", "-c", driver, str(SCRIPT.parent), str(SCRIPT)],
        env={**box.env, "FAULT": fault},
        text=True,
        capture_output=True,
        timeout=30,
        check=False,
    )
    assert result.returncode == expected, result.stderr
    if fault == "interrupt":
        assert "Check run history" in result.stderr
    assert "Backup complete" not in result.stdout
    code, output = box.run("verify", box.repository())
    assert code == 0, output


@pytest.mark.parametrize("rename_fails", [False, True])
def test_interrupted_sync_withdraws_receipt(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch, *, rename_fails: bool
) -> None:
    monkeypatch.setattr(sys, "path", [str(Path(__file__).resolve().parents[2] / "ops/kopia"), *sys.path])
    receipts = importlib.import_module("kopia_receipts")
    monkeypatch.setenv("REPO_ID", "fixture")
    repo = tmp_path / "repo"
    repo.mkdir()
    folder, record = tmp_path / "kopia-captures", {"run": "fixture"}
    target = folder / "fixture.json"
    sync = os.fsync

    def interrupt(fd: int) -> None:
        if target.exists() and os.path.samestat(os.fstat(fd), folder.stat()):
            assert not receipts.confirmation_checksum(folder, record, [])
            raise KeyboardInterrupt
        sync(fd)

    def refuse_write(*args: object, **kwargs: object) -> None:
        raise OSError

    if rename_fails:
        monkeypatch.setattr(os, "rename", refuse_write)
        monkeypatch.setattr(os, "pwrite", refuse_write)  # no further writes reach the device
    monkeypatch.setattr(os, "fsync", interrupt)
    with pytest.raises(KeyboardInterrupt):
        receipts.publish(repo, record, [], int)
    (uncertain,) = folder.iterdir()
    if rename_fails:
        assert uncertain == target and json.loads(target.read_bytes().removesuffix(b"!"))["run"] == "fixture"
    else:
        assert uncertain.suffix == ".uncertain" and json.loads(uncertain.read_text())["run"] == "fixture"
    assert not receipts.confirmation_checksum(folder, record, [])


def test_a_mismatched_saved_inventory_never_gets_a_receipt(box: Box) -> None:
    code, output = box.run(BAD_RECORD="1")
    assert code == 1 and "invalid or mismatched record" in output, output
    assert not (box.root / "kopia-captures").exists()


@pytest.mark.parametrize("nested", [False, True])
def test_missing_vault_with_equal_summary_cannot_get_a_receipt(box: Box, *, nested: bool) -> None:
    folder = box.home / "a/sub"
    folder.mkdir()
    (folder / "vault.kdbx").write_text("example")
    if nested:
        (folder / ".kopiaignore").write_text("*.kdbx\n")
    code, text = box.run(IGNORE="[]" if nested else '["*.kdbx"]')
    assert code == 2 and "Unexpected exclusion rules" in text and not box.snapshots(), text
    if nested:
        (folder / ".kopiaignore").unlink()
    # A change after preflight must still fail the independent snapshot comparison.
    code, text = box.run(SWAP_VAULT="1")
    assert code == 1 and "Missing or unexpected paths" in text, text
    assert not list((box.root / "kopia-captures").glob("*.json"))
    assert "Backup complete" not in text


def test_nested_kopia_policy_can_block_capture_even_without_an_ignore_file(box: Box) -> None:
    folder = box.home / "repo/nested"
    folder.mkdir()
    (folder / "vault.kdbx").write_text("required")
    code, text = box.run(NESTED_POLICY=str(folder))
    assert code == 2 and "Unexpected exclusion rules" in text and "*.kdbx" in text, text
    assert not box.snapshots() and not box.exports.exists()


def test_retention_suppression_and_late_policy_change(box: Box) -> None:
    code, text = box.run("check", IDENTICAL="true")
    assert code == 2 and "ignoreIdenticalSnapshots" in text, text
    code, text = box.run(LATE_KEEP="1")
    assert code == 2 and "Retention safety check failed" in text, text
    assert (box.exports / "backup-plan-used.yaml").is_file() and not box.snapshots()


def test_both_output_helpers_inherit_the_pinned_directory(box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    common = importlib.import_module("kopia_common")
    safety = importlib.import_module("kopia_safety")
    monkeypatch.setenv("PATH", box.env["PATH"])
    monkeypatch.setenv("MOUNT", str(box.root))
    monkeypatch.setenv("DISK_UUID", "U1")
    (box.root / "copy/probe").write_text('{"pinned":true}')
    (box.root / "bin/kopia").write_text(f"#!/bin/sh\nexec cat {common.PINNED}/probe\n")
    receipts = importlib.import_module("kopia_receipts")
    with receipts.locked_folder(box.root, fcntl.LOCK_SH) as mount, safety.pin_repository(mount, "copy"):
        assert common.output("kopia") == '{"pinned":true}'
        assert common.output_json("kopia") == {"pinned": True}


@pytest.mark.parametrize("pattern", ["cache/", "cache", "/cache/"])
def test_system_archive_uses_plan_semantics(box: Box, pattern: str) -> None:
    sudo = box.root / "bin/sudo"
    sudo.write_text('#!/bin/sh\nexec "$@"\n')
    sudo.chmod(0o755)
    root = box.root / "system"
    for folder in ("cache", "deep/cache", "file", "link"):
        (root / folder).mkdir(parents=True)
    (root / "cache/data").write_bytes(b"top")
    (root / "deep/cache/data").write_bytes(b"deep")
    (root / "file/cache").write_bytes(b"file")
    (root / "link/cache").symlink_to("../deep")
    box.plan.write_text(
        f'system_needs_root: [{{path: "{root}/", backup-status: true}}]\n'
        f'exclusion_lists: [{{source: all sources, patterns: ["{pattern}"]}}]\n'
    )
    code, text = box.run()
    assert code == 0, text
    base = str(root).lstrip("/")
    with tarfile.open(box.exports / "system-config.tar") as archive:
        names = {entry.name.removeprefix(base) for entry in archive}
        expected = {"", "/deep", "/file", "/link"}
        if pattern != "cache":
            expected.update(("/file/cache", "/link/cache"))
            assert archive.getmember(base + "/file/cache").isfile()
            assert archive.getmember(base + "/link/cache").issym()
        if pattern == "/cache/":
            expected.update(("/deep/cache", "/deep/cache/data"))
        assert names == expected


def test_system_root_link_cannot_pass_as_a_directory(box: Box) -> None:
    sudo = box.root / "bin/sudo"
    sudo.write_text('#!/bin/sh\nexec "$@"\n')
    sudo.chmod(0o755)
    link = box.root / "linked"
    link.symlink_to(box.home / "a")
    for path in (link, link / "b.db"):
        box.plan.write_text(f'system_needs_root: [{{path: "{path}", backup-status: true}}]\n')
        code, text = box.run()
        assert code == 2 and f"System source is a symbolic link: {link}" in text, text
        assert not box.snapshots() and not box.exports.exists()


def test_system_file_created_during_tar_prevents_completion(box: Box) -> None:
    sudo = box.root / "bin/sudo"
    sudo.write_text('#!/bin/sh\nif [ "$1" = tar ]; then touch "$LATE"; fi\nexec "$@"\n')
    sudo.chmod(0o755)
    source = box.root / "system"
    source.mkdir()
    box.plan.write_text(f'system_needs_root: [{{path: "{source}", backup-status: true}}]\n')
    code, text = box.run("run", LATE=str(source / "late"))
    assert (source / "late").exists()
    assert code != 0 and "System-file export failed" in text, text
    assert not list((box.root / "kopia-captures").glob("*.json"))


def test_successful_tar_that_omits_a_required_member_cannot_get_a_receipt(box: Box) -> None:
    sudo = box.root / "bin/sudo"
    sudo.write_text('#!/bin/sh\nif [ "$1" = tar ]; then exec tar -cf - --files-from=/dev/null; fi\nexec "$@"\n')
    sudo.chmod(0o755)
    source = box.root / "required"
    source.write_text("must survive")
    box.plan.write_text(f'system_needs_root: [{{path: "{source}", backup-status: true}}]\n')
    code, text = box.run("run", "--estimate=skip")
    assert code != 0 and "System-file export failed" in text, text
    assert not list((box.root / "kopia-captures").glob("*.json"))


@pytest.mark.parametrize("signal_name", ["TERM", "HUP"])
def test_interrupt_reaps_kopia_before_unlocking(box: Box, signal_name: str) -> None:
    tool = box.root / "bin/kopia"
    marker = box.root / "active-child"
    interrupt = f"""if [[ "$1 $2" == "snapshot create" ]]; then
    echo $$ > "$ACTIVE"
    kill -{signal_name} "$PPID"
    exec sleep 3
fi
"""
    tool.write_text(tool.read_text().replace("\n", "\n" + interrupt, 1))
    code, text = box.run(ACTIVE=str(marker))
    assert code == 130 and "Interrupted" in text, text
    assert not Path(f"/proc/{int(marker.read_text())}").exists()
    assert not box.snapshots() and not list((box.root / "kopia-captures").glob("*.json"))


@pytest.mark.parametrize("mode", ["full", "skip"])
@pytest.mark.parametrize("stage", ["export", "upload"])
def test_interruption_preserves_verified_backup(box: Box, mode: str, stage: str) -> None:
    original = box.home / "repo/content"
    original.write_text("verified")
    assert box.run()[0] == 0
    assert box.run("verify", box.repository())[0] == 0
    receipts = box.root / "kopia-captures"
    baseline = {p.name: p.read_bytes() for p in receipts.glob("*.json")}
    old = box.snapshots()
    assert baseline and old
    original.write_text("new content")
    marker = box.root / "active"
    tool = box.root / "bin" / ("docker" if stage == "export" else "kopia")
    trigger = '"$5" == pg_dumpall*' if stage == "export" else '"$1 $2" == "snapshot create"'
    pause = f'if [[ {trigger} ]]; then echo $$ > "$ACTIVE"; echo blocked-log >&2; exec sleep 12; fi\n'
    tool.write_text(tool.read_text().replace("\n", "\n" + pause, 1))
    if stage == "export":
        findmnt = box.root / "bin/findmnt"
        findmnt.write_text('#!/usr/bin/env bash\nif [[ -e "$ACTIVE" ]]; then echo U2; else echo U1; fi\n')
    # Only the live upload sees a full destination. No real filesystem is filled.
    driver = """
import os, runpy, shutil, sys, time
usage = shutil.disk_usage
write = sys.stderr.write
blocked = False
def slow_log(text):
    global blocked
    if "blocked-log" in text and os.environ["STAGE"] == "upload":
        pid = int(open(os.environ["ACTIVE"]).read())
        blocked = True
        for _ in range(200):
            if not os.path.exists(f"/proc/{pid}"):
                break
            time.sleep(0.01)
        else:
            write("watchdog stalled")
    return write(text)
sys.stderr.write = slow_log
def available(path):
    result = usage(path)
    if blocked:
        return result._replace(free=2 << 30)
    return result
shutil.disk_usage = available
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")
"""
    result = subprocess.run(
        [sys.executable, "-IS", "-c", driver, str(SCRIPT), "run", f"--estimate={mode}"],
        env={**box.env, "ACTIVE": str(marker), "STAGE": stage},
        text=True,
        capture_output=True,
        check=False,
        timeout=10,
    )
    assert result.returncode == 2, result.stderr
    assert ("Backup disk check failed" if stage == "export" else "safety reserve") in result.stderr
    assert "watchdog stalled" not in result.stderr
    assert "Continuing with remaining sources" not in result.stderr
    assert not Path(f"/proc/{int(marker.read_text())}").exists()
    assert box.snapshots() == old and {p.name: p.read_bytes() for p in receipts.glob("*.json")} == baseline
    marker.unlink()
    target = box.root / "after-interruption"
    assert box.run("verify", box.repository())[0] == 0
    code, text = box.run("restore-test", str(target), box.repository())
    assert code == 0 and (target / "02-repo/content").read_text() == "verified", text


def test_receipt_capacity_check_and_disk_full_leave_no_receipt(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    import errno

    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    receipts = importlib.import_module("kopia_receipts")
    monkeypatch.setenv("REPO_ID", "fixture")
    repo = tmp_path / "repo"
    repo.mkdir()
    checks: list[int] = []

    def check(needed: int) -> int:
        checks.append(needed)
        return needed + 1

    def full(fd: int) -> None:
        if not os.path.isdir(f"/proc/self/fd/{fd}"):
            raise OSError(errno.ENOSPC, "no space")

    monkeypatch.setattr(os, "fsync", full)
    with pytest.raises(OSError) as error:
        receipts.publish(repo, {"run": "fixture"}, [], check)
    assert error.value.errno == errno.ENOSPC and len(checks) == 1 and checks[0] > 4096
    assert not list((tmp_path / "kopia-captures").iterdir())


def test_clock_rollback_cannot_hide_a_new_failed_run(box: Box) -> None:
    index = box.store / "index.json"
    box.store.mkdir()
    index.write_text(json.dumps([{"id": "past", "tags": {"tag:run": "20990101T000000.000000Z"}}]))
    assert box.run()[0] == 0
    first = json.loads(index.read_text())[-1]["tags"]["tag:run"]
    assert first > "20990101T000000.000000Z"
    assert box.run("verify", box.repository())[0] == 0
    assert box.run(BADDB="two")[0] == 1
    assert json.loads(index.read_text())[-1]["tags"]["tag:run"] > first
    assert box.run("verify", box.repository())[0] != 0
    assert box.run("restore-test", str(box.root / "restore"), box.repository())[0] != 0


def test_git_checks_borrowed_objects_under_a_linked_root(box: Box) -> None:
    repo = box.home / "repo"
    real = box.root / "actual"
    repo.rename(real)
    repo.symlink_to(real)
    folder = real / ".git/objects/info"
    folder.mkdir(parents=True)
    (folder / "alternates").write_text(str(box.root / "outside"))
    (box.root / "outside").mkdir()
    code, text = box.run("git")
    assert code != 0 and "OUTSIDE PLAN" in text, text


def test_a_pipe_in_a_system_folder_is_left_out(box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    common = importlib.import_module("kopia_common")
    exports = importlib.import_module("kopia_exports")
    system = box.root / "system"
    system.mkdir()
    (system / "conf").write_text("x")
    os.mkfifo(system / "pipe")
    stubs = box.root / "stubs"
    stubs.mkdir()
    (stubs / "sudo").write_text('#!/bin/sh\nexec "$@"\n')
    (stubs / "sudo").chmod(0o755)
    monkeypatch.setenv("PATH", f"{stubs}:{os.environ['PATH']}")
    monkeypatch.setattr(exports, "EXPORTS", box.root)
    monkeypatch.setattr(common, "failures", [])
    exports.export_system(exports.Staging(0), SimpleNamespace(system=[str(system)], raw={}))
    with tarfile.open(box.root / "system-config.tar") as archive:
        names = [name.rsplit("/", 1)[-1] for name in archive.getnames()]
    assert sorted(names) == ["conf", "system"]
