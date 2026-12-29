"""Interactive first connection to a filesystem repository on a mounted USB drive."""

import fcntl
import os
import re
import shlex
import shutil
import stat
import sys
import tempfile
from enum import Enum, auto
from pathlib import Path
from typing import Any, NamedTuple, NoReturn, cast

from kopia_common import (
    HOME,
    PINNED,
    SETTINGS,
    STATE,
    ask,
    expand,
    interactive,
    output_json,
    stop,
    styled,
    succeeds,
)
from kopia_drives import Drive, choose_drive, drives
from kopia_exclusions import check_exclusions, missing_policies
from kopia_inventory import show_unclassified, undecided
from kopia_plan import EXAMPLE_PLAN, Plan
from kopia_receipts import locked_folder
from kopia_safety import KEEP_ALL, check_disk, check_receipt_location, check_safe, pin_repository
from kopia_space import estimate, system_estimate

# What Kopia 0.23.1 creates repositories with; an unknown name stops setup.
ENCRYPTION = ("AES256-GCM-HMAC-SHA256", "CHACHA20-POLY1305-HMAC-SHA256")
DEFAULT_PLAN = f"{HOME}/.local/state/app-configs-reports/backup-plan/backup-decided.yaml"


def invalid_settings(number: int) -> NoReturn:
    stop(f"{SETTINGS} line {number}: only NAME=value is read, with $HOME or ~ for your home folder.")


def settings_text(values: dict[str, str]) -> str:
    """Refuse a setting the next command would reject or interpret differently."""
    text = "".join(f"{key}={shlex.quote(value)}\n" for key, value in values.items())
    parsed = parse_settings(text)
    for number, (key, value) in enumerate(values.items(), 1):
        if parsed.get(key) != value:
            invalid_settings(number)
    return text


def save_settings(path: Path, values: dict[str, str], target: Destination) -> None:
    """Keep the repository pinned until the atomic replacement."""
    text = settings_text(values)
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete_on_close=False) as stream:
        stream.write(text)
        stream.flush()
        os.fsync(stream.fileno())
        fd = os.open(path.parent, os.O_DIRECTORY)
        try:
            os.fsync(fd)
            revalidate(target)
            os.replace(stream.name, path)
            try:
                os.fsync(fd)
            except OSError:
                stop(
                    f"Settings replaced at {path}, but persistence is unconfirmed. Check the settings before retrying."
                )
        finally:
            os.close(fd)


def check_retired_settings(values: dict[str, str]) -> None:
    locations: list[str] = []
    if "SQLITE_DIRS" in os.environ:
        locations.append("environment")
    if "SQLITE_DIRS" in values:
        locations.append(f"settings file {SETTINGS}")
    if locations:
        stop(
            f"SQLITE_DIRS is no longer supported. Configured in the {' and '.join(locations)}.\n"
            "Add required SQLite databases to the backup plan, remove this setting, and retry."
        )


def load_settings(*, recovery: bool = False) -> dict[str, str]:
    try:
        values = parse_settings(Path(SETTINGS).read_text())
    except OSError as error:
        stop(f"Cannot read the settings file {SETTINGS}: {error.strerror}.")
    supported = set("PLAN MOUNT REPO_FOLDER DISK_UUID REPO_ID PRIORITIES KOPIA_CONFIG_PATH".split())
    if not recovery:
        check_retired_settings(values)
    if values.keys() - supported and not recovery:
        stop(f"{SETTINGS} contains extra settings. Keep a copy and review them before running setup.")
    return {key: value for key, value in values.items() if key in supported}


def parse_settings(text: str) -> dict[str, str]:
    """Parse NAME=value lines. Nothing in the file is run."""
    values: dict[str, str] = {}
    for number, line in enumerate(text.splitlines(), 1):
        try:
            words = shlex.split(line, comments=True)
        except ValueError:
            words = ["?"]
        if words[:1] == ["export"]:
            del words[0]
        for word in words:
            name, equals, value = word.partition("=")
            value = re.sub(r"\$(HOME\b|\{HOME\})", lambda _: HOME, value)
            if not (equals and name.isidentifier()) or "$" in value or "`" in value:
                invalid_settings(number)
            values[name] = expand(value) if name in ("PLAN", "MOUNT") else value
    return values


