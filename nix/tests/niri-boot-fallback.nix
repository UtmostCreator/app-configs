# TODO(niri-trial): pending test and removal, see T-0032.
# The promise of T-0103 on a real UEFI start: a system that fails three times is
# left, and the earlier one starts without a key press. sys-update itself is
# covered by tests/bash/niri-maintenance.bats; this proves the two boot choices
# that it makes (pin_entry, then set-preferred) and the notice after login.
{ pkgs }:
let
  base = {
    imports = [ ../hosts/linux-niri/boot-recovery.nix ];
    virtualisation.useBootLoader = true;
    virtualisation.useEFIBoot = true;
    boot.loader.systemd-boot.enable = true;
    boot.loader.efi.canTouchEfiVariables = true;
    boot.loader.timeout = pkgs.lib.mkForce 1;
    system.switch.enable = true;
    services.greetd.enable = true;
    services.greetd.settings.default_session.command =
      "${pkgs.greetd}/bin/agreety --cmd ${pkgs.bashInteractive}/bin/bash";
    environment.systemPackages = [ pkgs.jq ];
    environment.etc."machine-id".text = "1234567890abcdef1234567890abcdef\n";
    # The variant that runs, as nvidia-open does on the laptop.
    specialisation.variant.configuration.environment.etc.variant.text = "variant\n";
  };
in
pkgs.testers.runNixOSTest {
  name = "linux-niri-boot-fallback";
  nodes = {
    machine =
      { nodes, ... }:
      {
        imports = [ base ];
        # In the store, but not held by this system: the last subtest removes it.
        virtualisation.additionalPaths = [ nodes.bad.system.build.toplevel ];
      };
    bad = {
      imports = [ base ];
      # A greeter that starts and dies, as after a broken update.
      services.greetd.settings.default_session.command = pkgs.lib.mkForce "${pkgs.coreutils}/bin/false";
    };
  };
  testScript =
    { nodes, ... }:
    ''
      boot = "bootctl --esp-path=/boot"

      def entry(init):
          return machine.succeed(
              f"{boot} --json=short list | jq -r --arg init 'init={init}/init' "
              "'.[] | select((.options // \"\" | split(\" \") | index($init)) != null) | .id'"
          ).strip()

      def running():
          machine.wait_for_unit("multi-user.target")
          return machine.succeed("readlink -f /run/booted-system").strip()

      machine.start(allow_reboot=True)
      machine.wait_for_unit("multi-user.target")
      good = machine.succeed("readlink -f /run/current-system/specialisation/variant").strip()
      bad = machine.succeed("readlink -f ${nodes.bad.system.build.toplevel}/specialisation/variant").strip()

      with subtest("run the variant, as the owner does"):
          machine.succeed(f"{boot} set-oneshot {entry(good)}")
          machine.reboot()
          assert running() == good
          machine.wait_for_unit("systemd-bless-boot.service")
          machine.succeed(f"{boot} --json=short list | jq -e '.[] | select(.isSelected) | .triesLeft == null'")
          machine.fail("test -s /run/app-configs-boot/failed-generation")

      with subtest("stage a system that cannot start, in the order of sys-update"):
          machine.succeed(f"{boot} set-default {entry(good)} && {boot} set-preferred {entry(good)}")
          machine.succeed(
              "nix-env -p /nix/var/nix/profiles/system --set ${nodes.bad.system.build.toplevel}"
          )
          machine.succeed("${nodes.bad.system.build.toplevel}/bin/switch-to-configuration boot")
          selected = machine.succeed(f"{boot} --json=short list | jq -r '.[] | select(.isDefault) | .id'").strip()
          assert selected == entry(good), "an interrupted update must still start the working system"
          machine.succeed(f"{boot} set-preferred {entry(bad)}")

      with subtest("three tries, then the earlier variant by itself"):
          for attempt in range(3):
              machine.reboot()
              assert running() == bad, f"try {attempt + 1}"
              machine.wait_until_succeeds("systemctl is-failed app-configs-login-ready.service", timeout=120)
          machine.reboot()
          now = running()
          assert now == good, f"started {now} instead"

      with subtest("the failure is known after the start"):
          machine.wait_for_unit("app-configs-boot-result.service")
          assert machine.succeed("cat /run/app-configs-boot/failed-generation").strip() == "2"
          # sys-update has to accept this state: the skipped entry stays "default".
          state = machine.succeed(
              f"{boot} --json=short list | jq -r '.[] | select(.isDefault) | [.id, .triesLeft] | @tsv'"
          ).split()
          assert state == [entry(bad), "0"], state

      with subtest("a one-time choice still wins"):
          machine.succeed(f"{boot} set-oneshot {entry(bad)}")
          machine.reboot()
          assert running() == bad
          machine.reboot()
          assert running() == good

      # No command of this repository removes system versions, so plain Nix does it.
      # tests/bash/generation-retention.bats checks which versions must stay.
      with subtest("an old version that was kept still starts after pruning (T-0079)"):
          profile = "/nix/var/nix/profiles/system"
          # Run another version: a running system is safe from garbage collection.
          machine.succeed(f"{boot} set-oneshot {entry(bad)}")
          machine.reboot()
          assert running() == bad
          machine.succeed(f"nix-env -p {profile} --set {bad}")
          # G44: leave little space on the guest EFI partition through pruning and reboot.
          machine.succeed("mountpoint -q /boot")
          free = "df -BM --output=avail /boot | tail -1 | tr -d M"
          blocks = int(machine.succeed(free)) - 16
          assert blocks > 0, blocks
          machine.succeed(f"dd if=/dev/zero of=/boot/filler bs=1M count={blocks} conv=fsync")
          assert 0 < int(machine.succeed(free)) <= 16
          machine.succeed(f"nix-env -p {profile} --delete-generations 2 && nix-collect-garbage")
          machine.succeed(f"{profile}/bin/switch-to-configuration boot")
          kept = machine.succeed(f"cd {profile}-1-link/.. && ls -d system-*-link").split()
          assert kept == ["system-1-link", "system-3-link"], kept
          machine.fail("test -e ${nodes.bad.system.build.toplevel}")
          assert entry("${nodes.bad.system.build.toplevel}") == ""
          machine.succeed(f"{boot} set-oneshot {entry(good)}")
          machine.reboot()
          assert running() == good
          machine.wait_for_unit("greetd.service")
          assert 0 < int(machine.succeed(free)) <= 16
    '';
}
