"""Run records and receipts written earlier must stay readable and confirmed.

The files in tests/fixtures/kopia are frozen: made-up values passed to write_record and
publish, "v1" by the code of commit 4897d6bf. Do not regenerate them to make a test pass.
"""

import importlib
import json
import sys
from pathlib import Path
from typing import Any

import pytest
from kopia_box import SCRIPT, Box

pytestmark = pytest.mark.skipif(sys.platform != "linux", reason="the script needs findmnt")

FIXTURES = Path(__file__).resolve().parents[1] / "fixtures/kopia"


def test_a_filename_cannot_steal_the_next_files_size(monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    restore = importlib.import_module("kopia_restore")
    header = b"-rw-r--r-- 2 2026-01-01 00:00:00 UTC " + b"x" * 32 + b"   "
    longer = b"a\n" + header + b"b"
    listing = longer + b"\n" + header + longer + b"\n"
    with pytest.raises(ValueError):
        restore.listed_name(listing, 0, {b"a", b"b", longer}, {b"a": [longer]})


def test_restore_refuses_destination_replaced_during_enrollment(
    tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    restore = importlib.import_module("kopia_restore")
    runs = importlib.import_module("kopia_runs")
    source, target = tmp_path / "source", tmp_path / "restored"
    source.mkdir()
    run = runs.Run({"sources": [str(source)], "snapshots": [{"path": str(source), "bytes": 1}]}, [], (), "")

    def select_run(_kopia: object, _wanted: str | None) -> Any:
        return run

    def confirm_run(_record: object, _missing: list[str]) -> bool:
        return True

    monkeypatch.setattr(restore, "chosen_run", select_run)
    monkeypatch.setattr(restore, "check_run", confirm_run)
    kopia = runs.Kopia(("kopia",), {}, tmp_path / "captures")

    def replace_target() -> None:
        target.symlink_to(source, target_is_directory=True)

    with pytest.raises(SystemExit, match="2"):
        restore.restore_latest(
            kopia, str(target), str(tmp_path / "repository"), allow_incomplete=False, before_restore=replace_target
        )
    assert target.is_symlink()
    assert not list(source.iterdir())


def snapshot_items(label: str) -> list[dict[str, Any]]:
    """The snapshot list of the frozen run. The old shape also saved its record as "done"."""
    record = json.loads((FIXTURES / f"run-record-{label}.json").read_text())
    saved = [(e["id"], e["obj"], e["path"], "") for e in record["snapshots"]]
    saved.append(("i2", "o2", "/home/example/record", "record"))
    if label == "v1":
        saved.append(("i3", "o2", "/home/example/record", "done"))
    return [
        {
            "id": ident,
            "tags": {"tag:run": record["run"], **({"tag:kind": kind} if kind else {})},
            "source": {"host": "example-host", "path": path},
            "rootEntry": {"obj": obj},
        }
        for ident, obj, path, kind in saved
    ]


@pytest.mark.parametrize(("label", "ids"), [("v1", ("i0", "i1", "i2", "i3")), ("current", ("i0", "i1", "i2"))])
def test_a_frozen_run_is_still_valid_confirmed_and_identified(
    label: str, ids: tuple[str, ...], tmp_path: Path, monkeypatch: pytest.MonkeyPatch
) -> None:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    monkeypatch.setenv("REPO_ID", "R1")
    receipts = importlib.import_module("kopia_receipts")
    runs = importlib.import_module("kopia_runs")
    text = (FIXTURES / f"run-record-{label}.json").read_text()
    receipt = (FIXTURES / f"run-receipt-{label}.json").read_text()
    record, checksum = json.loads(text), json.loads(receipt)["checksum"]
    (tmp_path / f"{record['run']}.json").write_text(receipt)
    items = snapshot_items(label)

    receipts.validate(record, record["run"])
    manifests = [{"id": item["id"], "obj": item["rootEntry"]["obj"]} for item in items]
    assert checksum and receipts.confirmation_checksum(tmp_path, record, manifests) == checksum

    def show(*command: str, env: dict[str, str] | None = None) -> str:
        return text

    monkeypatch.setattr(runs, "output", show)
    kopia = runs.Kopia(("kopia",), {}, tmp_path)
    loaded = runs.load_run(kopia, [(item["tags"], item) for item in items], record["run"])
    assert (loaded.ids, loaded.checksum, loaded.missing) == (ids, checksum, [])
    assert loaded.record["status"] == "complete"


def test_a_run_in_the_old_shape_is_verified_and_restored(box: Box) -> None:
    record = (FIXTURES / "run-record-v1.json").read_text()
    # What each stored object holds; the data counts are those in the frozen record.
    objects = {"o0": {"a.txt": "four", "b.txt": "more"}, "o1": {"plan.yaml": "plan\n"}, "o2": {"run.json": record}}
    for obj, files in objects.items():
        (box.store / obj).mkdir(parents=True)
        for name, text in files.items():
            (box.store / obj / name).write_text(text)
    items = [{**item, "inside": list(objects[item["rootEntry"]["obj"]])} for item in snapshot_items("v1")]
    (box.store / "index.json").write_text(json.dumps(items))
    receipts = box.root / "kopia-captures"
    receipts.mkdir()
    (receipts / f"{json.loads(record)['run']}.json").write_text((FIXTURES / "run-receipt-v1.json").read_text())

    code, output = box.run("verify")
    assert code == 0 and "✓ Verification passed" in output, output
    restored = box.root / "restored"
    code, output = box.run("restore-test", str(restored))
    assert code == 0 and "Restore completeness check passed" in output, output
    assert (restored / "01-documents/b.txt").read_text() == "more"
    assert (restored / "02-exports/plan.yaml").read_text() == "plan\n"


def test_restore_test_brings_the_latest_run_back_and_verify_finds_it(box: Box) -> None:
    assert box.run()[0] == 0
    copy, target = box.repository(), box.root / "restored"
    code, output = box.run("verify", copy)
    assert code == 0 and "All 3 snapshots" in output and "Verified run: 2" in output, output
    code, output = box.run("restore-test", str(target), copy)
    assert code == 0 and "Restore completeness check passed" in output, output
    assert (target / "01-a/b.db").read_bytes() == b"one"


@pytest.mark.parametrize(("original", "replacement"), [("b.db", b"c.db"), ("bad\ufffd", b"bad\xff")])
def test_a_restore_with_equal_totals_at_other_paths_is_refused(box: Box, original: str, replacement: bytes) -> None:
    if original != "b.db":
        (box.home / "a/b.db").rename(box.home / "a" / original)
    assert box.run()[0] == 0
    stored = next(box.store.glob(f"o*/{original}"))
    stub = box.root / "bin/kopia-python"
    # The restore alone goes wrong: the snapshot and its listing stay as they were.
    swap = (
        f"copy(source, target)\n    if (target / {original!r}).exists():\n"
        f"        (target / {original!r}).rename(target / os.fsdecode({replacement!r}))"
    )
    stub.write_text(stub.read_text().replace("    copy(source, target)", "    " + swap))
    code, output = box.run("restore-test", str(box.root / "restored"), box.repository())
    assert code == 1 and "Restored entries differ" in output and original in output, output
    assert stored.exists()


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
    assert (box.home / "a/b.db").read_bytes() == b"one"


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