class FolderState(Enum):
    NEW = auto()
    EMPTY = auto()
    EXISTING = auto()


class Destination(NamedTuple):
    path: Path
    state: FolderState
    identity: tuple[int, ...]


class InvalidFolder(ValueError):
    """A different name can fix this without changing the drive."""


def inspect_folder(path: Path) -> Destination:
    if path.resolve() != path or path.is_symlink() or path.is_mount():
        raise InvalidFolder("The repository must be on the selected drive. Choose another folder.")
    try:
        info = path.lstat()
    except FileNotFoundError:
        return Destination(path, FolderState.NEW, ())
    if not stat.S_ISDIR(info.st_mode):
        raise InvalidFolder("Choose an empty or new folder.")
    identity = (info.st_dev, info.st_ino)
    if not any(path.iterdir()):
        return Destination(path, FolderState.EMPTY, identity)
    try:
        marker = (path / "kopia.repository.f").lstat()
    except FileNotFoundError:
        raise InvalidFolder("Folder not empty. Choose another folder.") from None
    if not stat.S_ISREG(marker.st_mode) or marker.st_nlink != 1 or marker.st_size == 0:
        raise InvalidFolder("Invalid repository marker. Check the folder.")
    return Destination(path, FolderState.EXISTING, (*identity, marker.st_dev, marker.st_ino, marker.st_ctime_ns))


def revalidate(target: Destination, *, pinned: bool = True) -> None:
    check_disk()
    try:
        if inspect_folder(target.path) == target and (not pinned or PINNED.samefile(target.path)):
            return
    except InvalidFolder:
        pass
    stop("The selected repository changed. Check the drive and run setup again.")


def destination(drive: Drive, default: str, plan: Plan) -> Destination:
    os.environ.update(MOUNT=str(drive.mount), DISK_UUID=drive.uuid)
    sources = [*plan.paths, *plan.system, str(STATE), SETTINGS, os.environ["PLAN"]]
    while True:
        folder = ask(f"Repository folder [{default}]: ").strip() or default
        if "/" in folder or folder in (".", ".."):
            print("Enter a folder name, not a path.")
            continue
        if folder.casefold() == "kopia-captures":
            print("kopia-captures is reserved. Enter another folder name.")
            continue
        if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9._ -]{0,99}", folder):
            print("Invalid name. Start with a letter or digit; use letters, digits, spaces, dot, _ or -.")
            continue
        check_disk()
        try:
            target = inspect_folder(drive.mount / folder)
        except InvalidFolder as error:
            print(error)
            continue
        check_receipt_location(target.path, sources)
        return target


def section(data: dict[str, Any], key: str) -> dict[str, Any]:
    value = data.get(key)
    return cast("dict[str, Any]", value) if isinstance(value, dict) else {}


def check_connection(path: Path, expected: str, *, show: bool = False) -> str:
    status = output_json("kopia", "repository", "status", "--json")
    actual = status.get("uniqueIDHex")
    storage = section(status, "storage")
    if storage.get("type") != "filesystem" or section(storage, "config").get("path") != str(PINNED):
        stop(f"Kopia did not connect to {path}. Check the folder and retry.")
    if not isinstance(actual, str) or not re.fullmatch("[0-9a-fA-F]+", actual) or (expected and actual != expected):
        stop("Repository ID mismatch. Reconnect the correct drive and repository.")
    encryption = section(status, "contentFormat").get("encryption")
    if not isinstance(encryption, str) or encryption not in ENCRYPTION:
        stop("Repository encryption unverified. Setup stopped.")
    if show:
        print(f"Encryption: {encryption}")
    return actual


