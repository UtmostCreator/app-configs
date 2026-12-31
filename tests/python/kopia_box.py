"""Stand-ins for Kopia, the disk and Docker, and a made-up home folder for the Kopia tests."""

import json
import os
import subprocess
import sys
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[2] / "ops/kopia/kopia-backup.py"

# Stand-ins that accept only the calls the script is meant to make. The Kopia one keeps
# real copies, so a restore has something to give back.
# Answer frequent policy reads without starting a Python process for each folder.
KOPIA_CLI = r"""
if [[ $# == 3 && "$*" == "policy list --json" ]]; then
    printf '['
    for folder in "$NESTED_POLICY" "${OWN_POLICY:-}"; do
        if [[ "$folder" ]]; then printf '%s{"target":{"path":"%s"}}' "${comma:-}" "$folder"; comma=,; fi
    done
    echo ']'
    exit
fi
if [[ $# == 4 && "$1 $2 $3" == "policy show --json" ]]; then
    if [[ "$4" == "$NESTED_POLICY" ]]; then IGNORE='["*.kdbx"]'; fi
    if [[ "$4" == "$HOME/repo" && -n "${REPO_IGNORE:-}" ]]; then IGNORE=$REPO_IGNORE; fi
    if [[ "$LATE_KEEP" && -e "$HOME/.local/state/kopia-backup/exports/backup-plan-used.yaml" ]]; then KEEP=$LATE_KEEP; fi
    printf '{"retention":{"keepLatest":%s,"ignoreIdenticalSnapshots":%s},"files":{"ignore":%s,"ignoreDotFiles":[".kopiaignore"]}}\n' \
        "${KEEP:-1000000}" "${IDENTICAL:-false}" "${IGNORE:-[]}"
    exit
fi
if [[ $# == 3 && "$*" == "repository status --json" ]]; then
    printf '{"uniqueIDHex":"R1","storage":{"config":{"path":"%s"}}}\n' "$REPO"
    exit
fi
if [[ $# == 4 && "$*" == "snapshot list --all --json" ]]; then
    if [[ -f "$STORE/index.json" ]]; then exec cat "$STORE/index.json"; fi
    echo '[]'
    exit
fi
if [[ $# == 3 && "$1 $2" == "list -r" ]]; then
    cd "$STORE/$3" || exit 1
    # As Kopia 0.23.1: a byte that is not UTF-8 is shown as U+FFFD.
    find . -mindepth 1 -type d -printf "$3/%P/\n" -o -printf "$3/%P\n" | LC_ALL=C sed 's/[\xfe\xff]/\xef\xbf\xbd/g'
    exit
fi
exec "$0-python" "$@"
"""
KOPIA = r"""
import hashlib, json, os, stat, sys
from pathlib import Path

args = sys.argv[1:]
env = os.environ.get

config = None
if args and args[0].startswith("--config-file="):
    config = Path(args.pop(0).split("=", 1)[1])

def refuse(why="unexpected Kopia call"):
    sys.exit(f"{why}: {sys.argv[1:]}")

if args[:3] == ["repository", "connect", "filesystem"]:
    wanted = ["--readonly", "--no-persist-credentials", "--content-cache-size-mb=0", "--metadata-cache-size-mb=0"]
    marker = Path(args[3].removeprefix("--path="), "kopia.repository.f")
    if not config or args[4:] != wanted or not marker.is_file():
        refuse()
    store = marker.read_text()
    expected_password = Path(store, "expected-password")
    if expected_password.is_file() and env("KOPIA_PASSWORD") != expected_password.read_text():
        refuse("incorrect password")
    config.write_text(json.dumps({"readonly": True, "caching": {}, "store": store}))
    sys.exit()

# A connection sees only its own repository's snapshots.
store = Path(json.loads(config.read_text())["store"]) if config else Path(os.environ["STORE"])
if args == ["repository", "status", "--json"]:
    print('{"uniqueIDHex":"R1"}')
    sys.exit()
index = store / "index.json"
items = json.loads(index.read_text()) if index.is_file() else []

def listing(obj, long):
    top, lines = os.fsencode(store / obj), []
    for folder, dirs, names in os.walk(top):
        for name in sorted(dirs + names):
            path = os.path.join(folder, name)
            info = os.lstat(path)
            kind = "L" if stat.S_ISLNK(info.st_mode) else "d" if stat.S_ISDIR(info.st_mode) else "-"
            # As Kopia 0.23.1: a byte of a name that is not UTF-8 is shown as U+FFFD.
            shown = os.path.relpath(path, top).decode("utf-8", "surrogateescape")
            shown = "".join("\ufffd" if "\udc80" <= c <= "\udcff" else c for c in shown) + "/" * (kind == "d")
            if long:
                stored = os.readlink(path) if kind == "L" else b""
                ident = hashlib.sha256(stored).hexdigest()[:32]
                size = len(stored) if kind == "L" else info.st_size
                lines.append(f"{kind}rw-r--r-- {size:12} 2026-01-01 00:00:00 UTC {ident:<34} {shown}\n")
            else:
                lines.append(f"{obj}/{shown}\n")
    # Kopia promises no order, so the two listings must not be matched line by line.
    sys.stdout.buffer.write("".join(lines[::-1] if long else lines).encode())

def copy(source, target):
    import shutil
    if source.is_dir():
        def special(folder, names):  # as Kopia 0.23.1: sockets and pipes are left out without an error
            return [n for n in names if (p := Path(folder, n)).is_socket() or p.is_fifo()]

        shutil.copytree(source, target, symlinks=True, dirs_exist_ok=True, ignore=special)
    else:
        shutil.copy(source, target)

if args == ["snapshot", "list", "--all", "--json"]:
    print(json.dumps(items))
elif args[:6] == ["snapshot", "create", "--no-progress", "--json", "--pin=backup", "--tags"]:
    extra, path = args[6:-1], Path(args[-1])
    if extra[1:] not in ([], ["--tags", "kind:record"]) or not extra[0].startswith("run:"):
        refuse()
    number = len(items)
    store.mkdir(exist_ok=True)
    copy(path, store / f"o{number}")
    saved = store / f"o{number}"
    for vault in saved.rglob("*.kdbx"):
        if env("SWAP_VAULT") or "*.kdbx" in env("IGNORE", "") or (vault.parent / ".kopiaignore").exists():
            vault.rename(vault.with_suffix(".txt"))  # same size and count, wrong path
    inside = [str(f.relative_to(saved)) for f in saved.rglob("*") if f.is_file()]
    files = [f for f in [path, *path.rglob("*")] if f.is_file() and not f.is_symlink()]
    if env("TOUCH") == str(path) or (env("TOUCH_RECORD") and "kind:record" in extra):
        (path / "written-meanwhile").write_text("x")
    if env("DROP") and path.name == env("DROP"):
        files = files[1:]
    summary = {"files": len(files), "size": sum(f.stat().st_size for f in files),
               "numFailed": int(env("UNREAD", "0")), "numIgnoredErrors": int(env("IGNORED", "0"))}
    tags = dict(("tag:" + tag).rsplit(":", 1) for tag in extra if tag != "--tags")
    item = {"id": f"i{number}", "pins": ["backup"], "tags": tags, "source": {"path": str(path)}, "inside": inside,
            "rootEntry": {"obj": f"o{number}", "type": "d" if path.is_dir() else "f", "summ": summary}}
    index.write_text(json.dumps([*items, item]))
    print(json.dumps({**item, "incomplete": env("PARTIAL", "")}))
elif args[:3] == ["snapshot", "verify", "--verify-files-percent=100"]:
    if not args[3:] or "STORE" in os.environ or "KOPIA_BACKUP_SETTINGS" in os.environ:
        refuse()
    items = [item for item in items if item["id"] in args[3:]]
    if len(items) != len(args[3:]):
        refuse()
    roots = [(store / item["rootEntry"]["obj"], item["inside"]) for item in items]
    if not all(root.exists() and all((root / name).exists() for name in inside) for root, inside in roots):
        refuse("an object is missing")
    pending = store / "pending.json"
    if pending.exists():
        pending.replace(index)
elif args[:2] == ["list", "-r"] and len(args) == 3:
    listing(args[2], long=False)
elif args[:3] == ["list", "-l", "-r"] and len(args) == 4:
    listing(args[3], long=True)
elif args[:2] == ["content", "show"] and len(args) > 2:
    paths = (os.path.join(f, n) for f, d, names in os.walk(os.fsencode(store)) for n in d + names)
    targets = {hashlib.sha256(t).hexdigest()[:32]: t for t in (os.readlink(p) for p in paths if os.path.islink(p))}
    sys.stdout.buffer.write(b"".join(targets[ident] for ident in args[2:]))
elif args[:1] == ["show"] and len(args) == 2:
    print("{}" if env("BAD_RECORD") else (store / args[1]).read_text())
elif args[:4] == ["restore", "--no-overwrite-files", "--no-overwrite-directories", "--no-overwrite-symlinks"]:
    source, target = store / args[4], Path(args[5])
    if len(args) != 6 or target.exists():
        refuse("would overwrite")
    copy(source, target)
else:
    refuse()
"""
DOCKER = r"""
if [[ $# == 5 && "$*" == 'ps --filter volume=vol --format {{.Names}}' ]]; then
    echo c1
    exit
fi
[[ "$1 $2 $3 $4" == 'exec c1 sh -c' ]] || exit 1
if [[ "$5" == psql* ]]; then
    [[ "$5" == *"WHERE NOT (oid = 4 AND datname = 'template0' AND datistemplate AND NOT datallowconn)"* ]] || exit 1
fi
case "$5" in
    "psql "*pg_database_size*) [[ $# == 5 ]] && echo 10000 ;;
    "psql "*)
        [[ $# == 5 ]] || exit 1
        # LATE_DATABASES replaces the answer once the last database has been dumped.
        if [[ "${LATE_DATABASES:-}" && -e "$HOME/.local/state/kopia-backup/exports/postgres/vol/custom_template.dump" ]]; then
            [[ "$LATE_DATABASES" != fail ]] && echo "$LATE_DATABASES"
            exit
        fi
        echo '{"one":"1","two":"2","dbname=one":"3","--schema-only":"4","template1":"5","custom_template":"6"}'
        ;;
    "pg_dumpall --globals-only "*) [[ $# == 5 ]] && echo roles ;;
    "pg_dump -Fc -Z0 "*)
        [[ $# == 7 && "$6" == sh && "$7" == postgresql:///* ]] || exit 1
        database=${7#postgresql:///}
        database=${database//%3D/=}
        [[ "$database" != "$BADDB" ]] && echo "dump $database"
        ;;
    *) exit 1 ;;
esac
"""
PLAN = """schema_version: 1
include:
  - priority: P0
    items:
      - {path: "~/a", backup-status: true}
  - priority: P2
    items:
      - {path: "~/repo", backup-status: true}
system_needs_root: []
databases_export_first:
  - {volume: vol, backup-status: true}
"""


