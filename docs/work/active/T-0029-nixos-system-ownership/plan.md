---
documentation:
  schema_version: 1
  id: DOC-0068
  kind: plan
  status: blocked
  summary: "PC 1 ownership migration and generation 17 recovery plan"
  relations:
    related: [T-0029]
  review:
    approval_ref: unknown
    summary_by: agent
---

# PC 1 ownership migration and generation 17 recovery plan

Status: blocked on build inputs and local store capacity
Branch: main
Designed against: `39865ace150cc1e9c66434aac40f8d08ac8b7248`
Date: 2026-12-13

## Delivery order

| Change | Scope | Gate |
| --- | --- | --- |
| A. Recovery | Independent home restore, recovery USB, private legacy configuration backup and generation 17 retention | Verify the restored data, the boot entry and the means to recover from independent media. Obtain approval before any live recovery operation. |
| B. T-0029 | Move PC 1 NixOS ownership to the repository with GDM and GNOME only | Build and review the closure first. After approval, verify GNOME parity at runtime and after a controlled cold boot. Record the accepted GNOME generation before preparing it as the fallback for C. |
| C. Dual session | Add optional Niri through GDM | Log into both sessions on the same installation. Log out of Niri with the user manager still running and check that Niri-specific services stop and GNOME can still log in. |
| D. Niri adoption | Daily workflows and performance measurement | Establish a usable development baseline on the hardware with GNOME available as fallback. |
| E. GNOME retirement | Optional removal of GNOME Shell and GDM | Independently confirm Niri, recovery and the replacement login path. Obtain a separate decision. |

The 13 December authorisation covers build-only preparation for B and recovery
planning for A. Physical activation requires review of the GNOME candidate and
separate approval. Keep the existing filesystem, encryption, home, and
standalone Home Manager. Keep dependency upgrades and ADR-0065 independent.

## Acceptance checklist

- [ ] AC1. Review a GNOME-only closure built from a known commit and lock.
- [ ] AC2. Verify generation 17's store root, profile link and boot entry, and
  demonstrate independent recovery.
- [ ] AC3. After approval, verify GNOME parity at runtime and after cold boot.
- [ ] AC4. In a later change, verify both GDM sessions and Niri logout isolation.
- [ ] AC5. Prove representative daily work before considering GNOME retirement.

## Build-only preflight

- At the recorded revision, the flake exposes system outputs
  `linux-desktop-pilot`, `linux-niri` and `linux-niri-btrfs`. The intended
  PC 1 system attribute `nixosConfigurations.linux-desktop` is absent.
  `homeConfigurations.linux-desktop` remains the standalone Home Manager output.
- An offline, no-link Nix build dry run on the intended PC 1 system attribute
  exited 1 because the output is missing. There is no candidate closure to review.
- The current closure and the booted closure both resolve to generation 17,
  `/nix/store/42jb5g4svq8fryqzmvfq7f7vg9d6k3yq-nixos-system-nixos-26.11.20260531.331800d`.
  Its closure contains GNOME Shell 50.1 and GDM 50.0. The running kernel is
  6.18.33. The committed dual-session pilot evaluates to GNOME Shell 51.1,
  GDM 51.2 and kernel 6.18.66, with Niri enabled. Reuse only reviewed common
  modules and check that the PC 1 dependency pin matches the live baseline.
- The recorded repository lock SHA-256 is
  `1ac949fc26a60449ed786240b17fe07d65676d5ddb2f1039b4440fe28a23735d`.
  The root and Nix store filesystem showed 100% use at the time of inspection,
  with about 1–1.5 GiB available. Move the build to an adequately provisioned
  store or arrange approved capacity recovery before realising the closure.
- The system and user Nix GC timers are active. The system timer's next
  scheduled run was 14 December at 00:00 GMT. The profile directory showed only
  `system-17-link`. The ESP is mounted at `/boot` and has about 983 MiB free.
  The boot menu itself remains unverified because inspecting it requires root.

## Prepare the candidate

1. Obtain a sanitised PC 1 inventory from the live configuration. Include the
   exact public Nixpkgs pin, state version, hardware and filesystem definitions,
   initrd and encryption, bootloader, kernel and GPU options, display and network
   services, local service-module requirements and user/group membership. Keep
   credentials in their existing private provisioning paths. The live config
   imports a root-only auxiliary module. Have the owner supply its non-secret
   requirements, without copying the module into the checkout or Nix store.
2. Add the PC 1 system module and output against the live system dependency
   revision. Record any dependency mismatch explicitly and resolve it before
   treating the candidate as ownership-only. Use the repo as the system source.
   Keep a private legacy recovery copy and audit the existing `/etc/nixos`
   writers and rebuild entry points before retiring their write paths. Once
   ownership transfers, the legacy snapshot is recovery material and the
   accepted repository lock is the system's reproducibility record.
3. With an approved build store, resolve and build the exact reviewed source.
   Record commit, lock hash, derivation, toplevel store path, and closure diff.
   Compare boot, storage, hardware and services with the live inventory. Verify
   that GDM selects GNOME, that the system has no Niri session, and that Home
   Manager remains standalone.

   ```bash
   revision=$(git rev-parse HEAD)
   sha256sum nix/flake.lock
   candidate=$(nix build --no-link --print-out-paths --no-write-lock-file \
     "git+file://$PWD?rev=$revision&dir=nix#nixosConfigurations.linux-desktop.config.system.build.toplevel") &&
     nix store diff-closures /run/booted-system "$candidate"
   ```

   Run the ticket's flake, shell and configuration validation gates after
   implementing the output and ownership changes. Retain the exact accepted
   closure through the review and activation window.

## Generation 17 protection and acceptance

- Before an approved live trial, verify the independent backup restore and
  bootable recovery USB. Record the generation 17 closure and boot entry. Keep
  the legacy configuration backup private and verify it without recording its
  contents. See the [ticket procedure](ticket.md#existing-pc-backup-and-rollback).
- Before changing the profile, pause scheduled generation deletion and check
  other system-profile pruning paths. Set `nix.gc.automatic = false` in the
  trial system so activation does not re-enable its GC timer. Retain the
  `system-17-link` profile link and create a separate direct GC root such as
  `/nix/var/nix/gcroots/t0029-generation-17` pointing to the recorded closure.
  Verify the root resolves to the exact store path and appears in
  `nix-store --gc --print-roots`. A GC root preserves store contents. Preserve
  the profile link and boot entry separately. [Nix GC roots](https://nix.dev/manual/nix/2.35/package-management/garbage-collector-roots)
- Check the real bootloader, ESP space, and its retention limits before any
  approved boot-entry write. Choose a limit that keeps generation 17 within the
  retained entries throughout the trial. After each boot-entry update, verify
  generation 17 still appears and references its existing kernel and initrd.
  Resume pruning only under a retention policy that explicitly preserves the
  agreed rollback target. [NixOS bootloader retention](https://wiki.nixos.org/wiki/Bootloader#Limiting_amount_of_entries_with_grub_or_systemd-boot)
- After separate approval, `nixos-rebuild test` exercises the running system
  while keeping the boot default. Record GNOME login, keybindings, extensions,
  displays, graphics and ordinary workflows. The running kernel stays in
  memory during `test`. Require a controlled cold boot of the reviewed GNOME
  closure for kernel, GPU and boot validation, then prove generation 17 remains
  selectable. Record the exact GNOME generation accepted as the fallback before
  advancing to C. [NixOS rebuild modes](https://wiki.nixos.org/wiki/Nixos-rebuild)

No activation, boot entry change, generation pruning, or GC root mutation was
performed during this preflight.
