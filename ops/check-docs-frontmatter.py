"""Validate project documentation with RestSift and check cross-document references."""

import argparse
import json
from pathlib import Path
import re
import subprocess
import sys


def explain_failure(text):
    """Return one line per problem from a failed RestSift report."""
    try:
        report = json.loads(text)
        lines = []
        for finding in report["findings"]:
            details = finding.get("details") or [{}]
            for detail in details:
                field = detail.get("instance_location", "")
                message = detail.get("message") or finding["message"]
                lines.append(f"{finding['path']}: {field} {message}".replace(":  ", ": "))
        summary = f"RestSift: {report['outcome']}, {len(lines)} problem(s)"
        if report["refusal"]:
            summary += f"; {json.dumps(report['refusal'])}"
        return "\n".join([*lines, summary])
    except (ValueError, KeyError, TypeError, AttributeError):
        return text  # Unknown shape: show everything rather than hide it.


def check_documents():
    # The root README has no block: GitHub shows it as a table above the title.
    roots = [
        "SECURITY.md", "repo-docs", "reference", "scripts/ai",
        "ops/dev-stack/docs", "ops/projects/logging/README.md",
        "home/dot_config/browser/tampermonkey/README.md",
    ]
    # The guidance kit under docs/ai has its own provider-managed file format.
    roots.extend(
        str(path) for path in sorted(Path("docs").iterdir())
        if path.name != "ai" and (path.is_dir() or path.suffix in {".md", ".markdown"})
    )
    result = subprocess.run(
        ["res", "verify", "frontmatter", *roots, "--require",
         "--schema", "docs/frontmatter.schema.json", "--json"],
        stdout=subprocess.PIPE, text=True,
    )
    if result.returncode:
        print(explain_failure(result.stdout), file=sys.stderr)
        return result.returncode
    report = json.loads(result.stdout)
    if report["outcome"] != "valid" or not report["files"] or report["skipped"]:
        sys.exit("RestSift did not verify the entire selection")

    ids = {}
    references = []
    errors = []
    for entry in report["files"]:
        path = Path(entry["path"])
        # RestSift's --unique-key checks top-level fields only.
        header = json.loads(subprocess.check_output(
            ["yq", "--front-matter=extract", "-o=json", ".", str(path)]
        ))
        doc = header["documentation"]
        key = doc["id"]
        if key in ids:
            errors.append(f"{path}: duplicate {key} also in {ids[key]}")
        ids[key] = path
        if path.name == "ticket.md":
            if doc["kind"] != "ticket" or not path.parent.name.startswith(key + "-"):
                errors.append(f"{path}: ticket kind or ID disagrees with directory")
        if path.parent == Path("docs/architecture/decisions") and re.match(r"^[0-9]{4}-", path.name):
            if doc["kind"] != "adr" or key != f"ADR-{path.name[:4]}" or header.get("adr") != int(path.name[:4]):
                errors.append(f"{path}: decision kind or number disagrees with filename")
            if doc["status"] != header.get("status"):
                errors.append(f"{path}: decision statuses disagree")
        for target in doc.get("relations", {}).get("related", []):
            references.append((path, target))

    for path, target in references:
        if target not in ids:
            errors.append(f"{path}: unknown related document {target}")
    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print(f"Checked {len(ids)} documents and {len(references)} related IDs.")
    return 0


if __name__ == "__main__":
    argparse.ArgumentParser(description=__doc__).parse_args()
    try:
        sys.exit(check_documents())
    except (OSError, subprocess.CalledProcessError, ValueError, KeyError) as error:
        sys.exit(f"Front matter check incomplete: {error}")
