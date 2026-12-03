# Workload isolation in a running Niri session (T-0064, ADR-0054): cgroup
# placement, kernel-enforced memory ceilings and a bounded leaf OOM. Every
# allocation happens inside this guest.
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
  name = "linux-niri-workload-isolation";
  node.specialArgs = { inherit inputs self vars; };
  node.pkgsReadOnly = false;
  nodes.machine = {
    imports = [ ../hosts/linux-niri/system.nix ];
    virtualisation.memorySize = 4096;
    users.users.${user}.initialPassword = "vmtest";
    # The test instrumentation panics the guest on any OOM, including a
    # cgroup OOM. Use the kernel default of the installed host, so the leaf
    # OOM below is handled the way the laptop would handle it.
    boot.kernel.sysctl."vm.panic_on_oom" = 0;
  };

  testScript = ''
    ${builtins.readFile ./niri-workload-isolation.py}
    machine.start()
    machine.wait_for_unit("greetd.service")
    machine.wait_for_unit("home-manager-${user}.service")
    run_workload_isolation(machine, "${user}", "vmtest")
  '';
}
