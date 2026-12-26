---
documentation:
  schema_version: 1
  id: DOC-0012
  kind: guide
  status: active
  summary: "SSH Agent Setup (Linux / macOS / WSL) — Reference"
  review:
    approval_ref: unknown
    summary_by: agent
---

# SSH Agent Setup (Linux / macOS / WSL) — Reference

Long-form reference for the persistent ssh-agent setup. For the
copy-paste runbook see [`QUICKSTART.md`](../getting-started/unix-quickstart.md).

## Goal

A single ssh-agent per user, shared across every interactive shell, that
holds passphrase-protected keys with minimal re-prompting:

- **macOS**: prompt for the passphrase exactly **once ever**. The
  passphrase is stored in the user's login Keychain. Survives reboots,
  upgrades, and account re-logins until the user revokes it.
- **Linux / WSL**: prompt for the passphrase about **once per N hours**
  (default 8, see `APP_CONFIGS_SSH_KEY_LIFETIME`). Survives across every
  shell, tmux pane, VS Code terminal, and SSH'd sub-session until the
  agent forgets the key or dies.

Non-interactive invocations (scripts, `scp`, `rsync`, CI runners that
inherit the user shell) must never block on a passphrase prompt.

## Components

```
home/dot_config/app-configs/
    ssh-agent.sh                 # bash + zsh loader (POSIX-ish, chezmoi-managed)

home/dot_config/fish/conf.d/
    ssh-agent.fish               # fish loader (chezmoi-managed; auto-sourced)

ops/unix/
    ssh-agent-setup.sh           # idempotent installer (install / --remove);
                                 # also re-used by ops/install.sh.

docs/getting-started/unix-quickstart.md   # 1-command runbook
docs/guides/ssh-agent-setup.md            # this file
docs/reference/ssh-agent-snippets.md      # short reference from the original README
```

## How the loader decides what to do

`ssh-agent.sh` and `ssh-agent.fish` both run the same logic:

1. **Exit immediately for non-interactive shells.** This is the critical
   safety check — `scp`, `rsync --rsh`, and remote `ssh host cmd`
   invocations source the rc file but must not prompt.
2. **Read `APP_CONFIGS_SSH_KEYS`** (default: `id_ed25519`). Split on
   whitespace; resolve bare names against `~/.ssh/`; keep absolute paths.
3. **Branch on `uname -s`:**
   - `Darwin` → call `ssh-add --apple-use-keychain <key>` (falls back to
     legacy `-K` on older macOS) for each not-yet-loaded key. The agent
     is already running under launchd; we just attach keys to it and
     point the Keychain at them.
   - `Linux` (or other Unix) → prefer `keychain` if available (with
     `--timeout <minutes>` from the key lifetime), else fall
     back to a single shared `ssh-agent` whose env vars are persisted in
     `~/.ssh/agent.env` (keys added with `ssh-add -t <seconds>`).
4. **Skip keys already loaded** by comparing fingerprints from
   `ssh-keygen -lf <key>` against `ssh-add -l`. Cheap and idempotent.

## Why `keychain` on Linux

`keychain` (from Funtoo) is a small wrapper around `ssh-agent` that:

- Starts one agent per user per boot; keys are forgotten after the key
  lifetime (`--timeout`, default 8 h), after which the next shell prompts
  once more.
- Caches the agent's `SSH_AUTH_SOCK` / `SSH_AGENT_PID` under
  `~/.keychain/<host>-sh` (POSIX) or `<host>-fish` (fish).
- Auto-loads named keys, prompting only when the key isn't already in
  the agent.
- Cleans up the cache when the agent dies (e.g. after reboot).

The alternative — bare `eval $(ssh-agent)` in rc — spawns a new agent
per shell, leading to N agents and N passphrase prompts per session.

## Why Keychain on macOS

macOS ships a launchd-managed `ssh-agent` user agent (defined in
`/System/Library/LaunchAgents/com.openssh.ssh-agent.plist`) that auto-
starts on login and lives as long as the user session. Adding a key
with `--apple-use-keychain` writes the passphrase to the **login
keychain** (`~/Library/Keychains/login.keychain-db`), which:

