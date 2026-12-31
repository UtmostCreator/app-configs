# TODO(niri-trial): pending test and removal, see T-0032.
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
    imports = [ ./niri-vm-node.nix ];
    home-manager.users.${user}.myConfig.profile = "personal";
  };

  testScript = ''
    ${builtins.readFile ./niri-workload-isolation.py}
    machine.start()
    machine.wait_for_unit("greetd.service")
    machine.wait_for_unit("home-manager-${user}.service")
    run_workload_isolation(machine, "${user}", "vmtest")
  '';
}
