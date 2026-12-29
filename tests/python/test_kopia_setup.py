"""Drive selection and setup use a temporary home, plan and USB stand-in."""

import importlib
import os
import sys
from pathlib import Path
from types import ModuleType, SimpleNamespace

import pytest
from kopia_box import SCRIPT, Box

pytestmark = pytest.mark.skipif(sys.platform != "linux", reason="setup needs Linux mounts")


@pytest.fixture
def wizard(box: Box, monkeypatch: pytest.MonkeyPatch) -> ModuleType:
    monkeypatch.setattr(sys, "path", [str(SCRIPT.parent), *sys.path])
    setup = importlib.import_module("kopia_setup")
    for key, value in box.env.items():
        monkeypatch.setenv(key, value)
    monkeypatch.setattr(importlib.import_module("kopia_common"), "HOME", str(box.home))
    monkeypatch.setattr(importlib.import_module("kopia_inventory"), "HOME", str(box.home))
    monkeypatch.setattr(importlib.import_module("kopia_space"), "STATE", box.exports.parent)
    monkeypatch.setattr(importlib.import_module("kopia_safety"), "STATE", box.exports.parent)
    monkeypatch.setattr(setup, "SETTINGS", str(box.settings))
    monkeypatch.delenv("PLAN", raising=False)
    monkeypatch.setattr(setup, "DEFAULT_PLAN", str(box.root / "backup-decided.yaml"))
    monkeypatch.setattr(setup, "STATE", box.exports.parent)
    monkeypatch.setattr(setup, "HOME", str(box.home))
    monkeypatch.setattr(setup, "drives", lambda: [setup.Drive(box.root, "U1", "Test drive")])

    def choices(*, explain: bool = False) -> object:
        return setup.drives()

    monkeypatch.setattr(importlib.import_module("kopia_drives"), "drives", choices)
    monkeypatch.setattr(sys.stdin, "isatty", lambda: True)
    monkeypatch.setattr(sys.stdout, "isatty", lambda: True)
    return setup


def answers(monkeypatch: pytest.MonkeyPatch, folder: str, confirm: str = "y", *more: str, plan: str = "") -> None:
    replies = iter(("1", folder, confirm, *more))

    def reply(prompt: str) -> str:
        if "plan" in prompt.lower():
            assert plan, "unexpected plan prompt"
            return plan
        return next(replies)

    monkeypatch.setattr("builtins.input", reply)


def test_exclusion_preview_keeps_all_rules_in_a_private_report(
    wizard: ModuleType, capsys: pytest.CaptureFixture[str]
) -> None:
    wizard.preview_exclusions("/plan.yaml", {"/z": {"*.tmp"}, "/b": {"cache", "build"}, "/a": {"*.log"}})
    output = capsys.readouterr().out
    report = Path(output.splitlines()[-1].removeprefix("Full list: "))
    assert report.parent == Path("/tmp") and report.name.startswith("kopia-exclusions-")
    try:
        assert report.stat().st_mode & 0o077 == 0
        content = report.read_text()
        assert "/plan.yaml" in content
        assert content.splitlines()[-3:] == [
            "  '/a': '*.log'",
            "  '/b': 'build', 'cache'",
            "  '/z': '*.tmp'",
        ]
        assert "Planned exclusions: 4 rules" in output
        assert all(repr(path) not in output for path in ("/a", "/b", "/z"))
    finally:
        report.unlink(missing_ok=True)