- Is unlocked automatically when the user logs in.
- Survives reboots and macOS upgrades.
- Is encrypted at rest with the user's login password.

The `Host *` block the installer adds:

```ssh
Host *
    AddKeysToAgent yes
    IgnoreUnknown UseKeychain
    UseKeychain yes
```

It stands at the end of the file. ssh uses the first value it finds, so each value
of yours wins.

The order matters: `IgnoreUnknown UseKeychain` must come before
`UseKeychain yes`, or an ssh build without Apple's Keychain patch rejects the
unknown option.

- `AddKeysToAgent yes`: any time `ssh` itself loads a new key (because
  you `ssh somewhere` and it picks an `IdentityFile`), it gets added
  to the agent automatically.
- `IgnoreUnknown UseKeychain`: keeps the config valid on Linux
  (where `UseKeychain` is unknown), so the same `~/.ssh/config` is
  portable across all your machines. ssh uses the first `IgnoreUnknown`
  line it sees, so an earlier one that does not list `UseKeychain`
  overrides this one. Then the installer does not change the file and says
  which line to complete: otherwise ssh could refuse the whole file. It also
  leaves a file with `Include` or `Match final` alone, and prints the block for
  you to add: it cannot know what those lines change.
- `UseKeychain yes`: when prompted for a passphrase, store it in
  Keychain after success.

## Linux fallback (no `keychain` installed)

If `keychain` is missing, the snippet uses this strategy:

1. Read `~/.ssh/agent.env` (a file containing `SSH_AUTH_SOCK=...;
   export SSH_AUTH_SOCK;`-style lines) if it exists.
2. Run `ssh-add -l`. If it succeeds, the agent is alive — done.
3. If the agent is unreachable, run `ssh-agent -s > ~/.ssh/agent.env`
   to start a fresh one, then re-source the file.
4. Add any configured keys not already loaded.

This gives almost the same UX as `keychain`, but with two caveats:

- Agent does not auto-detect a stale `~/.keychain/...-sh` after a reboot
  as cleanly as `keychain` does. The fallback handles this by checking
  socket liveness via `ssh-add -l` exit code.
