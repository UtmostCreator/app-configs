"""Real Kopia, disposable home and repository, simulated USB mount."""

import importlib
import json
import os
import shutil
import subprocess
import sys
import termios
from pathlib import Path

import pytest
from kopia_box import SCRIPT, Box

ODD_NAME = " two\n-rw-r--r-- 1 2026-01-01 00:00:00 UTC x suffix "

pytestmark = pytest.mark.skipif(sys.platform != "linux", reason="setup needs Linux mounts")


def test_real_kopia_restores_the_plan_and_refuses_stale_exclusions(box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    tools = box.root / "tools"
    tools.mkdir()
    for name in ("lsblk", "findmnt"):
        (tools / name).symlink_to(box.root / "bin" / name)
    for name in ("kopia", "yq", "git", "bash"):
        path = shutil.which(name)
        if name == "kopia" and not path:
            pytest.skip("Kopia is unavailable")
        assert path, name
        (tools / name).symlink_to(path)
    box.env = {"PATH": str(tools), "HOME": str(box.home), "PLAN": str(box.plan), "KOPIA_USE_KEYRING": "false"}
    source = box.home / "README.md"
    source.write_bytes(b"single file")
    (box.home / "a/cache").mkdir()
    (box.home / "a/cache/discard").write_bytes(b"skip")
    (box.home / "a/build/tmp").mkdir(parents=True)
    (box.home / "a/build/tmp/discard").write_bytes(b"skip")
    (box.home / "a/sub/build/tmp").mkdir(parents=True)
    (box.home / "a/sub/build/tmp/keep").write_bytes(b"nested")
    # Names and links that the listing of a snapshot must give back to the restore check.
    (box.home / "a/ two").write_bytes(b"prefix")
    (box.home / "a" / ODD_NAME).write_bytes(b"odd")
    Path(os.fsdecode(os.fsencode(box.home) + b"/a/cache/not-utf8-\xff")).write_bytes(b"odd")
    (box.home / "a/empty folder").mkdir()
    (box.home / "a/link").symlink_to(" to -> nowhere\n")
    (box.home / "a/raw-link").symlink_to(os.fsdecode(b"\xfe"))
    box.plan.write_text(
        """schema_version: 1
include:
  - priority: P1
    items:
      - {path: "~/README.md", backup-status: true}
      - {path: "~/a", backup-status: true}
exclusion_lists:
  - {source: "~/a", patterns: ["b.db/", "cache/", "/build/tmp/", "/link/"]}
"""
    )

    create_repository(box)
    check_connection(box, monkeypatch)
    check_recovery(box, source)


def check_connection(box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    # Check what real Kopia saved, independently of the flags the stub expects.
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    runs = importlib.import_module("kopia_runs")
    with runs.connected(str(box.root / "example"), password=box.env["KOPIA_PASSWORD"], enroll=True) as connection:
        config = Path(connection.env["HOME"]) / "check.config"
        saved = json.loads(config.read_bytes())
        assert saved.get("readonly") is True
        assert saved.get("caching") == {}
        assert not Path(f"{config}.kopia-password").exists()
    assert not config.exists()


def create_repository(box: Box) -> None:
    # Setup and Kopia both require a terminal. Queue the drive, folder, consent and dummy password twice.
    master, slave = os.openpty()
    try:
        attrs = termios.tcgetattr(slave)
        attrs[3] &= ~termios.ECHO
        termios.tcsetattr(slave, termios.TCSANOW, attrs)
        os.write(master, b"1\nexample\ny\ndisposable\ndisposable\n")
        setup = subprocess.run(
            [sys.executable, "-IS", str(SCRIPT), "setup"],
            env={**box.env, "TERM": "xterm"},
            stdin=slave,
            stdout=slave,
            stderr=slave,
            timeout=30,
            check=False,
        )
        os.set_blocking(master, False)
        output = bytearray()
        while True:
            try:
                output.extend(os.read(master, 8192))
            except BlockingIOError:
                break
        assert setup.returncode == 0
        assert b"Setting policy for" not in output and b"ignore rules" not in output
        assert b"Planned exclusions: 4 rules" in output
        assert b"2 exclusions" not in output and output.count(b"Exclusions are in place.") == 1
    finally:
        os.close(master)
        os.close(slave)

    box.env["KOPIA_PASSWORD"] = "disposable"


def check_recovery(box: Box, source: Path) -> None:
    restored = box.root / "restored"
    for args in (("check",), ("run",), ("verify",), ("restore-test", str(restored))):
        code, output = box.run(*args)
        assert code == 0, output
    assert (restored / "01-README.md").read_bytes() == b"single file"
    assert (restored / "02-a/b.db").read_bytes() == b"one"
    assert (restored / "02-a/ two").read_bytes() == b"prefix"
    assert (restored / "02-a" / ODD_NAME).read_bytes() == b"odd"
    assert not (restored / "02-a/cache").exists()
    assert not (restored / "02-a/build/tmp").exists()
    assert (restored / "02-a/sub/build/tmp/keep").read_bytes() == b"nested"
    assert (restored / "02-a/link").is_symlink()
    assert (restored / "03-exports/backup-plan-used.yaml").read_bytes() == box.plan.read_bytes()
    receipts = box.root / "kopia-captures"
    (receipt,) = receipts.glob("*.json")
    assert len(json.loads(receipt.read_text())["snapshots"]) == 4

    box.plan.write_text(box.plan.read_text().replace('"b.db/", ', ""))
    code, output = box.run()
    assert code == 2 and "Unexpected exclusion rules" in output, output
    assert list(receipts.glob("*.json")) == [receipt]

    box.plan.write_bytes((restored / "03-exports/backup-plan-used.yaml").read_bytes())
    code, output = box.run(DISK="other")
    assert code == 2 and "Backup disk check failed" in output, output
    assert list(receipts.glob("*.json")) == [receipt]

    # Fail only at publication, after Kopia wrote the data and encrypted inventory.
    # Neither interruption nor ENOSPC may certify this run or invalidate the previous copy.
    source.write_bytes(b"changed")
    driver = """
import errno, os, runpy, signal, sys
sys.path.insert(0, sys.argv[1])
import kopia_receipts
def interrupt(*args):
    if os.environ["FAULT"] == "signal":
        os.kill(os.getpid(), signal.SIGTERM)
    raise OSError(errno.ENOSPC, "no space")
kopia_receipts.durable_write = interrupt
sys.argv = [sys.argv[2], "run", "--estimate=skip"]
runpy.run_path(sys.argv[0], run_name="__main__")
"""
    for fault, expected in (("signal", 130), ("full", 1)):
        result = subprocess.run(
            [sys.executable, "-IS", "-c", driver, str(SCRIPT.parent), str(SCRIPT)],
            env={**box.env, "FAULT": fault},
            capture_output=True,
            timeout=60,
            check=False,
        )
        assert result.returncode == expected, result.stderr
        assert list(receipts.glob("*.json")) == [receipt]
        code, output = box.run("verify")
        assert code != 0 and "was not confirmed" in output, output
        assert "Verified run:" not in output
    code, output = box.run("verify", "--run", receipt.stem)
    assert code == 0 and f"Verified run: {receipt.stem}" in output, output
    previous = box.root / "previous"
    code, output = box.run("restore-test", "--run", receipt.stem, str(previous))
    assert code == 0 and (previous / "01-README.md").read_bytes() == b"single file", output