def test_checked_in_example_reaches_drive_selection(
    wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    monkeypatch.setattr(sys.stdout, "isatty", lambda: True)
    monkeypatch.setenv("TERM", "xterm")
    monkeypatch.delenv("NO_COLOR", raising=False)

    def unclassified(_plan: object) -> list[str]:
        return ["one", "two"]

    monkeypatch.setattr(wizard, "undecided", unclassified)
    source = box.home / "Projects/app-configs/README.md"
    source.parent.mkdir(parents=True)
    source.write_text("Disposable example")
    box.plan.write_bytes(SCRIPT.with_name("example-plan.yaml").read_bytes())
    choices: list[str] = []

    def cancel(prompt: str) -> str:
        choices.append(prompt)
        return "0"

    monkeypatch.setattr("builtins.input", cancel)
    assert not wizard.setup()
    assert len(choices) == 1 and "drive" in choices[0].lower()
    assert choices[0].startswith("\033[1;34m") and choices[0].endswith("\033[0m")
    display = capsys.readouterr().out
    assert f"\033[2m{box.root}\033[0m" in display
    assert "\033[33m2 unclassified paths\033[0m are outside the backup selection." in display
    assert "mise run backup:list" in display and "\033[32m" not in display
    code, output = box.run("list")
    assert code == 0 and f"PRESENT  {source}" in output, output
    assert "\033" not in output


def test_discover_only_one_decided_plan(wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    box.settings.unlink()
    monkeypatch.delenv("PLAN", raising=False)
    folder = box.root / "plans"
    folder.mkdir(mode=0o700)
    monkeypatch.setattr(wizard, "DEFAULT_PLAN", str(folder / "backup-decided.yaml"))
    (folder / "backup-inventory.yaml").write_text("unrelated")
    selected = folder / "backup-decided-2026.yaml"
    selected.write_bytes(box.plan.read_bytes())
    selected.chmod(0o600)
    monkeypatch.setattr(wizard, "choose_drive", lambda: None)
    choices = iter(("y",))
    prompts: list[str] = []

    def select(prompt: str) -> str:
        prompts.append(prompt)
        return next(choices)

    monkeypatch.setattr("builtins.input", select)
    assert not wizard.setup()
    assert len(prompts) == 1 and "autodetected plan" in prompts[0]
    assert os.environ["PLAN"] == str(selected)
    monkeypatch.delenv("PLAN")

    choices = iter(("n", str(box.plan)))
    assert not wizard.setup()
    assert os.environ["PLAN"] == str(box.plan)
    monkeypatch.delenv("PLAN")

    choices = iter(("", ""))
    assert not wizard.setup()
    assert "PLAN" not in os.environ and not box.settings.exists()

    (folder / "backup-decided.yaml").write_text("wrong choice")
    choices = iter(("3", "1"))
    prompts.clear()
    assert not wizard.setup()
    assert len(prompts) == 2 and os.environ["PLAN"] == str(selected)
    assert not box.settings.exists()


@pytest.mark.parametrize("name", [".qmd", "nixos-config"])
def test_selected_project_cannot_match_a_parent_rule(
    wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch, name: str
) -> None:
    (box.home / "Projects" / name).mkdir(parents=True)
    original = box.plan.read_text().replace("~/repo", f"~/Projects/{name}")
    box.plan.write_text(original + f'exclusion_lists: [{{source: "~/Projects", patterns: ["/{name}"]}}]\n')
    monkeypatch.setattr(wizard, "choose_drive", lambda: pytest.fail("unresolved selection conflict"))
    with pytest.raises(SystemExit) as stopped:
        wizard.setup()
    assert stopped.value.code == 2 and box.run("list")[0] == 2


def test_missing_plan_stops_before_drive_selection(
    wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch
) -> None:
    original = box.settings.read_bytes()
    monkeypatch.setattr(wizard, "choose_drive", lambda: pytest.fail("selected drive before validating the plan"))
    box.plan.rename(box.root / "backup-decided.yaml")
    answers(monkeypatch, "new")
    with pytest.raises(SystemExit) as stopped:
        wizard.setup()
    assert stopped.value.code == 2 and box.settings.read_bytes() == original


@pytest.mark.parametrize("skip", [False, True])
def test_no_write_on_cancel_or_drive_swap(
    wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str], *, skip: bool
) -> None:
    monkeypatch.setattr(sys.stdout, "isatty", lambda: True)
    box.settings.unlink()
    box.plan.write_text(box.plan.read_text() + "exclusion_lists: [{source: all sources, patterns: [cache]}]\n")
    answers(monkeypatch, "new", "", plan=str(box.plan))
    assert not wizard.setup(skip=skip)
    assert not box.settings.exists() and not (box.root / "new").exists()

    report = capsys.readouterr().out.split("Full list: ")[1].splitlines()[0]
    assert not Path(report).exists()

    def swapped(prompt: str) -> str:
        if "plan" in prompt.lower():
            return ""
        if "y/N" in prompt:
            monkeypatch.setenv("DISK", "U2")
            return "y"
        return "1" if "drive" in prompt.lower() else "new"

    monkeypatch.setattr("builtins.input", swapped)
    with pytest.raises(SystemExit):
        wizard.setup()
    assert not box.settings.exists() and not (box.root / "new").exists()


def test_setup_refuses_unrelated_folders_and_links(
    wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch
) -> None:
    original = box.settings.read_bytes()
    (box.root / "link").symlink_to(box.home)
    for folder in ("../outside", "link", "home", "kopia-captures"):
        answers(monkeypatch, folder, "valid", "n")
        assert not wizard.setup()
        assert not (box.root / "valid").exists()
    assert original == box.settings.read_bytes()


@pytest.mark.parametrize("skip", [False, True])
def test_setup_creates_then_reconnects_and_keeps_settings_on_error(
    wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str], *, skip: bool
) -> None:
    monkeypatch.setattr(sys.stdout, "isatty", lambda: True)
    box.settings.unlink()
    commands: list[str] = []
    repo = box.root / "T7 backup"
    monkeypatch.setattr(sys.stderr, "isatty", lambda: False)
    monkeypatch.setenv("TERM", "xterm")

    def run(*args: str) -> bool:
        commands.append(args[2])
        assert ("--log-level=warning" in args) == (args[2] == "set" and sys.stderr.isatty())
        if args[2] == "create":
            (repo / "kopia.repository.f").write_text("fixture")
        return len(commands) < 4

    def status(*args: str) -> dict[str, object]:
        if args[1] == "policy":
            return {
                "retention": {"keepLatest": 100000},
                "compression": {"compressorName": "zstd"},
                "files": {"ignoreCacheDirs": False},
            }
        return {
            "uniqueIDHex": "abcd",
            "contentFormat": {"encryption": "AES256-GCM-HMAC-SHA256"},
            "storage": {"type": "filesystem", "config": {"path": str(wizard.PINNED)}},
        }

    monkeypatch.setattr(wizard, "succeeds", run)
    monkeypatch.setattr(wizard, "output_json", status)
    alternate = box.home / "alternate plan.yaml"
    box.plan.rename(alternate)
    answers(monkeypatch, repo.name, plan="~/alternate plan.yaml")
    assert wizard.setup(skip=skip)
    option = " -- --estimate=skip" if skip else ""
    assert f"Next: mise run backup:run{option}\nOptional: mise run backup:list" in capsys.readouterr().out
    first = box.settings.read_bytes()
    assert b"skip" not in first and b"ESTIMATE" not in first
    assert wizard.load_settings()["PLAN"] == str(alternate)
    monkeypatch.delenv("PLAN")
    assert wizard.load_settings()["REPO_FOLDER"] == repo.name
    assert b"made-up" not in first and box.settings.stat().st_mode & 0o777 == 0o600
    monkeypatch.setattr(sys.stderr, "isatty", lambda: True)
    answers(monkeypatch, "")
    with pytest.raises(SystemExit):
        wizard.setup()
    failed = capsys.readouterr()
    assert "Kopia could not save the policy" in failed.err
    assert "Exclusions are in place" not in failed.out and "Setup complete" not in failed.out
    assert commands == ["create", "set", "connect", "set"]
    assert len(list(box.root.glob("kopia-*/"))) == 1
    assert box.settings.read_bytes() == first

    # A stale rule must stop setup before even the global policy changes.
    monkeypatch.setenv("IGNORE", '["*.kdbx"]')

    def connect_only(*args: str) -> bool:
        assert args[2] == "connect", "unexpected policy write"
        return True

    monkeypatch.setattr(wizard, "succeeds", connect_only)
    answers(monkeypatch, "")
    with pytest.raises(SystemExit) as stopped:
        wizard.setup()
    assert stopped.value.code == 2 and box.settings.read_bytes() == first