def set_policy(*command: str) -> bool:
    return succeeds(*command, "--log-level=warning") if interactive() else succeeds(*command)


def configure_policy(target: Destination) -> None:
    policy = output_json("kopia", "policy", "show", "--global", "--json")
    latest = section(policy, "retention").get("keepLatest")
    if type(latest) is not int:
        stop("Cannot read the retention policy. Check the Kopia connection.")
    keep = max(KEEP_ALL, latest)
    flags = (f"--keep-latest={keep}", "--compression=zstd", "--ignore-cache-dirs=false")
    revalidate(target)
    if not set_policy("kopia", "policy", "set", "--global", *flags):
        stop("Kopia could not save the policy. Check the drive and retry.")
    saved = output_json("kopia", "policy", "show", "--global", "--json")
    if not (
        section(saved, "retention").get("keepLatest") == keep
        and section(saved, "compression").get("compressorName") == "zstd"
        and section(saved, "files").get("ignoreCacheDirs") is False
    ):
        stop("Kopia did not confirm the policy. Check the global policy before retrying.")


def private_settings(path: Path) -> dict[str, str]:
    try:
        info = path.lstat()
    except FileNotFoundError:
        check_retired_settings({})
        return {}
    if not stat.S_ISREG(info.st_mode) or info.st_nlink != 1 or info.st_uid != os.getuid():
        stop(f"Use a regular settings file you own at {path}.")
    return load_settings()


def open_repository(target: Destination) -> Destination:
    path = target.path
    action = "connect" if target.state == FolderState.EXISTING else "create"
    revalidate(target)
    if not succeeds("kopia", "repository", action, "filesystem", f"--path={PINNED}"):
        stop(f"Kopia could not {action} the repository. Check the folder and password.")
    if action == "create":
        try:
            target = inspect_folder(path)
        except InvalidFolder as error:
            stop(str(error))
        if target.state != FolderState.EXISTING:
            stop("Could not confirm repository creation. Check the folder before retrying.")
    revalidate(target)
    return target


def prepare_repository(target: Destination, previous: dict[str, str], plan: Plan, mount: int, config: Path) -> None:
    """Use Kopia's own credential handling without switching the normal CLI connection."""
    path = target.path
    same = previous.get("DISK_UUID") == os.environ["DISK_UUID"] and previous.get("REPO_FOLDER", "kopia") == path.name
    if same and target.state != FolderState.EXISTING:
        stop("Saved repository not found. Check the original repository folder.")
    values = dict(
        previous,
        PLAN=os.environ["PLAN"],
        MOUNT=str(path.parent),
        REPO_FOLDER=path.name,
        DISK_UUID=os.environ["DISK_UUID"],
        KOPIA_CONFIG_PATH=str(config),
    )
    settings_text(values)
    os.environ["KOPIA_CONFIG_PATH"] = str(config)
    os.environ.pop("KOPIA_PASSWORD", None)
    revalidate(target, pinned=False)
    expected = previous.get("REPO_ID", "") if same else ""
    with pin_repository(mount, path.name, create=target.state == FolderState.NEW):
        if target.state == FolderState.NEW:
            target = inspect_folder(path)
            if target.state != FolderState.EMPTY:
                stop("The new repository folder is no longer empty. Check the drive and retry.")
        target = open_repository(target)
        values["REPO_ID"] = apply_setup(target, expected, plan)
        settings = Path(SETTINGS)
        if private_settings(settings) != previous:
            stop("Settings changed during setup. Review them before retrying.")
        save_settings(settings, values, target)


def apply_setup(target: Destination, expected: str, plan: Plan) -> str:
    path = target.path
    repo_id = check_connection(path, expected, show=True)
    print("Applying backup policies…", flush=True)
    commands = missing_policies(plan.raw, plan.paths)
    configure_policy(target)
    for command in commands:
        revalidate(target)
        if not set_policy(*command):
            stop("Cannot apply the plan exclusions. Review the Kopia error and retry.")
    check_exclusions(plan.raw, plan.paths)
    revalidate(target)
    check_connection(path, repo_id)
    return repo_id


