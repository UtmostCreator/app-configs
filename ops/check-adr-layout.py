"""Check that every decision record has the parts its format requires.

Version 1 (up to ADR-0089): counts how many records need, have and miss each
part. Version 2 (`format: 2`, every newer record): prints one line per problem.
OK means that the parts are there and agree. It says nothing about whether the
decision is good, built or tested. Exits 1 on any problem.
Template: docs/architecture/decisions/adr-template.md.
"""

from pathlib import Path
import re
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
from adr_records import DOMAINS, FOLDER, LAST_VERSION_1, PLATFORMS, STATUSES, STATUSES_1, load  # noqa: E402

DECISION_KEYS = [
    "adr", "title", "status", "date", "platforms", "domain", "areas", "permits", "forbids",
    "amends", "supersedes", "superseded_by", "related",
]
DOCUMENTATION_KEYS = ["schema_version", "id", "kind", "status", "summary", "approval_ref", "summary_by"]
# A version 1 record with one of these statuses still has something to decide.
UNDECIDED = {"proposed", "partly-decided", "trial"}
# What version 2 needs. Everything else is written only when it applies.
SECTIONS = ["Decision", "Context and decision drivers", "Options and rationale", "Consequences"]
KEEP = {"index.md", "adr-template.md"}


def parts(record):
    """Version 1: {part: True, False or None}. None means the part does not apply."""
    front, body = record.front, record.body
    head = body.split("\n## ")[0]
    sections = re.findall(r"^## (.+)$", body, re.M)
    status, date = record.value("status"), record.value("date")
    line = re.search(r"^Status: ([a-z-]+).*· Date: *(\S+)", body, re.M)
    history = status in {"superseded", "rejected"}

    def section(pattern):
        return None if history else any(re.match(pattern, name) for name in sections)

    def answer(pattern):
        return None if history else bool(re.search(pattern, head, re.M))

    return {
        "Front matter: decision fields": all(re.search(rf"^{key}: ", front, re.M) for key in DECISION_KEYS),
        "Front matter: documentation fields": all(re.search(rf"^ +{key}: ", front, re.M) for key in DOCUMENTATION_KEYS),
        "Title line": record.heading_number == record.value("adr").zfill(4) and record.title == record.value("title"),
        "Status line": bool(line) and line.groups() == (status, date),
        "Answer first: decision or proposal": answer(r"^\*\*(Decision|Proposal)\b"),
        "Answer first: why": answer(r"^\*\*Why\b"),
        "Answer first: still open": answer(r"^\*\*Still open\b"),
        "Section: decision": section(r"(Proposed )?[Dd]ecision\b"),
        "Section: consequences and rollback": section(r"Consequences\b"),
        "Section: open decisions": section(r"Open decisions\b") if status in UNDECIDED else None,
    }


def is_date(text):
    return bool(re.fullmatch(r"\d{4}-\d{2}-\d{2}", text))


def reference_problem(record, reference):
    """Why an approval reference leads nowhere, or None. It is a link, or a path below the repo or the record."""
    if reference.startswith("https://"):
        return None
    name, _, anchor = reference.partition("#")
    path = (record.path.parent / name) if name else record.path
    if not path.is_file():
        return f'"{reference}" names no file; example: ../../work/active/T-0001-name/ticket.md#owner-decision'
    headings = re.findall(r"^#+ (.+)$", path.read_text(encoding="utf-8"), re.M)
    slugs = {re.sub(r"[^\w\- ]", "", heading.strip().lower()).replace(" ", "-") for heading in headings}
    if anchor and anchor not in slugs:
        return f'"{reference}" names no heading in {path.name}'
    return None


def version_2_problems(record):
    """One text per broken rule."""
    status, sections = record.value("status"), record.sections()
    if not is_date(record.value("date")):
        yield 'date is not valid; example: 2026-03-01'
    if record.value("status", "  ") or record.value("approval_ref", "    ") or re.search(r"^Status:", record.body, re.M):
        yield "the status belongs in the `status` field only; remove the copy"
    if record.value("areas"):
        yield "use `tags`, not `areas`"
    if not record.summary:
        yield "documentation.summary is empty; write the answer in one line"

    platforms = record.items("platforms")
    if "cross" in platforms and set(platforms) - {"cross", "windows"}:
        yield "`cross` already means every platform; only `windows` may stand beside it"

    for name in SECTIONS:
        if name not in sections:
            yield f'section "{name}" is missing'
    for name, text in sections.items():
        if not re.sub(r"<!--.*?-->", "", text, flags=re.S).strip():
            yield f'section "{name}" is empty; fill it in or remove it'
    prose = re.sub(r"```.*?```|`[^`\n]*`", "", record.body, flags=re.S)
    if "<!--" in prose:
        yield "an instruction comment from the template is left in the text"
    leftover = re.search(r"<(?!https?:|/?(?:br|kbd|sub|sup)\b)[A-Za-z][^>]*>", re.sub(r"<!--.*?-->", "", prose, flags=re.S))
    if leftover:
        yield f"a blank from the template is left in the text: {' '.join(leftover[0].split())}"

    proposed_text = sections.get("Decision", "").strip().startswith("Proposed:")
    if status == "proposed" and "Decision" in sections and not proposed_text:
        yield 'a proposed decision must start with "Proposed:"'
    if status == "accepted" and proposed_text:
        yield 'an accepted decision may not start with "Proposed:"'

    reference = record.value("ref", "  ")
    if status in {"accepted", "rejected"}:
        if not is_date(record.value("decided_on")):
            yield f"{status} needs decided_on, the day of the decision"
        if not record.value("by", "  ") or reference in {"", "unknown"}:
            yield f"{status} needs approval.by and approval.ref, a link to the exact words; without them keep it proposed"
    if status == "proposed" and (record.value("decided_on") or reference):
        yield "a proposed record has no decided_on or approval yet"
    if status == "retired" and not (is_date(record.value("retired_on")) and record.value("retirement_ref")):
        yield "retired needs retired_on and retirement_ref"