def test_system_access_failure_precedes_source_scans(
    wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch, capsys: pytest.CaptureFixture[str]
) -> None:
    source = box.root / "system"
    source.mkdir()
    box.plan.write_text(
        box.plan.read_text().replace(
            "system_needs_root: []", f'system_needs_root: [{{path: "{source}", backup-status: true}}]'
        )
    )
    sudo = box.root / "bin/sudo"
    sudo.write_text('#!/bin/sh\necho "denied $1" >&2\nexit 1\n')
    sudo.chmod(0o755)
    original = box.settings.read_bytes()
    monkeypatch.setattr(sys.stdout, "isatty", lambda: True)
    answers(monkeypatch, "new")
    with pytest.raises(SystemExit) as stopped:
        wizard.setup(skip=True)
    assert stopped.value.code == 2
    display = capsys.readouterr()
    assert "Administrator access required" in display.out and "Linux login password" not in display.out
    assert "Scanning" not in display.out
    assert "Could not measure system files" in display.err
    assert box.settings.read_bytes() == original and not (box.root / "new").exists()
    for args in (("check",), ("run", "--estimate=skip")):
        code, text = box.run(*args)
        assert code == 2 and "denied du" in text and "Could not measure system files" in text, text
        assert "Git dependency check passed" not in text and "Scanning" not in text
    assert not box.snapshots() and not box.exports.exists()


