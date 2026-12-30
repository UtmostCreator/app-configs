# TODO(niri-trial): pending test and removal, see T-0032.
# A new system gets three tries to start. After that systemd-boot takes the
# entry that sys-update kept as "default": the one that ran before (T-0103).
# The option is used as in ryan4yin/nix-config, lib/genVmHostModule.nix at
# 5d55f426. There the disk opens by itself; here each try asks for the
# passphrase, and a start that is switched off at that question counts too.
{
  config,
  lib,
  pkgs,
  ...
}:
let
  result = "/run/app-configs-boot/failed-generation";
in
{
  boot.loader.systemd-boot.bootCounting.enable = true;
  # By itself systemd counts a start as good before any login is possible. Here
  # it also needs the login screen. What comes after it, such as a black screen
  # in Niri, is not noticed: use sys-update rollback for that.
  systemd.services.app-configs-login-ready = lib.mkIf config.services.greetd.enable {
    description = "Check that the login screen runs before this start counts as good";
    requiredBy = [ "boot-complete.target" ];
    before = [ "boot-complete.target" ];
    after = [ "greetd.service" ];
    # Only while the tries of a new system are counted. greetd waits up to five
    # seconds for other jobs, this one too, so later starts must not have it.
    unitConfig.ConditionPathExists = "/sys/firmware/efi/efivars/LoaderBootCountPath-4a67b082-0a4c-41cf-b6c7-440b29bb8c4f";
    serviceConfig.Type = "oneshot";
    path = [
      pkgs.gawk
      pkgs.systemd
    ];
    # Neither greetd nor its processes tell: greetd counts as active before it
    # runs anything, and systemd starts it again when the greeter dies. A login
    # screen is a session of greetd that is still there after five seconds, or
    # that the owner has replaced by logging in.
    script = ''
      sessions() {
        for id in $(loginctl list-sessions --no-legend | awk '{ print $1 }'); do
          loginctl show-session "$id" --property=Id --property=Service --property=State --property=Class |
            awk -F= '{ v[$1] = $2 } END { if (v["Service"] == "greetd" && v["State"] != "closing") print v["Id"], v["Class"] }'
        done
      }
      for _ in $(seq 30); do
        before=$(sessions)
        if [ -n "$before" ]; then
          sleep 5
          after=$(sessions)
          if [ "$after" = "$before" ]; then exit 0; fi
          case "$after" in *" user"*) exit 0 ;; esac
        fi
        sleep 1
      done
      echo "The login screen did not stay up." >&2
      exit 1
    '';
  };

  # NixOS writes "preferred NEW" to loader.conf, which comes before the entry
  # that sys-update keeps. After three failed starts of nvidia-open the plain
  # variant of the same new system would start, and not the earlier system.
  # As "default" the line only counts when no choice is stored in the firmware.
  boot.loader.systemd-boot.extraInstallCommands = ''
    conf=/boot/loader/loader.conf
    ${pkgs.gawk}/bin/awk '
      /^preferred / { sub(/^preferred/, "default"); chosen = 1 }
      chosen && /^default nixos-\*$/ { next }
      { print }' "$conf" > "$conf.new"
    ${pkgs.coreutils}/bin/sync "$conf.new"
    ${pkgs.coreutils}/bin/mv -f "$conf.new" "$conf"
  '';

  # The boot files are readable by root only. Publish one number: the installed
  # generation, when its tries are used up and another one is running.
  systemd.services.app-configs-boot-result = {
    description = "Record whether the installed generation failed to start";
    wantedBy = [ "multi-user.target" ];
    unitConfig.RequiresMountsFor = [ "/boot" ];
    path = [
      pkgs.jq
      pkgs.systemd
    ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
      RuntimeDirectory = "app-configs-boot";
      RuntimeDirectoryMode = "0755";
      UMask = "0022";
    };
    script = ''
      # A failure here must show as a failed service, not as "all is well".
      set -o pipefail
      link=$(readlink /nix/var/nix/profiles/system)
      generation=''${link#system-}
      generation=''${generation%-link}
      bootctl --esp-path=/boot --json=short list |
        jq -r --arg generation "$generation" '
          [.[] | select((.version // "") == $generation)] as $mine |
          if any($mine[]; .isSelected) then empty
          elif any($mine[]; .triesLeft == 0) then $generation
          else empty end' > ${result}
    '';
  };

  systemd.user.services.app-configs-boot-notice = {
    description = "Say that the installed generation failed to start";
    wantedBy = [ "graphical-session.target" ];
    after = [ "graphical-session.target" ];
    unitConfig.ConditionFileNotEmpty = result;
    serviceConfig.Type = "oneshot";
    # Without a notification service the line in sys-readiness has to do.
    script = ''
      generation=$(cat ${result})
      for _ in 1 2 3 4 5 6; do
        ${lib.getExe pkgs.libnotify} --urgency=critical --app-name=sys-update \
          "Generation $generation did not start" \
          "The earlier system is running. Next: sys-readiness" && exit 0
        sleep 5
      done
    '';
  };
}
