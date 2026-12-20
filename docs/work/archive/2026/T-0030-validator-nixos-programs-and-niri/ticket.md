---
documentation:
  schema_version: 1
  id: T-0030
  kind: ticket
  status: closed
  summary: "Validate ownership on the integrated Niri host"
  review:
    approval_ref: unknown
    summary_by: agent
---

Source: local

# T-0030: Validate ownership on the integrated Niri host

Status: closed (2026-12-03): 3 of 3 checks passed on 2026-11-22 and again on 2026-12-03; owner decision to close. The checks stay in the suites and are repeated when the Niri ownership modules change

**Niri delivery · 23 November 2026 · 100% (3/3) · P0 build · medium complexity.** Positive and negative fixture suites passed. Six evaluated user profiles passed. Disposable chezmoi render checked the KDL exclusion. Repeat these checks if the deployment revision changes the relevant modules. [T-0032](../../../active/T-0032-niri-trial-session/ticket.md) · [ADR-0047](../../../../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md) · [ADR-0049](../../../../architecture/decisions/0049-niri-safest-staged-installation-order.md)
Evidence: [Niri component register](../../../../architecture/decisions/0046-niri-desktop-installation-decision-register.md)

NixOS owns native `programs.niri`, portals and its session package. Home Manager writes `~/.config/niri/config.kdl` and runs the selected user services on `linux-niri`. The older GNOME pilot still uses its chezmoi KDL. The validator must model the target on which each writer runs.

- Allow Niri on the NixOS surface. Continue rejecting unrelated unapproved declarations and Home Manager program violations.
- Scope the KDL and swayidle allowances to this integrated user. Check evaluated `nixosConfigurations.linux-niri.config.home-manager.users` as well as the standalone home outputs.
- Render the actual chezmoi ignore rules for the Niri host and prove it excludes the KDL even if an old desktop profile is selected. Retain collision checks for other paths and hosts.
- Verify both acceptance and rejection with `bats tests/bash/validate-config.bats tests/bash/niri-config.bats`, then run `bash ops/validate-config.sh` and its `--eval` mode. A generated path or an allowed option alone does not prove session behaviour.

**Verification, 2026-11-22.** The focused validator and Niri suites passed all 86 cases. The evaluated validator passed for the integrated user and all five standalone profiles.

**Verification, 2026-12-03.** [T-0064](../../../active/T-0064-niri-workload-isolation/ticket.md) added the application limit, the shared terminal budget, a swayidle slice setting and one swaylock scope drop-in to the integrated Niri home. `bash ops/validate-config.sh` and its `--eval` mode passed for the integrated user and all five standalone profiles. The full isolated shell suite ran 2,163 cases with no failure and five platform or tool skips.

**Closure, 2026-12-03.** Closed on the owner's decision. Evidence at `00ba0916`, which changes only the Niri guest tests and documentation since the previous verification: `bash ops/validate-config.sh` and its `--eval` mode passed, and the full isolated shell suite ran 2,163 cases with no failure and five platform or tool skips; it includes `tests/bash/validate-config.bats` and `tests/bash/niri-config.bats`. Condition of closure: these checks remain regression gates. Rerun both suites and both validator modes whenever `nix/hosts/linux-niri/`, the Niri home modules or `ops/validate-config.sh` change, and before the deployment revision is frozen ([T-0032](../../../active/T-0032-niri-trial-session/ticket.md)).
