---
adr: 80
title: "Linux Secret Service and keyring provider"
status: proposed
date: 2026-12-22
platforms: [linux, nixos]
domain: security
areas: [secrets, keyring, desktop]
permits: []
forbids: [second-secret-service-provider, unapproved-keyring-migration]
amends: [23]
supersedes: []
superseded_by: []
related: [41, 46, 47, 49, T-0032]
documentation:
  schema_version: 1
  id: ADR-0080
  kind: adr
  status: proposed
  summary: "Proposed: GNOME Keyring stays the only provider; oo7 and KeePassXC compared"
  review:
    approval_ref: unknown
    summary_by: agent
---

# ADR-0080: Linux Secret Service and keyring provider
Status: proposed (GNOME Keyring runs today as the baseline; no permanent provider is chosen) · Date: 2026-12-22 (moved from ADR-0023, written 2026-11-22) · Amends: [ADR-0023](0023-password-managers-and-secrets-cli.md) (takes over its Secret Service comparison)

**Proposal:** keep GNOME Keyring as the only Secret Service on Niri. Trial `oo7` only if there is a concrete reason to replace it.

**Why:** applications such as browsers and VS Code store their own passwords through this service. GNOME Keyring passed a login test in a VM guest, and a second provider would conflict with it.

**Still open.** One [fresh guest login with the laptop apps](../../work/active/T-0032-niri-trial-session/ticket.md#veila-lock-screen) lost the keyring daemon before a dummy item could be stored. Investigate that failure, check login and retrieval on the laptop and confirm the permanent provider.

ADR-0023 decides which password manager the owner uses. This record decides which background service stores secrets for applications. [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md) decides which GNOME-named parts stay.

## Context

The **KeePassXC password-manager decision stays unchanged**. An operating-system **Secret Service daemon** (`org.freedesktop.secrets`) and an XDG **Secret portal backend** (`org.freedesktop.impl.portal.Secret`) are different interfaces from KeePassXC's main database and browser extension. Replacing GNOME Shell does **not** force removal of the GNOME Keyring daemon.

**Tested in a guest, 31 December.** The [Veila test](../../../nix/tests/niri-veila.py) reads a dummy item while locked and again after the previous user manager exits and a fresh password login starts Niri. In two temporary tests, each guest retrieved its own dummy item after logout, [reboot and password login](0041-login-greeter-gdm-greetd-tuigreet-regreet.md#guest-login-and-recovery-on-31-december). These temporary probes checked the unlocked login collection and the GCR socket. A [follow-up guest with the laptop apps](../../work/active/T-0032-niri-trial-session/ticket.md#veila-lock-screen) retained the same Secret Service owner while locked and recovered its dummy item after reboot. The earlier crash remains unexplained. The [laptop checks](../../work/active/T-0032-niri-trial-session/ticket.md#veila-lock-screen) still need a dummy application item across a restart (H16).

## Proposed decision

Keep GNOME Keyring as the only running Secret Service on Niri. Never run two providers at once. Trial `oo7` only for a named problem, and only after the acceptance criteria below can be repeated for it.

### SSH key lifetime on Niri

**Owner, 2026-12-31:** "after login password entered it is now doesnt need ssh passphrase each time. and 8h could be kept as reference for work profile or if strict policy applies." This accepts the two paragraphs below: the login unlocks SSH on this personal laptop, and the eight-hour limit is a reference for a work laptop or a strict policy. The owner also called the earlier keyring and GCR set-up over-governed. The owner observed this on the laptop. The [Veila guest](../../../nix/tests/niri-veila.py) checks the login collection and SSH socket without an identity.

**Screen lock, 2026-12-31.** The owner clarified “if screens locks we must still be able to push pull changes esp ai”. On the personal Niri laptop, keep GCR available after password login while the screen is locked. A background job with access to the agent can still authenticate. A push still needs explicit authorisation. Keep the screen password prompt for interactive access.

[T-0032](../../work/active/T-0032-niri-trial-session/ticket.md#veila-lock-screen) records successful SSH authentication on the locked laptop. Two disposable guests pulled and pushed via GCR while locked and after unlock. After logout the former agent could no longer sign, and fresh SSH authentication failed. The eight-hour option below applies to stricter profiles.

Use GCR for login-based SSH access. GitHub SSH connects directly to the GCR socket so terminal and graphical clients use the same agent. An encrypted key can be unlocked on demand with its passphrase saved in the login keyring. GCR can retrieve that passphrase again while the keyring is unlocked, so removing a cached key does not enforce an eight-hour cutoff.

For a work laptop that needs a bounded cache, choose native OpenSSH as its only SSH agent. Set `programs.ssh.startAgent = true` and `programs.ssh.agentTimeout = "8h"`, disable the GCR SSH agent and remove the GitHub socket override. Set `AddKeysToAgent 8h` for GitHub. Keep the key passphrase and enter it again after the cache expires. GNOME Keyring can continue serving desktop applications. This is an alternative per-host policy. Check expiry with a short-lived test key and a fresh SSH connection before adopting it.

## Comparison

| Candidate | Advantages | Risks / trial outcome |
|---|---|---|
| **GNOME Keyring + existing Secret portal** | Already in the `programs.niri` integration and kept on the GNOME-free niri install as the single Secret Service provider. Login unlock is configured through greetd as well: greetd's PAM includes `login`, where the keyring hook is enabled (evaluated 2026-11-22; passed in a VM guest since, not on hardware); no additional migration | GNOME-named standalone daemon; must assess runtime closure and credential lifecycle separately from GNOME Shell; **baseline, not permanent winner** |
| **[oo7-daemon + oo7-portal](https://github.com/linux-credentials/oo7)** | Cross-desktop Rust Secret Service implementation, own portal and PAM support; can reduce GNOME-specific keyring services | Greetd PAM auto-unlock and exact Nix path/environment require real testing; potential auto-migration of old keyrings; two services need distinct, declared owners; **leading replacement candidate only** |
| **KeePassXC Secret Service** | Consolidates an existing personal password-management app with the system secrets interface | Unlock is tied to the KeePassXC process and database; do not assume portal/PAM feature parity or reliable unattended application startup |
| **KWallet** | Mature integration and service features | Adds KDE framework/daemon and potentially different login-PAM/portal integration, no free migration parity |

## Acceptance criteria

**P0 security gate (before changing keyring provider):** use fake secrets on a machine or VM that holds no real keyring. A disposable test user is not isolation: the pinned `services.oo7` module starts `oo7-daemon` from `default.target` for every user and enables its PAM hook on `login` (which greetd also uses); check exact pinned packages and `org.freedesktop.secrets` ownership, startup in a Niri session, greetd/PAM unlock after reboot, Secret portal requests, browser/VS Code/native application secret persistence, lock/suspend state and full rollback. [oo7 greetd report #516](https://github.com/linux-credentials/oo7/issues/516) was **closed in July 2026**; this does **not** prove every pinned Nix package version and greetd environment is safe. Do not test on the real KeePassXC database or migrate real GNOME keyring data without a backup and explicit approval.

Rules carried over from ADR-0047:

- Never let `oo7` migrate the real keyring silently, least of all on a first test.
- Do not put the keyring migration and a greeter change into one step.
- Test greetd's automatic unlock with the exact Nix package paths, `HOME`, `XDG_RUNTIME_DIR`, session activation and an encrypted keyring.
- KeePassXC needs its database opened by hand, so its exposure and lifetime differ. It is not an automatic Secret portal replacement.

**Reproducibility gate:** no package is allowed to silently replace the Secret provider or rewrite portal preferences. The chosen daemon, portal, PAM module, files and environment owner must be declared by Nix and verified with the actual session manager; `gnome-keyring` and `oo7-daemon` must not both claim `org.freedesktop.secrets`. With the pinned modules that is the default outcome: `services.oo7` does not turn gnome-keyring off (the niri and GNOME modules both default it on), and the niri portal config keeps routing Secret to gnome-keyring. A trial must switch the keyring off and reroute the Secret portal in the same generation, which is incompatible with keeping the GNOME fallback's keyring on that machine. Keep the [Niri desktop register](../../platforms/nixos/niri-desktop-register.md) gaps G18/G22 and [ADR-0047](0047-gnome-dependency-retirement-and-wayland-components.md) as the installation/retirement gate owners.

## Consequences and rollback

- Applications find their stored passwords as before. The keyring opens with the login password.
- Changing the provider needs every stored item moved or entered again.
- Undo a trial: turn off the new provider first, then turn GNOME Keyring on.

## Open decisions

| Question | Recommended | Why |
|---|---|---|
| Keep GNOME Keyring as the permanent provider? | Yes, once it passes on the laptop | It passed the guest test, and its closure pulls in no GNOME desktop (ADR-0047). |
