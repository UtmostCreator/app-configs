---
documentation:
  schema_version: 1
  id: DOC-0163
  kind: guide
  status: active
  summary: "Prepare a Kopia backup: what to include, what to leave out, and how to check the list"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Prepare a backup: what to include and what to leave out

This page helps you write two lists before a Kopia backup: the folders to save,
and the parts of them to leave out. It does not make a backup, and neither does
`sys-backup` yet. The reasons and safety rules are in
[ADR-0086](../architecture/decisions/0086-backup-scope-verification-and-recovery.md);
the commands that make, check and restore one are in
[T-0090](../work/active/T-0090-sys-backup/ticket.md#kopia-commands).

Keep your own lists outside this public repository: they name projects, and where
keys are.

## 1. List what to save

Include a folder when you could not get it back from somewhere else.

| Group | Look here | Easy to miss |
| --- | --- | --- |
| Keys and logins | Password vault and its key file, `~/.ssh`, `~/.gnupg`, `~/.local/share/keyrings` | Two-factor recovery codes, login files of small tools in hidden folders, a vault copy in `~/Downloads` |
| Projects | Your projects folder | Projects without a server, uncommitted work, stashes, `.env`, local Git hooks, worktrees kept in another folder |
| Settings and history | `~/.config`, shell history, AI sessions | Browser profile, Syncthing identity, tools in `~/.local/bin` that nothing else installs |
| Databases | Docker volumes, local databases | Export them. A copy made while they run can be unusable |
| System, needs administrator rights | `/etc/nixos`, saved Wi-Fi networks, Bluetooth pairings | |
| Loose files | Your home folder itself, `~/Downloads`, `~/Archive` | |

Then check what exists only on this computer. This reads and changes nothing:

```bash
sys-backup projects
```

It needs your private list, and says how to make it when there is none. Folders that only hold a downloaded program can stay out.

## 2. List what to leave out

These hold files that a command makes again. Checked in about 50 projects on
2026-12-28: the only tracked files in them were compiled Python files. Start with them:

```gitignore
node_modules
.venv
__pycache__
.pytest_cache
.mypy_cache
.ruff_cache
.gradle
.kotlin
.next
.nuxt
.turbo
```

For `~/.config` only, browsers and desktop apps make these again:

```gitignore
Cache
Code Cache
GPUCache
CachedData
CachedExtensionVSIXs
Crash Reports
```

**Never leave these out by name everywhere:** `.git`, `.env`, `vendor`, `dist`, `build`,
`data`, `logs`, `tmp`, `*.db`, `*.sqlite`, `*.zip`. In that check most `vendor`
folders, and more than a third of the `build` folders, held files that Git
tracks. Name the exact path instead, such as `/my-app/build`, after this command
prints nothing in that project:

```bash
git ls-files -- '*vendor/*' '*dist/*' '*build/*'
```

Do not reuse these lists for a backup:

- **`.gitignore`:** what Git ignores often exists only here.
- **Lists made for searching or bundling code,** such as RestSift's: they skip `vendor`, `dist`, `logs` and `tmp`.

## 3. Know how Kopia reads the list

Put the list in a file named `.kopiaignore` at the top of the folder you back up.
Tested with Kopia 0.23.1 on Linux and made-up files, on 2026-12-28:

| Rule or situation | Result |
| --- | --- |
| `node_modules` or `node_modules/` | Left out at every depth |
| `/build` | Left out only at the top; `a/build` is saved |
| `.kopiaignore` is a link to a file | Works |
| That link points nowhere | The backup stops with an error |
| `!name` in the file, when a Kopia policy leaves `name` out | `name` is saved again |
| A folder with a valid `CACHEDIR.TAG` | Left out by default, without being on your list |
| A `CACHEDIR.TAG` with other text in it | Saved |

Another program can put a `CACHEDIR.TAG` in a folder. To let only your own list
decide, set `--ignore-cache-dirs=false` in the Kopia policy. Leave it on if you
prefer less to maintain, and read the preview below.

**Kopia deletes older backups by its own history rule each time it makes a new
one.** Set the history before the first backup, as
[ADR-0086](../architecture/decisions/0086-backup-scope-verification-and-recovery.md#6-stages-of-a-backup) says.

## 4. Check the list before you trust it

1. Close the browser, chat, notes and AI apps. Their databases are open while they run, and Kopia does not warn when a file changes.
2. Look for files you cannot read. The command should print nothing:

   ```bash
   find FOLDER ! -type l ! -readable
   ```

   `FOLDER` is the folder to back up. On macOS this needs GNU `find`.
3. Connect to your repository, then preview. This saves none of your files:

   ```bash
   kopia snapshot estimate FOLDER
   ```

   Compare the size with what you expect, and read the folders it leaves out. Stop if one of them holds your own work.
4. Links are saved as links. If a link points outside your list, add the folder it points to.

## 5. Before you need it

- Keep the backup password on paper, away from the computer. If it is only in the vault, and the vault is only in the backup, neither opens.
- Make sure you can install Kopia on another computer without this one.
- Restore to a new folder first. A usual order is vault, SSH and GPG keys, this repository, settings, projects, databases.
- A backup counts only after you restored files from it and compared them. Make a new one before you reinstall a system or wipe a disk.

## Not tested

These lists on macOS or WSL2, and a full restore of settings and databases on another computer.
