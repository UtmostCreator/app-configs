{ lib, pkgs, ... }:
# Application memory ceilings for the systemd user app.slice. GNOME Shell ran
# in session.slice during the desktop audit.
#
# On systemd 260.1, percentage-based MemoryMax and MemorySwapMax both scale
# with physical RAM. The kernel enforces the swap ceiling in memory.swap.max.
# These limits bound workloads in app.slice. Other slices, containers and
# kernel allocations can still exhaust the host before app.slice hits a cap.
#
# A drop-in, not systemd.user.slices.app: that would replace the unit systemd
# ships. The app-slice-memory-limit flake check evaluates the rendered drop-in.
lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
  xdg.configFile."systemd/user/app.slice.d/50-memory-limit.conf".text = ''
    [Slice]
    MemoryMax=90%
    MemorySwapMax=75%
  '';
}