def save_connection(settings: Path, previous: dict[str, str], target: Destination, plan: Plan) -> None:
    settings.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
    profile = tempfile.TemporaryDirectory(dir=settings.parent, prefix="kopia-", delete=False)
    config = Path(profile.name) / "repository.config"
    try:
        with locked_folder(target.path.parent, fcntl.LOCK_EX) as mount:
            prepare_repository(target, previous, plan, mount, config)
    except BaseException:
        # A directory sync error can follow a successful rename. Never remove a referenced profile.
        try:
            if private_settings(settings).get("KOPIA_CONFIG_PATH") != str(config):
                profile.cleanup()
        except SystemExit:
            pass  # private_settings already reported why the profile must be kept.
        except (OSError, ValueError, RuntimeError) as error:
            reason = error.strerror if isinstance(error, OSError) and error.strerror else type(error).__name__
            print(f"Operation failed: {reason}. Check the drive and permissions before retrying.", file=sys.stderr)
        raise


def require_kopia() -> None:
    if shutil.which("kopia"):
        return
    flake = Path(__file__).resolve().parents[2] / "nix"
    if not shutil.which("nix") or not flake.is_dir() or os.environ.get("KOPIA_BACKUP_NIX"):
        stop("Kopia is missing. Install Kopia and retry.")
    os.environ["KOPIA_BACKUP_NIX"] = "1"
    args = ["nix", "shell", "--inputs-from", str(flake), "nixpkgs#kopia", "-c", sys.executable, "-I", *sys.argv]
    os.execvp("nix", args)


def preview_exclusions(plan_path: str, wanted: dict[str, set[str]]) -> Path | None:
    if not wanted:
        print("Exclusion policies to apply: none")
        return None
    folders = sorted(wanted)
    with tempfile.NamedTemporaryFile(
        mode="w", encoding="utf-8", prefix="kopia-exclusions-", suffix=".txt", dir="/tmp", delete=False
    ) as report:
        report.write(
            f"""Planned exclusions. Matching files and directories will be skipped.
Search for the source folder below. Check its rules and those of its parents.
For example, *.tmp matches names at any depth. /build matches only at the source root.

To include a match, cancel setup and edit the plan at {plan_path!r}.
Narrow or remove the matching rule under exclude or exclusion_lists.
Rules for "all sources" affect every folder. Check .kopiaignore and existing Kopia policies too.
Setup adds rules and leaves old ones in place. Editing this report has no effect.
Run mise run backup:setup again, then mise run backup:check.

"""
        )
        for source in folders:
            print(f"  {source!r}: {', '.join(map(repr, sorted(wanted[source])))}", file=report)

    count = sum(map(len, wanted.values()))
    print(f"Planned exclusions: {count} rule{'s' if count != 1 else ''}")
    print(f"Full list: {report.name}")
    return Path(report.name)


def select_plan(matches: list[Path]) -> str:
    print(styled("Choose a backup plan", "heading"))
    for number, candidate in enumerate(matches, 1):
        print(f"{number}. {candidate}")
    while True:
        choice = ask("Select plan number or enter a full path: ")
        if choice.startswith(("/", "~/")):
            return choice
        if choice in map(str, range(1, len(matches) + 1)):
            return str(matches[int(choice) - 1])


def choose_plan(previous: dict[str, str]) -> str | None:
    current = previous.get("PLAN") or os.environ.get("PLAN")
    if not current:
        folder = Path(DEFAULT_PLAN).parent
        matches = sorted(
            path
            for path in folder.glob("backup*.yaml")
            if (path.name.startswith("backup-decided") or path.name == "backup-plan.yaml")
            and not path.is_symlink()
            and path.is_file()
        )
        if len(matches) == 1:
            print(f"Backup plan: {matches[0]}")
            if ask("Do you want to continue using this autodetected plan? [y/N] ").strip().lower() in ("y", "yes"):
                return str(matches[0])
            current = ask("Backup plan file path: ")
            if not current.strip():
                return None
        elif matches:
            current = select_plan(matches)
        else:
            print(f"No backup plan found in {folder}. Example: {EXAMPLE_PLAN}")
            current = ask("Backup plan file path: ")
    path = expand(current)
    if not Path(path).is_absolute() or not Path(path).is_file():
        stop(f"Backup plan not found: {path}. See {EXAMPLE_PLAN}.")
    print(f"Backup plan: {path}")
    return path


