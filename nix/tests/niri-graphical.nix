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
  veilaTrial ? false,
}:
let
  user = vars.username;
  chooser = pkgs.writeShellScript "test-file-chooser" ''
    export GI_TYPELIB_PATH=${pkgs.glib}/lib/girepository-1.0
    exec ${pkgs.python3.withPackages (ps: [ ps.pygobject3 ])}/bin/python3 ${./niri-chooser.py} "$@"
  '';
  probe = if veilaTrial then pkgs.libsecret else chooser;
in
pkgs.testers.runNixOSTest {
  name = if veilaTrial then "linux-niri-veila-graphical" else "linux-niri-graphical";
  node.specialArgs = { inherit inputs self vars; };
  node.pkgsReadOnly = false;
  qemu.package = pkgs.qemu_kvm;
  nodes.machine = {
    imports = [
      ./niri-vm-node.nix
    ]
    ++ pkgs.lib.optional veilaTrial {
      myConfig.veilaTrial.enable = true;
      # Exercise the real sleep unit and its gate without suspending QEMU.
      systemd.services.systemd-suspend.serviceConfig.ExecStart = [
        ""
        "${pkgs.coreutils}/bin/touch /run/veila-test-suspended"
      ];
    };
    system.extraDependencies = [ probe ];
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
    ${pkgs.lib.optionalString veilaTrial (builtins.readFile ./niri-veila.py)}
    prepare_host()
    machine.start()
    try:
        machine.wait_for_unit("greetd.service")
        machine.wait_for_unit("home-manager-${user}.service")
        ${
          if veilaTrial then
            ''run_veila(machine, "${user}", "vmtest", subtest, "${pkgs.libsecret}/bin/secret-tool")''
          else
            ''run_graphical(machine, "${user}", "vmtest", "${../modules/home/scripts}", "${chooser}")''
        }
    finally:
        stop_without_cleanup(machine)
  '';
}