class Box:
    def __init__(self, root: Path) -> None:
        self.root = root
        self.home = root / "home"
        self.exports = self.home / ".local/state/kopia-backup/exports"
        self.plan = root / "plan.yaml"
        self.settings = root / "settings"
        self.store = root / "store"
        bin_dir = root / "bin"
        for folder in (bin_dir, self.home / "a", self.home / "repo"):
            folder.mkdir(parents=True)
        self.home.chmod(0o700)
        filesystem = {"type": "crypt", "fstype": "ext4", "uuid": "U1", "mountpoints": [str(root)]}
        container = {"type": "part", "fstype": "crypto_LUKS", "uuid": "outer", "children": [filesystem]}
        fake_usb = {"type": "disk", "name": "usb", "tran": "usb", "children": [container]}
        stubs = {
            "kopia": KOPIA_CLI,
            "kopia-python": KOPIA,
            "lsblk": "echo " + repr(json.dumps({"blockdevices": [fake_usb]})),
            "findmnt": 'if [[ "$*" == *elsewhere* ]]; then echo U2; else echo "${DISK:-U1}"; fi',
            "code": "echo x@1",
            "docker": DOCKER,
        }
        for name, body in stubs.items():
            shebang = f"{sys.executable} -IS" if name == "kopia-python" else "/usr/bin/env bash"
            (bin_dir / name).write_text(f"#!{shebang}\n{body}\n")
            (bin_dir / name).chmod(0o755)
        (self.home / "a/b.db").write_bytes(b"one")
        (self.home / "a/it's.db").write_bytes(b"three")
        self.repository()
        self.plan.write_text(PLAN)
        self.plan.chmod(0o600)
        self.settings.write_text(f"PLAN={self.plan}\nMOUNT={root}\nDISK_UUID=U1\nREPO_FOLDER=copy\nREPO_ID=R1\n")
        self.env = {
            "HOME": str(self.home),
            "PATH": f"{bin_dir}:{os.environ['PATH']}",
            "KOPIA_BACKUP_SETTINGS": str(self.settings),
            "KOPIA_PASSWORD": "made-up",
            "STORE": str(self.store),
            "REPO": "/proc/self/fd/198",
        }

    def snapshots(self) -> list[str]:
        index = self.store / "index.json"
        return [item["source"]["path"] for item in json.loads(index.read_text())] if index.exists() else []

    def repository(self) -> str:
        (self.root / "copy").mkdir(exist_ok=True)
        (self.root / "copy/kopia.repository.f").write_text(str(self.store))
        return str(self.root / "copy")

    def run(self, *arguments: str, **env: str) -> tuple[int, str]:
        done = subprocess.run(
            [sys.executable, "-IS", str(SCRIPT), *(arguments or ("run",))],
            env={**self.env, **env},
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
        return done.returncode, done.stdout + done.stderr
