# TODO(niri-trial): pending test and removal, see T-0032.
"""Offline storage comparison invoked by the existing Niri rehearsal driver."""
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import statistics
import subprocess
import sys
from time import perf_counter

root = Path("/var/tmp/niri-storage-benchmark")
storage = os.environ["BENCHMARK_STORAGE"]
fixture_environment = dict(
    os.environ, COMPOSER_ALLOW_SUPERUSER="1", COMPOSER_DISABLE_NETWORK="1", CI="1", COREPACK_ENABLE_NETWORK="0",
)
runs = 5


def command(argv, cwd=root, env=fixture_environment):
    if argv[0] != "time":
        print(f"storage benchmark: {shlex.join(argv)}", file=sys.stderr, flush=True)
    result = subprocess.run(
        argv, cwd=cwd, env=env, stdin=subprocess.DEVNULL, text=True, capture_output=True, timeout=180,
    )
    if result.returncode:
        raise RuntimeError(f"{argv}: {result.returncode}\n{result.stdout}\n{result.stderr}")
    return result.stdout


def sample(name, argv, workdir=root, output=None):
    print(f"storage benchmark: {name}", file=sys.stderr, flush=True)
    # GNU time measures process RSS and CPU alongside end-to-end seconds.
    metrics = root / "metrics"
    start = perf_counter()
    record = command(["time", "-q", "-o", str(metrics), "-f", "%U %S %M", *argv], cwd=workdir)
    elapsed = perf_counter() - start
    user, system, rss = metrics.read_text().split()
    row = {"workload": name, "seconds": elapsed, "user_seconds": float(user),
           "system_seconds": float(system), "peak_kib": int(rss)}
    if output:
        row.update(output(record))
    return row


def fixture():
    root.mkdir(mode=0o755)
    repo = root / "project"
    repo.mkdir()
    for name in ["src", "tests", "vendor-fixture"]:
        (repo / name).mkdir()
    # Deterministic source files and generated data avoid variability from
    # external registries, network transfer or host filesystem cache reuse.
    for number in range(128):
        (repo / "src" / f"f{number}.js").write_text(f"export const f{number} = {number};\n")
    (repo / "src/index.js").write_text(
        "".join(f"import {{f{i}}} from './f{i}.js';\n" for i in range(128))
        + "console.log(" + "+".join(f"f{i}" for i in range(128)) + ");\n",
    )
    (repo / "vendor-fixture/package.json").write_text('{"name":"niri-bench-lib","version":"1.0.0"}')
    (repo / "vendor-fixture/composer.json").write_text('{"name":"niri/fixture","version":"1.0.0"}')
    (repo / "package.json").write_text(json.dumps({
        "name": "niri-storage-fixture", "version": "1.0.0", "private": True,
        "dependencies": {"niri-bench-lib": "file:./vendor-fixture"},
        "scripts": {"build": "esbuild src/index.js --bundle --outfile=dist/app.js"},
    }))
    (repo / "composer.json").write_text(json.dumps({
        "name": "niri/storage-fixture",
        "repositories": [{"type": "path", "url": "./vendor-fixture", "options": {"symlink": False}}, {"packagist.org": False}],
        "require": {"niri/fixture": "1.0.0"},
    }))
    (repo / "tests/StorageTest.php").write_text(
        "<?php\nfinal class StorageTest extends \\PHPUnit\\Framework\\TestCase {\n"
        "public function testProjectAutoloader(): void {\n"
        "$this->assertFileExists(__DIR__ . '/../vendor/autoload.php');\n"
        "}\n}\n"
    )
    (repo / ".gitignore").write_text("dist/\nnode_modules/\nvendor/\ncomposer.lock\npnpm-lock.yaml\n")
    (repo / "Dockerfile").write_text("FROM scratch\nCOPY src /app\n")
    (repo / ".dockerignore").write_text("*\n!src\n!src/**\n")
    command(["git", "init", "-qb", "base"], repo)
    command(["git", "config", "user.email", "fixture@example.invalid"], repo)
    command(["git", "config", "user.name", "Storage fixture"], repo)
    command(["git", "add", "."], repo)
    command(["git", "commit", "-qm", "base"], repo)
    command(["git", "switch", "-qc", "generated"], repo)
    for number in range(2048):
        (repo / "src" / f"generated-{number}.txt").write_text(f"record={number}\n" + "data=storage benchmark\n" * 2048)
    command(["git", "add", "src"], repo)
    command(["git", "commit", "-qm", "generated"], repo)
    command(["git", "switch", "-q", "base"], repo)
    return repo


