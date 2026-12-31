# TODO(niri-trial): pending test and removal, see T-0032.
# The guest shared by the Niri session, workload-isolation and graphical
# tests. Workload isolation selects the personal profile to exercise Herdr,
# so it builds a separate system. Keep other differences in the test scripts.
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
  # ever focused. Use compositor bindings, `niri msg` or a PTY for input.
  # niri-graphical.nix uses GL-capable QEMU for checks that need focus.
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
