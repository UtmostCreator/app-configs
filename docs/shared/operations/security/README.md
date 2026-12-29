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

1. From another trusted device, stop using the affected account or system for
   changes. Use provider recovery steps to secure the accounts that control
   access to the rest, such as email and the password vault. Revoke the lost
   device’s sessions and access keys. Revoke or rotate exposed credentials at
   the provider before updating their consumers. Removing a value from Git
   leaves existing copies in circulation.
   [GitHub guidance on exposed credentials](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository)
2. Record the affected surface, changes made and any unresolved access gaps
   privately. Share locations and impact without secret values. Keep recovery
   material available, and check that replacement credentials work on a
   trusted device.
3. If the system needs replacing, follow [machine-loss recovery](../README.md#machine-loss-recovery).
   Use clean installation media and approved backups. Reconnect clients only
   after checking the recovered data and essential workflows.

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