def confirm_setup(
    plan: Plan, wanted: dict[str, set[str]], mount: Path, settings: Path, *, exists: bool, replacing: bool, skip: bool
) -> bool:
    report = preview_exclusions(os.environ["PLAN"], wanted)
    try:
        print("Kopia manages the connection credentials.")
        print(f"{'Replace' if replacing else 'Save'} settings: {settings}")
        if exists:
            print("This changes the global policy of the existing repository.")
        print(styled("Store the repository password separately from this computer and backup drive.", "warning"))
        estimate(plan, mount, "Setup stopped", system_bytes=system_estimate(plan), skip=skip)
        action = "Connect to this repository" if exists else "Create an encrypted repository"
        return ask(f"{action} and save settings? [y/N] ").strip().lower() in ("y", "yes")
    finally:
        if report is not None:
            report.unlink(missing_ok=True)


def setup(*, skip: bool = False) -> bool:
    if not sys.stdin.isatty() or not sys.stdout.isatty():
        stop("Run mise run backup:setup in a terminal.")
    settings = Path(SETTINGS)
    previous = private_settings(settings)
    selected = choose_plan(previous)
    if selected is None:
        return False
    os.environ["PLAN"] = selected
    os.environ["PRIORITIES"] = previous.get("PRIORITIES") or "P0 P1 P2"
    plan = Plan()
    wanted = check_safe(plan)
    if missing := plan.missing():
        stop("Required backup paths are missing or inaccessible:\n" + "\n".join(missing))
    plan.show_coverage()
    plan.show_reminder()
    show_unclassified(undecided(plan))
    drive = choose_drive()
    if drive is None:
        return False
    if any(drive.mount.iterdir()):
        print("Existing files detected. No formatting or deletion.")
    default = previous.get("REPO_FOLDER", "kopia")
    target = destination(drive, default, plan)
    path, exists = target.path, target.state == FolderState.EXISTING
    heading = "Connect to existing repository" if exists else "Create encrypted repository"
    print("\n" + styled(heading, "heading"))
    print(f"Repository: {path}\nPlan: {os.environ['PLAN']}\nPriorities: {os.environ['PRIORITIES']}")
    print("Retention: at least 100,000 latest snapshots\nCompression: zstd\nCache-tag exclusions: disabled")
    if not confirm_setup(plan, wanted, drive.mount, settings, exists=exists, replacing=bool(previous), skip=skip):
        return False
    if drive not in drives():
        stop("The drive or folder changed. Check the destination and run setup again.")
    revalidate(target, pinned=False)
    print("Connecting to repository…" if exists else "Creating encrypted repository…", flush=True)
    try:
        save_connection(settings, previous, target, plan)
    except BaseException:
        print(
            "Setup incomplete. Repository, policies or settings may have changed. Check them before retrying. Do not delete the repository.",
            file=sys.stderr,
        )
        raise
    if wanted and interactive():
        print(styled("✓ Exclusions are in place.", "success"))
    option = " -- --estimate=skip" if skip else ""
    print(styled("Setup complete.", "success") + " No backup run.")
    print(f"Next: mise run backup:run{option}\nOptional: mise run backup:list")
    return True


def validate_drive(state: str) -> Drive:
    for drive in drives():
        if str(drive.mount) == os.environ["MOUNT"] and drive.uuid == os.environ["DISK_UUID"]:
            return drive
    stop(f"{state} — the saved drive is unavailable or unsafe. Check the mount and retry.")
