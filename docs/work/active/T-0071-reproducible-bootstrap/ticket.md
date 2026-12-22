---
documentation:
  schema_version: 1
  id: T-0071
  kind: ticket
  status: in_progress
  summary: "Reproducible Nix bootstrap inputs"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0071: Reproducible Nix bootstrap inputs

Status: In progress. Implements [ADR-0067](../../../architecture/decisions/0067-reproducible-nix-bootstrap.md).
Follow-up to T-0008 and input to T-0063.

- Linux x86-64 and Apple Silicon macOS select the platform asset for
  [Determinate installer v3.25.0](https://github.com/DeterminateSystems/nix-installer/releases/tag/v3.25.0).
  Each asset has a pinned SHA-256. A mismatch blocks execution.
- Fresh installation must return the intended Determinate Nix client version
  and a matching daemon version before tools or dotfiles are installed.
- Evaluate all four bootstrap packages on both flake systems. Verify that a
  second run with the tools present makes no profile changes. Check Home
  Manager's first switch and its ownership transition.
- Complete cold-install validation in disposable supported environments.
  Record existing-install and dry-run behaviour separately.

Rollback the installer pin and bootstrap package transition as one source
change. Restore the prior profile generation if necessary. Leave the system
Nix installation under its existing owner.

## Local verification (2026-12-13)

All four locked tool outputs evaluated on both supported flake systems. The
Linux installer asset matched the published digest and reported version
3.25.0. Focused tests covered hash rejection, client and daemon version checks,
and Home Manager's locked fallback and profile handoff. Cold installation
remains open.

## Gaps from the ADR review (2026-12-22)

The ADR review found these gaps. The owner set all of them to P0. Listing one here does not approve the fix; the [gap index](../T-0078-adr-review/ticket.md#gap-index-every-gap-is-p0) shows the suggested order.

| ID | Priority | Gap | Closed when | Decision |
| --- | --- | --- | --- | --- |
| H10 | P0 | Cold bootstrap install | One cold install passes in a disposable machine | [ADR-0067](../../../architecture/decisions/0067-reproducible-nix-bootstrap.md) |
| C07 | P0 | **Done 2026-12-22:** the plan now calls the pinned, checksum-checked installer. Was: `docs/plans/migration/implementation.md` shows an unpinned Nix installer command | It uses the pinned installer | None |
