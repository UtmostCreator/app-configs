# TODO(niri-trial): pending test and removal, see T-0032.
# Checks that need a Niri session with a working display output (T-0032):
# keyboard focus, typing into windows, focus order through the window
# backend, the cgroup of typed commands, the application keys and the
# recent-projects picker, and unlocking with the password.
#
# niri's DRM backend refuses software rendering, and the QEMU that NixOS
# tests use by default has no GL. This test runs a QEMU with a virgl GPU
# that renders through a DRM render node of the machine it runs on. The Nix
# build sandbox has no such node, so the flake exports only the driver:
#   nix build -o result ./nix#niri-graphical-vm-driver
#   result/bin/nixos-test-driver
{
  inputs,
  pkgs,
  self,
  vars,
}:
let
  user = vars.username;
in
pkgs.testers.runNixOSTest {
  name = "linux-niri-graphical";
  node.specialArgs = { inherit inputs self vars; };
  node.pkgsReadOnly = false;
  qemu.package = pkgs.qemu_kvm;
  nodes.machine = {
    imports = [ ./niri-vm-node.nix ];
    # These change the VM start script only. The system stays the one the
    # session and workload-isolation tests boot.
    virtualisation.qemu.options = [
      "-vga none"
      "-device virtio-vga-gl"
      "-display egl-headless"
      # Read by stop_without_cleanup; relative to the VM state directory.
      "-pidfile qemu.pid"
    ];
  };

  testScript = ''
    ${builtins.readFile ./niri-graphical.py}
    prepare_host()
    machine.start()
    try:
        machine.wait_for_unit("greetd.service")
        machine.wait_for_unit("home-manager-${user}.service")
        run_graphical(machine, "${user}", "vmtest", "${../modules/home/scripts}")
    finally:
        stop_without_cleanup(machine)
  '';
}
