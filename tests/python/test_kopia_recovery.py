"""Recovery on a fresh installation with a disposable keyring and repository."""

import json
import subprocess
import sys
from pathlib import Path

import pytest
from kopia_box import SCRIPT, Box

pytestmark = pytest.mark.skipif(sys.platform != "linux", reason="the script needs findmnt")


def test_restore_without_backup_settings_enrolls_once(box: Box) -> None:
    code, output = box.run()
    assert code == 0, output
    (box.root / "copy").rename(box.root / "kopia-backup")
    evaluation = box.root / "kopia-evals"
    evaluation.mkdir()
    (evaluation / "kopia.repository.f").write_text("evaluation repository")
    box.env.pop("KOPIA_BACKUP_SETTINGS")
    box.env.pop("KOPIA_PASSWORD")
    box.env["KEYRING"] = str(box.root / "dummy-keyring")
    expected_password = box.store / "expected-password"
    expected_password.write_text("disposable")
    keyring = box.root / "bin/secret-tool"
    keyring.write_text(
        f"""#!{sys.executable}
import os, sys
from pathlib import Path

action, *args = sys.argv[1:]
keyring = Path(os.environ["KEYRING"])
attributes = ["app", "app-configs-kopia-recovery", "disk", "U1", "repository", "kopia-backup"]
if action == "lookup" and args == attributes and keyring.is_file():
    print(keyring.read_text())
elif action == "store" and args == [
    "--collection=/org/freedesktop/secrets/collection/login", "--label=Kopia backup recovery", *attributes
]:
    keyring.write_text(sys.stdin.read())
else:
    sys.exit(1)
"""
    )
    keyring.chmod(0o755)
    first = box.home / "Documents/backup-restored"
    driver = """
import getpass, os, runpy, sys
for stream in (sys.stdin, sys.stdout, sys.stderr):
    stream.isatty = lambda: True
getpass.getpass = lambda prompt: os.environ["DUMMY_INPUT"]
sys.argv = sys.argv[1:]
runpy.run_path(sys.argv[0], run_name="__main__")
"""

    def restore_in_terminal(destination: Path, password: str, *flags: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, "-IS", "-c", driver, str(SCRIPT), "restore-test", str(destination), *flags],
            env={**box.env, "TERM": "xterm", "DUMMY_INPUT": password},
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )

    profile = box.home / ".config/kopia-recovery.json"
    (receipt,) = (box.root / "kopia-captures").glob("*.json")
    hidden_receipt = receipt.with_suffix(".hold")
    receipt.rename(hidden_receipt)
    incomplete = restore_in_terminal(first, "disposable")
    assert incomplete.returncode != 0 and "was not confirmed" in incomplete.stdout + incomplete.stderr
    assert not any(path.exists() for path in (profile, Path(box.env["KEYRING"]), first))
    hidden_receipt.rename(receipt)

    enrolled = restore_in_terminal(first, "disposable")
    assert enrolled.returncode == 0, enrolled.stdout + enrolled.stderr
    assert (first / "01-a/b.db").read_bytes() == b"one"
    assert json.loads(profile.read_text()) == {"DISK_UUID": "U1", "REPO_FOLDER": "kopia-backup", "REPO_ID": "R1"}

    second = box.home / "Documents/restore-again"
    code, output = box.run("restore-test", str(second))
    assert code == 0, output
    assert (second / "01-a/b.db").read_bytes() == b"one"
    refused = box.home / "Documents/wrong-disk"
    code, output = box.run("restore-test", str(refused), DISK="wrong")
    assert code == 2 and "Backup disk check failed" in output, output
    assert not refused.exists()
    expected_password.write_text("rotated")
    renamed = box.home / "Documents/after-rotation"
    code, output = box.run("restore-test", str(renamed))
    assert code == 2 and "incorrect password" in output, output
    assert not renamed.exists()
    refreshed = restore_in_terminal(renamed, "rotated", "--refresh-keyring")
    assert refreshed.returncode == 0, refreshed.stdout + refreshed.stderr
    assert (renamed / "01-a/b.db").read_bytes() == b"one"
    Path(box.env["KEYRING"]).unlink()
    recovered = box.home / "Documents/after-keyring-reset"
    enrolled_again = restore_in_terminal(recovered, "rotated")
    assert enrolled_again.returncode == 0, enrolled_again.stdout + enrolled_again.stderr
    assert (recovered / "01-a/b.db").read_bytes() == b"one"


def test_restore_without_backup_settings_refuses_evaluation_repository(box: Box) -> None:
    (box.root / "copy").rename(box.root / "kopia-evals")
    box.env.pop("KOPIA_BACKUP_SETTINGS")
    box.env.pop("KOPIA_PASSWORD")
    target = box.home / "restored"
    code, output = box.run("restore-test", str(target))
    assert code == 2 and "Mount the backup drive" in output, output
    assert not target.exists()
