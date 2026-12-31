---
documentation:
  schema_version: 1
  id: T-0086
  kind: ticket
  status: proposed
  summary: "Give each command one installer"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0086: Give each command one installer

Status: proposed, P0 (written down only; no work has started)

## Problem

When two tools install the same command, PATH order decides which copy runs, and an old copy can hide an update. The duplicates found on the desktop are [below](#known-duplicates-on-the-desktop). Nothing warns about new ones.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| U12 | P0 | Nothing warns when two tools install the same command, and some packages were installed by hand | The warning exists, and hand-installed packages are declared or removed | [ADR-0078](../../../architecture/decisions/0078-one-owner-per-binary.md) |

## Order of work

1. The owner accepts the rule and the short list of allowed duplicates.
2. Write the failing tests named under [the planned check](#the-planned-check).
3. Add the warning to `ops/audit.sh --live`. It must warn, not fail.
4. Go through the hand-installed packages one by one: declare or remove.

## Known duplicates on the desktop

Moved from ADR-0078 on 2026-12-23. None is on its allowlist.

Found by the live inventory of the linux-desktop host on 2026-11-16, with the imperative elements re-read on 2026-12-22. Each is proposed for removal or a decision; none is applied by ADR-0078. HM wins on PATH for all system copies.

| Item | Where it comes from | Follow-up | Status |
|---|---|---|---|
| brave, keepassxc, neovim, vscode, opencode, wget (system copies) | the hand-edited /etc/nixos/configuration.nix environment.systemPackages (lines 150-161 as of 2026-11-16; machine-local, will drift). HM wins: vscode 1.119 vs 1.146, neovim 0.12.2 vs 0.12.6, opencode 1.15.13 vs 2.2.6 | remove the system copies: T-0029 | Pr |
| firefox (system copy) | programs.firefox.enable in the hand-edited /etc/nixos/configuration.nix (line 146 as of 2026-11-16; machine-local, will drift) | remove: T-0029 | Pr |
| universal-ctags (system copy) | the hand-edited /etc/nixos/configuration.nix environment.systemPackages, not `nix/modules/nixos/default.nix` (only the build-only pilot host imports that module; see T-0029:34 and :42). Unintended: no reason recorded in commit 8aaa94ef | remove the system copy: T-0029 | Pr |
| gcc, gnumake, gnupg, sqlite, yamllint; new since November: google-cloud-sdk, libxml2, maestro, miller (imperative nix profile elements) | outside the four-element allowlist | per element: keep (move into Home Manager) or remove (new follow-up row). python312 is resolved: `python3` is in `nix/modules/home/dev.nix` (owner decision 2026-11-17), and the element was gone from the live profile on 2026-12-22 | Pr |
| rg, fd, jq, node, shellcheck, actionlint (mise global shadows of the HM copies) | mise globals (2026-11-16; not re-checked since) | remove: ADR-0014 makes mise per-project only, and ADR-0078 asks for one owner | Pr |
| uv in ~/.local/bin, first on PATH before the HM uv | owner directory 6 allows only vendor binaries (ADR-0006) and chezmoi scripts | remove | Pr |
| `jq` and `gdu` in ~/.local/bin (seen 2026-12-22) | not vendor binaries under ADR-0006, and not chezmoi scripts | decide per tool: declare it or remove it | Pr |

## On the Niri laptop

Repaired on 2026-12-31: `ops/audit.sh --live` compared the hand-installed packages with the GNOME desktop there, and advised to build it. It now compares with `/etc/profiles/per-user/`, where NixOS installs the home packages. A collision there is a warning: it cannot stop an update, but the hand-installed copy hides the new version. On the laptop it found none that day.

Still open: the same audit says "no run recorded" for `sys-update` on Niri. The update command there writes a log, but no record of the result that the audit could read.

## The planned check

Moved from ADR-0078 on 2026-12-23. Not written yet.

- `live_owner_duplicates` in `ops/audit.sh --live` (planned, not yet written; the check, not the ADRs). It skips what `live_nix_profile` already reports.
- Severity WARN, not FAIL: the repo-audit timer runs `--live` and raises a toast on any FAIL (`nix/modules/home/scripts/repo-audit.sh`).
- Tests: planned tests/bash/audit-owner-duplicates.bats (not yet created), with seeded directories, one allowlisted and one unlisted duplicate. A change to `ops/audit.sh` or `ops/lib/*` runs the full `bats tests/bash` suite (AGENTS.md).
- The planned check must define how it recognises the NixOS base and desktop-module set (for example system-path entries not declared by the repo systemPackages or programs.* settings or by the hand-edited configuration, computed from an eval or from a named static list), and the planned audit-owner-duplicates.bats gets a case for it. The method is left to follow-up I-01.

## Not included

Removing any package automatically. The old system packages on the desktop belong to [T-0029](../T-0029-nixos-system-ownership/ticket.md).

## Next step

On the Niri laptop, check `type -a chezmoi mise lefthook` in the desktop terminal before deciding whether to remove the duplicate user copies. [T-0106](../../archive/2026/T-0106-niri-user-setup-automation/ticket.md) verified the system copies in the agent shell only.

**Owner:** answer the two questions in [ADR-0078](../../../architecture/decisions/0078-one-owner-per-binary.md).

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
