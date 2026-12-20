{ lib, pkgs, ... }:
# Memory budget for terminal work, shared by the GNOME desktop (gui.nix) and
# the integrated Niri user (nix/hosts/linux-niri/home.nix).
#
# Every Ghostty tab or split is a transient
# app-ghostty-surface-transient-*.scope. A dash-prefix drop-in moves new tabs
# into app-terminals.slice and caps each tab. Verified with systemd 260 on
# GNOME and with systemd 262 in the Niri guest test.
#
# The shared RAM budget is soft 60% / hard 70%. Each tab has a soft 40% /
# hard 50% ceiling inside it. systemd resolves the RAM and swap percentages
# against physical RAM. These ceilings bound workloads in the slice. Other
# workloads can create host-wide pressure independently. A cgroup OOM can
# select any eligible workload inside the cgroup that reached its ceiling.
# systemd-oomd can monitor individual tabs.
#
# The Ghostty main process stays outside the slice: Niri starts it in
# app-niri-ghostty-*.scope, GNOME in app-com.mitchellh.ghostty.service and
# Vicinae inside vicinae.service. Existing tabs keep their old placement
# until reopened. Tune from
# `systemctl --user show app-terminals.slice -p MemoryPeak`.
# See docs/platforms/nixos/desktop-stability.md. Tested by
# tests/bash/terminal-memory-limits.bats and
# nix/tests/niri-workload-isolation.nix.
{
  imports = [
    ./heavy-jobs.nix
    ./memory-pressure-monitor.nix
  ];
  config = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
    xdg.configFile."systemd/user/app-ghostty-surface-transient-.scope.d/50-memory.conf".text = ''
      [Scope]
      Slice=app-terminals.slice
      MemoryHigh=40%
      MemoryMax=50%
      MemorySwapMax=12%
    '';
    systemd.user.slices.app-terminals = {
      Unit = {
        Description = "Terminals and AI agent services (shared memory budget)";
        # Never restart this slice on a Home Manager switch: restarting a slice
        # stops every terminal tab and remote-control service inside it. That
        # happened on 2026-11-24 when changed limits were switched in, and the
        # Claude Remote Control servers stayed down for days. After changing the
        # limits below, check `systemctl --user show app-terminals.slice -p
        # MemoryHigh -p MemoryMax`; if they did not apply, they will at the next
        # login (restarting the slice by hand also stops everything in it).
        X-SwitchMethod = "keep-old";
      };
      Slice = {
        MemoryAccounting = true;
        MemoryHigh = "60%";
        MemoryMax = "70%";
        # systemd 260.1 scales this against physical RAM. Read memory.swap.max
        # for the kernel-enforced ceiling in bytes.
        MemorySwapMax = "25%";
      };
    };
  };
}