def test_estimate_tracks_a_single_busy_source_and_clears_before_failure(
    wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch
) -> None:
    import io
    import threading
    from collections.abc import Iterator

    safety = importlib.import_module("kopia_safety")
    space = importlib.import_module("kopia_space")
    refreshed = threading.Event()

    class Terminal(io.StringIO):
        def isatty(self) -> bool:
            return True

        def write(self, value: str, /) -> int:
            written = super().write(value)
            if self.getvalue().count("Scanning · 0/1") >= 2:
                refreshed.set()
            return written

    terminal = Terminal()
    monkeypatch.setenv("TERM", "xterm")
    monkeypatch.setenv("NO_COLOR", "1")
    monkeypatch.setattr(sys, "stdout", terminal)
    monkeypatch.setattr(sys, "stderr", terminal)
    plan = SimpleNamespace(paths=[str(box.home / "repo")], raw={}, system=[], volumes=[], content=b"")
    calls: list[str] = []

    def scan(source: str, errors: list[OSError], rules: object) -> Iterator[tuple[str, os.stat_result]]:
        calls.append(source)
        yield source, os.stat(source)
        if len(calls) == 1:
            assert refreshed.wait(timeout=5)
        else:
            safety.stop("test failure")

    monkeypatch.setattr(importlib.import_module("kopia_inventory"), "source_entries", scan)
    space.estimate(plan, box.root, "test", system_bytes=0)
    text = terminal.getvalue()
    assert calls == plan.paths and text.count("Scanning · 0/1") >= 2, text
    assert "1 entry" in text and "sources complete" not in text
    assert text.index("Scanned 1 source") < text.index("Estimating local exports")
    terminal.seek(0)
    terminal.truncate()
    with pytest.raises(SystemExit):
        space.estimate(plan, box.root, "test", system_bytes=0)
    text = terminal.getvalue()
    assert "\rSTOPPED: test failure" in text and "Scanned 1 source" not in text, text
    assert "\033" not in text