def fio_result(output):
    job, = json.loads(output)["jobs"]
    latency = job["write"]["clat_ns"]["percentile"]
    assert job["error"] == 0
    return {"write_p95_ns": latency["95.000000"], "write_p99_ns": latency["99.000000"],
            "write_bytes_per_second": job["write"]["bw_bytes"]}


def filesystem_used():
    if storage == "btrfs":
        report = command(["btrfs", "filesystem", "usage", "-b", "/"])
        return int(re.search(r"(?m)^\s*Used:\s*(\d+)", report).group(1))
    return int(command(["df", "-B1", "--output=used", str(root)]).splitlines()[-1])


def tree_allocated(path):
    allocated = int(command(["du", "-s", "-B1", str(path)]).split()[0])
    if storage == "ext4":
        return allocated, allocated
    report = command(["compsize", "-b", str(path)])
    physical = int(re.search(r"(?m)^TOTAL\s+\S+\s+(\d+)", report).group(1))
    return allocated, physical


def nix_sample(index):
    bash_path = os.environ["BENCHMARK_BASH"]
    recipe = root / "build.nix"
    builder = str(Path(bash_path))
    script = "for ((i=0; i<131072; i++)); do printf 'record=%d\\n' $i; done > \"$out\""
    recipe.write_text(
        '{ name }: derivation { inherit name; system = "x86_64-linux"; '
        + f'builder = builtins.storePath {json.dumps(builder)}; '
        + f'args = [ "-ec" {json.dumps(script)} ]; }}\n'
    )
    outputs = []
    def out_path(path):
        outputs.append(path.strip())
        return {}
    build = sample("nix-build", ["nix", "build", "--impure", "-f", str(recipe), "--argstr", "name", f"bench-{index}",
        "--offline", "--no-link", "--print-out-paths"], output=out_path)
    path, = outputs
    assert Path(path).is_file()
    collect = sample("nix-gc", ["nix-store", "--gc"])
    assert not Path(path).exists()
    return build, collect


def snapshot_samples():
    project = Path("/home/niri-benchmark-data")
    project.mkdir()
    payload = project / "project.bin"
    payload.write_bytes(b"development input\n" * 524288)
    command(["sync", "-f", str(payload)])
    expected = command(["sha256sum", str(payload)]).split()[0]
    records = []
    try:
        for index in range(runs):
            snapshot = Path(f"/.snapshots/benchmark-{index}")
            command(["sync", "-f", str(payload)])
            before = filesystem_used()
            records.append(sample("home-snapshot", [
                "btrfs", "subvolume", "snapshot", "-r", "/home", str(snapshot),
            ]))
            try:
                command(["sync", "-f", str(snapshot)])
                records[-1]["allocated_bytes_delta"] = filesystem_used() - before
                payload.unlink()
                records.append(sample("home-snapshot-restore", [
                    "cp", "--archive", "--reflink=auto", str(snapshot / project.name / payload.name),
                    str(payload),
                ]))
                assert command(["sha256sum", str(payload)]).split()[0] == expected
            finally:
                command(["btrfs", "subvolume", "delete", str(snapshot)])
    finally:
        shutil.rmtree(project)
    return records


versions = {
    executable: command([executable, "--version"], cwd="/").splitlines()[0]
    for executable in ("nix", "git", "php", "composer", "phpunit", "node", "pnpm", "esbuild", "fio",
                       "qemu-img", "docker", "pgbench")
}
baseline = {
    "cpus": os.cpu_count(),
    "memory_kib": int(re.search(r"(?m)^MemTotal:\s+(\d+)", Path("/proc/meminfo").read_text()).group(1)),
    "filesystem_size_and_free_bytes": [int(value) for value in command(
        ["df", "-B1", "--output=size,avail", "/var"], cwd="/",
    ).splitlines()[-1].split()],
    "docker_storage_driver": command(["docker", "info", "--format", "{{.Driver}}"], cwd="/").strip(),
}
print(f"storage benchmark: prepare {storage} fixtures", file=sys.stderr, flush=True)
repo = fixture()
rows = []
assert baseline["docker_storage_driver"] == "overlay2", baseline
package_install = ["pnpm", "install", "--offline", "--ignore-scripts", "--store-dir", str(root / "pnpm-store")]
composer_options = ["--no-interaction", "--no-plugins", "--no-scripts"]
command(["composer", "update", "--no-install", *composer_options], repo)
command(["composer", "install", *composer_options], repo)
command([*package_install], repo)
command(["pnpm", "run", "build"], repo)
command(["docker", "build", "--no-cache", "--network=none", "--tag", "niri-storage-rehearsal:warm", "."], repo)
command(["docker", "image", "rm", "niri-storage-rehearsal:warm"], repo)
command(["docker", "builder", "prune", "--force"], repo)
command(["nix-store", "--gc"])

