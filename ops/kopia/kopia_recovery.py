"""Enroll and reopen a portable backup through the login keyring."""

import fcntl
import getpass
import os
import shutil
import stat
import subprocess
from collections.abc import Callable, Generator
from contextlib import contextmanager
from pathlib import Path

from kopia_common import HOME, RECOVERY_PROFILE, interactive, json_object, stop
from kopia_drives import Drive, drives
from kopia_receipts import durable_write, locked_folder
from kopia_runs import Kopia, connected


def recovery_profile() -> dict[str, str]:
    try:
        info = RECOVERY_PROFILE.lstat()
    except FileNotFoundError:
        return {}
    if not stat.S_ISREG(info.st_mode) or info.st_uid != os.getuid() or info.st_nlink != 1 or info.st_mode & 0o077:
        stop(f"Use a private regular recovery profile you own at {RECOVERY_PROFILE}.")
    values = json_object(RECOVERY_PROFILE.read_bytes())
    mount_id, folder, repo_id = (values.get(key) for key in ("DISK_UUID", "REPO_FOLDER", "REPO_ID"))
    if (
        not isinstance(mount_id, str)
        or not mount_id
        or not isinstance(folder, str)
        or not folder
        or Path(folder).name != folder
        or folder in (".", "..")
        or not isinstance(repo_id, str)
        or not repo_id
    ):
        stop(f"Recovery profile is invalid at {RECOVERY_PROFILE}. Restore the saved profile before retrying.")
    return {"DISK_UUID": mount_id, "REPO_FOLDER": folder, "REPO_ID": repo_id}


def recovery_repository(profile: dict[str, str]) -> tuple[Drive, Path]:
    choices: list[tuple[Drive, Path]] = []
    for drive in drives(writable=False):
        if profile and drive.uuid != profile["DISK_UUID"]:
            continue
        folder = drive.mount / profile.get("REPO_FOLDER", "kopia-backup")
        marker = folder / "kopia.repository.f"
        if not folder.is_symlink() and marker.is_file() and not marker.is_symlink():
            choices.append((drive, folder))
    if len(choices) != 1:
        stop("Expected one mounted USB drive with the backup repository. Mount the backup drive and retry.")
    return choices[0]


def keyring_command() -> tuple[str, ...]:
    if shutil.which("secret-tool"):
        return ("secret-tool",)
    if shutil.which("nix"):
        flake = Path(__file__).resolve().parents[2] / "nix"
        return ("nix", "shell", "--inputs-from", str(flake), "nixpkgs#libsecret", "-c", "secret-tool")
    stop("The login keyring requires secret-tool. Install libsecret and retry.")


def keyring(*command: str, password: str | None = None) -> subprocess.CompletedProcess[bytes]:
    try:
        return subprocess.run(command, input=(password or "").encode(), stdout=subprocess.PIPE, timeout=60, check=False)
    except subprocess.TimeoutExpired:
        stop("The login keyring did not respond. Unlock it and retry.")


def save_profile(drive: Drive, repository: Path, repo_id: str) -> None:
    RECOVERY_PROFILE.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    values = {"DISK_UUID": drive.uuid, "REPO_FOLDER": repository.name, "REPO_ID": repo_id}
    with locked_folder(RECOVERY_PROFILE.parent, fcntl.LOCK_EX) as config:
        durable_write(config, RECOVERY_PROFILE.name, values)


@contextmanager
def recovery_connection(*, refresh: bool) -> Generator[tuple[Path, Kopia, Callable[[], None] | None]]:
    with locked_folder(Path(HOME), fcntl.LOCK_EX):
        profile = recovery_profile()
        drive, repository = recovery_repository(profile)
        os.environ.update(profile, MOUNT=str(drive.mount), DISK_UUID=drive.uuid)
        command = keyring_command()
        attributes = ("app", "app-configs-kopia-recovery", "disk", drive.uuid, "repository", repository.name)
        lookup = None if refresh else keyring(*command, "lookup", *attributes)
        password = lookup.stdout.decode().removesuffix("\n") if lookup and lookup.returncode == 0 else ""
        remember_password = not password
        if remember_password:
            if not interactive():
                stop("Kopia password is unavailable. Unlock the login keyring or rerun in a terminal to enroll.")
            if not profile:
                print(f"Enroll the mounted Kopia repository for this login.\n{repository}")
            password = getpass.getpass("Kopia repository password: ")
            if not password:
                stop("Kopia password is required to enroll the repository.")
        with locked_folder(drive.mount, fcntl.LOCK_SH) as mount:
            with connected(str(repository), password=password, mount=mount, enroll=not profile) as kopia:
                os.environ["REPO_ID"] = kopia.repo_id

                def remember() -> None:
                    if remember_password:
                        result = keyring(
                            *command,
                            "store",
                            "--collection=/org/freedesktop/secrets/collection/login",
                            "--label=Kopia backup recovery",
                            *attributes,
                            password=password,
                        )
                        if result.returncode != 0:
                            stop("Could not save the Kopia password. Unlock the login keyring and retry.")
                    if not profile:
                        save_profile(drive, repository, kopia.repo_id)

                yield repository, kopia, remember if remember_password or not profile else None
