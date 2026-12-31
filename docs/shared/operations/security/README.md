---
documentation:
  schema_version: 1
  id: TPL-0018
  kind: index
  status: active
  summary: "Security operations"
  review:
    approval_ref: unknown
    summary_by: agent
---

<!-- glyphbrace: seeded once and yours to edit. Glyphbrace never rewrites or removes it. -->
# Security operations

Use the [security policy](../../../../SECURITY.md) to report a repository
issue. Use the steps below if a device is missing or credential access may
have been exposed.

## Trust boundaries

- **Git** holds public configuration, safe examples and sanitised findings.
  Keep passwords, tokens, private keys, personal values, recovery material
  and raw machine logs outside Git. Store recovery credentials in a protected
  location that stays accessible without the affected device or its backup.
- **CI** uses hosted runners and requests read access to repository contents.
  The checked-in workflows do not pass personal credentials to CI. Keep
  personal files and live recovery credentials out of jobs and artifacts.
  [Workflows](../../../../.github/workflows) · [GitHub Actions secrets](https://docs.github.com/en/actions/concepts/security/secrets)
- **Secret scanning** runs in the local [pre-push hook](../../../../ops/hooks/pre-push.sh)
  and in the [committed security workflow](../../../../.github/workflows/security.yml)
  on supported push and pull request events. If the local scan was skipped,
  the outgoing commits were unchecked at the time of push. A subsequent CI
  scan cannot undo exposure, and a clean scan does not catch every sensitive
  value.

## Respond to loss or exposure

Use another trusted device. Stop making changes from the affected system.
Report a work device or account to its administrator immediately. A locked
Niri session can still run Git jobs. Locking the screen does not revoke access.

1. **Email and password manager.** Use the provider's recovery process if
   locked out. Check recovery addresses, forwarding rules and sign-in methods.
   Remove unfamiliar access, change exposed passwords and sign out the missing
   device. Confirm you can still sign in with a trusted second factor.
   [Google account recovery](https://support.google.com/accounts/answer/6294825)
2. **Code hosting.** Revoke affected SSH and deploy keys, access tokens,
   sessions and app grants. Check recent account and repository changes.
   Removing a credential from Git leaves existing copies in circulation.
   [GitHub account checks](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/preventing-unauthorized-access)
3. **AI tools and remote control.** End remote sessions, disconnect linked
   clients and revoke exposed API keys. Check recent jobs and changes.
4. **Private network.** Remove the missing device and revoke any exposed
   enrolment keys. Check the device list for unexpected additions.
   [Remove a Tailscale device](https://tailscale.com/docs/features/access-control/device-management/how-to/remove)
5. **Chat bots.** Revoke exposed bot tokens. Check authorised users, hooks
   and destinations before reconnecting a bot.
6. **File sync.** Disconnect the device from its peers and cloud accounts.
   Pause sync on trusted copies until you have checked for unwanted changes
   or deletions. Preserve a known good copy offline.
7. **Browser sessions.** Revoke the device's browser sync access and sign
   out affected sites through their account controls. Check saved sign-ins
   and replace any remaining exposed credentials at their providers.

Keep a private record of actions and unresolved access. Check replacements
from a trusted device before reconnecting clients. For a replacement system,
follow [machine-loss recovery](../README.md#machine-loss-recovery) using clean
media and approved backups. Verify recovered data and essential workflows.

**Rehearsal.** Keep a printed copy away from the laptop. From another device,
locate each recovery and revocation control without changing any account.
Record the date and any inaccessible controls privately. Keep account names,
recovery codes and other private details out of Git.

## Protection limits

- Disk encryption protects a locked volume. Once it is unlocked, running apps
  can still reach files their permissions allow.
  [Red Hat LUKS guidance](https://docs.redhat.com/en/documentation/red_hat_enterprise_linux/10/html/managing_storage_devices/encrypting-block-devices-by-using-luks)
- Encryption protects backup contents from unauthorised reading. A full check
  and a compared restore are separate evidence for completeness and recovery.
  [Backup checks and restore steps](../../../guides/backup-list.md#8-prepare-for-recovery)
- A Nix rollback restores a retained configuration or generation. Recover
  deleted personal documents from a backup.
  [Platform rollback paths](../../../reference/glossary.md#which-undo-do-i-need)
