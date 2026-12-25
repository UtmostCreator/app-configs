---
documentation:
  schema_version: 1
  id: DOC-0037
  kind: guide
  status: active
  summary: "NixOS system rebuild (`nixos-rebuild`)"
  review:
    approval_ref: unknown
    summary_by: agent
---

# NixOS system rebuild (`nixos-rebuild`)

On **linux-niri**, rebuild the complete system and integrated Home Manager user from the reviewed checkout. On the working PC use `bash ops/install.sh --host linux-niri` to build. On the installed laptop use the target-specific boot/recovery procedure. [Niri runbook](niri-install.md)

The rest of this page describes the **existing GNOME desktop**. Its standalone Home Manager output manages the user environment, while its system configuration lives in `/etc/nixos`.

Two layers, two commands:

| Layer | Owns | Apply with | In this repo? |
| --- | --- | --- | --- |
| User environment | CLI/GUI packages, dotfiles, fish/atuin/starship config | `home-manager switch -b hm-bak --flake ./nix#linux-desktop` (automated by `ops/install.sh`) | **Yes** (`nix/`) |
| NixOS system | login shell, services, users, `nix.gc`, `trusted-users`, kernel, bootloader | `sudo nixos-rebuild switch` | **No** (`/etc/nixos/`) — you own it |

Standalone Home Manager also serves non-NixOS systems. Each NixOS host can choose its own integration independently.

## What `nixos-rebuild` does

From the official manual: it builds the system described by
`/etc/nixos/{configuration.nix,flake.nix}` into `/nix/store`, runs the
activation script, and stops/(re)starts system services as needed. **Every
time you change the system config you must run `nixos-rebuild`** for it to take
effect.

### Subcommands (when to use which)

| Command | Effect | Use when |
| --- | --- | --- |
| `sudo nixos-rebuild switch` | Build + activate now + set as **boot default** | Normal apply. Persists across reboot. |
| `sudo nixos-rebuild test` | Build + activate now, **not** added to boot menu | Risky change you want to try; reverts on reboot. |
| `sudo nixos-rebuild boot` | Build + set boot default, **don't activate now** | Kernel/driver change to take effect on next boot. |
| `sudo nixos-rebuild dry-activate` | Build + show what activation *would* do | Preview service restarts before committing. |
| `sudo nixos-rebuild build` | Build only, no activation | Just check it compiles. |
| `sudo nixos-rebuild switch --rollback` | Activate the **previous** generation | Undo a bad system change. |
| `nixos-rebuild list-generations` | List system generations | See history / pick a rollback target. |

Flake-based systems (this machine is one — `/etc/nixos/flake.nix` exists) take
`--flake`:

```bash
sudo nixos-rebuild switch --flake /etc/nixos#nixos
```

`nh` (installed by this repo) is a friendlier wrapper:

```bash
nh os switch /etc/nixos      # = nixos-rebuild switch, nicer output + diff
nh os boot   /etc/nixos
```

## Update the system packages

`sys-update` updates your programs, not this system: the desktop has its own
`/etc/nixos/flake.lock`. When the running system is more than 30 days old,
`sys-update` warns you and names this page.

At the end the computer starts a system built from today's packages, and the old
one stays in the boot menu.

> **Not tested as a whole yet.** These steps were written on 2026-12-24 and have not
> been run on the desktop from start to end.

**Before you start:** you need `sudo`, internet access, enough free space for a second
system, and time to restart. Run no other big build at the same time. Already installed
the new version? Then only the restart in step 4 is left.

1. Look for passwords, tokens or keys in the file that only root can read. The build
   copies the whole folder to `/nix/store`, which every user of this computer can read.
   Stop if you find one.

   ```bash
   sudo less /etc/nixos/app-configs-extra.nix
   ```

2. Build the new system in a copy. This changes nothing in `/etc/nixos` or in the running
   system. The commands need Bash, so start it first and keep this window open.

   ```bash
   bash
   ```

   ```bash
   work=$(mktemp -d) &&
   sudo cp -rL /etc/nixos/. "$work"/ &&
   sudo chown -R "$(id -u)" "$work" &&
   cd "$work" &&
   nix flake update &&
   nix build "path:$work#nixosConfigurations.nixos.config.system.build.toplevel" &&
   nix store diff-closures /run/current-system ./result
   ```

   The last command lists what changes. Look at the kernel, the NVIDIA driver, GNOME,
   systemd and everything that is removed. If a command fails, stop: nothing was installed.

3. Install it for the next start. This keeps a copy of the old lock and replaces the
   real one. The running system does not change yet. If the last command fails, copy
   `/etc/nixos/flake.lock.before` back.

   ```bash
   sudo cp /etc/nixos/flake.lock /etc/nixos/flake.lock.before &&
   sudo cp "$work/flake.lock" /etc/nixos/flake.lock &&
   sudo nixos-rebuild boot --flake /etc/nixos#nixos
   ```

