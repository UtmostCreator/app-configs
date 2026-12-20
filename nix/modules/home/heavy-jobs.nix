{ lib, pkgs, ... }:
# Budget and queue for heavy developer jobs (T-0076, ADR-0068). The slice sits
# beside app-terminals.slice, so a build cannot throttle the tabs and AI
# sessions that started it. Jobs enter it only through `heavy-run`.
#
# CPUWeight=idle makes jobs yield to other app.slice units. It does not apply
# against session.slice, and Nix builds run in the daemon, outside this slice.
# MemoryMax bounds a job, which is killed when reclaim is not enough. There is
# deliberately no MemoryHigh: the kernel documents it for use with an external
# monitor.
# ConcurrencySoftMax (systemd 258+) queues further jobs.
#
# See docs/platforms/nixos/desktop-stability.md. Tested by
# tests/bash/heavy-run.bats, tests/bash/terminal-memory-limits.bats and
# nix/tests/niri-workload-isolation.nix.
let
  reporter = pkgs.writeShellScript "heavy-run-report" (
    builtins.readFile ./scripts/heavy-run-report.sh
  );
in
lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
  home.packages = [
    (pkgs.writeShellApplication {
      name = "heavy-run";
      # No runtimeInputs: they would be put first in the PATH the job gets.
      text = ''
        heavy_run_reporter=${reporter}
        ${builtins.readFile ./scripts/heavy-run.sh}
      '';
    })
  ];
  systemd.user.slices.app-heavy = {
    Unit = {
      Description = "Heavy developer jobs (idle CPU weight, one at a time)";
      # Restarting a slice stops every job in it.
      X-SwitchMethod = "keep-old";
    };
    Slice = {
      MemoryAccounting = true;
      CPUWeight = "idle";
      MemoryMax = "45%";
      MemorySwapMax = "5%";
      ConcurrencySoftMax = 1;
    };
  };
}
