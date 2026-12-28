"""Check that the lists in the ADR index match the decision records.

Usage: python3 ops/adr-index.py [--write] [--root DIR]

Without an option it only checks. --write replaces the text between the two
"generated" lines in docs/architecture/decisions/index.md. The rows come from
each record's front matter; the State column comes from delivery-state.tsv.
"""

import argparse
from pathlib import Path
import sys

sys.path.insert(0, str(Path(__file__).resolve().parent / "lib"))
from adr_records import DOMAINS, FOLDER, load  # noqa: E402

START = "<!-- generated: python3 ops/adr-index.py --write -->"
END = "<!-- end generated -->"
STATE_FILE = "delivery-state.tsv"
WAITS_FOR_OWNER = {"Needs owner", "Built, needs owner"}
WAITS_FOR_PROOF = {"Built, checks open", "Needs evidence", "In trial"}
# The status says who decided, the state says what exists today. These pairs fit.
BUILD_STATES = {"Built, checks open", "Partly built"}
ALLOWED_STATES = {
    "decided": BUILD_STATES | {"Implemented", "Policy"},
    "decided-unverified": BUILD_STATES | {"Selected, not built"},
    "partly-decided": BUILD_STATES | {"Selected, not built", "Policy"},
    "proposed": {"Built, needs owner", "Needs owner", "Needs evidence"},
    "trial": {"In trial"},
    "accepted": BUILD_STATES | {"Implemented", "Selected, not built", "In trial", "Policy"},
    "superseded": {"Superseded"},
    "retired": {"Retired"},
    "rejected": {"Rejected"},
}


def read_states(path):
    states = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if line and not line.startswith("#"):
            number, _, state = line.partition("\t")
            if number in states:
                sys.exit(f"FAIL  adr-index  {path.name} lists {number} twice")
            states[number] = state
    return states


def render(records, states):
    lines = []
    for domain, question in DOMAINS.items():
        members = [record for record in records if record.value("domain") == domain]
        if not members:
            continue
        lines += [f"### {domain.replace('-', ' ').capitalize()}", "", question, "",
                  "| ID | Decision in one line | Status | State | Date | Platforms |",
                  "|----|----------------------|--------|-------|------|-----------|"]
        for record in members:
            lines.append(
                f"| [{record.number}]({record.path.name}) | **{record.title}.** {record.summary} "
                f"| {record.value('status')} | {states[record.number]} | {record.value('date')} "
                f"| {', '.join(record.items('platforms'))} |")
        lines.append("")

    def view(name, keep):
        found = [f"[{record.number}]({record.path.name})" for record in records if keep(record)]
        return [f"| {name} | {len(found)} | {', '.join(found)} |"] if found else []

    lines += ["### Other ways to look", "", "| View | Count | Records |", "|------|------:|---------|"]
    lines += view("Waiting for the owner", lambda r: states[r.number] in WAITS_FOR_OWNER)
    lines += view("Waiting for a check or trial", lambda r: states[r.number] in WAITS_FOR_PROOF)
    for platform in ["linux", "nixos", "macos", "wsl", "windows"]:
        lines += view(f"Platform: {platform}", lambda r: {platform, "cross"} & set(r.items("platforms"))
                      if platform != "windows" else "windows" in r.items("platforms"))
    for status in sorted({record.value("status") for record in records}):
        lines += view(f"Status: `{status}`", lambda r: r.value("status") == status)
    return "\n".join(lines) + "\n"


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--write", action="store_true", help="update the index")
    parser.add_argument("--root", type=Path, default=Path(__file__).resolve().parent.parent)
    options = parser.parse_args()
    folder = options.root / FOLDER
    records = load(options.root)
    states = read_states(folder / STATE_FILE)
    numbers = {record.number for record in records}
    problems = [f"{number} has no line in {STATE_FILE}" for number in sorted(numbers - set(states))]
    problems += [f"{STATE_FILE} lists {number}, which is no record" for number in sorted(set(states) - numbers)]
    problems += [f"{record.path.name}: domain \"{record.value('domain')}\" is not valid" for record in records
                 if record.value("domain") not in DOMAINS]
    problems += [f"{record.number}: state \"{states[record.number]}\" is not allowed for status "
                 f"\"{record.value('status')}\"" for record in records
                 if record.number in states and states[record.number] not in ALLOWED_STATES.get(record.value("status"), ())]
    index = folder / "index.md"
    text = index.read_text(encoding="utf-8")
    if text.count(START) != 1 or text.count(END) != 1:
        problems.append("index.md needs one start line and one end line for the generated part")
    if problems:
        print("\n".join(f"FAIL  adr-index  {problem}" for problem in problems))
        return 1
    before, rest = text.split(START)
    wanted = f"{before}{START}\n\n{render(records, states)}\n{END}{rest.split(END)[1]}"
    if wanted == text:
        print(f"OK  adr-index  {len(records)} records, up to date")
        return 0
    if options.write:
        index.write_text(wanted, encoding="utf-8")
        print(f"OK  adr-index  index.md updated from {len(records)} records")
        return 0
    print("FAIL  adr-index  index.md does not match the records\n      required: python3 ops/adr-index.py --write")
    return 1


if __name__ == "__main__":
    sys.exit(main())