db_user = os.environ["BENCHMARK_USER"]
db = root / "postgres"
socket = root / "socket"
for directory in (db, socket):
    directory.mkdir(mode=0o700)
    shutil.chown(directory, user=db_user)
db_run = ["runuser", "-u", db_user, "--"]
initdb = Path(shutil.which("initdb")).resolve()
pg_bin = initdb.parent
pg_ctl = [*db_run, str(pg_bin / "pg_ctl"), "-D", str(db), "-w"]
command([*db_run, str(initdb), "-D", str(db), "--auth=trust", "--no-instructions"])
command([*pg_ctl, "-l", str(db / "log"), "-o", f"-k {socket} -c listen_addresses=''", "start"])
try:
    db_cli = ["-h", str(socket), "-U", db_user]
    for index in range(runs):
        print(f"storage benchmark: {storage} repetition {index + 1} of {runs}", file=sys.stderr, flush=True)
        # Start each repeated workload with the same files and warm runtime.
        command(["git", "switch", "-q", "base"], repo)
        for path in ("vendor", "node_modules", "dist"):
            target = repo / path
            if target.exists():
                shutil.rmtree(target)
        rows.append(sample("git-checkout-status", ["bash", "-ec", "git switch -q generated && git status --porcelain"], repo))
        rows.append(sample("composer-phpunit", ["bash", "-ec",
            "composer install --no-interaction --no-plugins --no-scripts && phpunit tests"], repo))
        rows.append(sample("pnpm-build", ["bash", "-ec",
            "pnpm install --offline --ignore-scripts --store-dir /var/tmp/niri-storage-benchmark/pnpm-store && pnpm run build"], repo))
        rows.append(sample("fio-random-write", ["fio", "--name=rehearsal", "--filename=write-probe",
            "--size=256m", "--rw=randwrite", "--bs=4k", "--ioengine=libaio", "--direct=1",
            "--iodepth=4", "--randrepeat=1", "--runtime=15", "--time_based", "--output-format=json"], output=fio_result))
        (root / "write-probe").unlink()
        image = str(root / "image.qcow2")
        rows.append(sample("qcow2-write-read", ["bash", "-ec",
            "qemu-img create -q -f qcow2 \"$1\" 256M && "
            "qemu-io -f qcow2 -t none -c 'write -P 0x42 0 256M' -c flush -c 'read -P 0x42 0 256M' \"$1\"", "run", image]))
        Path(image).unlink()
        rows.extend(nix_sample(index))
        image_tag = f"niri-storage-rehearsal:{index}"
        rows.append(sample("docker-build", ["docker", "build", "--no-cache", "--network=none",
            "--tag", image_tag, "."], repo))
        command(["docker", "image", "rm", image_tag], repo)
        command(["docker", "builder", "prune", "--force"], repo)
        database = f"rehearsal_{index}"
        command([*db_run, "createdb", *db_cli, database])
        rows.append(sample("postgres-initialize", [*db_run, "pgbench", *db_cli, "-i", "-s", "5", database]))
        rows.append(sample("postgres-transactions", [*db_run, "pgbench", *db_cli, "-c", "2", "-t", "200", database]))
        command([*db_run, "dropdb", *db_cli, database])
finally:
    command([*pg_ctl, "-m", "fast", "stop"])

command(["git", "switch", "-q", "base"], repo)
command(["sync", "-f", str(repo)])
before = filesystem_used()
allocated_before, physical_before = tree_allocated(repo / "src")
command(["git", "switch", "-q", "generated"], repo)
command(["sync", "-f", str(repo)])
added = filesystem_used() - before
allocated_after, physical_after = tree_allocated(repo / "src")
if storage == "btrfs":
    rows.extend(snapshot_samples())
summary = {}
for name in sorted({row["workload"] for row in rows}):
    matching = [row for row in rows if row["workload"] == name]
    summary[name] = {"median_seconds": statistics.median(row["seconds"] for row in matching)}
    if "write_p95_ns" in matching[0]:
        summary[name]["median_write_p95_ns"] = statistics.median(row["write_p95_ns"] for row in matching)
print(json.dumps({"storage": storage, "runs": runs, "rows": rows, "summary": summary,
                  "generated_tree_filesystem_used_delta_bytes": added,
                  "generated_tree_allocated_file_bytes": allocated_after - allocated_before,
                  "generated_tree_physical_file_bytes": physical_after - physical_before,
                  "kernel": os.uname().release,
                  "mount": command(["findmnt", "-nro", "SOURCE,FSTYPE,OPTIONS", "-T", str(root)]).strip(),
                  "versions": versions, "baseline": baseline,
                  "cache": "primed package and build tools; fresh output and pruned Docker build cache each run"}, indent=2))