- Agent isn't cleaned up on logout; processes may accumulate if you
  start many fresh agents (the snippet only starts one per stale state,
  so in practice it's fine).

Install `keychain` whenever possible — it's < 100 KB.

## Configuration knobs

| Variable                  | Default            | Effect                                                                  |
| ------------------------- | ------------------ | ----------------------------------------------------------------------- |
| `APP_CONFIGS_SSH_KEYS`    | `id_ed25519`       | Space-separated list of keys to auto-load. Bare names → `~/.ssh/<name>`. Absolute paths used as-is. |
| `APP_CONFIGS_SSH_KEY_LIFETIME` | `8`          | Hours the agent retains keys (Linux / WSL). `boot` (or `0`, or empty) disables the timeout. Keys stay loaded until the agent exits, which can happen at logout or reboot. Invalid values such as `abc` and `-1` use the default. On macOS the Keychain stores the passphrase and the loader re-adds the key at login. |

Set it in three places, in order of precedence:

1. Before sourcing the snippet in `~/.bashrc` / `~/.zshrc`:
   ```bash
   export APP_CONFIGS_SSH_KEYS="<github-key> <work-key>"
   export APP_CONFIGS_SSH_KEY_LIFETIME=24   # optional, hours; boot disables expiry
   ```
2. As a fish universal variable:
   ```fish
   set -Ux APP_CONFIGS_SSH_KEYS <github-key> <work-key>
   set -Ux APP_CONFIGS_SSH_KEY_LIFETIME 24   # optional, hours; boot disables expiry
   ```
3. Via the installer's environment, which writes (1) for you:
   ```bash
   APP_CONFIGS_SSH_KEYS="<github-key> work" \
       bash ops/unix/ssh-agent-setup.sh
   ```

A new lifetime applies to keys loaded after the change. Keys already in the
running agent keep their old lifetime until the agent restarts
(`keychain --clear`, or log out and back in).

Keys that ssh itself adds through `AddKeysToAgent yes` (the macOS `Host *`
block) get **no** lifetime, whatever this variable says. Use
`AddKeysToAgent 8h` in `~/.ssh/config` to match the default.

After a key expires, an already open shell or tmux pane has ssh ask for the
passphrase on every use. Open a new shell, or run `keychain <key>`, to load it
once again.

### Choosing the shell to wire

`APP_CONFIGS_SSH_SHELL` (`bash`, `zsh` or `fish`) is an install-time
override for which shell's rc file the installer wires; it is not read by the
snippet at run time. Without it the installer uses your login shell from
`/etc/passwd`, then `$SHELL`. Any other shell is an error that aborts before
any file is touched, and the message names the override. `--remove` needs no
shell: it cleans every rc file.

```bash
APP_CONFIGS_SSH_SHELL=zsh bash ops/unix/ssh-agent-setup.sh
```

## Idempotency rules

- The bash/zsh rc block is delimited by:
  ```
  # >>> app-configs ssh-agent >>>
  ...
  # <<< app-configs ssh-agent <<<
  ```
  The installer strips the block before re-writing it, so running the
  installer twice never duplicates lines.
- The fish snippet is a single `.fish` file in `conf.d`. Re-running the
  installer overwrites it.
- The macOS `~/.ssh/config` block uses the same `# >>> ... <<<` markers.
  The installer always manages its own block: each run removes the old
  block and writes a fresh one, regardless of other `UseKeychain` lines in
  the config. If the markers are unpaired (begin without end or vice versa),
  duplicated or nested, it stops and leaves the file unchanged.

## Rollback

```bash
bash ops/unix/ssh-agent-setup.sh --remove
```

Removes only what the installer created, and never a chezmoi-managed file:

- The marker-delimited block from `~/.bashrc`, `~/.bash_profile`, `~/.zshrc`
  (skipped for any of them that chezmoi manages).
- `~/.config/app-configs/ssh-agent.sh` and
  `~/.config/fish/conf.d/ssh-agent.fish`, only when the file is identical to
  the repo snippet and not chezmoi-managed. A file that differs is kept with
  a warning.
- The marker block in `~/.ssh/config` on macOS.

Does **not** touch:

- Keys themselves (`~/.ssh/*`).
- Existing macOS Keychain entries (use Keychain Access.app → delete
  the "SSH:" entry).
- The `keychain` apt/dnf/brew package.

To also forget the passphrase on macOS:

```bash
security delete-generic-password -l "SSH: $HOME/.ssh/<github-key>"
```

To also forget on Linux (clear running agent):

```bash
ssh-add -D       # drop all keys from the running agent
keychain --clear # clear keychain cache; next shell will re-prompt
```

## Troubleshooting

Both recipes are opt-in edits to your own `~/.ssh/config`. The installer does
not write them and its behaviour is unchanged.

### "Permission denied to <other account>" (several accounts on one host)

With several keys loaded, ssh offers every agent key in turn and the host
accepts the first one it knows, which may belong to a different account. Pin
the key for that host with `IdentitiesOnly yes` in a specific `Host` block,
not in `Host *`:

```ssh
Host github-work
    HostName github.com
    User git
    IdentityFile ~/.ssh/<work-key>
    IdentitiesOnly yes
```

Then use `git@github-work:<org>/<repo>.git` as the remote. `ssh -T git@github-work`
shows which account answered.

### GitLab: "bad signature for RSA key" / host key warnings after an update

Some OpenSSH and GitLab combinations fail when ssh rewrites known_hosts
entries (`UpdateHostKeys`). Turn that off for the GitLab host only:

```ssh
Host gitlab.com
    UpdateHostKeys no
```

Use your own GitLab hostname for a self-hosted instance.

## See also

- `docs/guides/shell-setup.md` — Zsh/Starship/Oh-My-Zsh baseline.
- [`man ssh_config`](https://man.openbsd.org/ssh_config) — full directive list.
- [keychain upstream](https://www.funtoo.org/Keychain) — Funtoo's
  reference page.
