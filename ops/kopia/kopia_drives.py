"""Select a data filesystem only after classifying its entire USB disk."""

import os
import shutil
from pathlib import Path
from typing import Any, NamedTuple, cast

from kopia_common import ask, output_json, stop, styled

SYSTEM = "Protected system drive"
PROTECTED = {
    "0xef",
    "0x27",
    "0x82",
    "c12a7328-f81f-11d2-ba4b-00a0c93ec93b",  # EFI
    "21686148-6449-6e6f-744e-656564454649",  # BIOS boot
    "bc13c2ff-59e6-4262-a352-b275fd6f7172",  # extended boot
    "de94bba4-06d1-4d40-a16a-bfd50179d6ac",  # Windows recovery
    "0657fd6d-a4ab-43c4-84e5-0933c84b4f4f",  # swap
    "4f68bce3-e8cd-4db1-96e7-fbcaf984b709",  # Linux root x86-64
    "b921b045-1df0-41c3-af44-4c6f280d3fae",  # Linux root arm64
}
MS_RESERVED = "e3c9e316-0b5c-4db8-817d-f92df00215ae"
MARKERS = {
    "windows": {"system32", "win.ini"},
    "efi": {"boot", "microsoft", "systemd", "linux"},
    "boot": {"efi", "grub", "grub2", "loader"},
    "etc": {"os-release", "fstab", "nixos"},
    "system": {"library"},
}


def has_system_files(root: Path) -> bool:
    for item in root.iterdir():
        name = item.name.casefold()
        if name in {"bootmgr", "mach_kernel", "grub", "casper"}:
            return True
        if name in MARKERS and (item.is_symlink() or item.is_dir()):
            if item.is_symlink() or any(child.name.casefold() in MARKERS[name] for child in item.iterdir()):
                return True
    return False


def data_volumes(device: dict[str, Any]) -> list[dict[str, Any]]:
    """Only an empty MSR and an unlocked, single-mapping LUKS container are transparent."""
    result: list[dict[str, Any]] = []
    for part in device_rows(device, "children") or [device]:
        children = device_rows(part, "children")
        if str(part.get("parttype")).lower() == MS_RESERVED and not (part.get("fstype") or mounts(part) or children):
            continue
        if (
            part.get("fstype") == "crypto_LUKS"
            and not mounts(part)
            and not part.get("ro")
            and len(children) == 1
            and children[0].get("type") == "crypt"
        ):
            part = children[0]
        result.append(part)
    return result


def device_rows(table: dict[str, Any], name: str) -> list[dict[str, Any]]:
    found = table.get(name)
    if found is None:
        return []
    if not isinstance(found, list) or not all(isinstance(item, dict) for item in cast("list[object]", found)):
        stop(f"Invalid list of {name}.")
    return cast("list[dict[str, Any]]", found)


class Drive(NamedTuple):
    mount: Path
    uuid: str
    model: str


def system_partition(part: dict[str, Any]) -> bool:
    flags = int(part.get("partflags") or "0", 0)
    return (
        str(part.get("parttype")).lower() in PROTECTED
        or bool(flags & (0x80 if part.get("pttype") == "dos" else 0x4))
        or part.get("fstype") in ("swap", "iso9660")
        or any(m in ("/", "/boot", "/boot/efi", "/nix", "/home", "[SWAP]") for m in mounts(part))
        or any(system_partition(child) for child in device_rows(part, "children"))
    )


def mounts(part: dict[str, Any]) -> list[str]:
    return [p for p in cast("list[str | None]", part.get("mountpoints") or []) if p]


def inspect_volume(part: dict[str, Any], *, writable: bool = True) -> str:
    paths = mounts(part)
    if not paths:
        return "Cannot verify this drive. Mount its remaining partitions and retry."
    if len(paths) != 1 or not part.get("uuid") or part.get("children"):
        return "Drive identity unverified."
    name = paths[0]
    if not name.startswith(("/run/media/", "/media/", "/mnt/", "/tmp/")):
        return "Unsupported mount location."
    if not name.isprintable() or any(c in name for c in "$`"):
        return "Unsupported mount name."
    root = Path(name)
    try:
        if has_system_files(root):
            return SYSTEM
    except OSError:
        return "Cannot inspect this drive."
    if writable and (part.get("ro") or not os.access(root, os.W_OK | os.X_OK)):
        return "Read-only drive."
    return ""


def drives(*, explain: bool = False, writable: bool = True) -> list[Drive]:
    fields = "NAME,MODEL,TRAN,UUID,MOUNTPOINTS,RO,PARTTYPE,PARTFLAGS,PTTYPE,FSTYPE,TYPE"
    tree = output_json("lsblk", "--json", "--output", fields)
    result: list[Drive] = []
    unavailable: list[str] = []
    for device in device_rows(tree, "blockdevices"):
        if device.get("type") != "disk":
            continue
        model = str(device.get("model") or device["name"]).strip()
        volumes = data_volumes(device)
        if system_partition(device):
            reason = SYSTEM
        elif device.get("tran") != "usb" or (writable and device.get("ro")):
            reason = "Requires a writable USB drive."
        else:
            reasons = [inspect_volume(p, writable=writable) for p in volumes] or ["No data partition."]
            reason = SYSTEM if SYSTEM in reasons else next(filter(None, reasons), "")
        if reason:
            unavailable.append(f"  {model!r} — {reason}")
        else:
            result.extend(Drive(Path(mounts(p)[0]), p["uuid"], model) for p in volumes)
    if explain and unavailable:
        print("\n" + styled("Excluded drives", "heading"), *unavailable, sep="\n")
        print("Detected system drives are blocked. Use a data-only drive.")
    return result


def choose_drive() -> Drive | None:
    choices = drives(explain=True)
    if not choices:
        stop("No eligible USB drive. Connect and mount a writable data-only drive.")
    print("\n" + styled("Select backup drive", "heading"))
    for number, drive in enumerate(choices, 1):
        usage = shutil.disk_usage(drive.mount)
        capacity = f"{usage.total / 2**30:.1f} GiB · {usage.free / 2**30:.1f} GiB free"
        print(f"{number}. {drive.model!r} — {capacity}\n   {styled(str(drive.mount), 'muted')}")
    print(f"{len(choices) + 1}. Enter a listed drive’s mount path\n0. Cancel\nNo drives will be formatted or erased.")
    while True:
        answer = ask("Select drive [0]: ").strip()
        if answer in ("", "0"):
            return None
        if answer == str(len(choices) + 1):
            manual = ask("Backup drive mount path: ").strip()
            for drive in choices:
                if manual.rstrip("/") == str(drive.mount):
                    return drive
            print("This path is unavailable. Choose a listed backup drive.")
        elif answer.isdecimal() and len(answer) <= 6 and 1 <= int(answer) <= len(choices):
            return choices[int(answer) - 1]
        else:
            print("Enter a listed number.")
