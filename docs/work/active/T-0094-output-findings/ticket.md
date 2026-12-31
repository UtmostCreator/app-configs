---
documentation:
  schema_version: 1
  id: T-0094
  kind: ticket
  status: open
  summary: "Messages that are still wrong or incomplete, found after the T-0088 batches"
  relations:
    related: [T-0088, ADR-0083]
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0094: Messages that are still wrong or incomplete

Status: open (waits for the owner's choice; nothing here is changed)

Found on 2026-12-24 while fixing [T-0088](../T-0088-output-standard/ticket.md). "Seen" means that real output from a test repository showed it. The others were read in the code.

## Hides what is lost or changed

| ID | Where | Problem | How known |
| --- | --- | --- | --- |
| N1 | `sys-update`, failed switch | Says that the previous version is still active, but not that the new dotfiles are already written and that a rollback leaves them | Seen |
| N2 | `sys-update` summary | Offers `sys-update rollback` right after it said that a rollback is not possible | Seen |
| N3 | `mise run sync:apply` | Asks after a dotfile preview only, and looks for Home Manager after the dotfiles are replaced | Code |
| N4 | `bootstrap.sh` | Gone: the script was removed on 2026-12-25. It was: a yes to the chezmoi changes also starts the program switch | Code |
| N5 | Uninstall | Says "packages"; linked files and user services go too | Code |
| N6 | `ws-verify` | The fix for one tmux pane ends the whole session | Moved to [multi-repo-setup](../../../shared/overview/project-interaction.md). No local change. |
| N7 | macOS memory guard | The warning does not say that it will stop the largest program | Code |
| N8 | `sys-update`, edited files | "Override" and "the repo version wins" do not say that the edits are lost | Code |
| N9 | Windows Claude status line | Says "close sessions first", but writes at once | Code |

## False or incomplete result

| ID | Where | Problem | How known |
| --- | --- | --- | --- |
| N10 | `--selection-diff` | "IN SYNC" compares the current lock file; an update fetches newer versions first | Code |
| N11 | `sys-setup` failure | Suggests a rollback also when nothing was changed, which goes back one version too far | Code; the effect was not run |
| N12 | `sys-readiness` and `sys-setup` | Readiness checks running services. Setup checks whether Nix loads the settings. The files can be current while the timers are stopped. | On December 31 the same desktop fixture gave “Nothing to add” with both timers stopped and again with nix-gc active. Only the stopped case sent the user back to setup |
| N13 | `sys-update` on macOS | Names a rollback that does not switch the system back | Code |
| N14 | `sys-update`, nix profile | "no entries" when the list cannot be read | Code |
| N15 | `sys-update` | "Nothing was changed" after a pull | Code |
| N16 | `sys-install --host linux-niri` | Only builds; does not say that nothing was installed | Code |
| N17 | `killport` here. `ws-stop-frontend` moved to multi-repo-setup. | A port held by another user reads as free | Code |
| N18 | Niri first-boot check | "Required checks passed" hides a failed optional disk check | Code |

## Words that mislead

| ID | Where | Problem | How known |
| --- | --- | --- | --- |
| N19 | Niri maintenance | "commit checkout changes before staging" reads like `git add` | Code |
| N20 | Selection diff | "the profile may have moved" reads like personal and work | Code |
| N21 | AI login check | "login needed" while days are left | Code |
| N22 | `tailscale-setup.sh` | The preview reads like an order | Removed on 2026-12-26 |
| N23 | `ws-verify` on Linux | Some fixes still name macOS programs | Moved to [multi-repo-setup](../../../shared/overview/project-interaction.md). No local change. |
| N24 | Pre-push hook, possible secret | Does not say how to find the file without printing the value | Seen |
| N25 | `sys-install` | The installer captures the snapshot path before approval, but restore instructions still reach the terminal | On December 31 a disposable home with one file produced the correct copy, one path on stdout and restore instructions on stderr. No restore ran |
| N26 | `sys-cleanup` | "freed" is the change in free disk space, so other programs count too | Seen |

## Not a message

| ID | Where | Problem |
| --- | --- | --- |
| N27 | `starship-untracked.bats` | One test failed once in a full run and passed in five later ones. The cause is not known |

## Done when

Each row is fixed with a test, or closed by the owner. Show the text before and after first ([output rule](../../../../.claude/rules/output.md)).

## Next step

**Owner:** choose which rows to fix. Recommended first: N1, N2 and N11, because they matter when an update goes wrong.