def test_replaced_repository_before_confirmation(wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch) -> None:
    box.repository()
    original = box.settings.read_bytes()
    replies = iter(("1", "copy", "y"))

    def swap(prompt: str) -> str:
        if "y/N" in prompt:
            (box.root / "copy").rename(box.root / "original")
            box.repository()
        return next(replies)

    monkeypatch.setattr("builtins.input", swap)
    with pytest.raises(SystemExit):
        wizard.setup()
    assert box.settings.read_bytes() == original and not list(box.root.glob("kopia-*/repository.config"))


@pytest.mark.parametrize("swap_at", ["create", "final status"])
def test_setup_rejects_replacement_after_pinning(
    wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch, swap_at: str
) -> None:
    original = box.settings.read_bytes()
    repo = box.root / "new"
    policies: list[object] = []

    def swap() -> None:
        repo.rename(box.root / "moved")
        repo.mkdir()
        (repo / "kopia.repository.f").write_text("replacement")

    def create(*args: str) -> bool:
        assert args[2] == "create"
        (wizard.PINNED / "kopia.repository.f").write_text("created")
        if swap_at == "create":
            swap()
        return True

    def status(path: object, expected: str, *, show: bool = False) -> str:
        if not show and swap_at == "final status":
            swap()
        return "abcd"

    monkeypatch.setattr(wizard, "succeeds", create)
    monkeypatch.setattr(wizard, "check_connection", status)
    monkeypatch.setattr(wizard, "configure_policy", policies.append)
    answers(monkeypatch, repo.name)
    with pytest.raises(SystemExit) as stopped:
        wizard.setup()
    assert stopped.value.code == 2
    assert (repo / "kopia.repository.f").read_text() == "replacement"
    assert len(policies) == (0 if swap_at == "create" else 1)
    assert box.settings.read_bytes() == original


@pytest.mark.parametrize("name", ["plan$test", "plan$HOME", "plan`test", "plan\ntest"])
def test_unreadable_generated_settings_stop_before_creation(
    wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch, name: str
) -> None:
    box.settings.unlink()
    plan = box.plan.rename(box.root / name)
    monkeypatch.setenv("PLAN", str(plan))
    answers(monkeypatch, "new")
    with pytest.raises(SystemExit) as stopped:
        wizard.setup()
    assert stopped.value.code == 2
    assert not (box.root / "new").exists() and not box.settings.exists()


@pytest.mark.parametrize("failure", ["settings", "cleanup"])
def test_setup_cleanup_cannot_hide_original_failure(
    capsys: pytest.CaptureFixture[str], wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch, failure: str
) -> None:
    box.settings.unlink()

    def create(*args: str) -> bool:
        if failure == "settings":
            box.settings.mkdir()
        raise OSError("creation interrupted")

    def cleanup(profile: object) -> None:
        raise PermissionError(13, "cleanup refused")

    if failure == "cleanup":
        monkeypatch.setattr(wizard.tempfile.TemporaryDirectory, "cleanup", cleanup)
    monkeypatch.setattr(sys.stdout, "isatty", lambda: True)  # capsys replaces the wizard fixture's stream
    monkeypatch.setattr(wizard, "succeeds", create)
    answers(monkeypatch, "new", plan=str(box.plan))
    with pytest.raises(OSError, match="creation interrupted"):
        wizard.setup()
    diagnostic = "regular settings file" if failure == "settings" else "cleanup refused"
    assert diagnostic in capsys.readouterr().err
    assert len(list(box.root.glob("kopia-*/"))) == 1


