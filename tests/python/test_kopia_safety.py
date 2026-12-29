"""Backup selections must not bypass exclusions or silently skip a SQLite root."""

import sys

import pytest
from kopia_box import PLAN, Box

pytestmark = pytest.mark.skipif(sys.platform != "linux", reason="the script needs findmnt")


def test_sqlite_root_link_cannot_turn_a_populated_scan_into_zero_exports(box: Box) -> None:
    link = box.root / "linked"
    link.symlink_to(box.home / "a")
    box.settings.write_text(box.settings.read_text().replace(f"SQLITE_DIRS={box.home}", f"SQLITE_DIRS={link}/"))
    code, output = box.run()
    assert code == 2 and str(link) in output and not box.snapshots(), output
    box.settings.write_text(box.settings.read_text().replace(str(link), str(box.home / "a")))
    code, output = box.run()
    assert code == 0 and box.value(box.exports / "sqlite/home/a/b.db") == 1, output


def test_exclusion_lists_also_apply_to_separately_selected_files(box: Box) -> None:
    file = box.home / "report.tmp"
    file.write_text("excluded")
    plan = (
        PLAN.replace('"~/repo"', '"~/report.tmp"') + 'exclusion_lists: [{source: all sources, patterns: ["*.tmp"]}]\n'
    )
    box.plan.write_text(plan)
    code, output = box.run(IGNORE='["*.tmp"]')
    assert code == 2 and str(file) in output and not box.snapshots(), output
    file.rename(box.home / "report.txt")
    box.plan.write_text(plan.replace("report.tmp", "report.txt"))
    code, output = box.run(IGNORE='["*.tmp"]')
    assert code == 0 and str(box.home / "report.txt") in box.snapshots(), output
