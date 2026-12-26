---
documentation:
  schema_version: 1
  id: DOC-0088
  kind: plan
  status: active
  summary: "NixOS architecture follow-up"
  relations:
    related: [T-0070]
  review:
    approval_ref: unknown
    summary_by: agent
---

# NixOS architecture follow-up

The approved first batch covers verification and bootstrap. Recovery planning
and read-only trust review run alongside it. Physical activation remains a
separate owner decision.
The [implementation meter](progress.md) records acceptance and blockers for each batch.

| Batch | Existing work and scope | Acceptance | Rollback |
| --- | --- | --- | --- |
| 1 | T-0058 and ADR-0005 security, T-0070 and ADR-0066 verification, T-0071 and ADR-0067 bootstrap, T-0009 trust review. Cache deterministic Nix tests where suitable after the gates are working. | Fast, integration and per-target release results; independent push and PR events; verified bootstrap on supported OSes. | Revert each independent change. |
| 2 | ADR-0063 and T-0010 protect the baseline, separate dependency preparation from activation, reconcile maintenance with sys-update, and record declared, built, staged, running and booted identities. Use T-0032/T-0066 for physical recovery and storage. | Independent restore; retain known-good closures and boot entries through cleanup; fail interrupted staging safely; match the accepted candidate after a cold boot. | Select a preserved generation, then use independent media if needed. |
| 3 | T-0029 and ADR-0012 prepare a repository-owned GNOME-only PC1 candidate. Preserve the hardware, encryption, accounts, state versions and standalone Home Manager. Audit all /etc/nixos writers. | Build a closed revision, review differences, verify current GNOME operation and cold boot separately, then record one system configuration owner. | Boot generation 17 and restore its documented configuration owner. |
| 4 | T-0032 and ADR-0041 add optional GDM Niri on the same installation after the accepted GNOME-only baseline. Keep the separate Niri installer and Btrfs pilot under T-0066. | Both GDM sessions work on one installation, Niri session services stop on logout even with a persistent user manager, and daily work and recovery pass. GNOME retirement remains a separate decision. | Choose GNOME or the retained GNOME-only generation. |
| 5 | ADR-0021, T-0029 and T-0032 guide typed reusable NixOS modules and desktop-neutral Home Manager sharing. Audit broad mkForce uses. | Equal standalone and integrated tooling where intended, profile and service ownership preserved, fresh and existing-home checks pass. | Revert each extraction independently. |
| 6 | T-0009 and ADR-0066 cover daemon and cache trust, isolated closure transfer, dependency exceptions and drift. ADR-0023 covers interactive secrets. Consider sops-nix only for a demonstrated unattended service. Keep ADR-0065 independent. Project dev shells, flake apps, interactive VM debugging and orchestration reduction are optional. | Demonstrate exact closure transfer, measure cache gains before publishing, review each exceptional pin and test synthetic service secrets if applicable. | Remove the separately introduced inputs or configuration and retain the previous builders and secret owners. |

## Gate 0 and recovery protection

1. Check filesystem and inode headroom on the checkout, Nix store and temporary
   directory. Check I/O pressure, memory and VM availability. Run heavy jobs
   sequentially. Preserve recovery media and closures during investigation.
2. Record the generation 17 profile link, its exact closure and its boot entry.
   Identify running, staged and booted system paths independently. Preserve
   Home Manager generation links and record backup and offline media identity.
3. After approval on the target, suspend automatic generation deletion before
   creating a trial candidate. Add a dedicated GC root for each protected
   closure. Keep the bootloader's retention high enough for each named
   generation and verify its actual entry. GC roots alone do not keep entries.
4. In a disposable VM, protect the baseline and candidate, stage a distinct
   generation, simulate interruption, exercise GC, verify the retained links
   and entries, and cold boot the known-good one. The storage rehearsal now
   tests targeted collection of an unprotected guest path, rejects collection
   of the known-good closure, and verifies its generation link and boot entry
   before selecting the rollback. Then exercise offline recovery without
   touching host storage. Record the guest evidence separately from hardware.
5. On hardware, require an independent backup restore, authenticated TTY,
   known-good fallback and offline disk access before approving physical
   changes. Boot into the GNOME-only candidate and record the exact closure.

## Read-only trust audit

The current daemon reports that the current account is trusted. Signature
verification is enabled. The repository configures nix-community and Garnix
substituters, and provides an opt-in desktop trusted-user path in
`ops/system-setup.sh`. `ops/readiness.sh` expects trusted access in its Nix
readiness check. Build with the reviewed central cache configuration in an
isolated guest and audit those callers before proposing a root-only policy.
Release workflows use GitHub-hosted runners. A project cache, signing keys
and a workstation builder are separate rollout decisions.

## PC1 GNOME ownership handoff

Keep T-0029 separate from the Niri trial. Inventory existing PC1 hardware,
filesystems, encryption, accounts, GNOME services, system state version and
/etc/nixos writers. Build the repository GNOME-only closure and review it
against generation 17. Record the accepted Git revision, lockfile digest and
system closure. Keep the /etc/nixos source available for recovery until the
repository-owned configuration is accepted as the sole writer.

After recovery acceptance and a separate physical approval, compare the runtime
candidate and clean cold boot against the old GNOME baseline. Include display
manager, graphical login, audio, network and the existing Home Manager state.
Record both the active and booted closure. Retain generation 17 and its boot
entry until the owner accepts recovery and the later GDM trial. Roll back by
selecting generation 17 and restoring the recorded configuration owner.

### Local recovery evidence (2026-12-13)

An isolated KVM NixOS guest protected a synthetic store path using only a
dedicated GC root. Nix listed the root, refused targeted deletion of that path
and collected a separate unprotected path. The encrypted ext4 rehearsal passed on retry, including the protected
generation and boot-entry assertions, one-shot boot rollback, and offline
recovery. The physical recovery gate remains open. The VM runs left the
host generation links, boot entries and garbage collection untouched.