def test_displaced_mount_never_redirects_a_child_write(
    wizard: ModuleType, box: Box, monkeypatch: pytest.MonkeyPatch
) -> None:
    safety = importlib.import_module("kopia_safety")
    space = importlib.import_module("kopia_space")

    def retained(path: str) -> None:
        assert path == "kopia"

    monkeypatch.setattr(space, "check_retention", retained)
    disk = box.root / "disk"
    disk.mkdir()
    monkeypatch.setenv("MOUNT", str(disk))
    monkeypatch.setenv("DISK_UUID", "U1")
    moved = box.root / "displaced"
    with wizard.locked_folder(disk, wizard.fcntl.LOCK_EX) as mount:
        with safety.pin_repository(mount, "new", create=True):
            pinned = wizard.PINNED
            (pinned / "kopia.repository.f").write_text("fixture")
            budget = space.Capture(disk / "new")
            budget.margin = space.reserve(1)
            child = box.root / "bin/kopia"
            child.write_text(f"#!/bin/sh\nmv '{disk}' '{moved}'\nmkdir -p '{disk}/new'\necho data > {pinned}/data\n")
            with pytest.raises(SystemExit):
                space.monitored_snapshot(budget, "kopia")
            assert (moved / "new/data").read_text() == "data\n"
            assert not list((disk / "new").iterdir())
    assert not os.path.exists(pinned)


def test_skip_still_budgets_exports_and_reserve(box: Box, wizard: ModuleType, monkeypatch: pytest.MonkeyPatch) -> None:
    space = importlib.import_module("kopia_space")
    gib = 1 << 30
    source = box.home / "repo"
    with (source / "large").open("wb") as file:
        file.truncate(99 * gib)
    plan = SimpleNamespace(paths=[str(source)], raw={}, system=[], volumes=[], content=b"")
    cache = source / "cache"
    cache.mkdir()
    with (cache / "ignored").open("wb") as file:
        file.truncate(200 * gib)
    plan.raw = {"exclude": [{"path": str(cache)}]}
    disk = SimpleNamespace(free=7 * gib)
    local = SimpleNamespace(free=4 * gib)

    def usage(path: Path) -> SimpleNamespace:
        return disk if path == box.root else local

    def exports(plan: object) -> int:
        return gib // 2

    monkeypatch.setattr(space, "export_estimate", exports)
    monkeypatch.setattr(space.shutil, "disk_usage", usage)
    space.estimate(plan, box.root, "test", system_bytes=gib // 2, skip=True)
    with pytest.raises(SystemExit):
        space.estimate(plan, box.root, "test", system_bytes=gib // 2)
    disk.free = 6 * gib - 1
    with pytest.raises(SystemExit):
        space.estimate(plan, box.root, "test", system_bytes=gib // 2, skip=True)
    disk.free = 7 * gib
    local.free = 3 * gib - 1
    with pytest.raises(SystemExit):
        space.estimate(plan, box.root, "test", system_bytes=gib // 2, skip=True)


def test_skip_is_one_run_only_and_still_validates_coverage(box: Box) -> None:
    original = box.settings.read_bytes()
    nested = box.home / "a/sub"
    nested.mkdir()
    ignore = nested / ".kopiaignore"
    ignore.write_text("*.kdbx")
    code, text = box.run("run", "--estimate=skip")
    assert code == 2 and "Unexpected exclusion rules" in text and not box.snapshots()
    ignore.unlink()
    code, text = box.run("run", "--estimate=skip", DROP="exports")
    assert code == 1 and "Backup incomplete" in text and "Full capacity estimate skipped" in text, text
    assert text.count("Backup drive:") == 1 and " free · 2.0 GiB reserve" in text
    assert "Local exports: ~" in text and " free locally" in text
    assert "Capturing 3 sources" in text and "2 selected paths + 1 export bundle" in text
    assert "Preparing exports" not in text and "sources complete" not in text
    assert not list((box.root / "kopia-captures").glob("*.json"))
    assert box.settings.read_bytes() == original
    code, text = box.run("run")
    assert code == 0 and "Required space" in text and "Full capacity estimate skipped" not in text, text
