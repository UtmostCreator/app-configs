---
documentation:
  schema_version: 1
  id: DOC-0137
  kind: reference
  status: active
  summary: "Plain meanings of Nix, desktop and recovery terms, and what each undo command restores"
  review:
    approval_ref: unknown
    summary_by: agent
---

# Glossary

What does this word mean in this repository? Each entry gives a short meaning and links to the page that owns the details.

**Trying to undo something?** Start with [Which undo do I need?](#which-undo-do-i-need)

## Which undo do I need?

"Rollback" means different things on different machines. First decide what broke, then pick the row.

| What broke | Use | What it changes | What it does not change |
| --- | --- | --- | --- |
| Your programs or user services after `sys-update`, on a standalone Home Manager host | `sys-update rollback` | Reactivates the recorded previous user generation if available and restores eligible recorded pins | The operating system and your dotfiles. It prints the dotfile snapshot path for manual recovery |
| The system on the Niri laptop | `sys-update rollback <number>` | Selects that whole system for the **next boot only** | The running session, until you reboot. The permanent default |
| The system on the Niri laptop, and it does not start | Hold **Space** at startup and choose an earlier entry with the same graphics variant | Which system starts this time | Your files |
| The system on the GNOME desktop | `sudo nixos-rebuild switch --rollback` | Switches to the previous system **now** | Your Home Manager profile, which is separate there |
| macOS after `sys-update` | `sys-update rollback`, then the `sudo …/activate` command it prints if the previous system is available | Rollback restores eligible recorded pins. The activation command switches the system | Dotfiles require a separate restore |
| A file in your home, on the Btrfs Niri profile | A Snapper snapshot | The file you copy back | Anything, if the disk itself is lost: snapshots are on the same disk |
| A lost or broken disk | A Kopia backup on separate storage | The data included in the backup | [Full independent recovery is still open](../work/active/T-0080-backup-and-restore-proof/ticket.md) |

Details: [undo an update](../getting-started/install.md#undo-an-update) · [system rebuild](../platforms/nixos/rebuild.md) · [Niri laptop](../platforms/nixos/niri-first-boot-handoff.md#adopt-this-profile-on-an-existing-niri-installation) · [recover one file](../platforms/nixos/niri-install.md#recover-one-file-from-a-local-home-snapshot) · [backup decision](../architecture/decisions/0033-communication-sync-notes-and-backup.md)

**A generation is not a backup.** It brings back programs and settings built by Nix. It does not bring back documents you deleted.

## Nix

### Store path

One built item under `/nix/store`, such as `/nix/store/…-git-2.38.1`. [Nix glossary](https://nix.dev/manual/nix/latest/glossary)

### Closure

A store path plus everything it needs, directly or indirectly. Copying a system's closure copies all the software that system needs to run. It does not include your documents. [Nix glossary](https://nix.dev/manual/nix/latest/glossary)

### Generation

A numbered, saved version of a profile. This repository has **two kinds**: system generations (the whole NixOS system) and Home Manager generations (your user programs and settings). On the GNOME desktop they are separate. On the Niri laptop, Home Manager is part of the system. [Which layer owns what](../platforms/nixos/rebuild.md)

### Garbage collection (GC)

Deleting store paths that nothing refers to any more. Deleting old generations first is what makes their software removable. An age limit can therefore remove the last system known to work. [ADR-0063](../architecture/decisions/0063-nixos-recovery-retention.md) says not to do that for system generations; the setup script does not follow it yet.

### GC root

A link that tells Nix to keep a closure. `sys-update` creates one for the previous Home Manager generation or macOS system. The [Niri recovery procedure](../platforms/nixos/niri-install.md#5-prove-recovery-before-selecting-a-shell) also shows how to protect a boot-tested closure and retain its boot entry.

### Substituter

A place Nix can download ready-made builds from instead of building them, usually called a binary cache. A valid signature shows who built something, not that it is safe. [ADR-0075](../architecture/decisions/0075-nix-binary-caches-and-trust.md)

### Activation

Making a finished build the one in use: switching links and restarting services. **Building changes nothing on your running system; activating does.** [Rebuild subcommands](../platforms/nixos/rebuild.md#subcommands-when-to-use-which)

## Desktop

### Greeter

The login screen. The Niri laptop uses tuigreet, and the GNOME desktop uses GDM. A greeter starts your session; a **screen locker** protects one that is already running. [ADR-0041](../architecture/decisions/0041-login-greeter-gdm-greetd-tuigreet-regreet.md)

### Portal

A background service that applications ask for desktop features such as choosing a file or sharing the screen. The Niri laptop uses a GNOME-named portal for screen sharing. That does **not** mean the GNOME desktop is installed. [ADR-0047](../architecture/decisions/0047-gnome-dependency-retirement-and-wayland-components.md)

## Memory limits

### Slice

A named group of running programs that share limits. For example, `app-terminals.slice` holds the terminal tabs. A slice can sit inside another, and then both limits apply. [systemd manual](https://www.freedesktop.org/software/systemd/man/latest/systemd.slice.html)

### Scope

A smaller group for programs that were started together, such as one Ghostty tab. If one tab uses too much memory, its own limit can stop it without closing the others. If the shared slice runs out, a different tab may be the one stopped. [Limits in use](../platforms/nixos/desktop-stability.md#fixed-in-this-repo)

## Adding a term

Add a term only when at least two pages need it. Write one or two sentences, then link to the page that owns the details. Do not copy limits, versions or settings here, because they change.