4. Restart when you have time to fix a problem. Then check the date in the version, and
   that no service failed.

   ```bash
   nixos-version
   systemctl --failed
   ```

**If it does not work,** choose the previous version in the boot menu. To keep it, make
it the default again and put the old lock back:

```bash
sudo nixos-rebuild switch --rollback
sudo cp /etc/nixos/flake.lock.before /etc/nixos/flake.lock
```

This brings back programs and system settings, not your files. Do no clean-up until the
new version has worked for a few days.

## When is a system rebuild REQUIRED?

Run `sudo nixos-rebuild switch` after editing `/etc/nixos/*` for any of these.
The repo install (`ops/install.sh`) does **not** do these automatically
because they are system-level and need `sudo`:

1. **Make fish the login shell** (recommended after install — see below).
2. **System-level garbage collection / store optimise timer**
   (`nix.gc.automatic`, `nix.optimise.automatic`).
3. **Kernel, drivers, bootloader, file systems** → use `boot`, then reboot.
4. **System services / daemons** (docker daemon, ssh, networking).
5. **New users or user shell changes.**

You do **not** need a system rebuild for: installing/removing the CLI/GUI apps
this repo manages, or changing dotfiles — those are `home-manager switch` +
`chezmoi apply`, both automated.

## Recommended system snippet for this setup

`sudo sys-setup --apply` sets all of this for you. To do it by hand instead, add this to
`/etc/nixos/configuration.nix` (inside the top-level attrset), then rebuild:

> The weekly clean-up has no age limit, so it never deletes a rollback version ([ADR-0063](../../architecture/decisions/0063-nixos-recovery-retention.md)).

```nix
{
  # 1. fish as a registered shell + the login shell for your user.
  programs.fish.enable = true;
  users.users.utmostcreator.shell = pkgs.fish;

  # 2. Declarative, scheduled, NON-destructive store maintenance.
  nix.gc = {
    automatic = true;
    dates = "weekly";
  };
  nix.optimise.automatic = true;

  # 3. After a power cut, a new program is complete or not there.
  nix.settings.fsync-store-paths = true;
}
```

Apply it:

```bash
sudo nixos-rebuild switch --flake /etc/nixos#nixos    # flake system
# or, non-flake systems:
sudo nixos-rebuild switch
```

### Who owns which file

| File in `/etc/nixos` | Owner |
| --- | --- |
| `configuration.nix` | You. `sys-setup` only adds one import, when your system does not load its file yet |
| `flake.nix` and every file with another name | You. `sys-setup` never changes them |
| `app-configs-*.nix` | `sys-setup`. The first line says so, and the next run replaces the file |

Put your own settings in `configuration.nix` or in a file with a name of your own. Did you
write an `app-configs-*.nix` yourself? The report names it, and `--apply` stops before
any change. Rename your file, or allow it for that one file with
`sudo sys-setup --apply --replace=app-configs-docker.nix`. The script then compares its backup with
the file, replaces it and prints where the backup is.

### Which value counts

A value in your own files replaces ours, also one with `lib.mkDefault`. Exceptions:

- **Lists that Nix joins**, such as `trusted-users` and `environment.systemPackages`: both parts count.
- **The time zone:** the NixOS installer already writes one, so ours is stronger. Yours needs
  `lib.mkForce`, or use `sudo SYSTEM_TIMEZONE=Area/City sys-setup --apply`.
- **Two values of yours that differ:** NixOS refuses to build, and `sys-setup` puts every file back.

### Do you need to be a trusted user?

