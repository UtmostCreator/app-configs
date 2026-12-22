---
documentation:
  schema_version: 1
  id: T-0083
  kind: ticket
  status: proposed
  summary: "Fix unreachable pages and weak documentation checks"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0083: Fix unreachable pages and weak documentation checks

Status: proposed, P0 (written down only; no work has started)

## Problem

Some guides cannot be reached by links, one checker hides its own error, and several files wait for another session. On 2026-12-22 a single wrong field made `ops/check-docs-frontmatter.py` print about 79 KB.

## Done when

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| D06 | P0 | No page shows what is evaluated, built, booted and proven on each platform | One support page exists and is kept current | [ADR-0019](../../../architecture/decisions/0019-platform-scope-linux-macos-wsl2-first.md), [ADR-0021](../../../architecture/decisions/0021-cross-platform-parity-and-profiles.md) |
| C13 | P0 | ADR-0047, 0048, 0041, 0049, 0038 and 0071 still hold research or test details that belong elsewhere | Each is moved as listed under ["Considered, not changed"](../T-0078-adr-review/ticket.md#considered-not-changed) | [ADR-0038](../../../architecture/decisions/0038-disko-nixos-anywhere-fresh-hosts.md), [ADR-0041](../../../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md), [ADR-0047](../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md), [ADR-0048](../../../architecture/decisions/0048-niri-launcher-vscode-project-workflows.md), [ADR-0049](../../../architecture/decisions/0049-niri-safest-staged-installation-order.md), [ADR-0071](../../../architecture/decisions/0071-office-suites-by-profile.md) |
| C15 | P0 | Readers cannot reach some pages by links. Two agents counted 17 and 20 outside `docs/work`, under different rules; 13 of them are lasting guides or references. No check covers this, or links to a missing heading (none is broken today) | The lasting pages are linked, and a test covers headings and those pages. Recommended: leave out archived tickets and evidence | None |
| C16 | P0 | `.claude/rules/project.md` tells agents to run `bats tests/bash`, which skips the scratch `HOME` and guards in `ops/run-bats.sh` | It names `mise run test:bash` | None |
| C17 | P0 | One wrong field makes `ops/check-docs-frontmatter.py` print about 79 KB, which hides the problem | It prints one line per problem and still fails; tests cover unknown errors too | None |
| C18 | P0 | No test compares an ADR's date, platforms and title with its index row. Today only the ADR-0066 heading breaks the format | `adr-contract.bats` compares all three | None |
| B01 | P0 | ADR-0014 needs an edit, but another session holds it | Plainer title "Configuration ownership: one tool per concern"; remove the pointer to superseded ADR-0060; name `linux-niri` in the system-services row | [ADR-0014](../../../architecture/decisions/0014-tool-stack-recap.md) |
| B03 | P0 | ADR-0066 needs an edit, but another session holds it | Standard title line, a "Decision" heading and a plainer title | [ADR-0066](../../../architecture/decisions/0066-immutable-nix-verification.md) |
| B04 | P0 | `docs/work/index.md` needs an edit, but another session holds it | Add the rows for T-0078 to T-0087, listed below | None |
| B05 | P0 | `AGENTS.md` needs an edit, but another session holds it | Mention the new rule files for agents other than Claude | None |
| B06 | P0 | The session re-entry guide is deleted in the worktree, but the context economy guide still links to it | The guide is restored, or the link is removed | None |

## Order of work

1. Make the checker print one line per problem, with tests for unknown errors.
2. Link the 13 lasting pages that readers cannot reach. Then add a test for those folders.
3. Extend `tests/lib/find-missing-paths.py` to check heading links.
4. Compare each ADR's date, platforms and title with its index row.
5. Add the support page: evaluated, built, booted and real host, each with dated proof or "unknown".
6. When the other session is done, make the B edits and add a test that every active ticket is in the index.

## Not included

A generated ADR index, an index in every folder, and new tools. Archived tickets and evidence stay outside the reachability test, unless the owner wants them in.

## Next step

**Agent:** step 1, once the owner allows code changes.

### Rows to add to `docs/work/index.md`

That file was being edited by another session, so these are ready to paste:

```markdown
| [T-0078: Review every decision record](active/T-0078-adr-review/ticket.md) | pending review; owner answers and gap index | 2026-12-22 |
| [T-0079: Stop clean-up from deleting safe rollback versions](active/T-0079-safe-rollback-generations/ticket.md) | proposed, P0 | 2026-12-22 |
| [T-0080: Set up backups and prove a restore](active/T-0080-backup-and-restore-proof/ticket.md) | proposed, P0 | 2026-12-22 |
| [T-0081: Review Nix trust, caches and version pins](active/T-0081-nix-trust-caches-and-pins/ticket.md) | proposed, P0 | 2026-12-22 |
| [T-0082: Add the tools and services the Niri laptop lacks](active/T-0082-niri-laptop-missing-tools/ticket.md) | proposed, P0 | 2026-12-22 |
| [T-0083: Fix unreachable pages and weak documentation checks](active/T-0083-documentation-checks/ticket.md) | proposed, P0 | 2026-12-22 |
| [T-0084: Start only the apps and services that need it](active/T-0084-startup-apps-and-services/ticket.md) | proposed, P0 | 2026-12-22 |
| [T-0085: Test and choose the remaining everyday tools](active/T-0085-everyday-tool-choices/ticket.md) | proposed, P0 | 2026-12-22 |
| [T-0086: Give each command one installer](active/T-0086-one-installer-per-command/ticket.md) | proposed, P0 | 2026-12-22 |
| [T-0087: Fix the Git pull setting and the failing prompt test](active/T-0087-small-git-and-prompt-defects/ticket.md) | proposed, P0 | 2026-12-22 |
```

The [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows how this fits with the other work.
