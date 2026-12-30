---
documentation:
  schema_version: 1
  id: DOC-0167
  kind: plan
  status: blocked
  summary: "NixOS-WSL into the flake: phases with their files, gates, checks and way back"
  relations:
    related: [T-0029]
  review:
    approval_ref: unknown
    summary_by: agent
---

# NixOS-WSL as a computer of the flake: plan

Status: blocked on the owner's answers below
Designed against: `12ffa9c6`
Date: 2026-12-30

**Result:** this repository describes the WSL system, as it already does for the Niri laptop. One lock file covers it, and a rollback covers the whole system.

**Why, and what must be included (P0 to P3):** [ADR-0092](../../../architecture/decisions/0092-nixos-system-configuration-owner.md#what-the-wsl-move-must-include). **How others do it:** [research page](../../../research/ideas-from-public-configs.md).

**Not included:** Home Manager stays a separate step. No image of our own, no change to Windows, and nothing for GNOME.

## Questions for the owner

| Question | Recommended | Needed before |
| --- | --- | --- |
| May WSL become a normal computer of the flake? (question 22 in [T-0105](../T-0105-owner-questions/ticket.md)) | Yes | Phase 2 |
| Shall `sudo` in WSL ask for a password? | Yes | Phase 2 |
| May the copy move and change to our newer packages in one step? | Yes for the copy. The real WSL takes two steps | Phase 3 |

## Delivery order

| Phase | Who | Changes | Go on when | Way back |
| --- | --- | --- | --- | --- |
| 1. Record | Agent on the WSL computer | Nothing | The values below are known | Not needed |
| 2. Code | Agent | Repository | It builds, and the old scripts refuse a moved system | Revert the commit |
| 3. Trial | Owner and agent | A copy, `NixOS-test` | Every check passes, and going back worked | Delete the copy |
| 4. Real WSL | Owner | The real `NixOS` | The same checks pass | Previous version, recovery shell, then the export |
| 5. Clean up | Agent, then owner | Repository, then WSL | Some days of normal use | Revert the commit |

Stop when a check fails, or when the trial needs more code than it removes.

## Phase 1: record

Run inside WSL: `id`, `getent passwd nixos`, `nixos-version`, `systemctl --failed`, `nixos-rebuild list-generations`, `findmnt`, and `sudo -k true` to see whether it asks for a password.

`sudo passwd -S <user>` must show `P`: the user has a password. If not, set one before phase 3, or `sudo` can lock you out. In PowerShell: `wsl -d NixOS -u root passwd <user>`.

Then take these values, not the files. **First the owner checks `/etc/nixos` for passwords, hashes, tokens and keys. No agent opens those files before that.**

| From | Take |
| --- | --- |
| `configuration.nix` | `system.stateVersion`, the computer name, every `wsl.*` line, anything added by hand |
| `app-configs-extra.nix` | The settings listed at its top: time zone, linger, trust, Docker, Tailscale |
| `id` | The user ID, if it is not 1000: set `users.users.<name>.uid`. The main group and its ID must stay the same too |


Do not copy the other `app-configs-*.nix`: they are copies of `nix/modules/nixos/`. `personal.yaml`, `~/.ssh`, tokens and exports never go into Git.

## Phase 2: code

In `nix/flake.nix`:

```nix
# inputs
nixos-wsl = {
  url = "github:nix-community/NixOS-WSL/main";
  inputs.nixpkgs.follows = "nixpkgs";
};

# outputs
nixosConfigurations.wsl-nixos = nixpkgs.lib.nixosSystem {
  specialArgs = { inherit inputs self vars; };
  modules = [
    inputs.nixos-wsl.nixosModules.default
    ./hosts/wsl-nixos/system.nix
  ];
};
```

New file `nix/hosts/wsl-nixos/system.nix`:

```nix
{ vars, ... }:
{
  imports = [
    ../../modules/nixos/system-setup.nix
    ../../modules/nixos/docker.nix
    ../../modules/nixos/wsl.nix
  ];
  nixpkgs.hostPlatform = "x86_64-linux";
  networking.hostName = "nixos"; # the real value
  system.stateVersion = "26.05"; # the real value; never raise it
  wsl.enable = true;
  wsl.ssh-agent.enable = true;
  security.sudo.wheelNeedsPassword = true; # if the owner agrees
  myConfig.systemSetup = {
    user = vars.username;
    timeZone = "Europe/London";
    linger = false; # the value from phase 1; sys-setup leaves it off without Tailscale
    wsl = true;
  };
}
```


What is known about this code: with NixOS-WSL revision `b0fdca8b` it built on 2026-12-30 on the Niri laptop, in a copy of the repository. It was never started. Release 2605.7.2 does not build: it stops at an assertion about `boot.bootspec.enable`.

Tasks:

- [ ] Add the code with the values from phase 1. Run `git add` on the new file before evaluating.
- [ ] The new input adds entries to `flake.lock`. Tell the owner, and change no other input.
- [ ] `ops/system-setup.sh --apply` and `ops/windows/bootstrap.ps1` refuse a system that this repository describes, with a test for each. Write down first how they recognise one.
- [ ] `ops/update-all.sh` builds, activates and rolls back the WSL system too. This needs the full Bash suite. It may be a separate commit, but comes before phase 4.
- [ ] `nix flake check ./nix` and the system build pass, and an independent review passes.

## Phase 3: trial on a copy

You need: PowerShell on the Windows computer, and free disk space for two more copies of the WSL disk. `<folder>` is a private Windows folder that no cloud service copies: the export holds keys. `<new folder>` is an empty folder for the copy.

1. The owner exports WSL.

   **Save all work first. This stops every WSL distribution, and an agent that runs inside one.**

   ```powershell
   wsl --shutdown
   wsl --export NixOS <folder>\nixos.vhdx --format vhd
   ```

2. Import it under another name. This copies the file, so the export stays as it is:

   ```powershell
   wsl --import NixOS-test <new folder> <folder>\nixos.vhdx --vhd
   ```

   Do not run both distributions at once: they start the same services.

3. Open the copy with `wsl -d NixOS-test`. Both distributions look alike, so go on only when `echo $WSL_DISTRO_NAME` prints `NixOS-test`. Check this again each time you open it. Its repository must contain the commit of phase 2.

   Build and compare. This activates nothing:

   ```bash
   nixos-rebuild build --flake ./nix#wsl-nixos
   nix store diff-closures /run/current-system ./result
   ```

   Expect many newer versions. Stop when something is missing that you use.

4. Activate it for the next start:

   ```bash
   nixos-rebuild boot --sudo --flake ./nix#wsl-nixos
   ```

   Then run `wsl --terminate NixOS-test` in PowerShell, open it again and do the [checks](#checks).

5. Go back once with `sudo nixos-rebuild boot --rollback`, restart and check. Then activate the new version again.

Two faults that others had, with their repair. Add one only if you see the fault; both built together on 2026-12-30:

| Fault | Repair | Source |
| --- | --- | --- |
| `nixos-rebuild switch` hangs while it reloads D-Bus | `services.dbus.implementation = "dbus";`. Activate it with `nixos-rebuild boot` and restart WSL: `switch` refuses this change | [tskovlund](https://github.com/tskovlund/nix-config/blob/be3bf35f1326afebe7fba54465aca4cc26f2e48e/hosts/wsl/default.nix) |
| VS Code cannot start its WSL part, because `uname` is missing | `wsl.extraBin = [ { src = "${pkgs.coreutils}/bin/uname"; } ];`, and `pkgs` beside `vars` in the first line of the file | [user3301](https://github.com/user3301/dotfiles/blob/b713cd0cc5f71c61c7b1a41b04f2c169b8cf98f3/hosts/nixos-wsl/configuration.nix) |

If it does not start, open the recovery shell from PowerShell. `<N>` is the number of an older version from `nixos-rebuild list-generations`. Without `--system` at the end it would use the version that does not start:

```powershell
wsl -d NixOS-test --system --user root -- /mnt/wslg/distro/bin/nixos-wsl-recovery --system /nix/var/nix/profiles/system-<N>-link
```

Inside it, run `nixos-rebuild boot --rollback`. Then run `wsl --terminate NixOS-test` and open it again. This was not tested. If it fails, import the export under a new name, such as `NixOS-test2`, into another empty folder.

## Phase 4: the real WSL

Only after a clear yes from the owner for this step. Do not start until the way to keep today's package versions is written here and was tried on the copy. Make a new export and keep it.

1. Move with the package versions that WSL has now, and explain every difference.
2. Change to the versions of the repository as a second step.

Do the checks after each. How step 1 keeps today's versions is still open: the values from phase 1 decide it.

## Checks

- [ ] The user ID, main group, mounts and failed services are the same as in phase 1, and your files still belong to you.
- [ ] fish is the login shell, and `sudo` behaves as the owner chose.
- [ ] `git fetch` over SSH and a signed commit work with the key in Windows, also in a new fish window. Our own key loader must not replace the agent.
- [ ] A link opens in Windows, copying reaches Windows, and VS Code connects.
- [ ] `sys-readiness` reports no new problem.
- [ ] The previous version and the recovery shell both started.
- [ ] `sys-setup --apply` refuses.
- [ ] Phase 4 only: `bootstrap.ps1 -DryRun` refuses. **Never run `bootstrap.ps1` during the trial: it always works on the real `NixOS`.**
- [ ] `sys-update` covers the system.

## Phase 5: clean up

Each row needs the owner's yes. Never run `wsl --unregister` from a script: it deletes everything in the distribution.

| Where | What | When |
| --- | --- | --- |
| WSL computer | `/etc/nixos/app-configs-*.nix` and their backups, `NixOS-test`, old exports | After some days of normal use |
| `ops/windows/bootstrap.ps1` | Step 9 applies the flake instead of `system-setup.sh`; its tests follow | First, or a new installation has no system layer |
| `ops/system-setup.sh` | The WSL parts, their tests and `system-setup-old-wsl-module.golden` | After that |
| `ops/install.sh`, `ops/readiness.sh`, `ops/wsl-check.sh`, `docs/platforms/wsl/` | The advice to run `sys-setup` on WSL | With the same change |
| `ops/system-setup.sh`, `sys-setup`, `system-setup.bats` as a whole | Not yet: the GNOME desktop uses them | When GNOME is gone ([T-0101](../T-0101-replace-gnome-with-niri/ticket.md)) |

`nix/modules/nixos/system-setup.nix`, `docker.nix` and `wsl.nix` stay: the new system imports them. Afterwards update ADR-0001, ADR-0092, T-0104 and the WSL guides.

## State

- 2026-12-30: an earlier version of these steps was sent to the session `W11-WSL2-setup` on the Windows computer. No answer has been seen.