No. Installing, updating, rolling back and cleaning up work without it. A user in
`trusted-users` can do everything that root can, without a password
([Nix manual](https://nix.dev/manual/nix/latest/command-ref/conf-file.html#conf-trusted-users)).

It is needed when a command of yours changes a protected setting of Nix. An example is a
download server whose signature your system does not know. If you need that often, add its key
to the system instead. To allow it for your user:

```bash
sudo TRUST_USER=1 sys-setup --apply    # TRUST_USER=0 takes it back
```

Versions before 2026-12-25 always added your user. `sys-setup` keeps that entry and names it,
until you turn it off.

### What the power-cut protection costs

With `fsync-store-paths`, Nix waits for the disk with every new package, also in downloads and
builds. Copying 420 MB to an SSD took about 4.5 seconds, and 0.8 without it (5.6 times as long).
Most of that work comes later anyway: with a full write to disk at the end it was 4.5 to 7.3
against 3.8 to 4.5 seconds. A whole update has not been measured. To turn it off, set
`nix.settings.fsync-store-paths = false;` in `configuration.nix`.

## Do I need to reboot?

- **Usually no.** `switch` activates immediately; most changes (packages,
  shells, most services) take effect without a reboot. Open a **new terminal**
  to pick up a login-shell change.
- **Reboot required** for: kernel updates, bootloader/initrd changes, some
  GPU/driver and firmware changes, or anything applied with `boot` instead of
  `switch`.
- After a kernel/driver change: `sudo nixos-rebuild boot && sudo reboot`.

## Confirm system readiness after a rebuild

```bash
nixos-rebuild list-generations | head        # new generation is "Current"
systemctl --failed                            # no failed system units
systemctl --user --failed                     # no failed user units
echo $SHELL                                    # fish, after login-shell change + new login
nix-collect-garbage --dry-run 2>/dev/null | tail -1   # GC sanity (optional)
```

If something is wrong, roll back instantly:

```bash
sudo nixos-rebuild switch --rollback
```

## Dual-boot with Windows (optional)

This repo ships an **opt-in** NixOS module and a **read-only** detector for a
safe Windows + Linux boot menu via systemd-boot (the bootloader this machine
already uses). Nothing here runs automatically — it is config you apply to
`/etc/nixos` yourself.

- Module: `nix/modules/nixos/dual-boot.nix` (options under `myConfig.dualBoot`).
  Inert unless `enable = true`, so single-OS users can ignore it.
- Detector: `ops/detect-os-disks.sh` — scans disks live (read-only) and
  prints a suggested `myConfig.dualBoot` snippet. It never writes config and
  never touches the bootloader.

### 1. Detect what you have

```bash
bash ops/detect-os-disks.sh            # human report + suggested snippet
AI_OUTPUT=json bash ops/detect-os-disks.sh   # machine-readable
```

It reports, per physical disk, whether it holds Windows or Linux, marks the
disk the current OS booted from, and tells you whether Windows is on the **same**
disk/ESP as NixOS or a **separate** one.

### 2. Enable the module in `/etc/nixos`

Import it and set the options the detector suggested. Two cases:

**Same disk/ESP** (systemd-boot auto-detects Windows — fully reproducible):

```nix
myConfig.dualBoot.enable = true;
```

**Separate disk** (Windows on its own ESP — needs a one-time device handle):

```nix
myConfig.dualBoot = {
  enable = true;
  windowsOnSeparateDisk = true;
  # windowsDeviceHandle = "HD0c1";  # discover it once (step 3)
};
```

> systemd-boot cannot load an EFI binary from another disk's ESP directly, so
> the separate-disk path chainloads Windows **read-only** via the EDK2 UEFI
> Shell. Neither OS can overwrite the other's ESP: systemd-boot only ever writes
> to its own ESP (`/boot` here), and Windows lives on its own disk.

### 3. Discover `windowsDeviceHandle` (separate disk only)

1. Set `windowsOnSeparateDisk = true` (this adds the EDK2 UEFI Shell entry),
   then `sudo nixos-rebuild boot --flake /etc/nixos#nixos`.
2. Reboot, choose **"EDK2 UEFI Shell"** from the systemd-boot menu.
3. Run `map -c` to list consistent device handles (e.g. `HD0c1`).
4. For each handle, run `ls HD0c1:\EFI`; the Windows ESP has a `Microsoft` dir.
5. Confirm with `HD0c1:\EFI\Microsoft\Boot\Bootmgfw.efi` (Windows should boot).
6. Put that handle in `windowsDeviceHandle`, then
   `sudo nixos-rebuild switch --flake /etc/nixos#nixos`.

### 4. Make NixOS the default and set menu order

The module sets `boot.loader.efi.canTouchEfiVariables = true`, so after a
rebuild **`efibootmgr` is available** on the system and the NixOS UEFI entry is
registered. To make NixOS the firmware default (instead of Windows):

```bash
efibootmgr                       # list entries; note the NixOS + Windows IDs
sudo efibootmgr -o 0001,0000     # boot order: NixOS first, then Windows (use YOUR ids)
```

Within the systemd-boot menu itself, NixOS sorts ahead of the Windows entry by
default; `myConfig.dualBoot.timeout` (default 5s) controls the menu wait.

> Rollback: every `nixos-rebuild switch` creates a generation; pick an older one
> from the boot menu or run `sudo nixos-rebuild switch --rollback`. The boot
> order change is reversible with another `efibootmgr -o`.

## Where this fits in the install flow

1. `bash ops/install.sh` — user env (packages + dotfiles + fish config).
   *Fully automated, no sudo.*
2. **(optional, recommended)** edit `/etc/nixos/configuration.nix` with the
   snippet above and run `sudo nixos-rebuild switch` — makes fish the login
   shell and enables system GC.
3. Open a new terminal (or reboot if a kernel/driver changed). Run the
   readiness checks above.

See `docs/getting-started/install.md` for the end-to-end timeline and
`docs/platforms/nixos/install.md` for NixOS failure modes.
