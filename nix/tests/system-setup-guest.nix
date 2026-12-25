# `sudo sys-setup --apply` for real, in a NixOS machine with its own /etc/nixos:
# rebuild, second run, your own values, a failed build, a rollback, and what the
# Nix daemon does with fsync-store-paths. No network, nothing stubbed.
# Not the real thing: the kernel is started by QEMU and there is no boot loader, so
# the machine always starts with its first system again.
# Run: mise run test:guests system system-recovery
{
  pkgs,
  inputs,
  part, # system | system-recovery: guests that can run at the same time
}:
let
  inherit (pkgs) lib;
  repository = lib.cleanSource ../..;
  # The systems that the guest builds, evaluated here so that every build input is there.
  evaluate =
    own:
    (import (inputs.nixpkgs + "/nixos") {
      system = "x86_64-linux";
      configuration = {
        imports = [
          ./system-setup-base.nix
          ../modules/nixos/system-setup.nix
          own
        ];
        myConfig.systemSetup = {
          user = "alice";
          timeZone = "Europe/London";
          linger = true;
        };
      };
    }).config;
  targets = map evaluate (
    if part == "system" then
      [
        { }
        { myConfig.systemSetup.trusted = true; }
      ]
    else
      [
        { }
        {
          programs.fish.enable = false;
          nix.settings.fsync-store-paths = false;
        }
        { environment.etc.marker.text = "2"; }
      ]
  );
in
pkgs.testers.runNixOSTest {
  name = "${part}";
  node.pkgsReadOnly = false;
  nodes.machine = {
    imports = [ ./system-setup-base.nix ];
    system.extraDependencies = [
      repository
      inputs.nixpkgs.outPath
      pkgs.stdenv
      pkgs.stdenvNoCC
    ]
    ++ lib.concatMap (target: [
      target.system.build.toplevel
      target.system.build.toplevel.inputDerivation
      target.system.build.etc.inputDerivation
      target.system.path.inputDerivation
    ]) targets;
  };
  testScript = ''
    repository = "${repository}"
    part = "${part}"
    nixpkgs = "${inputs.nixpkgs.outPath}"
  ''
  + builtins.readFile ./system-setup-guest.py;
}
