# TODO(niri-trial): pending test and removal, see T-0032.
# The guest shared by the Niri session, workload-isolation and graphical
# tests. All three boot this exact node, so Nix builds one system for them.
# Keep test-specific settings in the test scripts; a node difference builds a
# second system.
{ lib, vars, ... }:
{
  imports = [ ../hosts/linux-niri/system.nix ];
  users.users.${vars.username}.initialPassword = "vmtest";
  virtualisation.memorySize = 4096;
  # One vCPU (the default) on purpose. Measured 2026-12-03: four vCPUs cut the
  # session test from about 26 s to about 20 s, but 1 run in 25 timed out
  # waiting for the first Ghostty window while xwayland-satellite logged
  # output-offset updates in a loop; 15 runs with one vCPU all passed. For a
  # faster interactive loop, run a built driver with QEMU_OPTS="-smp 4".
  # With the default test QEMU, Niri has no display output in this guest
  # (`niri msg outputs` prints {}): it gets no usable renderer. Nothing is
  # ever focused, so the session and workload-isolation tests use key
  # bindings and `niri msg`, not typing into a window. niri-graphical.nix
  # boots the same system with a GL-capable QEMU for checks that need focus.
  # Both desktops' monitor is opt-in. The guest runs it, so its timer, alerts and
  # evidence are tested in a real session (T-0069).
  home-manager.sharedModules = [ { myConfig.memoryPressureMonitor.enable = true; } ];
  # The host stamps the git revision into the system, which changes about 35
  # derivations on every commit. A fixed value lets a commit that does not
  # touch the guest reuse the built test. The install test
  # (niri-install.nix) keeps the real revision.
  system.configurationRevision = lib.mkForce "vm-test";
  # A specialisation is a second full system. These tests never boot one;
  # the install test builds and checks nvidia-open.
  specialisation = lib.mkForce { };
}