def field_problems(record, by_number):
    """Both versions: the values of the fields, and the records they name."""
    status, platforms = record.value("status"), record.items("platforms")
    allowed = STATUSES if record.version == 2 else STATUSES_1
    if status not in allowed:
        yield f'status "{status}" is not valid; use one of: {", ".join(allowed)}'
    if record.value("adr") != str(int(record.number)) or record.heading_number != record.number:
        yield f"the adr field, the title line and the file name must all say {int(record.number)}"
    if not platforms or set(platforms) - PLATFORMS:
        yield f'platforms {platforms} is not valid; use: {", ".join(sorted(PLATFORMS))}'
    if status == "superseded" and not record.items("superseded_by"):
        yield "superseded needs superseded_by"
    # by_number has plain numbers only, so "010" and words are refused too.
    for key in ("amends", "supersedes", "superseded_by"):
        for item in record.items(key):
            if item not in by_number:
                yield f'{key} names "{item}", which is no record'
            elif key == "amends" and f"ADR-{record.number}" not in by_number[item].text:
                yield f"amends {item}, but ADR {item} never mentions ADR-{record.number}"
    if int(record.number) > 19 and "windows" in platforms and "19" not in record.items("amends") + record.items("related"):
        yield "windows needs ADR 19 in amends or related"
    formats = {"areas": r"[\w.-]+", "permits": r"[\w.-]+", "forbids": r"[\w.-]+", "related": r"T-\d+|[1-9]\d*"}
    for key, pattern in formats.items():
        for item in record.items(key):
            if not re.fullmatch(pattern, item, re.ASCII):
                yield f'{key} item "{item}" has a bad format'


def shared_problems(record, by_number):
    """Rules for both versions."""
    if record.value("format") not in {"", "2"}:
        yield f'format "{record.value("format")}" is not valid; use 2'
    if record.version == 1 and int(record.number) > LAST_VERSION_1:
        yield "a new record needs `format: 2`; copy adr-template.md"
    if record.value("domain") not in DOMAINS:
        yield f'domain "{record.value("domain")}" is not valid; use one of: {", ".join(DOMAINS)}'
    for reference in (record.value("ref", "  "), record.value("approval_ref", "    "), record.value("retirement_ref")):
        if reference not in {"", "unknown"} and (problem := reference_problem(record, reference)):
            yield f"approval reference {problem}"
    # Old `decided` records may lack a link to the words; every other permission needs one.
    if record.version == 2:
        approved = record.value("status") not in {"proposed", "rejected"}
    else:
        approved = record.value("status") == "decided" or record.value("approval_ref", "    ") not in {"", "unknown"}
    if record.items("permits") and not approved:
        yield "`permits` is only for what the owner approved; move the words to `tags` (version 1: `areas`)"
    # The older record changes only once the newer one is approved, and then both say so.
    for item in record.items("supersedes"):
        older = by_number.get(item)
        linked = older and str(int(record.number)) in older.items("superseded_by")
        if record.version == 2 and record.value("status") == "proposed":
            if linked:
                yield f"ADR {item} is marked as replaced by this record, which is only proposed"
        elif older and not linked:
            yield f"supersedes {item}, but ADR {item} does not list it in superseded_by"
    for item in record.items("superseded_by"):
        newer = by_number.get(item)
        if newer and str(int(record.number)) not in newer.items("supersedes"):
            yield f"superseded_by {item}, but ADR {item} does not list it in supersedes"
    seen, queue = set(), record.items("supersedes")
    while queue:
        item = queue.pop()
        if item == str(int(record.number)):
            yield "supersedes itself through a circle of records"
            break
        if item not in seen and item in by_number:
            seen.add(item)
            queue += by_number[item].items("supersedes")


def main():
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent
    records = load(root)
    if not records:
        sys.exit("FAIL  adr-layout  no decision records found")
    by_number = {}
    problems = {record.path.name: [] for record in records}
    for record in records:
        number = str(int(record.number))
        if number in by_number:
            problems[record.path.name].append(f"number {record.number} is also used by {by_number[number].path.name}")
        by_number.setdefault(number, record)
    for record in records:
        problems[record.path.name] += field_problems(record, by_number)
        problems[record.path.name] += shared_problems(record, by_number)
        if record.version == 2:
            problems[record.path.name] += version_2_problems(record)

    old = {record.number: parts(record) for record in records if record.version == 1}
    if old:
        print("need  have  miss  not needed  part")
        for name in next(iter(old.values())):
            applies = {number: found[name] for number, found in old.items() if found[name] is not None}
            missing = [number for number, found in applies.items() if not found]
            note = f"  missing: {' '.join(missing)}" if missing else ""
            counts = f"{len(applies):4}  {len(applies) - len(missing):4}  {len(missing):4}  {len(old) - len(applies):10}"
            print(f"{counts}  {name}{note}")

    for name, found in problems.items():
        for problem in found:
            print(f"FAIL  {name}  {problem}")
    known = KEEP | set(problems)
    stray = sorted(path.name for path in (root / FOLDER).glob("*.md") if path.name not in known)
    for name in stray:
        print(f"FAIL  {name}  is not a decision record; if it is yours, keep a copy outside the repo and then move it away")

    incomplete = {number for number, found in old.items() if False in found.values()}
    incomplete |= {name[:4] for name, found in problems.items() if found}
    failed = incomplete or stray
    print(f"{'FAIL' if failed else 'OK'}  adr-layout  {len(records) - len(incomplete)} of {len(records)} records are complete")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
