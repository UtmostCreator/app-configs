"""Read decision records. Shared by ops/check-adr-layout.py and ops/adr-index.py."""

from pathlib import Path
import re

FOLDER = "docs/architecture/decisions"
# Records up to this number may keep version 1. Every newer one is version 2.
LAST_VERSION_1 = 89

DOMAINS = {
    "governance": "What does this repo cover, who owns what, and which rules hold?",
    "provisioning": "How is a machine installed, set up and configured?",
    "desktop": "What does the desktop use, and why? The full Niri component list and its open gaps are in the "
    "[Niri desktop register](../../platforms/nixos/niri-desktop-register.md).",
    "developer-tools": "What do I type in, edit with and build with?",
    "applications": "Which app do I use for this job?",
    "security": "What is trusted, what stays private and where do secrets live?",
    "storage": "How are disks and home folders laid out, encrypted and cleaned?",
    "recovery": "How do I get back to a working state? ADR-0033 chose the backup tools; ADR-0086 says how to use Kopia.",
    "operations": "How do I update and check a machine, why is it slow, and what protects it?",
    "networking": "How do machines reach each other?",
}
PLATFORMS = {"linux", "nixos", "macos", "wsl", "windows", "cross"}
STATUSES = ["proposed", "accepted", "rejected", "superseded", "retired"]
STATUSES_1 = ["decided", "decided-unverified", "partly-decided", "proposed", "trial", "superseded", "rejected"]


class Record:
    def __init__(self, path):
        self.path = path
        self.number = path.name[:4]
        self.text = path.read_text(encoding="utf-8")
        match = re.match(r"---\n(.*?)\n---\n(.*)", self.text, re.S)
        self.front, self.body = match.groups() if match else ("", self.text)
        self.version = 2 if self.value("format") == "2" else 1
        heading = re.search(r"^# ADR-(\d{4}): (.+)$", self.body, re.M)
        self.heading_number, self.title = (heading[1], heading[2].strip()) if heading else ("", "")

    def value(self, key, indent=""):
        """One plain value. indent="  " reads a field below `documentation` or `approval`."""
        found = re.search(rf"^{indent}{key}:[ \t]*(.*)$", self.front, re.M)
        text = found[1].strip() if found else ""
        if text[:1] in {'"', "'"}:
            return text[1:].split(text[0])[0]
        return re.sub(r"\s+#.*", "", text)

    def items(self, key):
        return [item.strip() for item in self.value(key).strip("[]").split(",") if item.strip()]

    @property
    def summary(self):
        return self.value("summary", "  ")

    def sections(self):
        """{heading: text} for every second-level heading."""
        parts = re.split(r"^## (.+)$", self.body, flags=re.M)
        return dict(zip(map(str.strip, parts[1::2]), parts[2::2]))


def load(root):
    return [Record(path) for path in sorted((Path(root) / FOLDER).glob("[0-9]*.md"))]
