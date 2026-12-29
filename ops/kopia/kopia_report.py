"""Show capture results separately from verification and recovery."""

import os
import sys

import kopia_common as common
from kopia_common import display_path, fail, failures, safe, styled
from kopia_plan import Plan
from kopia_receipts import Entry
from kopia_space import readable


def changed_source(path: str, changed: list[str], source: common.SourceProgress | None) -> None:
    count = len(changed)
    if source is not None:
        source.changed = count
    affected = changed[1] if changed[0] == path and count > 1 else changed[0]
    first = safe(os.path.relpath(affected, path))
    heading = styled(f"✗ {display_path(path)}", "error", stream=sys.stderr)
    unit = "entry" if count == 1 else "entries"
    fail(
        f"Changes detected during snapshot creation: {safe(path)} "
        f"({count} filesystem entries, first: {safe(affected)}). "
        "Close applications writing to this location and retry.",
        display=f"{heading} — {count} {unit} changed during capture\n  First: {first if first != '.' else display_path(path)}",
    )


def incomplete(captured: int, total: int, failed: dict[str, int]) -> None:
    stream = sys.stderr
    print("\n" + styled("Backup incomplete.", "error", stream=stream), file=stream)
    print(f"Sources captured: {captured}/{total}", file=stream)
    if failed:
        print(f"Failed sources:   {len(failed)}", file=stream)
    if changed := sum(1 for count in failed.values() if count):
        print(f"Changed during capture: {changed} source{'s' if changed != 1 else ''}", file=stream)
    if len(failures) != len(failed):
        print(f"Errors:           {len(failures)}", file=stream)
    for path, changes in failed.items():
        reason = f" — {changes} changed {'entry' if changes == 1 else 'entries'}" if changes else ""
        print(f"  {display_path(path)}{reason}", file=stream)
    # Keep one heading per failure kind. Changed paths already have a count above.
    headings = dict.fromkeys(message.partition(": ")[0].partition(". ")[0] for message in failures)
    for heading in headings:
        if heading != "Changes detected during snapshot creation":
            print(f"  {safe(heading)}", file=stream)
    print("Existing snapshots are retained.", file=stream)
    print(styled("Capture not confirmed.", "warning", stream=stream), file=stream)
    if failed and all(failed.values()) and len(failures) == len(failed):
        print("Close applications writing to these paths and retry.", file=stream)
    else:
        print("Resolve the failures, then retry.", file=stream)
    if common.error_log:
        common.error_log.details()


def report_capture(
    plan: Plan,
    run: str,
    started: float,
    done: list[Entry],
    total: int,
    failed_sources: dict[str, int],
    *,
    confirmed: bool | None,
) -> None:
    if confirmed is None:
        print(styled("Capture confirmation uncertain.", "warning", stream=sys.stderr), file=sys.stderr)
        print("Check run history before retrying:\n  python3 -I ops/kopia/kopia-backup.py runs", file=sys.stderr)
        if common.error_log:
            common.error_log.details()
        return
    if not confirmed and not failures and plan.left_out:
        print(
            f"\n{styled('Partial backup created.', 'warning', stream=sys.stderr)} {len(plan.left_out)} sources omitted by priority filtering.\n"
            f"No complete capture receipt was created. Run: {run}.\n"
            + "\n".join(f"OMITTED  {name}" for name in plan.left_out)
            + "\nRun all priorities for a verifiable backup.",
            file=sys.stderr,
        )
        return
    if not confirmed:
        captured = sum(item["path"] not in failed_sources for item in done)
        incomplete(captured, total, failed_sources)
        return
    print(
        styled("✓ Backup complete", "success") + "\n"
        f"Sources saved: {len(done)}/{total} · Snapshot data: {readable(sum(item['bytes'] for item in done))} · "
        f"Duration: {common.elapsed(started)}\n"
        f"Run: {run}\nFull verification not run.\nNext: mise run backup:verify"
    )
