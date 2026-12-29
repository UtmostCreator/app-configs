"""Stand-ins for Kopia, the disk and Docker, and a made-up home folder for the Kopia tests."""

import json
import os
import sqlite3
import subprocess
import sys
from contextlib import closing
from pathlib import Path

SCRIPT = Path(__file__).resolve().parents[2] / "ops/kopia/kopia-backup.py"

# Stand-ins that accept only the calls the script is meant to make. The Kopia one keeps
# real copies, so a restore has something to give back.
KOPIA = r"""
import json, os, sys

args = sys.argv[1:]
env = os.environ.get
if args == ["repository", "status", "--json"]:
    print(json.dumps({"uniqueIDHex": "R1", "storage": {"config": {"path": env("REPO", "/disk/kopia")}}}))
    sys.exit()
if args[:3] == ["policy", "show", "--json"] and len(args) == 4:
    print(json.dumps({"retention": {"keepLatest": int(env("KEEP", "1000000"))},
                      "files": {"ignore": json.loads(env("IGNORE", "[]")), "ignoreDotFiles": [".kopiaignore"]}}))
    sys.exit()

from pathlib import Path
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
    config.write_text(marker.read_text())
    sys.exit()

# A connection sees only its own repository's snapshots.
store = Path(config.read_text()) if config else Path(os.environ["STORE"])
if args == ["repository", "status", "--json"]:
    print('{"uniqueIDHex":"R1"}')
    sys.exit()
index = store / "index.json"
items = json.loads(index.read_text()) if index.is_file() else []

def copy(source, target):
    import shutil
    if source.is_dir():
        shutil.copytree(source, target, symlinks=True, dirs_exist_ok=True)
    else:
        shutil.copy(source, target)

if args == ["snapshot", "list", "--all", "--json"]:
    print(json.dumps(items))
elif args[:5] == ["snapshot", "create", "--no-progress", "--json", "--tags"]:
    extra, path = args[5:-1], Path(args[-1])
    if extra[1:] not in ([], ["--tags", "kind:record"], ["--tags", "kind:done"]) or not extra[0].startswith("run:"):
        refuse()
    number = len(items)
    store.mkdir(exist_ok=True)
    copy(path, store / f"o{number}")
    saved = store / f"o{number}"
    inside = [str(f.relative_to(saved)) for f in saved.rglob("*") if f.is_file()]
    files = [f for f in [path, *path.rglob("*")] if f.is_file() and not f.is_symlink()]
    if env("TOUCH") == str(path) or (env("TOUCH_DONE") and "kind:done" in extra):
        (path / "written-meanwhile").write_text("x")
    if env("DROP") and path.name == env("DROP"):
        files = files[1:]
    summary = {"files": len(files), "size": sum(f.stat().st_size for f in files),
               "numFailed": int(env("UNREAD", "0")), "numIgnoredErrors": int(env("IGNORED", "0"))}
    tags = dict(("tag:" + tag).rsplit(":", 1) for tag in extra if tag != "--tags")
    item = {"id": f"i{number}", "tags": tags, "source": {"path": str(path)}, "inside": inside,
            "rootEntry": {"obj": f"o{number}", "summ": summary}}
    if "kind:done" in extra and not env("DIFFERENT_DONE"):
        item["rootEntry"]["obj"] = items[-1]["rootEntry"]["obj"]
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
elif args[:1] == ["show"] and len(args) == 2:
    print((store / args[1]).read_text())
elif args[:4] == ["restore", "--no-overwrite-files", "--no-overwrite-directories", "--no-overwrite-symlinks"]:
    source, target = store / args[4], Path(args[5])
    if len(args) != 6 or target.exists():
        refuse("would overwrite")
    copy(source, target)
else:
    refuse()
"""
DOCKER = r"""
import os, sys
args = sys.argv[1:]
if args == ["ps", "--filter", "volume=vol", "--format", "{{.Names}}"]:
    print("c1")
    sys.exit()
if args[:4] != ["exec", "c1", "sh", "-c"]:
    sys.exit(f"unexpected Docker call: {args}")
script, rest = args[4], args[5:]
if script.startswith("psql ") and not rest:
    print('["one", "two", "dbname=one", "--schema-only"]')
elif script.startswith("pg_dumpall --globals-only ") and not rest:
    print("roles")
elif script.startswith("pg_dump -Fc -Z0 ") and rest[:1] == ["sh"] and len(rest) == 2:
    database = rest[1]
    if database.startswith("postgresql:///"):
        from urllib.parse import unquote
        database = unquote(database.removeprefix("postgresql:///"))
    elif database.startswith("dbname="):
        database = database.removeprefix("dbname=")
    elif database == "--schema-only":
        database = "default schema"
    if database == os.environ.get("BADDB"):
        sys.exit(1)
    print("dump", database)
else:
    sys.exit(f"unexpected Docker call: {args}")
"""
PLAN = """include:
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
        stubs = {
            "kopia": KOPIA,
            "findmnt": 'if [[ "$*" == *elsewhere* ]]; then echo U2; else echo "${DISK:-U1}"; fi',
            "code": "echo x@1",
            "docker": DOCKER,
        }
        for name, body in stubs.items():
            shebang = f"{sys.executable} -IS" if name in ("kopia", "docker") else "/usr/bin/env bash"
            (bin_dir / name).write_text(f"#!{shebang}\n{body}\n")
            (bin_dir / name).chmod(0o755)
        self.database(self.home / "a/b.db", 1)
        self.database(self.home / "a_b.db", 2)
        self.database(self.home / "a/it's.db", 3)
        (self.root / "copy").mkdir()
        self.plan.write_text(PLAN)
        self.settings.write_text(f"PLAN={self.plan}\nMOUNT={root}\nDISK_UUID=U1\nREPO_ID=R1\nSQLITE_DIRS={self.home}\n")
        self.env = {
            "HOME": str(self.home),
            "PATH": f"{bin_dir}:{os.environ['PATH']}",
            "KOPIA_BACKUP_SETTINGS": str(self.settings),
            "KOPIA_PASSWORD": "made-up",
            "STORE": str(self.store),
            "REPO": str(root / "copy"),
        }

    def snapshots(self) -> list[str]:
        index = self.store / "index.json"
        return [item["source"]["path"] for item in json.loads(index.read_text())] if index.exists() else []

    def repository(self) -> str:
        (self.root / "copy").mkdir(exist_ok=True)
        (self.root / "copy/kopia.repository.f").write_text(str(self.store))
        return str(self.root / "copy")

    def database(self, path: Path, value: int) -> None:
        with closing(sqlite3.connect(path)) as connection, connection:
            connection.execute("create table t(x)")
            connection.execute("insert into t values (?)", (value,))

    def value(self, path: Path) -> int:
        with closing(sqlite3.connect(path)) as connection:
            return connection.execute("select x from t").fetchone()[0]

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
