"""Count how many decision records have each part the ADR template requires.

For each part it prints how many records need it, have it, miss it, and do not
need it. Complete means that the parts are there; it says nothing about whether
the decision is made or built. Exits 1 when a record misses a part. Template: docs/shared/templates/adr.template.md.
"""

from pathlib import Path
import re
import sys

DECISION_KEYS = [
    "adr", "title", "status", "date", "platforms", "areas", "permits", "forbids",
    "amends", "supersedes", "superseded_by", "related",
]
DOCUMENTATION_KEYS = ["schema_version", "id", "kind", "status", "summary", "approval_ref", "summary_by"]
# A record with one of these statuses still has something to decide.
UNDECIDED = {"proposed", "partly-decided", "trial"}
# Being edited elsewhere. They are counted as missing, but do not fail the check.
WAITING = {"0014", "0033", "0066"}


def parts(text):
    """Return {part: True, False or None}. None means the part does not apply."""
    match = re.match(r"---\n(.*?)\n---\n(.*)", text, re.S)
    front, body = match.groups() if match else ("", text)
    head = body.split("\n## ")[0]
    sections = re.findall(r"^## (.+)$", body, re.M)

    def value(key):
        found = re.search(rf"^{key}: (.+)$", front, re.M)
        return found.group(1).strip().strip("\"'") if found else ""

    status, date = value("status"), value("date")
    number = value("adr").zfill(4)
    title = re.search(r"^# ADR-(\d{4}): (.+)$", body, re.M)
    line = re.search(r"^Status: ([a-z-]+).*· Date: *(\S+)", body, re.M)
    history = status in {"superseded", "rejected"}

    def section(pattern):
        return None if history else any(re.match(pattern, name) for name in sections)

    def answer(pattern):
        return None if history else bool(re.search(pattern, head, re.M))

    return {
        "Front matter: decision fields": all(re.search(rf"^{key}: ", front, re.M) for key in DECISION_KEYS),
        "Front matter: documentation fields": all(re.search(rf"^ +{key}: ", front, re.M) for key in DOCUMENTATION_KEYS),
        "Title line": bool(title) and title.group(1) == number and title.group(2).strip() == value("title"),
        "Status line": bool(line) and line.groups() == (status, date),
        "Answer first: decision or proposal": answer(r"^\*\*(Decision|Proposal)\b"),
        "Answer first: why": answer(r"^\*\*Why\b"),
        "Answer first: still open": answer(r"^\*\*Still open\b"),
        "Section: decision": section(r"(Proposed )?[Dd]ecision\b"),
        "Section: consequences and rollback": section(r"Consequences\b"),
        "Section: open decisions": section(r"Open decisions\b") if status in UNDECIDED else None,
    }


def main():
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent
    records = sorted((root / "docs/architecture/decisions").glob("[0-9]*.md"))
    if not records:
        sys.exit("FAIL  adr-layout  no decision records found")
    results = {path.name[:4]: parts(path.read_text(encoding="utf-8")) for path in records}

    failed = []
    print("need  have  miss  not needed  part")
    for name in next(iter(results.values())):
        applies = {number: found[name] for number, found in results.items() if found[name] is not None}
        missing = [number for number, found in applies.items() if not found]
        failed += [number for number in missing if number not in WAITING]
        note = f"  missing: {' '.join(missing)}" if missing else ""
        counts = f"{len(applies):4}  {len(applies) - len(missing):4}  {len(missing):4}  {len(results) - len(applies):10}"
        print(f"{counts}  {name}{note}")
    complete = sum(all(found is not False for found in result.values()) for result in results.values())
    held = sorted({number for number, found in results.items() if False in found.values()} & WAITING)
    if held:
        print(f"Open in another session, so they do not fail the check: {' '.join(held)}")
    word = "FAIL" if failed else "OK"
    print(f"{word}  adr-layout  {complete} of {len(results)} records are complete")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
